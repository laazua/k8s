#!/usr/bin/env bash
# =============================================================================
# T035 add-node API VIP 路由救急验收测试（TDD：先红后绿）· A14/C4/C15
#
#   根因：新节点 `ip route get k8s_vip` 经网关 → kubelet 无法 reach k8s_vip → 不注册。
#   修复：kubelet 之前，仅当 k8s_vip 非空且当前路由经网关时
#         `ip route replace k8s_vip/32 dev k8s_vip_interface(default ens192)`，只改本节点路由；
#   不改 kubelet_apiserver_url / k8s_apiserver_port / haproxy_port；二次 changed=0；--check 零写入。
#
#   Part A 静态接线断言；Part B 运行时（mock `ip`，不触碰宿主网络）；Part C 牙齿。
#   宿主零污染：全部落盘 mktemp；不 systemctl；不写宿主 /etc。
#
#   用法: tests/add-node/test_t035_vip_route.sh
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

REPO="$PWD"
PLAY=playbooks/add-node.yml
ROLE_TASKS=roles/add-node/tasks/vip-route.yml
MAIN_TASKS=roles/add-node/tasks/main.yml

pass_count=0
fail=0
ok()  { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }
check_not() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then bad "$d"; else ok "$d"; fi; }
check_eq() { local d="$1" want="$2" got="$3"; if [[ "$want" == "$got" ]]; then ok "$d"; else bad "$d [期望=$want 实际=${got:-<空>}]"; fi; }
changed_of() { grep -oE 'changed=[0-9]+' "$1" 2>/dev/null | cut -d= -f2 | awk '{s+=$1} END{print s+0}'; }

ANSIBLE_PLAYBOOK="${ANSIBLE_PLAYBOOK:-$(command -v ansible-playbook 2>/dev/null || echo "$HOME/ansible/bin/ansible-playbook")}"
if [[ "$ANSIBLE_PLAYBOOK" == */ansible/bin/ansible-playbook ]]; then
  export PYTHONPATH="$(dirname "$(dirname "$ANSIBLE_PLAYBOOK")")${PYTHONPATH:+:$PYTHONPATH}"
fi

echo "== Part A：静态接线（add-node 含 VIP route rescue；kubelet 之前；--check 零写入；不改端口口径）=="

# check_vip_static <tasks-file>：静态断言 VIP 路由救急块完整
check_vip_static() {
  local f="$1"
  grep -q 'add-node | 读取 API VIP 当前路由' "$f" \
    && grep -q 'add-node | API VIP 被网关路由时改走本地接口' "$f" \
    && grep -q 'ansible.builtin.command' "$f" \
    && grep -Fq 'ip route get {{ k8s_vip }}' "$f" \
    && grep -Fq 'ip route replace {{ k8s_vip }}/32 dev {{ k8s_vip_interface | default('"'"'ens192'"'"') }}' "$f" \
    && grep -q 'register: route' "$f" \
    && grep -q 'changed_when: false' "$f" \
    && grep -q 'failed_when: false' "$f" \
    && grep -Fq 'k8s_vip | default('"'"''"'"') | length > 0' "$f" \
    && grep -q 'not ansible_check_mode' "$f" \
    && grep -Fq "' via ' in" "$f" \
    && grep -q 'k8s_vip_interface' "$f" \
    && grep -q 'ens192' "$f" \
    && ! grep -q 'delegate_to' "$f" \
    && ! grep -qE 'kubelet_apiserver_url|k8s_apiserver_port|haproxy_port' "$f"
}

check "VIP 路由救急任务文件存在 roles/add-node/tasks/vip-route.yml" test -f "$ROLE_TASKS"
check "静态：VIP 路由救急块完整（ip route replace/32/k8s_vip/k8s_vip_interface/not ansible_check_mode/via/无delegate/不改端口）" \
  check_vip_static "$ROLE_TASKS"
check "静态：add-node role main.yml 接线 vip-route（导入 vip-route.yml）" grep -q 'vip-route.yml' "$MAIN_TASKS"

# 顺序：vip-route 接在 cert 之后；add-node role 先于 containerd/kubelet
if grep -q 'vip-route.yml' "$MAIN_TASKS"; then
  order="$(grep -nE 'bootstrap.yml|validate.yml|cert.yml|vip-route.yml' "$MAIN_TASKS" | awk -F: '{print $NF}' | tr '\n' ' ')"
  case "$order" in
    *bootstrap.yml*validate.yml*cert.yml*vip-route.yml*) ok "顺序：bootstrap → validate → cert → vip-route" ;;
    *) bad "顺序错误：$order" ;;
  esac
else
  bad "顺序：main.yml 未导入 vip-route.yml"
fi
check "顺序：kubelet 之前（add-node 在 kubelet 之前；containerd 在 kubelet 之前）" \
  bash -c "grep -nE 'role: (add-node|containerd|kubelet)' '$REPO/$PLAY' | head -3 | tr '\n' ' ' | grep -qE 'add-node.*containerd.*kubelet'"

