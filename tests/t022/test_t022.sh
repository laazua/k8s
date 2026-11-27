#!/usr/bin/env bash
# =============================================================================
#  T022 真实部署环境项收口（group_vars/haproxy/kubelet/keepalived）验收测试
#
#   TDD：先红后绿。本任务交付为静态断言 + 门禁接线（无沙箱/真机执行项）。
#
#  用法:
#    tests/t022/test_t022.sh            # 静态断言全量（默认）
#    tests/t022/test_t022.sh --static-only  # 显式只跑静态断言（同上语义）
#    tests/t022/test_t022.sh -h|--help      # 打印本头部
#
#  覆盖（契约 T022 A1–A10）：
#    A1 group_vars 位于 inventory/group_vars/（根级不再生效）
#    A2 haproxy 前端端口接线 haproxy_lb_port <- haproxy_port（默认 16443）
#    A3 haproxy backend 端口接线 haproxy_backend_port <- k8s_apiserver_port（默认 6443）
#    A4 SElinux setsebool -P haproxy_connect_any=1 有文档指引
#    A5 kubelet 证书缺失 fail-fast 有明确错误
#    A6 make lint rc=0
#    A7 docs/variables.md 与 role defaults 一致（gen_vars_doc --check）
#    A8 tests/e2e/full_flow.sh --static-only rc=0（交付门禁不回退）
#    A9 tests/skeleton group_vars 迁移断言指向 inventory/group_vars/
#    A10 本脚本 bash -n 语法自检
#
#  输出协议：PASS/FAIL/SKIP <描述> 逐条 + RESULT/PASS/FAIL/SKIP 汇总
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

STATIC_ONLY=1
for a in "$@"; do
  case "$a" in
    --static-only) STATIC_ONLY=1 ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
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

echo "== T022 真实部署环境项收口（group_vars/haproxy/kubelet/keepalived）=="

# ---------------------------------------------------------------------------
echo "-- A1 group_vars 位于 inventory 同级（根级不再生效）"
# ---------------------------------------------------------------------------
check "A1 inventory/group_vars/all/main.yml 存在" bash -c "[[ -f 'inventory/group_vars/all/main.yml' ]]"
check "A1 inventory/group_vars/k8s_master/main.yml 存在" bash -c "[[ -f 'inventory/group_vars/k8s_master/main.yml' ]]"
check "A1 inventory/group_vars/k8s_node/main.yml 存在" bash -c "[[ -f 'inventory/group_vars/k8s_node/main.yml' ]]"
check "A1 inventory/group_vars/etcd/main.yml 存在" bash -c "[[ -f 'inventory/group_vars/etcd/main.yml' ]]"
check "A1 根级 group_vars/ 目录不存在（该 inventory 下不生效）" bash -c "! test -d group_vars"

# ---------------------------------------------------------------------------
echo "-- A2 haproxy 前端端口接线：haproxy_lb_port <- haproxy_port（默认 16443）"
# ---------------------------------------------------------------------------
check "A2 haproxy defaults 的 haproxy_lb_port 复用 haproxy_port" \
  bash -c "grep -qE '^haproxy_lb_port:.*haproxy_port' roles/haproxy/defaults/main.yml"
check "A2 haproxy defaults 的 haproxy_lb_port 默认 16443" \
  bash -c "grep -qE '^haproxy_lb_port:.*16443' roles/haproxy/defaults/main.yml"

# ---------------------------------------------------------------------------
echo "-- A3 haproxy backend 端口接线：haproxy_backend_port <- k8s_apiserver_port（默认 6443）"
# ---------------------------------------------------------------------------
check "A3 haproxy defaults 的 haproxy_backend_port 复用 k8s_apiserver_port" \
  bash -c "grep -qE '^haproxy_backend_port:.*k8s_apiserver_port' roles/haproxy/defaults/main.yml"
check "A3 haproxy defaults 的 haproxy_backend_port 默认 6443" \
  bash -c "grep -qE '^haproxy_backend_port:.*6443' roles/haproxy/defaults/main.yml"

# ---------------------------------------------------------------------------
echo "-- A4 SElinux：haproxy 前端绑定需 setsebool -P haproxy_connect_any=1（RedHat 系）"
# ---------------------------------------------------------------------------
check "A4 docs/usage.md 含 setsebool -P haproxy_connect_any=1 指引" \
  bash -c "grep -q 'setsebool -P haproxy_connect_any=1' docs/usage.md"

# ---------------------------------------------------------------------------
echo "-- A5 kubelet 证书缺失 fail-fast（T004/T014 签发流程，缺省报明确错误）"
# ---------------------------------------------------------------------------
check "A5 roles/kubelet/tasks/validate.yml 缺证书 fail-fast 提示" \
  bash -c "grep -q '缺少 kubelet 客户端证书' roles/kubelet/tasks/validate.yml"

# ---------------------------------------------------------------------------
echo "-- A6 静态门禁 make lint rc=0（yamllint + syntax-check）"
# ---------------------------------------------------------------------------
check "A6 make lint rc=0" bash -c "make lint >/dev/null 2>&1"

# ---------------------------------------------------------------------------
echo "-- A7 docs/variables.md 与 role defaults 一致（防文档漂移）"
# ---------------------------------------------------------------------------
check "A7 scripts/gen_vars_doc.py --check rc=0" \
  bash -c "python3 scripts/gen_vars_doc.py --check >/dev/null 2>&1"

# ---------------------------------------------------------------------------
echo "-- A8 tests/e2e/full_flow.sh --static-only rc=0（交付门禁不回退）"
# ---------------------------------------------------------------------------
check "A8 tests/e2e/full_flow.sh --static-only rc=0" \
  bash -c "tests/e2e/full_flow.sh --static-only >/dev/null 2>&1"

# ---------------------------------------------------------------------------
echo "-- A9 tests/skeleton group_vars 迁移断言指向 inventory/group_vars/"
# ---------------------------------------------------------------------------
check "A9 tests/skeleton 断言引用 inventory/group_vars/all/main.yml" \
  bash -c "grep -q 'inventory/group_vars/all/main.yml' tests/skeleton/test_skeleton.sh"

# ---------------------------------------------------------------------------
echo "-- A10 本脚本 bash -n 语法自检"
# ---------------------------------------------------------------------------
check "A10 tests/t022/test_t022.sh bash -n rc=0" bash -c "bash -n tests/t022/test_t022.sh"

echo
echo "RESULT=$([[ $fail -eq 0 ]] && echo PASS || echo FAIL)"
echo "PASS=$pass_count"
echo "FAIL=$fail"
echo "SKIP=$skip_count"
[[ $fail -eq 0 ]]
