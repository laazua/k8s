#!/usr/bin/env bash
# T049：Cilium 数据面连通根因（per-endpoint routes）静态断言 + 牙齿
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_not() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  FAIL $n"; FAIL=$((FAIL+1)); else echo "  PASS $n"; PASS=$((PASS+1)); fi; }

DEF=roles/cilium/defaults/main.yml
TMPL=roles/cilium/templates/cilium.yaml.j2

echo "-- A1 默认启用 per-endpoint routes（T049 根因：无 /32 路由 + rp_filter strict）"
check "defaults 定义 cilium_enable_endpoint_routes: true" \
  grep -qE '^cilium_enable_endpoint_routes:[[:space:]]*(true|yes)$' "$DEF"

echo "-- A2 ConfigMap 使用 agent 真实 flag（连字符）且变量化"
check "template 含 enable-endpoint-routes 键（agent flag）" \
  grep -qE '^  enable-endpoint-routes:' "$TMPL"
check "template 变量化引用 cilium_enable_endpoint_routes" \
  grep -q 'cilium_enable_endpoint_routes' "$TMPL"
check_not "template 不含点号键 enable.endpoint.routes" \
  grep -qE '^  enable\.endpoint-routes|^  endpoint-routes\.enabled' "$TMPL"

echo "-- A3 不改网络口径"
check_not "未引入 kubeProxyReplacement=true" \
  grep -qE '^cilium_kube_proxy_replacement:[[:space:]]*true' "$DEF"
check "kubeProxyReplacement 仍默认 false" \
  grep -qE '^cilium_kube_proxy_replacement:[[:space:]]*false' "$DEF"

echo ""
echo "T049 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
