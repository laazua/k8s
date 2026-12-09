#!/usr/bin/env bash
# T059 · apiserver 审计日志与策略（静态断言 + 模板/参数渲染）
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_grep() { local n="$1" f="$2" p="$3"; if grep -qE -- "$p" "$f"; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }

PY=(python3)
python3 -c 'import jinja2, yaml' >/dev/null 2>&1 || PY=(env "PYTHONPATH=/home/zhangsan/ansible${PYTHONPATH:+:$PYTHONPATH}" python3)
run_py() { local n="$1" m="$2"; if "${PY[@]}" tests/t059/check.py "$m" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }

echo "-- A1 defaults：开关 / 路径 / 轮转 / 权限"
D=roles/kube-apiserver/defaults/main.yml
check_grep "审计默认开启" "$D" '^kube_apiserver_audit_enabled: true'
check_grep "policy 路径变量" "$D" '^kube_apiserver_audit_policy_path:'
check_grep "日志路径默认非空" "$D" '^kube_apiserver_audit_log_path:.*kube-apiserver-audit\.log'
check_grep "日志目录变量" "$D" '^kube_apiserver_audit_log_dir:'
check_grep "maxage 默认 30" "$D" '^kube_apiserver_audit_log_maxage: 30'
check_grep "maxsize 默认 100" "$D" '^kube_apiserver_audit_log_maxsize: 100'
check_grep "maxbackup 默认 10" "$D" '^kube_apiserver_audit_log_maxbackup: 10'
check_grep "日志目录权限 0750" "$D" '^kube_apiserver_audit_log_dir_mode: "0750"'
check_grep "日志文件权限 0600" "$D" '^kube_apiserver_audit_log_file_mode: "0600"'
check_grep "policy 权限 0644" "$D" '^kube_apiserver_audit_policy_mode: "0644"'
check_grep "policy 覆盖变量（默认空）" "$D" '^kube_apiserver_audit_policy: ""'

echo "-- A2 facts：5 个 flag，且受开关门控"
run_py "facts 启用时含 5 个审计 flag" facts-enabled
run_py "facts 关闭时不含审计 flag" facts-disabled

echo "-- A3 policy 模板与覆盖"
[ -f roles/kube-apiserver/templates/audit-policy.yaml.j2 ] && { echo "  PASS 模板存在"; PASS=$((PASS+1)); } || { echo "  FAIL 模板存在"; FAIL=$((FAIL+1)); }
run_py "policy 默认渲染语义" policy-default
run_py "policy 变量整体覆盖" policy-override

echo "-- A4 config 任务：目录/文件权限、渲染 policy、开关门控"
run_py "config 审计任务/权限/门控" config

echo "-- A5 文档：位置/轮转/权限/关闭"
U=docs/usage.md
check_grep "usage 含审计开关" "$U" 'kube_apiserver_audit_enabled'
check_grep "usage 含 policy 路径" "$U" 'audit-policy\.yaml|audit_policy'
check_grep "usage 含日志路径" "$U" 'audit-log-path|/var/log/kubernetes'
check_grep "usage 含轮转参数" "$U" 'maxbackup'
check_grep "usage 含关闭方式" "$U" 'audit_enabled.*false|关闭审计'

echo ""
echo "T059 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
