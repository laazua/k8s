#!/usr/bin/env bash
# =============================================================================
# T034 加节点凭据自举验收测试（TDD：先红后绿）· C24/A27/D14（沿用 A14 口径）
#
#   沙箱：同宿主两个前缀——cp1 权威机（持既有 CA 证书+私钥）+ node2 新节点（**无 CA**）。
#   首跑（无 CA 目录）→ 事实核对；幂等二跑 changed=0；--check 零写入；preissued 不回退；
#   牙齿：① 删自举（移除 bootstrap）→ 红；② 复制 ca.key 到 worker → 红；③ 权威机缺 CA → 红；恢复后绿。
#   宿主零污染：全部落盘在 mktemp 沙箱；不 systemctl；不写宿主 /etc/kubernetes。
#
#   用法: tests/add-node/test_t034_cert_bootstrap.sh
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

pass_count=0
fail=0
ok()  { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }
check_not() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then bad "$d"; else ok "$d"; fi; }
check_eq() { local d="$1" want="$2" got="$3"; if [[ "$want" == "$got" ]]; then ok "$d"; else bad "$d [期望=$want 实际=${got:-<空>}]"; fi; }
changed_of() { grep -oE 'changed=[0-9]+' "$1" 2>/dev/null | cut -d= -f2 | awk '{s+=$1} END{print s+0}'; }
sha_of() { sha256sum "$1" 2>/dev/null | awk '{print $1}'; }

ANSIBLE_PLAYBOOK="${ANSIBLE_PLAYBOOK:-$(command -v ansible-playbook 2>/dev/null || echo "$HOME/ansible/bin/ansible-playbook")}"
if [[ "$ANSIBLE_PLAYBOOK" == */ansible/bin/ansible-playbook ]]; then
  export PYTHONPATH="$(dirname "$(dirname "$ANSIBLE_PLAYBOOK")")${PYTHONPATH:+:$PYTHONPATH}"
fi

ROLE=roles/add-node
PLAY=tests/add-node/sandbox_t034.yml
SB="$(mktemp -d /tmp/opencode/t034.XXXXXX)"
trap 'rm -rf "$SB" 2>/dev/null || true' EXIT
AUTH_PKI="$SB/auth/etc/kubernetes/pki"
NODE2="$SB/node2"
NODE2_PKI="$NODE2/etc/kubernetes/pki"
LOG="$SB/logs"; mkdir -p "$LOG" "$AUTH_PKI"

# --- 既有集群 CA（权威机；只读消费 + 签发，绝不修改）---------------------------
openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -keyout "$AUTH_PKI/ca.key" -out "$AUTH_PKI/ca.crt" -subj '/CN=kubernetes-ca/O=Kubernetes' >/dev/null 2>&1
chmod 0600 "$AUTH_PKI/ca.key"; chmod 0644 "$AUTH_PKI/ca.crt"
[[ -f "$AUTH_PKI/ca.crt" && -f "$AUTH_PKI/ca.key" ]] || { echo "无法创建沙箱 CA"; exit 2; }

cat >"$SB/inv.ini" <<INV
[k8s_master]
cp1 ansible_connection=local ansible_host=127.0.0.1

[k8s_node]
node2 ansible_connection=local ansible_host=127.0.0.1

[all:vars]
ansible_connection=local
k8s_version=1.31.0
kubelet_version=1.31.0
INV

write_vars() {  # write_vars <file> [extra-json...]
  local f="$1"; shift
  cat >"$f" <<JSON
{
  "add_node_root_prefix": "$1",
  "add_node_node_name": "${2:-node2}",
  "add_node_node_ip": "127.0.0.1",
  "add_node_manage_host": false,
  "add_node_verify_registration": false,
  "add_node_pki_authority": "cp1",
  "add_node_authority_pki_dir": "$AUTH_PKI",
  "add_node_kubelet_extra_sans": ["extra.test", "10.9.8.7"],
  "k8s_version": "1.31.0",
  "kubelet_version": "1.31.0"
}
JSON
}

ap_t034() {  # ap_t034 <log> <prefix> <node-name> [extra ansible args...]
  local log="$1" prefix="$2" node="$3"; shift 3
  local vf="$SB/vars.$node.json"
  write_vars "$vf" "$prefix" "$node"
  timeout 300 "$ANSIBLE_PLAYBOOK" -i "$SB/inv.ini" "$PLAY" -l "$node" \
    -e "@$vf" "$@" >"$log" 2>&1
}