# --check 零写入静态：replace 带 not ansible_check_mode；read-only 不写
check "静态：--check 零写入（replace when 含 not ansible_check_mode；read-only changed_when:false/failed_when:false/check_mode:false）" \
  bash -c "grep -A6 'API VIP 被网关路由时改走本地接口' '$REPO/$ROLE_TASKS' | grep -q 'not ansible_check_mode' && grep -A8 '读取 API VIP 当前路由' '$REPO/$ROLE_TASKS' | grep -q 'changed_when: false' && grep -A8 '读取 API VIP 当前路由' '$REPO/$ROLE_TASKS' | grep -q 'check_mode: false'"

# 不改 kubelet / 端口口径
check_not "不改 kubelet_apiserver_url" grep -rq 'kubelet_apiserver_url' "$ROLE_TASKS"
check_not "不改 k8s_apiserver_port" bash -c "grep -q 'k8s_apiserver_port' '$REPO/$ROLE_TASKS'"
check_not "不改 haproxy_port" bash -c "grep -q 'haproxy_port' '$REPO/$ROLE_TASKS'"
check "kubelet_apiserver_url 口径未变（k8s_vip:k8s_apiserver_port）" \
  grep -q 'https://{{ k8s_vip | default(kubelet_node_ip) }}:{{ k8s_apiserver_port | default(6443) }}' roles/kubelet/defaults/main.yml
check_not "不新增把 kubelet 指向 k8s-master 的硬编码" grep -rqE 'kubelet_apiserver_url.*k8s-master' "$ROLE_TASKS"

echo "== Part B：运行时（mock ip；不触碰宿主网络；实测真实 vip-route.yml）=="

SB="$(mktemp -d /tmp/opencode/t035.XXXXXX)"
trap 'rm -rf "$SB" 2>/dev/null || true' EXIT
mkdir -p "$SB/bin" "$SB/log"
MOCK_LOG="$SB/log/ip_calls.log"

# mock `ip`：记录调用；`ip route get` 输出由 MOCK_ROUTE_GET_OUT 控制
cat >"$SB/bin/ip" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$MOCK_IP_LOG"
if [[ "${1:-}" == "route" && "${2:-}" == "get" ]]; then
  printf '%s\n' "${MOCK_ROUTE_GET_OUT:-10.0.0.100 via 192.168.1.1 dev eth0 src 192.168.1.10}"
fi
exit 0
MOCK
chmod +x "$SB/bin/ip"

write_sb() {  # write_sb <play-file> [tasks-file]
  cat >"$1" <<YAML
---
- name: T035 sandbox vip-route
  hosts: localhost
  connection: local
  gather_facts: false
  vars:
    k8s_vip: "10.0.0.100"
    k8s_vip_interface: "ens192"
  tasks:
    - name: import real vip-route tasks
      ansible.builtin.import_tasks: "$2"
YAML
}

