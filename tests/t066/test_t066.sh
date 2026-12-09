#!/usr/bin/env bash
# T066 · 升级 drain/cordon + 独立 etcd 备份/恢复 + 真实验收清单 静态断言
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

PY=(python3)
python3 -c 'import jinja2, yaml' >/dev/null 2>&1 || PY=(env "PYTHONPATH=/home/zhangsan/ansible${PYTHONPATH:+:$PYTHONPATH}" python3)

echo "-- T066 static checks"
"${PY[@]}" tests/t066/check.py