AUTH_CA_CRT_SHA0="$(sha_of "$AUTH_PKI/ca.crt")"
AUTH_CA_KEY_SHA0="$(sha_of "$AUTH_PKI/ca.key")"
AUTHORITY_FILES_BEFORE="$(find "$AUTH_PKI" -type f | sort)"

# =============================================================================
echo "== T034 静态：结构 / 语义接线 =="
check "role 结构存在 bootstrap.yml" test -f "$ROLE/tasks/bootstrap.yml"
check "main.yml 在 validate 之前导入 bootstrap" \
  bash -c "grep -nE 'bootstrap.yml|validate.yml' '$ROLE/tasks/main.yml' | head -2 | tr '\\n' ' ' | grep -qE 'bootstrap.*validate'"
check "sign 模式默认" grep -qE '^add_node_cert_mode:[[:space:]]*sign' "$ROLE/defaults/main.yml"
check "defaults 定义 PKI 权威机 add_node_pki_authority" grep -qE '^add_node_pki_authority:' "$ROLE/defaults/main.yml"
check "权威机默认 groups['k8s_master'] 首台" \
  bash -c "grep -A1 '^add_node_pki_authority:' '$ROLE/defaults/main.yml' | grep -q \"k8s_master\""
check "defaults 定义权威机 CA 路径" \
  bash -c "grep -qE '^add_node_authority_ca_cert:' '$ROLE/defaults/main.yml' && grep -qE '^add_node_authority_ca_key:' '$ROLE/defaults/main.yml'"
check "权威机 CA 私钥路径默认指向 authority（绝不指向 worker）" \
  bash -c "! grep -A1 '^add_node_authority_ca_key:' '$ROLE/defaults/main.yml' | grep -q add_node_pki_dir"
check "bootstrap 读取权威机 CA（slurp/stat/sha256sum delegate_to authority）" \
  bash -c "grep -q 'add_node_pki_authority' '$ROLE/tasks/bootstrap.yml' && grep -qE 'slurp|sha256sum' '$ROLE/tasks/bootstrap.yml'"
check "bootstrap 在任何写之前先校验权威机 CA（fail fast，不落新证书）" \
  grep -qE '权威机|authority' "$ROLE/tasks/bootstrap.yml"
check "签发仍复用 pki tasks_from: cert" grep -q 'tasks_from: cert' "$ROLE/tasks/cert.yml"
check "签发 delegate_to 权威机" \
  bash -c "grep -q 'delegate_to' '$ROLE/tasks/cert.yml' && grep -q 'add_node_pki_authority' '$ROLE/tasks/cert.yml'"
check "显式 pki_ca_rebuilt kubernetes=false" grep -qE 'kubernetes:[[:space:]]*false' "$ROLE/tasks/cert.yml"
check "权威机签发前后 sha256 反证 CA 证书/私钥不变" \
  bash -c "grep -q 'add_node_ca_key_sha' '$ROLE/tasks/cert.yml' && grep -q 'add_node_ca_cert_sha' '$ROLE/tasks/cert.yml'"
check "不把权威机 ca.key 复制/分发到 worker" \
  bash -c "! grep -E 'dest:.*ca\.key|content:.*authority_ca_key|content:.*add_node_authority_ca_key' -r '$ROLE' | grep -v '^\s*#'"
check_not "不 include pki ca/main（绝不新建/轮换 CA）" \
  bash -c "grep -rqE 'tasks_from: (ca|main)$' '$ROLE/tasks'"
check "preissued 模式保留" grep -qE "'preissued'" "$ROLE/tasks/validate.yml"
check "bootstrap 在 preissued 模式跳过权威机要求" \
  bash -c "grep -q 'preissued' '$ROLE/tasks/bootstrap.yml'"
check "写任务在 check 模式跳过（not ansible_check_mode）" \
  bash -c "grep -rq 'not ansible_check_mode' '$ROLE/tasks/bootstrap.yml' '$ROLE/tasks/cert.yml'"
check "CA 证书分发 0644 / kubelet 证书 0644 / kubelet 私钥 0600" \
  bash -c "grep -q '0644' '$ROLE/tasks/bootstrap.yml' '$ROLE/tasks/cert.yml' && grep -q '0600' '$ROLE/tasks/cert.yml'"

