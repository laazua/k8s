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
#    A3 sshd 配置幂等+sshd -t 校验+reload handler（模板指令语义断言）
#    A4 运维用户+sudoers NOPASSWD 幂等+visudo -cf 校验
#    A5 缺关键输入 fail fast 可诊断；仓库无私钥（fail-fast 修复提示语义断言）
#    A6 playbook 接线+tags
#    A7 牙齿：A2/A3/A4/A5 语义断言覆盖破坏性变异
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
check "A3 tasks 落盘/引用 TrustedUserCAKeys 路径变量" \
  bash -c "grep -q 'ssh_ca_trusted_user_ca_keys_file' roles/ssh-ca/tasks/main.yml"
check "A3 模板渲染 TrustedUserCAKeys 指令（语义牙齿）" \
  bash -c "grep -qE '^TrustedUserCAKeys[[:space:]]+\{\{[[:space:]]*ssh_ca_trusted_user_ca_keys_file[[:space:]]*\}\}' roles/ssh-ca/templates/ssh-ca.conf.j2"
check "A3 sshd_config Include 确保+sshd -t validate" \
  bash -c "grep -qF 'validate: \"sshd -t -f %s\"' roles/ssh-ca/tasks/main.yml"
check "A3 tasks 执行完整 sshd -t 校验" \
  bash -c "grep -qE 'ansible.builtin.command:[[:space:]]*sshd -t|command:[[:space:]]*sshd -t' roles/ssh-ca/tasks/main.yml"
check "A3 handler 先校验再 reload sshd" \
  bash -c "grep -q 'Validate sshd config' roles/ssh-ca/handlers/main.yml && grep -q 'Reload sshd' roles/ssh-ca/handlers/main.yml && grep -qE 'sshd -t' roles/ssh-ca/handlers/main.yml"
check "A3 tasks notify sshd handler（配置变更才重载）" \
  bash -c "grep -rq 'notify:' roles/ssh-ca/tasks/main.yml && grep -q 'notify: Reload sshd' roles/ssh-ca/tasks/main.yml"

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
check "A5 有 CA 公钥缺失 fail fast assert（含变量名）" \
  bash -c "grep -q 'ansible.builtin.assert' roles/ssh-ca/tasks/main.yml && grep -q 'ssh_ca_pubkey' roles/ssh-ca/tasks/main.yml"
check "A5 缺公钥 assert 含修复提示（语义牙齿）" \
  bash -c "grep -Fq '修复：在 inventory/group_vars/all/main.yml 或 -e 中提供 CA 公钥；CA 私钥不得入库。' roles/ssh-ca/tasks/main.yml"
check "A5 公钥格式 assert 含修复提示（语义牙齿）" \
  bash -c "grep -Fq '修复：提供有效的 SSH User CA 公钥内容（ssh-ed25519/ssh-rsa/ecdsa-* 等），' roles/ssh-ca/tasks/main.yml"
check "A5 仓库无私钥文件（全仓扫描 ssh-ca 相关新增）" \
  bash -c "! grep -rlE 'BEGIN (OPENSSH|RSA|EC|DSA) PRIVATE KEY' roles/ssh-ca/ tests/t031/ 2>/dev/null | grep -q ."

# ---------------------------------------------------------------------------
echo "-- A6 playbook 接线+tags"
# ---------------------------------------------------------------------------
check "A6 playbooks/ssh-ca.yml 存在" bash -c "[[ -f playbooks/ssh-ca.yml ]]"
check "A6 ssh-ca.yml 编排 ssh-ca role" \
  bash -c "grep -qE 'role:[[:space:]]*ssh-ca' playbooks/ssh-ca.yml"
check "A6 site.yml 不编排 ssh-ca.yml（T038：独立前置入口）" \
  bash -c "! grep -qE 'import_playbook:[[:space:]]*ssh-ca\.yml' playbooks/site.yml"
check "A6 ssh-ca.yml 保留为独立前置入口（T038）" \
  bash -c "[[ -f playbooks/ssh-ca.yml ]]"
check "A6 role tasks 带 ssh-ca tag" \
  bash -c "grep -rq 'ssh-ca' roles/ssh-ca/tasks/main.yml"

# ---------------------------------------------------------------------------
echo "-- A7 牙齿语义锚点（破坏性变异应被 A2/A3/A4/A5 判红）"
# ---------------------------------------------------------------------------
check "A7 牙齿-CA落盘: tasks 引用 ssh_ca_trusted_user_ca_keys_file" \
  bash -c "grep -q 'ssh_ca_trusted_user_ca_keys_file' roles/ssh-ca/tasks/main.yml"
check "A7 牙齿-sshd模板: TrustedUserCAKeys 指令在模板中" \
  bash -c "grep -qE '^TrustedUserCAKeys[[:space:]]+\{\{[[:space:]]*ssh_ca_trusted_user_ca_keys_file[[:space:]]*\}\}' roles/ssh-ca/templates/ssh-ca.conf.j2"
check "A7 牙齿-sudoers: visudo -cf validate 在 tasks 中" \
  bash -c "grep -qF 'validate: \"visudo -cf %s\"' roles/ssh-ca/tasks/main.yml"
check "A7 牙齿-fail-fast: 两条修复提示均存在" \
  bash -c "grep -Fq '修复：在 inventory/group_vars/all/main.yml 或 -e 中提供 CA 公钥；CA 私钥不得入库。' roles/ssh-ca/tasks/main.yml && grep -Fq '修复：提供有效的 SSH User CA 公钥内容（ssh-ed25519/ssh-rsa/ecdsa-* 等），' roles/ssh-ca/tasks/main.yml"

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
