#!/usr/bin/env bash
# =============================================================================
#  T038/T039 验收脚本（TDD：先红后绿）
#
#  用法: tests/ssh_ca/test_ssh_ca_keygen.sh
#
#  T038：site.yml 不再 import ssh-ca.yml；ssh-ca.yml 独立前置入口；文档顺序。
#  T039：roles/ssh-ca 可选自生成 SSH User CA 密钥对（控制端、幂等、私钥不入库/不上节点、
#        公钥自动喂给 TrustedUserCAKeys、缺 ssh-keygen fail fast）+ 牙齿变异判红。
#
#  输出协议：PASS/FAIL 逐条 + RESULT/PASS/FAIL/SKIP 汇总
# =============================================================================
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/../.." || exit 2; pwd)"
cd "$ROOT" || exit 2
mkdir -p /tmp/opencode
TMP="$(mktemp -d /tmp/opencode/t39-XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

AP="${ANSIBLE_PLAYBOOK:-$(command -v ansible-playbook 2>/dev/null || echo "$HOME/ansible/bin/ansible-playbook")}"
if [[ "$AP" == */ansible/bin/ansible-playbook ]]; then
  export PYTHONPATH="$(dirname "$(dirname "$AP")"):${PYTHONPATH:-}"
fi
export ANSIBLE_ROLES_PATH="$ROOT/roles"
export ANSIBLE_LOCALHOST_WARNING=false
export ANSIBLE_HOST_KEY_CHECKING=false

pass_count=0
fail=0
skip_count=0
ok()   { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then ok "$label"; else bad "$label"; fi
}
expect_red() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then bad "$label（变异未被判红）"; else ok "$label"; fi
}

echo "== T038/T039 ssh-ca 前置顺序 + 自生成 CA 密钥对 =="

# ---------------------------------------------------------------------------
echo "-- T038 site.yml 解耦 + 独立前置入口 + 文档顺序"
# ---------------------------------------------------------------------------
check "T038 site.yml 不再 import ssh-ca.yml" \
  bash -c "! grep -qE 'import_playbook:[[:space:]]*ssh-ca\.yml' playbooks/site.yml"
check "T038 site.yml 仍按顺序编排 control-plane/node/taints" \
  bash -c "grep -qE 'import_playbook:[[:space:]]*control-plane\.yml' playbooks/site.yml && grep -qE 'import_playbook:[[:space:]]*node\.yml' playbooks/site.yml && grep -qE 'import_playbook:[[:space:]]*taints\.yml' playbooks/site.yml"
check "T038 playbooks/ssh-ca.yml 保留为独立入口" \
  bash -c "[[ -f playbooks/ssh-ca.yml ]] && grep -qE 'role:[[:space:]]*ssh-ca' playbooks/ssh-ca.yml"
check "T038 ssh-ca.yml 注释含已有 SSH + become 前置说明" \
  bash -c "grep -q 'become' playbooks/ssh-ca.yml"
check "T038 site.yml 注释不再宣称包含 ssh-ca" \
  bash -c "! grep -qi 'SSH CA 免密访问' playbooks/site.yml"
check "T038 README 写明 ssh-ca.yml 前置顺序" \
  bash -c "grep -q 'ssh-ca.yml' README.md && grep -q 'make deploy' README.md"
check "T038 docs/usage.md 写明前置顺序（ssh-ca.yml → site.yml/make deploy）" \
  bash -c "grep -q 'playbooks/ssh-ca.yml' docs/usage.md && grep -q 'playbooks/site.yml' docs/usage.md && grep -q 'make deploy' docs/usage.md"
check "T038 make deploy 仍只调用 site.yml（不要求 ssh-ca 变量）" \
  bash -c "awk '/^deploy:/{f=1;print;next} f&&/^[a-zA-Z0-9_-]+:/{exit} f' Makefile | grep -q 'playbooks/site.yml' && ! awk '/^deploy:/{f=1;print;next} f&&/^[a-zA-Z0-9_-]+:/{exit} f' Makefile | grep -q 'ssh_ca'"