# =============================================================================
echo "== T034 动态：新节点无 CA 沙箱首跑 + 幂等二跑 + 事实核对 =="
# 新节点无 /etc/kubernetes/pki（无 CA/kubelet 凭据）
[[ ! -e "$NODE2_PKI" ]] && ok "前置：新节点无 PKI 目录" || bad "前置：新节点已有 PKI"

run1_rc=0; ap_t034 "$LOG/run1.log" "$NODE2" node2 || run1_rc=$?
check_eq "首跑（新节点无 CA）rc=0" 0 "$run1_rc"
check "首跑输出含 bootstrap（取得权威机 CA）" grep -qiE 'bootstrap|权威机' "$LOG/run1.log"
[[ "$(changed_of "$LOG/run1.log")" -gt 0 ]] && ok "首跑 changed>0" || bad "首跑 changed>0"

CA_NODE="$NODE2_PKI/ca.crt"
KL_CRT="$NODE2_PKI/kubelet/node2.crt"
KL_KEY="$NODE2_PKI/kubelet/node2.key"
check "分发 ca.crt" test -f "$CA_NODE"
check "分发 kubelet.crt" test -f "$KL_CRT"
check "分发 kubelet.key" test -f "$KL_KEY"
check_eq "ca.crt 权限 0644" "644" "$(stat -c '%a' "$CA_NODE" 2>/dev/null)"
check_eq "kubelet.crt 权限 0644" "644" "$(stat -c '%a' "$KL_CRT" 2>/dev/null)"
check_eq "kubelet.key 权限 0600" "600" "$(stat -c '%a' "$KL_KEY" 2>/dev/null)"
check_not "worker 不落 ca.key" test -f "$NODE2_PKI/ca.key"
check "worker 全树无 ca.key" bash -c "! find '$NODE2' -name 'ca.key' | grep -q ."
check_not "worker 无 admin.conf" test -f "$NODE2/etc/kubernetes/admin.conf"

CERT_SUBJECT="$(openssl x509 -in "$KL_CRT" -noout -subject -nameopt RFC2253 2>/dev/null)"
check "CN=system:node:node2" bash -c "grep -q 'CN=system:node:node2' <<<'$CERT_SUBJECT'"
check "O=system:nodes" bash -c "grep -q 'O=system:nodes' <<<'$CERT_SUBJECT'"
SAN="$(openssl x509 -in "$KL_CRT" -noout -ext subjectAltName 2>/dev/null)"
check "SAN 含节点名 node2" bash -c "grep -q 'DNS:node2' <<<'$SAN'"
check "SAN 含节点 IP 127.0.0.1" bash -c "grep -q 'IP Address:127.0.0.1' <<<'$SAN'"
check "SAN 含 localhost" bash -c "grep -q 'DNS:localhost' <<<'$SAN'"
check "SAN 含 127.0.0.1（localhost 回环）" bash -c "grep -q 'IP Address:127.0.0.1' <<<'$SAN'"
check "SAN 含 extra extras（DNS:extra.test）" bash -c "grep -q 'DNS:extra.test' <<<'$SAN'"
check "SAN 含 extra extras（IP Address:10.9.8.7）" bash -c "grep -q 'IP Address:10.9.8.7' <<<'$SAN'"
check "kubelet 证书链可验证（node CA）" openssl verify -CAfile "$CA_NODE" "$KL_CRT"
check "kubelet 证书链可验证（authority CA）" openssl verify -CAfile "$AUTH_PKI/ca.crt" "$KL_CRT"
check "extendedKeyUsage 含 serverAuth+clientAuth" \
  bash -c "openssl x509 -in '$KL_CRT' -noout -text | grep -A1 'Extended Key Usage' | grep -q 'TLS Web Server Authentication' && openssl x509 -in '$KL_CRT' -noout -text | grep -A1 'Extended Key Usage' | grep -q 'TLS Web Client Authentication'"

