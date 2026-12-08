#!/usr/bin/env bash
# T050：完整性门禁（最小）- Cilium 配置键名/生效性/产物验证脚本化 断言
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@"; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_not() { local n="$1"; shift; if "$@"; then echo "  FAIL $n"; FAIL=$((FAIL+1)); else echo "  PASS $n"; PASS=$((PASS+1)); fi; }

TMPL=roles/cilium/templates/cilium.yaml.j2
APPLY=roles/cilium/tasks/apply.yml
VERIFY=playbooks/verify.yml

echo "-- C26/D17 配置键名：无点号 Helm 值名"
check_not "无 cni.install" grep -qE '^  cni\.install:' "$TMPL"
check_not "无 cni.bin-path" grep -qE '^  cni\.bin-path:' "$TMPL"
check_not "无 cni.conf-path" grep -qE '^  cni\.conf-path:' "$TMPL"
check_not "无 cni.chaining-mode" grep -qE '^  cni\.chaining-mode:' "$TMPL"
check_not "无 cni.exclusive" grep -qE '^  cni\.exclusive:' "$TMPL"
check "有 install-cni agent flag" grep -qE '^  install-cni:' "$TMPL"
check "有 cni-bin-path agent flag" grep -qE '^  cni-bin-path:' "$TMPL"

echo "-- C27 配置生效：apply 后重启+等待"
check "apply.yml rollout restart ds/cilium" bash -c "grep -q restart '$APPLY' && grep -q ds/cilium '$APPLY'"
check "apply.yml rollout status 等待" bash -c "grep -q status '$APPLY' && grep -q rollout '$APPLY'"

echo "-- C25/A29 组件产物验证脚本化"
check "verify 检查 cilium-cni 二进制" grep -q '/opt/cni/bin/cilium-cni' "$VERIFY"
check "verify 检查 conflist" grep -q '05-cilium.conflist' "$VERIFY"
check "verify 检查无 bridge 残留" grep -q '10-bridge.conflist' "$VERIFY"
check "verify 检查 CoreDNS rollout" grep -q 'CoreDNS' "$VERIFY"
check "site.yml 引入 verify.yml" grep -q 'verify.yml' playbooks/site.yml

echo ""
echo "T050 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