# ---------------------------------------------------------------------------
echo "-- T039 静态：开关 / 默认路径 / 生成任务 / 安全"
# ---------------------------------------------------------------------------
check "T039 defaults 声明 ssh_ca_keygen（默认 false）" \
  bash -c "grep -qE '^ssh_ca_keygen:[[:space:]]*false' roles/ssh-ca/defaults/main.yml"
check "T039 defaults 声明 ssh_ca_keygen_path 且默认项目根路径" \
  bash -c "grep -qE '^ssh_ca_keygen_path:' roles/ssh-ca/defaults/main.yml && grep -Fq '{{ playbook_dir | dirname }}/ssh_user_ca' roles/ssh-ca/defaults/main.yml"
check "T039 keygen.yml 存在且由 main.yml 按开关引入" \
  bash -c "[[ -f roles/ssh-ca/tasks/keygen.yml ]] && grep -q 'include_tasks: keygen.yml' roles/ssh-ca/tasks/main.yml && grep -Fq 'when: ssh_ca_keygen | bool' roles/ssh-ca/tasks/main.yml"
check "T039 生成命令为 ssh-keygen -t ed25519 -N '' -C k8s-user-ca" \
  bash -c "grep -qE \"ssh-keygen.*-t[[:space:]]+ed25519.*-N.*''.*-C[[:space:]]+k8s-user-ca\" roles/ssh-ca/tasks/keygen.yml"
check "T039 生成任务有 creates 保护（已存在不覆盖）" \
  bash -c "grep -qE 'creates:.*ssh_ca_keygen_path' roles/ssh-ca/tasks/keygen.yml"
check "T039 生成/权限任务 delegate_to localhost + run_once + become:false" \
  bash -c "grep -q 'delegate_to: localhost' roles/ssh-ca/tasks/keygen.yml && grep -q 'run_once: true' roles/ssh-ca/tasks/keygen.yml && grep -q 'become: false' roles/ssh-ca/tasks/keygen.yml"
check "T039 私钥相关任务 no_log: true" \
  bash -c "grep -q 'no_log: true' roles/ssh-ca/tasks/keygen.yml"
check "T039 私钥 0600 / 公钥 0644" \
  bash -c "grep -Fq 'mode: \"0600\"' roles/ssh-ca/tasks/keygen.yml && grep -Fq 'mode: \"0644\"' roles/ssh-ca/tasks/keygen.yml"
check "T039 缺 ssh-keygen fail fast 含诊断提示" \
  bash -c "grep -q '缺少 ssh-keygen' roles/ssh-ca/tasks/keygen.yml && grep -q '修复：' roles/ssh-ca/tasks/keygen.yml"
check "T039 公钥自动喂给 ssh_ca_pubkey_file" \
  bash -c "grep -Fq 'ssh_ca_pubkey_file: \"{{ ssh_ca_keygen_path }}.pub\"' roles/ssh-ca/tasks/main.yml"
check "T039 TrustedUserCAKeys 流程沿用既有变量" \
  bash -c "grep -qF 'lookup('\"'\"'ansible.builtin.file'\"'\"', ssh_ca_pubkey_file)' roles/ssh-ca/tasks/main.yml && grep -qE '^TrustedUserCAKeys[[:space:]]+\{\{[[:space:]]*ssh_ca_trusted_user_ca_keys_file[[:space:]]*\}\}' roles/ssh-ca/templates/ssh-ca.conf.j2"
check "T039 无私钥分发任务（无 src=私钥路径的 copy/template/fetch）" \
  bash -c "! grep -qE 'src:[[:space:]]*\"?\{\{[[:space:]]*ssh_ca_keygen_path' roles/ssh-ca/tasks/*.yml && ! grep -qE 'ansible.builtin.(fetch|synchronize)' roles/ssh-ca/tasks/keygen.yml"
check "T039 .gitignore 命中默认私钥/公钥路径" \
  bash -c "git check-ignore -q ssh_user_ca && git check-ignore -q ssh_user_ca.pub"
