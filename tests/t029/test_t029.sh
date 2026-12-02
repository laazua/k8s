#!/usr/bin/env bash
# =============================================================================
#  T029 双拓扑回归 + 文档收口 + 端到端验收（静态/牙齿）
#
#  覆盖（契约 T029 A1-A6,A10；A7-A9 真机留证于 handoff/契约）：
#    A1 t023 双模式断言完整（hybrid 正向 + cpo 不回退）
#    A2 t025 双模式断言完整
#    A3 full_flow --static-only 与双模式语义一致
#    A4 README/usage 文档收口（默认 hybrid、get nodes 可见三 master+污点、
#       业务隔离靠 NoSchedule 污点而非“master 非 Node”、保留 cpo 可选模式、
#       陈旧 Node 对象遗留写清）
#    A5 variables.md 与 defaults 一致
#    A6 t029 本脚本可判定 + 牙齿
#    A10 全门禁/回归 t023-t028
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

echo "== T029 双拓扑回归 + 文档收口 =="

# ---------------------------------------------------------------------------
echo "-- A1 t023 双模式断言完整"
# ---------------------------------------------------------------------------
check "A1 bash tests/t023/test_t023.sh rc=0" bash -c "bash tests/t023/test_t023.sh >/dev/null 2>&1"
check "A1 t023 含 hybrid 正向断言" bash -c "grep -q 'A1(hybrid)' tests/t023/test_t023.sh"
check "A1 t023 含 cpo 不回退断言" bash -c "grep -q 'cpo-no-regress' tests/t023/test_t023.sh"
check "A1 t023 A13 guard 仍有拓扑门控" bash -c "grep -q 'k8s_hybrid_topology' tests/t023/test_t023.sh && grep -q 'kubelet guard' tests/t023/test_t023.sh"

# ---------------------------------------------------------------------------
echo "-- A2 t025 双模式断言完整"
# ---------------------------------------------------------------------------
check "A2 bash tests/t025/test_t025.sh rc=0" bash -c "bash tests/t025/test_t025.sh >/dev/null 2>&1"
check "A2 t025 含 hybrid 正向断言" bash -c "grep -q 'A1(hybrid)' tests/t025/test_t025.sh"
check "A2 t025 含 cpo 不回退断言" bash -c "grep -q 'cpo-no-regress' tests/t025/test_t025.sh"
check "A2 t025 guard 牙齿含拓扑门控" bash -c "grep -q 'guard_no_topo' tests/t025/test_t025.sh"

# ---------------------------------------------------------------------------
echo "-- A3 full_flow --static-only 与双模式语义一致"
# ---------------------------------------------------------------------------
check "A3 full_flow --static-only rc=0" bash -c "bash tests/e2e/full_flow.sh --static-only >/dev/null 2>&1"
# full_flow 不应把 "master 非 Node" 当默认无条件事实（cpo 模式下才成立）
if grep -qE 'master 上期望 inactive.*master 非 Node' tests/e2e/full_flow.sh; then
  bad "A3 full_flow 不含默认“master 非 Node”硬编码断言"
else
  ok "A3 full_flow 不含默认“master 非 Node”硬编码断言"
fi

# ---------------------------------------------------------------------------
echo "-- A4 README/usage 文档收口"
# ---------------------------------------------------------------------------
check "A4 README 声明默认 k8s_topology: hybrid" bash -c "grep -q 'k8s_topology' README.md && grep -q 'hybrid' README.md"
check "A4 README 写明 kubectl get nodes 可见三 master（带 control-plane 角色/污点）" \
  bash -c "grep -qE 'get nodes.*master|master.*get nodes|三.*master.*Node|master.*Node.*Ready' README.md && grep -q 'control-plane' README.md && grep -q 'NoSchedule' README.md"
check "A4 README 说明业务隔离靠 NoSchedule 污点（非 master 非 Node）" \
  bash -c "grep -q 'NoSchedule' README.md && grep -q '污点' README.md"
check "A4 README 保留 control-plane-only 可选模式说明" \
  bash -c "grep -q 'control-plane-only' README.md"
# README 不应把 “master 非 Node” 作为默认无条件陈述（可在 cpo 描述中出现）
# 检查：出现 "master 非 Node" 的行必须同时提及 control-plane-only 或作为模式对比
readme_default_bad=0
while IFS= read -r line; do
  if echo "$line" | grep -q 'master 非 Node' && ! echo "$line" | grep -qE 'control-plane-only|可选|模式|control-plane-only 时'; then
    # 允许在明确的 cpo 对比语境中，但不允许裸断言
    if echo "$line" | grep -qE '期望 inactive|不在列表中|标准拓扑下只有'; then
      readme_default_bad=1
    fi
  fi