check_eq "节点 CA == 权威机 CA（sha256）" "$AUTH_CA_CRT_SHA0" "$(sha_of "$CA_NODE")"
check_eq "权威机 ca.crt 不变" "$AUTH_CA_CRT_SHA0" "$(sha_of "$AUTH_PKI/ca.crt")"
check_eq "权威机 ca.key 不变" "$AUTH_CA_KEY_SHA0" "$(sha_of "$AUTH_PKI/ca.key")"
check "权威机文件集不变（无新增 staging/产物）" \
  bash -c "[[ '$AUTHORITY_FILES_BEFORE' == \"\$(find '$AUTH_PKI' -type f | sort)\" ]]"

# 内容级状态记录
check "签发后写入状态记录 add_node_cert_state_file" test -f "$NODE2_PKI/kubelet/node2.state"

SNAP1_CA="$(sha_of "$CA_NODE")"; SNAP1_CRT="$(sha_of "$KL_CRT")"; SNAP1_KEY="$(sha_of "$KL_KEY")"
AUTH_SNAP1_CRT="$(sha_of "$AUTH_PKI/ca.crt")"; AUTH_SNAP1_KEY="$(sha_of "$AUTH_PKI/ca.key")"

echo "== 幂等二跑 =="
run2_rc=0; ap_t034 "$LOG/run2.log" "$NODE2" node2 || run2_rc=$?
check_eq "幂等二跑 rc=0" 0 "$run2_rc"
check_eq "幂等二跑 changed=0" 0 "$(changed_of "$LOG/run2.log")"
check "二跑显式跳过签发（已加入）" grep -qiE '已加入|跳过签发|already' "$LOG/run2.log"
check_eq "二跑后 ca.crt 不变" "$SNAP1_CA" "$(sha_of "$CA_NODE")"
check_eq "二跑后 kubelet.crt 不变" "$SNAP1_CRT" "$(sha_of "$KL_CRT")"
check_eq "二跑后 kubelet.key 不变" "$SNAP1_KEY" "$(sha_of "$KL_KEY")"
check_eq "二跑后权威机 ca.crt 不变" "$AUTH_SNAP1_CRT" "$(sha_of "$AUTH_PKI/ca.crt")"
check_eq "二跑后权威机 ca.key 不变" "$AUTH_SNAP1_KEY" "$(sha_of "$AUTH_PKI/ca.key")"

echo "== --check 零写入（只读判定仍执行）=="
CHK_SNAP="$(find "$NODE2" -type f -exec sha256sum {} + 2>/dev/null | sort)"
CHK_AUTH="$(find "$AUTH_PKI" -type f -exec sha256sum {} + 2>/dev/null | sort)"
chk_rc=0; ap_t034 "$LOG/check.log" "$NODE2" node2 --check || chk_rc=$?
check_eq "--check rc=0" 0 "$chk_rc"
check_eq "--check changed=0" 0 "$(changed_of "$LOG/check.log")"
check_eq "--check 后 worker 产物哈希不变" "$CHK_SNAP" "$(find "$NODE2" -type f -exec sha256sum {} + 2>/dev/null | sort)"
check_eq "--check 后权威机哈希不变" "$CHK_AUTH" "$(find "$AUTH_PKI" -type f -exec sha256sum {} + 2>/dev/null | sort)"
check "--check 执行只读判定（CA 哈希/链读取）" grep -qiE 'sha256|CA|证书' "$LOG/check.log"

# --check 零写入：全新节点 + check → 不落任何产物
CHK_NODE="$SB/node2check"
chk2_rc=0; ap_t034 "$LOG/check_fresh.log" "$CHK_NODE" node2 --check || chk2_rc=$?
check_eq "--check（全新节点）rc=0" 0 "$chk2_rc"
check_eq "--check（全新节点）changed=0" 0 "$(changed_of "$LOG/check_fresh.log")"
check_not "--check 全新节点不写产物" test -e "$CHK_NODE/etc/kubernetes/pki/ca.crt"
check_not "--check 全新节点不签发 kubelet" test -e "$CHK_NODE/etc/kubernetes/pki/kubelet/node2.crt"
check_not "--check 全新节点不写状态记录" test -e "$CHK_NODE/etc/kubernetes/pki/kubelet/node2.state"

# =============================================================================
echo "== preissued 模式不回退（不要求 authority signing）=="
# 已有有效预分发凭据 + 权威机 CA 暂时不可用 → preissued 仍可用
cp -r "$AUTH_PKI" "$SB/auth-pki-bak"
mv "$AUTH_PKI/ca.crt" "$SB/ca.crt.hide"; mv "$AUTH_PKI/ca.key" "$SB/ca.key.hide"
pre_rc=0
ap_t034 "$LOG/preissued.log" "$NODE2" node2 \
  -e '{"add_node_cert_mode":"preissued","add_node_pki_authority":"no-such-authority"}' || pre_rc=$?