check "T039 docs/variables.md 已同步新增变量" \
  bash -c "grep -q 'ssh_ca_keygen' docs/variables.md"

# ---------------------------------------------------------------------------
echo "-- T039 动态：沙箱生成 / 权限 / 幂等 / fail-fast（只跑 keygen/preflight 标签）"
# ---------------------------------------------------------------------------
cat > "$TMP/play.yml" <<'EOF'
---
- name: T039 keygen sandbox
  hosts: localhost
  connection: local
  gather_facts: false
  roles:
    - role: ssh-ca
  post_tasks:
    - name: verify generated pubkey feeds role
      ansible.builtin.assert:
        that:
          - ssh_ca_pubkey_effective == (lookup('ansible.builtin.file', ssh_ca_keygen_path ~ '.pub') | trim)
      when: ssh_ca_keygen | bool
      delegate_to: localhost
      run_once: true
      tags: [ssh-ca, "ssh-ca:preflight"]
EOF

KEYGEN_OPTS=(
  -i localhost, -c local "$TMP/play.yml"
  --tags ssh-ca:keygen
  -e ssh_ca_keygen=true
  -e ssh_ca_keygen_bin=ssh-keygen
)

if [[ ! -x "$AP" ]] && ! command -v "$AP" >/dev/null 2>&1; then
  bad "T039 ansible-playbook 可用（$AP）"
