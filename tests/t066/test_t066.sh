#!/usr/bin/env bash
# T066 · 升级 drain/cordon + 独立 etcd 备份/恢复 + 真实验收清单 静态 + sandbox 断言
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

PY=(python3)
python3 -c 'import jinja2, yaml' >/dev/null 2>&1 || PY=(env "PYTHONPATH=/home/zhangsan/ansible${PYTHONPATH:+:$PYTHONPATH}" python3)

if [ -z "${ANSIBLE_PLAYBOOK:-}" ]; then
  if command -v ansible-playbook >/dev/null 2>&1; then
    ANSIBLE_PLAYBOOK="$(command -v ansible-playbook)"
  elif [ -x "$HOME/ansible/bin/ansible-playbook" ]; then
    ANSIBLE_PLAYBOOK="$HOME/ansible/bin/ansible-playbook"
  fi
  export ANSIBLE_PLAYBOOK
fi

echo "-- T066 static checks"
"${PY[@]}" tests/t066/check.py || exit 1

echo "-- T066 r1 blocker checks"
"${PY[@]}" tests/t066/check_r1.py || exit 1

echo "-- T066 r1 rendered restore checks"
"${PY[@]}" tests/t066/test_r1_render.py || exit 1

echo "-- T066 r1 backup checks"
"${PY[@]}" tests/t066/test_r1_backup.py || exit 1