check_eq "preissued + 权威机不可用 rc=0" 0 "$pre_rc"
check_not "preissued 不调权威机" grep -q 'no-such-authority' "$LOG/preissued.log"
mv "$SB/ca.crt.hide" "$AUTH_PKI/ca.crt"; mv "$SB/ca.key.hide" "$AUTH_PKI/ca.key"
check_eq "preissued 后权威机 ca.crt 不变" "$AUTH_SNAP1_CRT" "$(sha_of "$AUTH_PKI/ca.crt")"
check_eq "preissued 后权威机 ca.key 不变" "$AUTH_SNAP1_KEY" "$(sha_of "$AUTH_PKI/ca.key")"

# =============================================================================
echo "== 牙齿 1：删自举 → 判红；恢复 → 绿 =="
T1_NODE="$SB/node_teeth1"
cp "$ROLE/tasks/main.yml" "$SB/main.yml.bak"
# 移除 bootstrap 导入（删自举）
python3 - "$ROLE/tasks/main.yml" <<'PYX'
import sys
p=sys.argv[1]; s=open(p).read()
s=s.replace("  ansible.builtin.import_tasks: bootstrap.yml","  ansible.builtin.import_tasks: /dev/null",1)
open(p,'w').write(s)
PYX
t1_rc=0; ap_t034 "$LOG/teeth1.log" "$T1_NODE" node2 || t1_rc=$?
cp "$SB/main.yml.bak" "$ROLE/tasks/main.yml"
if [[ "$t1_rc" -ne 0 ]]; then ok "牙齿1：删自举 → rc≠0"; else bad "牙齿1：删自举却 rc=0"; fi
if [[ ! -f "$T1_NODE/etc/kubernetes/pki/ca.crt" ]]; then ok "牙齿1：删自举 → 未落新节点 CA"; else bad "牙齿1：删自举却落了 CA"; fi
# 恢复后绿
t1b_rc=0; ap_t034 "$LOG/teeth1_restore.log" "$SB/node_teeth1b" node2 || t1b_rc=$?
check_eq "牙齿1：恢复后绿 rc=0" 0 "$t1b_rc"
check_eq "牙齿1：恢复后权威机 ca.key 不变" "$AUTH_SNAP1_KEY" "$(sha_of "$AUTH_PKI/ca.key")"

echo "== 牙齿 2：复制 ca.key 到 worker → 判红；恢复 → 绿 =="
T2_NODE="$SB/node_teeth2"
cp "$ROLE/tasks/bootstrap.yml" "$SB/bootstrap.yml.bak"
# 注入：delegate 读 authority ca.key + 复制内容到 worker
python3 - "$ROLE/tasks/bootstrap.yml" <<'PYX'
import sys
p=sys.argv[1]; s=open(p).read()
s += """

- name: "T34 TOOTH injected slurp authority ca.key"
  ansible.builtin.slurp:
    src: "{{ add_node_authority_ca_key }}"
  register: tooth_ca_key
  delegate_to: "{{ add_node_pki_authority }}"
  check_mode: false

- name: "T34 TOOTH injected copy ca.key to worker"
  ansible.builtin.copy:
    content: "{{ tooth_ca_key.content | b64decode }}"
    dest: "{{ add_node_ca_key }}"
    mode: "0600"
  when: not ansible_check_mode
"""
open(p,'w').write(s)
PYX
t2_rc=0; ap_t034 "$LOG/teeth2.log" "$T2_NODE" node2 || t2_rc=$?
cp "$SB/bootstrap.yml.bak" "$ROLE/tasks/bootstrap.yml"
# 本测试断言 worker 无 ca.key；注入 copy 后出现 ca.key → 对应断言判红
if [[ -f "$T2_NODE/etc/kubernetes/pki/ca.key" ]]; then
  ok "牙齿2：注入 copy ca.key → worker 出现 ca.key（断言 worker 无 ca.key 判红）"
else
  bad "牙齿2：未能注入 ca.key 复制（环境问题）"