else
  ok "T039 ansible-playbook 可用（$AP）"

  "$AP" "${KEYGEN_OPTS[@]}" -e "ssh_ca_keygen_path=$TMP/ssh_user_ca" > "$TMP/run1.log" 2>&1
  rc1=$?
  check "T039 首次生成 rc=0" bash -c "[[ $rc1 -eq 0 ]]"
  check "T039 私钥文件已生成" bash -c "[[ -f $TMP/ssh_user_ca ]]"
  check "T039 公钥文件已生成" bash -c "[[ -f $TMP/ssh_user_ca.pub ]]"
  check "T039 私钥权限 0600" bash -c "[[ \$(stat -c %a $TMP/ssh_user_ca) == 600 ]]"
  check "T039 公钥权限 0644" bash -c "[[ \$(stat -c %a $TMP/ssh_user_ca.pub) == 644 ]]"
  check "T039 公钥为 ssh-ed25519" bash -c "grep -q '^ssh-ed25519 ' $TMP/ssh_user_ca.pub"
  priv_hash="$(sha256sum "$TMP/ssh_user_ca" 2>/dev/null | awk '{print $1}')"
  pub_hash="$(sha256sum "$TMP/ssh_user_ca.pub" 2>/dev/null | awk '{print $1}')"

  "$AP" "${KEYGEN_OPTS[@]}" -e "ssh_ca_keygen_path=$TMP/ssh_user_ca" > "$TMP/run2.log" 2>&1
  rc2=$?
  check "T039 二次运行 rc=0" bash -c "[[ $rc2 -eq 0 ]]"
  check "T039 二次运行 changed=0" bash -c "grep -q 'changed=0' $TMP/run2.log"
  check "T039 二次运行私钥未覆盖（hash 不变）" \
    bash -c "[[ \"\$(sha256sum $TMP/ssh_user_ca | awk '{print \$1}')\" == '$priv_hash' ]]"
  check "T039 二次运行公钥未覆盖（hash 不变）" \
    bash -c "[[ \"\$(sha256sum $TMP/ssh_user_ca.pub | awk '{print \$1}')\" == '$pub_hash' ]]"

  # 缺 ssh-keygen → fail fast
  "$AP" "${KEYGEN_OPTS[@]}" -e ssh_ca_keygen_bin="$TMP/nonexistent-ssh-keygen" \
    -e "ssh_ca_keygen_path=$TMP/missing/ssh_user_ca" > "$TMP/nobin.log" 2>&1
  rc_bin=$?
  check "T039 缺 ssh-keygen 时 rc!=0" bash -c "[[ $rc_bin -ne 0 ]]"
  check "T039 缺 ssh-keygen 时诊断信息可见" bash -c "grep -q '缺少 ssh-keygen' $TMP/nobin.log"

  # 公钥存在但私钥缺失 → 不生成半套密钥
  mkdir -p "$TMP/half"
  echo 'ssh-ed25519 AAAAplaceholder leftover' > "$TMP/half/ssh_user_ca.pub"
  "$AP" "${KEYGEN_OPTS[@]}" -e "ssh_ca_keygen_path=$TMP/half/ssh_user_ca" > "$TMP/half.log" 2>&1
  rc_half=$?
  check "T039 半套密钥 rc!=0" bash -c "[[ $rc_half -ne 0 ]]"
  check "T039 半套密钥诊断信息可见" bash -c "grep -q '半套密钥' $TMP/half.log"
  check "T039 半套密钥原始公钥未被覆盖" bash -c "grep -q 'AAAAplaceholder' $TMP/half/ssh_user_ca.pub"

  # 开关关闭时缺公钥 fail fast（T031 语义不回退）
  "$AP" -i localhost, -c local "$TMP/play.yml" --tags ssh-ca:preflight \
    -e ssh_ca_keygen=false -e ssh_ca_pubkey='' -e ssh_ca_pubkey_file='' \
    > "$TMP/preflight_off.log" 2>&1
  rc_off=$?
  check "T039 开关关闭缺公钥 rc!=0" bash -c "[[ $rc_off -ne 0 ]]"
  check "T039 开关关闭 fail-fast 提示仍可诊断" bash -c "grep -q '缺少 SSH User CA 公钥输入' $TMP/preflight_off.log"

  # 开关开启时公钥自动喂给 role（含 post_task 内容比对）
  "$AP" -i localhost, -c local "$TMP/play.yml" --tags ssh-ca:preflight \
    -e ssh_ca_keygen=true -e "ssh_ca_keygen_path=$TMP/ssh_user_ca" \
    > "$TMP/preflight_on.log" 2>&1
  rc_on=$?
  check "T039 开关开启 preflight rc=0（生成的公钥被 role 使用）" bash -c "[[ $rc_on -eq 0 ]]"
  check "T039 生成公钥内容校验通过（post_task）" \
    bash -c "grep -q 'verify generated pubkey feeds role' $TMP/preflight_on.log && ! grep -q 'fatal:' $TMP/preflight_on.log"

  # 私钥不被 git add（临时 git repo，复制真实 .gitignore）
  mkdir -p "$TMP/gitrepo"
  cp "$ROOT/.gitignore" "$TMP/gitrepo/.gitignore"
  cp "$TMP/ssh_user_ca" "$TMP/gitrepo/ssh_user_ca"
  echo x > "$TMP/gitrepo/keep.txt"
  (cd "$TMP/gitrepo" && git init -q && git add -A)
  check "T039 git add -A 会暂存普通文件（对照）" \
    bash -c "cd $TMP/gitrepo && git ls-files | grep -q '^keep.txt$'"
  check "T039 git add -A 不暂存私钥" \
    bash -c "cd $TMP/gitrepo && ! git ls-files | grep -q '^ssh_user_ca$'"
fi

