#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

PASS=0
FAIL=0
PY=(python3)
python3 -c 'import jinja2, yaml' >/dev/null 2>&1 || PY=(env "PYTHONPATH=/home/zhangsan/ansible${PYTHONPATH:+:$PYTHONPATH}" python3)

run() {
  local name="$1" mode="$2"
  if "${PY[@]}" tests/t065/check.py "$mode" >/tmp/t065_$$.out 2>/tmp/t065_$$.err; then
    echo "[PASS] $name"
    PASS=$((PASS+1))
  else
    echo "[FAIL] $name"
    echo "--- stdout ---"; cat /tmp/t065_$$.out || true
    echo "--- stderr ---"; cat /tmp/t065_$$.err || true
    FAIL=$((FAIL+1))
  fi
}

run "A1 defaults 含资源护栏变量且默认保守" defaults-guards
run "A2 unit/drop-in 模板含条件护栏渲染" templates-guards
run "A3 logging defaults 保守且默认关闭" logging-defaults
run "A4 logging 模板渲染关键配置" logging-templates
run "A5 logging tasks 受开关门控" logging-tasks
run "A6 docs 含日志轮转/资源护栏说明" docs

rm -f /tmp/t065_$$.out /tmp/t065_$$.err
if "${PY[@]}" tests/t065/render_check.py >/tmp/t065_$$.out 2>/tmp/t065_$$.err; then
  echo "[PASS] A7 每组件空/null/显式值真实渲染"; PASS=$((PASS+1))
else
  echo "[FAIL] A7 每组件空/null/显式值真实渲染"; cat /tmp/t065_$$.out /tmp/t065_$$.err || true; FAIL=$((FAIL+1))
fi
rm -f /tmp/t065_$$.out /tmp/t065_$$.err

echo "T065 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