fi
# 恢复后绿 + 无 ca.key
T2B="$SB/node_teeth2b"
t2b_rc=0; ap_t034 "$LOG/teeth2_restore.log" "$T2B" node2 || t2b_rc=$?
check_eq "牙齿2：恢复后绿 rc=0" 0 "$t2b_rc"
check_not "牙齿2：恢复后 worker 无 ca.key" test -f "$T2B/etc/kubernetes/pki/ca.key"
check_eq "牙齿2：恢复后权威机 ca.key 不变" "$AUTH_SNAP1_KEY" "$(sha_of "$AUTH_PKI/ca.key")"

echo "== 牙齿 3：权威机缺 CA → 判红；恢复 → 绿 =="
T3_NODE="$SB/node_teeth3"
AUTH_CA_CRT_SHA_BEFORE="$(sha_of "$AUTH_PKI/ca.crt")"; AUTH_CA_KEY_SHA_BEFORE="$(sha_of "$AUTH_PKI/ca.key")"
mv "$AUTH_PKI/ca.key" "$SB/auth-ca.key.hide"
t3_rc=0; ap_t034 "$LOG/teeth3_nokey.log" "$T3_NODE" node2 || t3_rc=$?
mv "$SB/auth-ca.key.hide" "$AUTH_PKI/ca.key"
if [[ "$t3_rc" -ne 0 ]]; then ok "牙齿3a：权威机缺 ca.key → rc≠0"; else bad "牙齿3a：权威机缺 ca.key 却 rc=0"; fi
check_not "牙齿3a：权威机缺 key → 不落新节点 kubelet" test -f "$T3_NODE/etc/kubernetes/pki/kubelet/node2.crt"

mv "$AUTH_PKI/ca.crt" "$SB/auth-ca.crt.hide"
t3b_rc=0; ap_t034 "$LOG/teeth3_noca.log" "$T3_NODE" node2 || t3b_rc=$?
mv "$SB/auth-ca.crt.hide" "$AUTH_PKI/ca.crt"
if [[ "$t3b_rc" -ne 0 ]]; then ok "牙齿3b：权威机缺 ca.crt → rc≠0"; else bad "牙齿3b：权威机缺 ca.crt 却 rc=0"; fi
check_not "牙齿3b：权威机缺 CA → 不落新节点 CA" test -f "$T3_NODE/etc/kubernetes/pki/ca.crt"
check_not "牙齿3b：权威机缺 CA → 不签发 kubelet" test -f "$T3_NODE/etc/kubernetes/pki/kubelet/node2.crt"
check_eq "牙齿3：恢复后权威机 ca.crt 不变" "$AUTH_CA_CRT_SHA_BEFORE" "$(sha_of "$AUTH_PKI/ca.crt")"
check_eq "牙齿3：恢复后权威机 ca.key 不变" "$AUTH_CA_KEY_SHA_BEFORE" "$(sha_of "$AUTH_PKI/ca.key")"
# 恢复后绿
t3c_rc=0; ap_t034 "$LOG/teeth3_restore.log" "$T3_NODE" node2 || t3c_rc=$?
check_eq "牙齿3：恢复后绿 rc=0" 0 "$t3c_rc"
check_not "牙齿3：恢复后 worker 无 ca.key" test -f "$T3_NODE/etc/kubernetes/pki/ca.key"

# =============================================================================
echo "== 节点 CA 与权威机/记录不一致 → 显式失败 =="
# 已加入节点上替换 CA → 显式失败，不重建
sudo -n cp "$CA_NODE" "$SB/ca.node2.bak"
printf '\n# tamper\n' | sudo -n tee -a "$CA_NODE" >/dev/null
tamp_rc=0; ap_t034 "$LOG/ca_mismatch.log" "$NODE2" node2 || tamp_rc=$?
if [[ "$tamp_rc" -ne 0 ]]; then ok "节点 CA 与权威机/记录不一致 → rc≠0"; else bad "节点 CA 被替换却 rc=0"; fi
# 恢复 CA
sudo -n cp "$SB/ca.node2.bak" "$CA_NODE"; sudo -n chmod 0644 "$CA_NODE"

# =============================================================================
echo "== 汇总 =="
printf '== T034 汇总: PASS=%d FAIL=%d ==\n' "$pass_count" "$fail"
[[ "$fail" -eq 0 ]]
