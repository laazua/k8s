#!/usr/bin/env bash
# =============================================================================
#  T030 基础工具依赖前置（openssl/tar/unzip）· 静态验收脚本（TDD 先红后绿）
#
#  用法:
#    tests/t030/test_t030.sh              # 全量静态断言
#    tests/t030/test_t030.sh -h|--help    # 打印本头部
#
#  契约 A1–A8（A9 真机最小验证见 contracts/T030.md §9）：
#    A1 base defaults：os_family 包名映射 + 可覆盖变量 + 工具清单
#    A2 base deps.yml：安装+校验+接线 main.yml（base:system,base:deps）
#    A3 fail fast 可诊断：工具名/期望包名/ansible_os_family/修复提示
#    A4 pki openssl 探测对齐：保留探测+assert，清晰 fail-fast，无重复安装
#    A5 download/unarchive 路径 tar/unzip 前置诊断
#    A6 base sandbox/check-mode 安全：deps package install check_mode guard
#    A7 牙齿：删变量/删接线/删 fail-fast → 本脚本判红（手工执行）
#    A8 回归门禁：lint/skeleton/full_flow static/syntax/varsdoc
#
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

echo "== T030 基础工具依赖前置（openssl/tar/unzip）=="

# ---------------------------------------------------------------------------
echo "-- A1 base defaults：os_family 包名映射 + 可覆盖变量"
# ---------------------------------------------------------------------------
check "A1 tests/t030/test_t030.sh bash -n rc=0" bash -c "bash -n tests/t030/test_t030.sh"
check "A1 base defaults 声明 base_dep_packages_map" \
  bash -c "grep -qE '^base_dep_packages_map:' roles/base/defaults/main.yml"
check "A1 base_dep_packages_map 含 RedHat 映射" \
  bash -c "grep -qE '^[[:space:]]+RedHat:' roles/base/defaults/main.yml"
check "A1 base_dep_packages_map 含 Debian 映射" \
  bash -c "grep -qE '^[[:space:]]+Debian:' roles/base/defaults/main.yml"
for tool in openssl tar unzip; do
  check "A1 base defaults 声明 base_dep_package_${tool}" \
    bash -c "grep -qE '^base_dep_package_${tool}:' roles/base/defaults/main.yml"
done
check "A1 base defaults 声明 base_dep_tools 清单" \
  bash -c "grep -qE '^base_dep_tools:' roles/base/defaults/main.yml"
check "A1 base_dep_tools 包含 openssl/tar/unzip" \
  bash -c "grep -q 'name: openssl' roles/base/defaults/main.yml && grep -q 'name: tar' roles/base/defaults/main.yml && grep -q 'name: unzip' roles/base/defaults/main.yml"

# ---------------------------------------------------------------------------
echo "-- A2 base deps 安装+校验+接线"
# ---------------------------------------------------------------------------
check "A2 roles/base/tasks/deps.yml 存在" bash -c "[[ -f roles/base/tasks/deps.yml ]]"
check "A2 main.yml import deps.yml" \
  bash -c "grep -qF 'import_tasks: deps.yml' roles/base/tasks/main.yml"
check "A2 main.yml deps 接线带 base:deps tag" \
  bash -c "grep -qF 'base:deps' roles/base/tasks/main.yml"
check "A2 main.yml deps 接线带 base:system tag（sandbox skip 语义）" \
  bash -c "awk '/import_tasks: deps.yml/{found=1} found && /base:system/{print; exit}' roles/base/tasks/main.yml | grep -q base:system || grep -B2 -A2 'deps.yml' roles/base/tasks/main.yml | grep -qF 'base:system'"
check "A2 deps.yml 有 package 安装任务" \
  bash -c "grep -qE 'ansible.builtin.package' roles/base/tasks/deps.yml"
check "A2 deps.yml 有命令探测任务" \
  bash -c "grep -qE 'ansible.builtin.command' roles/base/tasks/deps.yml && grep -q 'check_cmd' roles/base/tasks/deps.yml"
check "A2 deps.yml 有 fail fast assert" \
  bash -c "grep -qE 'ansible.builtin.assert' roles/base/tasks/deps.yml"

# ---------------------------------------------------------------------------
echo "-- A3 fail fast 可诊断（工具名/期望包名/修复提示）"
# ---------------------------------------------------------------------------
check "A3 deps.yml 失败消息含 期望包名" \
  bash -c "grep -q '期望包名' roles/base/tasks/deps.yml"
check "A3 deps.yml 失败消息含 ansible_os_family" \
  bash -c "grep -q 'ansible_os_family' roles/base/tasks/deps.yml"
check "A3 deps.yml 失败消息含修复提示/覆盖变量" \
  bash -c "grep -q 'base_dep_package_' roles/base/tasks/deps.yml && grep -q '修复' roles/base/tasks/deps.yml"
check "A3 deps.yml 失败消息含工具名占位" \
  bash -c "grep -q '基础工具缺失或不可用' roles/base/tasks/deps.yml"

# ---------------------------------------------------------------------------
echo "-- A4 pki openssl 探测对齐（不重复安装逻辑）"
# ---------------------------------------------------------------------------
check "A4 pki 保留 openssl 探测" \
  bash -c "grep -q 'openssl version' roles/pki/tasks/main.yml"
check "A4 pki 保留 openssl assert" \
  bash -c "grep -q 'pki_openssl_version.rc == 0' roles/pki/tasks/main.yml"
check "A4 pki fail_msg 含期望包名" \
  bash -c "grep -q '期望包名' roles/pki/tasks/main.yml"
check "A4 pki fail_msg 含 base:deps 修复提示" \
  bash -c "grep -q 'base:deps' roles/pki/tasks/main.yml"
check "A4 pki 无重复 package 安装 openssl" \
  bash -c "! grep -qE 'ansible.builtin.package|ansible.builtin.yum|ansible.builtin.apt|ansible.builtin.dnf' roles/pki/tasks/main.yml"

# ---------------------------------------------------------------------------
echo "-- A5 download/unarchive 路径 tar/unzip 前置诊断"
# ---------------------------------------------------------------------------
check "A5 download 有 tar 探测" \
  bash -c "grep -q 'tar --version' roles/download/tasks/main.yml"
check "A5 download 有 unzip 探测" \
  bash -c "grep -q 'unzip -v' roles/download/tasks/main.yml"
check "A5 download fail_msg 含期望包名" \
  bash -c "grep -q '期望包名' roles/download/tasks/main.yml"
check "A5 download 使用 base_dep_package_* 默认" \
  bash -c "grep -q 'base_dep_package_tar' roles/download/tasks/main.yml && grep -q 'base_dep_package_unzip' roles/download/tasks/main.yml"
check "A5 download 有 fail fast assert" \
  bash -c "grep -B5 -A30 'download:deps | 断言' roles/download/tasks/main.yml | grep -q 'ansible.builtin.assert'"

# ---------------------------------------------------------------------------
echo "-- A6 base sandbox/check-mode 安全"
# ---------------------------------------------------------------------------
check "A6 deps package install 有 check_mode guard" \
  bash -c "grep -q 'not ansible_check_mode' roles/base/tasks/deps.yml"
check "A6 deps command 探测 check_mode: false（只读探测）" \
  bash -c "grep -B2 -A12 '探测基础工具可用性' roles/base/tasks/deps.yml | grep -q 'check_mode: false'"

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
