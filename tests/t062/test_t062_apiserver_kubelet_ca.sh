#!/usr/bin/env bash
# T062 · apiserver 显式 kubelet CA 校验（静态断言 + facts 渲染）
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_grep() { local n="$1" f="$2" p="$3"; if grep -qE -- "$p" "$f"; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_not() { local n="$1" f="$2" p="$3"; if grep -qE -- "$p" "$f"; then echo "  FAIL $n"; FAIL=$((FAIL+1)); else echo "  PASS $n"; PASS=$((PASS+1)); fi; }

PY=(python3)
python3 -c 'import jinja2, yaml' >/dev/null 2>&1 || PY=(env "PYTHONPATH=/home/zhangsan/ansible${PYTHONPATH:+:$PYTHONPATH}" python3)

run_py() {
  local name="$1" mode="$2"
  if "${PY[@]}" tests/t062/check.py "$mode" >/dev/null 2>&1; then
    echo "  PASS $name"; PASS=$((PASS+1))
  else
    echo "  FAIL $name"; FAIL=$((FAIL+1))
  fi
}

D=roles/kube-apiserver/defaults/main.yml
F=roles/kube-apiserver/tasks/facts.yml
V=roles/kube-apiserver/tasks/validate.yml

echo "-- A1 defaults：可配变量，默认指向集群 CA（默认启用）"
check_grep "定义 kubelet_certificate_authority 变量" "$D" '^kube_apiserver_kubelet_certificate_authority:'
check_grep "默认指向集群 CA（ca.crt/client_ca）" "$D" '^kube_apiserver_kubelet_certificate_authority:.*(ca\.crt|client_ca_file)'
check_not "默认非空（非空串占位）" "$D" '^kube_apiserver_kubelet_certificate_authority: ""'
check_not "默认非空（空白）" "$D" "^kube_apiserver_kubelet_certificate_authority: ''"

echo "-- A2 facts：kubelet CA flag 接入启动参数"
check_grep "facts 含 --kubelet-certificate-authority" "$F" '--kubelet-certificate-authority='
check_grep "flag 使用可配变量" "$F" 'kubelet-certificate-authority.*kube_apiserver_kubelet_certificate_authority'

echo "-- A3 required files / 校验覆盖"
run_py "required_files 或校验包含 kubelet CA 变量" required

echo "-- A4 渲染：默认启用时参数存在；显式置空时可禁用"
run_py "默认渲染含 kubelet-certificate-authority" render-default
run_py "置空后不渲染 kubelet-certificate-authority" render-disabled

echo ""
echo "T062 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
