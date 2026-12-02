#!/usr/bin/env bash
# =============================================================================
#  T031 SSH CA 免密登录 + 免密提权用户 role · 静态验收脚本（TDD 先红后绿）
#
#  用法:
#    tests/t031/test_t031.sh
#
#  契约 A1–A8（A9 真机最小验证见 contracts/T031.md）：
#    A1 role/defaults 变量完整
#    A2 CA 公钥受管落盘（TrustedUserCAKeys，权限，内容来自变量，无私钥）
#    A3 sshd 配置幂等+sshd -t 校验+reload handler
#    A4 运维用户+sudoers NOPASSWD 幂等+visudo -cf 校验
#    A5 缺关键输入 fail fast 可诊断；仓库无私钥
#    A6 playbook 接线+tags
#    A7 牙齿（手工，见契约）
#    A8 回归门禁
#  输出协议：PASS/FAIL 逐条 + RESULT/PASS/FAIL/SKIP 汇总
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

for a in "$@"; do
  case "$a" in
    -h|--help) sed -n '2,24p' "$0"; exit 0 ;;
    *) echo "未知参数: $a" >&2; exit 2 ;;
  esac
done

pass_count=0
fail=0
skip_count=0
ok()   { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then ok "$label"; else bad "$label"; fi
}

echo "== T031 SSH CA 免密登录 + 免密提权用户 =="

# ---------------------------------------------------------------------------
echo "-- A1 role/defaults 变量完整"
# ---------------------------------------------------------------------------
check "A1 tests/t031/test_t031.sh bash -n rc=0" bash -c "bash -n tests/t031/test_t031.sh"
check "A1 roles/ssh-ca/defaults/main.yml 存在" bash -c "[[ -f roles/ssh-ca/defaults/main.yml ]]"
check "A1 defaults 声明 ssh_ca_trusted_user_ca_keys_file" \
  bash -c "grep -qE '^ssh_ca_trusted_user_ca_keys_file:' roles/ssh-ca/defaults/main.yml"
check "A1 defaults 声明 ssh_ca_pubkey（公钥内容/路径变量）" \
  bash -c "grep -qE '^ssh_ca_pubkey:' roles/ssh-ca/defaults/main.yml"
check "A1 defaults 声明 ssh_ca_user（运维用户）" \
  bash -c "grep -qE '^ssh_ca_user:' roles/ssh-ca/defaults/main.yml"
check "A1 defaults 声明 ssh_ca_sudoers_file" \
  bash -c "grep -qE '^ssh_ca_sudoers_file:' roles/ssh-ca/defaults/main.yml"
check "A1 defaults 声明 ssh_ca_sudoers_rule（NOPASSWD 可收窄）" \
  bash -c "grep -qE '^ssh_ca_sudoers_rule:' roles/ssh-ca/defaults/main.yml"
check "A1 defaults 声明 ssh_ca_principals_*（principals/映射可配置）" \
  bash -c "grep -qE '^ssh_ca_principals_file:' roles/ssh-ca/defaults/main.yml && grep -qE '^ssh_ca_principals:' roles/ssh-ca/defaults/main.yml"
check "A1 defaults 声明 ssh_ca_sshd_config_file（受管 sshd 配置）" \
  bash -c "grep -qE '^ssh_ca_sshd_config_file:' roles/ssh-ca/defaults/main.yml"

# ---------------------------------------------------------------------------
echo "-- A2 CA 公钥受管落盘（TrustedUserCAKeys，权限，无私钥）"
# ---------------------------------------------------------------------------
check "A2 roles/ssh-ca/tasks/main.yml 存在" bash -c "[[ -f roles/ssh-ca/tasks/main.yml ]]"
check "A2 tasks 落盘 TrustedUserCAKeys（copy/template）" \
  bash -c "grep -qE 'ansible.builtin.(copy|template)' roles/ssh-ca/tasks/main.yml && grep -q 'ssh_ca_trusted_user_ca_keys_file' roles/ssh-ca/tasks/main.yml"
check "A2 CA key 文件权限 0644/0600/root 所有" \
  bash -c "grep -B5 -A20 'ssh_ca_trusted_user_ca_keys_file' roles/ssh-ca/tasks/main.yml | grep -qE \"mode:.*0?6[04][04]\""
check "A2 CA key 内容来自变量（非硬编码私钥/公钥字面量）" \
  bash -c "grep -q 'ssh_ca_pubkey' roles/ssh-ca/tasks/main.yml"
check "A2 仓库无私钥（roles/ssh-ca）" \
  bash -c "! grep -rlE 'BEGIN (OPENSSH|RSA|EC|DSA) PRIVATE KEY' roles/ssh-ca/ 2>/dev/null | grep -q ."

# ---------------------------------------------------------------------------
echo "-- A3 sshd 配置幂等+sshd -t 校验+reload handler"
# ---------------------------------------------------------------------------
check "A3 tasks 配置 TrustedUserCAKeys 指令" \
  bash -c "grep -rq 'TrustedUserCAKeys' roles/ssh-ca/tasks/ roles/ssh-ca/templates/ 2>/dev/null"
