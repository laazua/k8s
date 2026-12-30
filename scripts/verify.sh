#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

# 支持本机已知 Ansible 安装路径
if [ -d "/home/zhangsan/ansible" ]; then
  export PYTHONPATH="/home/zhangsan/ansible${PYTHONPATH:+:$PYTHONPATH}"
fi
ANSIBLE_PLAYBOOK_BIN="${ANSIBLE_PLAYBOOK_BIN:-$(command -v ansible-playbook || true)}"
if [ -z "$ANSIBLE_PLAYBOOK_BIN" ] && [ -x "/home/zhangsan/ansible/bin/ansible-playbook" ]; then
  ANSIBLE_PLAYBOOK_BIN="/home/zhangsan/ansible/bin/ansible-playbook"
fi

echo "[1/4] yamllint"
yamllint -c tests/lint/.yamllint.yml .

echo "[2/4] ansible-lint"
if command -v ansible-lint >/dev/null 2>&1; then
  ANSIBLE_LINT_CONFIG=tests/lint/.ansible-lint ansible-lint
else
  echo "SKIP: ansible-lint 未安装"
fi

echo "[3/4] ansible-playbook --syntax-check"
if [ -n "$ANSIBLE_PLAYBOOK_BIN" ]; then
  for pb in playbooks/*.yml; do
    [ -f "$pb" ] || continue
    echo "  - $pb"
    "$ANSIBLE_PLAYBOOK_BIN" --syntax-check -i inventories/sample/hosts.ini "$pb"
  done
else
  echo "SKIP: ansible-playbook 未安装"
fi

echo "[4/4] pytest"
python3 -m pytest -q tests/integration

echo "OK"