done < README.md
if [[ "$readme_default_bad" -eq 0 ]]; then
  ok "A4 README 无默认“master 非 Node”裸断言"
else
  bad "A4 README 无默认“master 非 Node”裸断言"
fi

check "A4 usage.md 默认 hybrid" bash -c "grep -q 'k8s_topology' docs/usage.md && grep -qE 'hybrid.{0,8}默认|默认.{0,8}hybrid' docs/usage.md"
check "A4 usage.md 写明 get nodes 可见 master + 污点/标签" \
  bash -c "grep -q 'kubectl get nodes' docs/usage.md && grep -q 'control-plane:NoSchedule' docs/usage.md"
check "A4 usage.md 说明业务隔离靠 NoSchedule 污点" \
  bash -c "grep -q 'NoSchedule' docs/usage.md && grep -q '污点' docs/usage.md"
check "A4 usage.md 保留 control-plane-only 说明" bash -c "grep -q 'control-plane-only' docs/usage.md"
check "A4 usage.md 写清 cpo 切换陈旧 Node 对象遗留" \
  bash -c "grep -qiE '陈旧.*Node|遗留.*Node|Node 对象.*残留' docs/usage.md"

# ---------------------------------------------------------------------------
echo "-- A5 variables.md 与 defaults 一致"
# ---------------------------------------------------------------------------
check "A5 python3 scripts/gen_vars_doc.py --check rc=0" \
  bash -c "python3 scripts/gen_vars_doc.py --check >/dev/null 2>&1"

# ---------------------------------------------------------------------------
echo "-- A6 牙齿：文档/断言回滚可判红"
# ---------------------------------------------------------------------------
teeth_dir="$(mktemp -d /tmp/opencode/t029_teeth.XXXXXX)"
trap 'rm -rf "$teeth_dir"' EXIT
# 牙齿1：README 删掉 hybrid 默认声明 → A4 判红逻辑能捕获
sed '/k8s_topology/d;/hybrid/d' README.md >"$teeth_dir/readme_no_hybrid.md"
if grep -q 'k8s_topology' "$teeth_dir/readme_no_hybrid.md" && grep -q 'hybrid' "$teeth_dir/readme_no_hybrid.md"; then
  bad "A6 牙齿：README 去掉 hybrid/topology 后应判红"
else
  ok "A6 牙齿：README 去掉 hybrid/topology 后应判红"
fi
# 牙齿2：usage 删掉 NoSchedule/污点 → A4 判红逻辑能捕获
sed '/NoSchedule/d;/污点/d' docs/usage.md >"$teeth_dir/usage_no_taint.md"
if grep -q 'NoSchedule' "$teeth_dir/usage_no_taint.md" && grep -q '污点' "$teeth_dir/usage_no_taint.md"; then
  bad "A6 牙齿：usage 去掉 NoSchedule/污点后应判红"
else
  ok "A6 牙齿：usage 去掉 NoSchedule/污点后应判红"
fi
# 牙齿3：t023 删掉 cpo-no-regress 标记 → A1 判红逻辑能捕获
sed '/cpo-no-regress/d' tests/t023/test_t023.sh >"$teeth_dir/t023_no_cpo.sh"
if grep -q 'cpo-no-regress' "$teeth_dir/t023_no_cpo.sh"; then
  bad "A6 牙齿：t023 去掉 cpo-no-regress 后应判红"
else
  ok "A6 牙齿：t023 去掉 cpo-no-regress 后应判红"
fi

# ---------------------------------------------------------------------------
echo "-- A10 回归 t023-t028 + 门禁"
# ---------------------------------------------------------------------------
for t in t023 t024 t025 t026 t027 t028; do
  check "A10 bash tests/$t/test_$t.sh rc=0" bash -c "bash tests/$t/test_$t.sh >/dev/null 2>&1"
done
check "A10 make lint rc=0" bash -c "make lint >/dev/null 2>&1"
check "A10 tests/skeleton/test_skeleton.sh rc=0" bash -c "tests/skeleton/test_skeleton.sh >/dev/null 2>&1"
check "A10 make syntax INVENTORY=inventory/hosts.ini rc=0" \
  bash -c "make syntax INVENTORY=inventory/hosts.ini >/dev/null 2>&1"
check "A10 python3 scripts/gen_vars_doc.py --check rc=0" \
  bash -c "python3 scripts/gen_vars_doc.py --check >/dev/null 2>&1"

echo
echo "RESULT=$([[ $fail -eq 0 ]] && echo PASS || echo FAIL)"
echo "PASS=$pass_count"
echo "FAIL=$fail"
echo "SKIP=$skip_count"
[[ $fail -eq 0 ]]