check "A3 sshd 配置有 validate sshd -t" \
  bash -c "grep -rqE 'sshd -t|validate.*sshd' roles/ssh-ca/tasks/ roles/ssh-ca/handlers/ 2>/dev/null"
check "A3 有 sshd reload/restart handler" \
  bash -c "grep -rqE 'reload|restart' roles/ssh-ca/handlers/main.yml 2>/dev/null && grep -rqE 'ssh|sshd' roles/ssh-ca/handlers/main.yml 2>/dev/null"
check "A3 tasks notify sshd handler（配置变更才重载）" \
  bash -c "grep -rq 'notify:' roles/ssh-ca/tasks/ 2>/dev/null && grep -rqE 'ssh|sshd|Reload' roles/ssh-ca/tasks/ 2>/dev/null"

# ---------------------------------------------------------------------------
echo "-- A4 运维用户+sudoers NOPASSWD 幂等+visudo -cf 校验"
# ---------------------------------------------------------------------------
check "A4 tasks 确保运维用户存在" \
  bash -c "grep -rqE 'ansible.builtin.user' roles/ssh-ca/tasks/ 2>/dev/null && grep -q 'ssh_ca_user' roles/ssh-ca/tasks/main.yml"
check "A4 sudoers 写入 /etc/sudoers.d/ 片段" \
  bash -c "grep -rq '/etc/sudoers.d' roles/ssh-ca/tasks/ roles/ssh-ca/defaults/ 2>/dev/null"
check "A4 sudoers mode 0440" \
  bash -c "grep -rqE \"mode:.*0?440|ssh_ca_sudoers_mode\" roles/ssh-ca/tasks/ roles/ssh-ca/defaults/ 2>/dev/null"
check "A4 sudoers 有 visudo -cf validate" \
  bash -c "grep -rqE 'visudo -cf|validate.*visudo' roles/ssh-ca/tasks/ 2>/dev/null"
check "A4 sudoers 规则含 NOPASSWD 且可变量化" \
  bash -c "grep -q 'NOPASSWD' roles/ssh-ca/defaults/main.yml && grep -q 'ssh_ca_sudoers_rule' roles/ssh-ca/tasks/main.yml"

# ---------------------------------------------------------------------------
echo "-- A5 缺关键输入 fail fast 可诊断；仓库无私钥"
# ---------------------------------------------------------------------------
check "A5 有 CA 公钥缺失 fail fast assert" \
  bash -c "grep -rqE 'ansible.builtin.assert|ansible.builtin.fail' roles/ssh-ca/tasks/ 2>/dev/null && grep -rq 'ssh_ca_pubkey' roles/ssh-ca/tasks/ 2>/dev/null"
check "A5 fail fast 消息含变量名/修复提示" \
  bash -c "grep -rq '修复' roles/ssh-ca/tasks/ 2>/dev/null && grep -rq 'ssh_ca_pubkey' roles/ssh-ca/tasks/ 2>/dev/null"
check "A5 仓库无私钥文件（全仓扫描 ssh-ca 相关新增）" \
  bash -c "! grep -rlE 'BEGIN (OPENSSH|RSA|EC|DSA) PRIVATE KEY' roles/ssh-ca/ tests/t031/ 2>/dev/null | grep -q ."

# ---------------------------------------------------------------------------
echo "-- A6 playbook 接线+tags"
# ---------------------------------------------------------------------------
check "A6 playbooks/ssh-ca.yml 存在" bash -c "[[ -f playbooks/ssh-ca.yml ]]"
check "A6 ssh-ca.yml 编排 ssh-ca role" \
  bash -c "grep -qE 'role:[[:space:]]*ssh-ca' playbooks/ssh-ca.yml"
check "A6 site.yml 接线 ssh-ca.yml（最小接线）" \
  bash -c "grep -qE 'import_playbook:[[:space:]]*ssh-ca\.yml' playbooks/site.yml"
check "A6 role tasks 带 ssh-ca tag" \
  bash -c "grep -rq 'ssh-ca' roles/ssh-ca/tasks/main.yml"

# ---------------------------------------------------------------------------
echo "-- A8 回归门禁"
# ---------------------------------------------------------------------------
check "A8 make lint rc=0" bash -c "make lint >/dev/null 2>&1"
check "A8 tests/skeleton/test_skeleton.sh rc=0" \
  bash -c "tests/skeleton/test_skeleton.sh >/dev/null 2>&1"
check "A8 full_flow --static-only rc=0" \
  bash -c "bash tests/e2e/full_flow.sh --static-only >/dev/null 2>&1"
check "A8 make syntax INVENTORY=inventory/hosts.ini rc=0" \
  bash -c "make syntax INVENTORY=inventory/hosts.ini >/dev/null 2>&1"
check "A8 gen_vars_doc --check rc=0" \
  bash -c "python3 scripts/gen_vars_doc.py --check >/dev/null 2>&1"

echo
echo "RESULT=$([[ $fail -eq 0 ]] && echo PASS || echo FAIL)"
echo "PASS=$pass_count"
echo "FAIL=$fail"
echo "SKIP=$skip_count"
[[ $fail -eq 0 ]]