# ---------------------------------------------------------------------------
echo "-- T039 牙齿：变异临时副本应判红"
# ---------------------------------------------------------------------------
static_keygen_ok() {
  local d="$1"
  local t="$d/roles/ssh-ca/tasks" g="$d/roles/ssh-ca/defaults/main.yml" gi="$d/.gitignore"
  grep -qE '^ssh_ca_keygen:[[:space:]]*false' "$g" || return 1
  grep -qE '^ssh_ca_keygen_path:' "$g" || return 1
  [[ -f "$t/keygen.yml" ]] || return 1
  grep -q 'include_tasks: keygen.yml' "$t/main.yml" || return 1
  grep -Fq 'when: ssh_ca_keygen | bool' "$t/main.yml" || return 1
  grep -qE "ssh-keygen.*-t[[:space:]]+ed25519.*-N.*''.*-C[[:space:]]+k8s-user-ca" "$t/keygen.yml" || return 1
  grep -qE 'creates:.*ssh_ca_keygen_path' "$t/keygen.yml" || return 1
  grep -q 'delegate_to: localhost' "$t/keygen.yml" || return 1
  grep -q 'run_once: true' "$t/keygen.yml" || return 1
  grep -q 'become: false' "$t/keygen.yml" || return 1
  grep -q 'no_log: true' "$t/keygen.yml" || return 1
  grep -Fq 'mode: "0600"' "$t/keygen.yml" || return 1
  grep -Fq 'mode: "0644"' "$t/keygen.yml" || return 1
  grep -Fq 'ssh_ca_pubkey_file: "{{ ssh_ca_keygen_path }}.pub"' "$t/main.yml" || return 1
  grep -q '缺少 ssh-keygen' "$t/keygen.yml" || return 1
  grep -q '/ssh_user_ca\*' "$gi" || return 1
  ! grep -qE 'src:[[:space:]]*"\{\{[[:space:]]*ssh_ca_keygen_path' "$t"/*.yml || return 1
  return 0
}

MUT="$TMP/mut"
mkdir -p "$MUT/roles"
cp -a "$ROOT/roles/ssh-ca" "$MUT/roles/"
cp "$ROOT/.gitignore" "$MUT/.gitignore"
if static_keygen_ok "$MUT"; then ok "牙齿基线：副本静态断言通过"; else bad "牙齿基线：副本静态断言未通过"; fi

# 1) 删生成任务
rm -rf "$MUT/roles/ssh-ca"; cp -a "$ROOT/roles/ssh-ca" "$MUT/roles/"
sed -i "/ssh-keygen.*-t[[:space:]]*ed25519/d" "$MUT/roles/ssh-ca/tasks/keygen.yml"
expect_red "牙齿-删生成任务判红" static_keygen_ok "$MUT"

# 2) 去覆盖保护（creates 消失）
rm -rf "$MUT/roles/ssh-ca"; cp -a "$ROOT/roles/ssh-ca" "$MUT/roles/"
sed -i '/creates:.*ssh_ca_keygen_path/d' "$MUT/roles/ssh-ca/tasks/keygen.yml"
expect_red "牙齿-去覆盖保护判红" static_keygen_ok "$MUT"

# 3) 去 .gitignore
rm -rf "$MUT/roles/ssh-ca"; cp -a "$ROOT/roles/ssh-ca" "$MUT/roles/"
sed -i '/ssh_user_ca/d' "$MUT/.gitignore"
expect_red "牙齿-移除 .gitignore 判红" static_keygen_ok "$MUT"

# 4) 加私钥分发任务（模拟私钥复制到节点）
rm -rf "$MUT/roles/ssh-ca"; cp -a "$ROOT/roles/ssh-ca" "$MUT/roles/"
cat >> "$MUT/roles/ssh-ca/tasks/keygen.yml" <<'EOF'

- name: mutate leak private key to nodes
  ansible.builtin.copy:
    src: "{{ ssh_ca_keygen_path }}"
    dest: /tmp/ssh_user_ca
EOF
expect_red "牙齿-私钥复制到节点判红" static_keygen_ok "$MUT"

# 5) 恢复仓库副本 → 绿
rm -rf "$MUT/roles/ssh-ca"; cp -a "$ROOT/roles/ssh-ca" "$MUT/roles/"
cp "$ROOT/.gitignore" "$MUT/.gitignore"
if static_keygen_ok "$MUT"; then ok "牙齿-恢复副本判绿"; else bad "牙齿-恢复副本未判绿"; fi

echo
echo "RESULT=$([[ $fail -eq 0 ]] && echo PASS || echo FAIL)"
echo "PASS=$pass_count"
echo "FAIL=$fail"
echo "SKIP=$skip_count"
[[ $fail -eq 0 ]]