run_vip() {  # run_vip <log-name> <route-get-out> [extra-vars...] [-- --check]
  local logname="$1" routeout="$2"; shift 2
  local extra=() checkflag=()
  while [[ $# -gt 0 ]]; do
    if [[ "$1" == "--" ]]; then shift; checkflag=("$@"); break; fi
    extra+=("$1"); shift
  done
  : >"$MOCK_LOG"
  env PATH="$SB/bin:$PATH" MOCK_IP_LOG="$MOCK_LOG" MOCK_ROUTE_GET_OUT="$routeout" \
    "$ANSIBLE_PLAYBOOK" -i localhost, "$SB/sb.yml" "${extra[@]}" "${checkflag[@]}" >"$SB/log/$logname" 2>&1
}

write_sb "$SB/sb.yml" "$REPO/$ROLE_TASKS"

VIA_OUT='10.0.0.100 via 192.168.1.1 dev eth0 src 192.168.1.10 uid 1000'
DIRECT_OUT='10.0.0.100 dev ens192 src 192.168.1.10 uid 1000'

# --- B1：当前经网关 → 执行 rescue；只改本节点；不动端口
if run_vip run1.log "$VIA_OUT"; then
  ok "B1 rc=0（经网关 → 执行 route rescue）"
else
  bad "B1 rc≠0"; sed -n '1,40p' "$SB/log/run1.log"
fi
check "B1 只读 ip-route-get k8s_vip 被调用" grep -qF 'route get 10.0.0.100' "$MOCK_LOG"
check "B1 ip-route-replace k8s_vip/32 dev k8s_vip_interface 被调用" \
  grep -qF 'route replace 10.0.0.100/32 dev ens192' "$MOCK_LOG"
check_not "B1 replace 不触碰其它主机/网关（无 via / 无 src 改写）" \
  bash -c "grep 'route replace' '$MOCK_LOG' | grep -qE 'via|src'"
check_eq "B1 replace 恰好调用一次" 1 "$(grep -cF 'route replace' "$MOCK_LOG" || true)"

# --- B2：幂等二次：已直连（无 via）→ 不再 replace；changed=0
if run_vip run2.log "$DIRECT_OUT"; then ok "B2 rc=0（已直连）"; else bad "B2 rc≠0"; sed -n '1,40p' "$SB/log/run2.log"; fi
check_not "B2 无 via → 不调用 route replace" grep -qF 'route replace' "$MOCK_LOG"
check_eq "B2 changed=0（二次幂等）" 0 "$(changed_of "$SB/log/run2.log")"

# --- B3：k8s_vip 为空 → 完全跳过
if run_vip run3.log "$VIA_OUT" -e k8s_vip=; then ok "B3 rc=0（k8s_vip 空）"; else bad "B3 rc≠0"; sed -n '1,40p' "$SB/log/run3.log"; fi
check_not "B3 k8s_vip 空 → 不调用 ip route get" grep -qF 'route get' "$MOCK_LOG"
check_not "B3 k8s_vip 空 → 不调用 route replace" grep -qF 'route replace' "$MOCK_LOG"
check_eq "B3 changed=0" 0 "$(changed_of "$SB/log/run3.log")"

# --- B4：自定义 k8s_vip_interface（不硬编码 NIC）
if run_vip run4.log "$VIA_OUT" -e k8s_vip_interface=eth9; then ok "B4 rc=0"; else bad "B4 rc≠0"; sed -n '1,40p' "$SB/log/run4.log"; fi
check "B4 自定义 k8s_vip_interface=eth9 生效" grep -qF 'route replace 10.0.0.100/32 dev eth9' "$MOCK_LOG"

# --- B5：--check 零写入：replace 不执行；只读仍执行；changed=0
if run_vip check.log "$VIA_OUT" -- --check; then ok "B5 rc=0（--check）"; else bad "B5 rc≠0"; sed -n '1,40p' "$SB/log/check.log"; fi
check "B5 --check 只读 ip-route-get 仍执行" grep -qF 'route get 10.0.0.100' "$MOCK_LOG"
check_not "B5 --check 零写入：不调用 route replace" grep -qF 'route replace' "$MOCK_LOG"
check_eq "B5 --check changed=0" 0 "$(changed_of "$SB/log/check.log")"

# --- B6：`ip route get` 失败（failed_when:false）→ 不阻断；无 via → 不 replace
: >"$MOCK_LOG"
cat >"$SB/bin/ip" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$MOCK_IP_LOG"
if [[ "${1:-}" == "route" && "${2:-}" == "get" ]]; then
  echo "RTNETLINK answers: Network is unreachable" >&2
  exit 1
fi
exit 0
MOCK
chmod +x "$SB/bin/ip"
if env PATH="$SB/bin:$PATH" MOCK_IP_LOG="$MOCK_LOG" "$ANSIBLE_PLAYBOOK" -i localhost, "$SB/sb.yml" >"$SB/log/run6.log" 2>&1; then
  ok "B6 rc=0（route get 失败不阻断；failed_when:false）"
else
  bad "B6 rc≠0"; sed -n '1,40p' "$SB/log/run6.log"
fi
check_not "B6 无 via → 不 replace" grep -qF 'route replace' "$MOCK_LOG"

echo "== Part C：牙齿（删 ip route replace → 红；恢复 → 绿）=="

if check_vip_static "$REPO/$ROLE_TASKS"; then ok "C0 基线绿"; else bad "C0 基线红"; fi

# C1 静态牙齿：临时副本删除 `ip route replace` 行 → 静态断言失败
cp "$REPO/$ROLE_TASKS" "$SB/vip-route.bak"
grep -vF 'ip route replace' "$REPO/$ROLE_TASKS" >"$SB/vip-route.broken.yml"
check_not "C1 删 ip route replace → 静态判红" check_vip_static "$SB/vip-route.broken.yml"
check "C1 恢复 → 静态判绿" check_vip_static "$REPO/$ROLE_TASKS"

# C2 运行时牙齿：删 ip route replace 行的副本 → 不再改路由
# restore good mock ip
cat >"$SB/bin/ip" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$MOCK_IP_LOG"
if [[ "${1:-}" == "route" && "${2:-}" == "get" ]]; then
  printf '%s\n' "${MOCK_ROUTE_GET_OUT:-10.0.0.100 via 192.168.1.1 dev eth0 src 192.168.1.10}"
fi
exit 0
MOCK
chmod +x "$SB/bin/ip"
write_sb "$SB/sb_broken.yml" "$SB/vip-route.broken.yml"
: >"$MOCK_LOG"
env PATH="$SB/bin:$PATH" MOCK_IP_LOG="$MOCK_LOG" MOCK_ROUTE_GET_OUT="$VIA_OUT" \
  "$ANSIBLE_PLAYBOOK" -i localhost, "$SB/sb_broken.yml" >"$SB/log/teeth.log" 2>&1
check_not "C2 删 ip route replace → 运行时不改路由（无 replace 调用）" grep -qF 'route replace' "$MOCK_LOG"

echo
echo "==================================="
echo "T035 PASS=$pass_count FAIL=$fail"
echo "==================================="
[[ "$fail" -eq 0 ]] || exit 1
exit 0
