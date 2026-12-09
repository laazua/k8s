#!/usr/bin/env bash
# T064 · PodSecurity/Admission 基线可配置（静态断言 + facts/模板渲染）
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
  if "${PY[@]}" tests/t064/check.py "$mode" >/dev/null 2>&1; then
    echo "  PASS $name"; PASS=$((PASS+1))
  else
    echo "  FAIL $name"; FAIL=$((FAIL+1))
  fi
}

D=roles/kube-apiserver/defaults/main.yml
F=roles/kube-apiserver/tasks/facts.yml
C=roles/kube-apiserver/tasks/config.yml
V=roles/kube-apiserver/tasks/validate.yml
T=roles/kube-apiserver/templates/admission-config.yaml.j2

echo "-- A1 defaults：NodeRestriction 保留 + PodSecurity 默认启用 + admission config 可配"
check_grep "启用插件含 NodeRestriction" "$D" 'kube_apiserver_enable_admission_plugins:.*NodeRestriction'
check_grep "启用插件含 PodSecurity" "$D" 'kube_apiserver_enable_admission_plugins:.*PodSecurity'
check_grep "admission config 开关默认 true" "$D" '^kube_apiserver_admission_config_enabled: true'
check_grep "admission config 路径变量" "$D" '^kube_apiserver_admission_config_path:'
check_grep "PodSecurity enforce 默认 baseline" "$D" '^kube_apiserver_pod_security_enforce: "baseline"'
check_grep "PodSecurity audit 默认 baseline" "$D" '^kube_apiserver_pod_security_audit: "baseline"'
check_grep "PodSecurity warn 默认 baseline" "$D" '^kube_apiserver_pod_security_warn: "baseline"'
check_grep "PodSecurity enforce-version 可配" "$D" '^kube_apiserver_pod_security_enforce_version:'
check_grep "PodSecurity audit-version 可配" "$D" '^kube_apiserver_pod_security_audit_version:'
check_grep "PodSecurity warn-version 可配" "$D" '^kube_apiserver_pod_security_warn_version:'
check_grep "豁免命名空间含 kube-system" "$D" 'kube_apiserver_pod_security_exempt_namespaces:' 
check_grep "kube-system 在豁免列表" "$D" '- kube-system'

echo "-- A2 facts：admission-control-config-file 门控接入"
check_grep "facts 含 --admission-control-config-file" "$F" '--admission-control-config-file='
check_grep "flag 使用 admission config 路径变量" "$F" 'admission-control-config-file.*kube_apiserver_admission_config_path'
check_grep "flag 受 admission_config_enabled 门控" "$F" 'kube_apiserver_admission_config_enabled'

echo "-- A3 config：模板渲染受管且受开关门控"
check_grep "config 渲染 admission-config.yaml.j2" "$C" 'admission-config.yaml.j2'
check_grep "config 目标路径变量" "$C" 'kube_apiserver_admission_config_path'
check_grep "config 受 admission_config_enabled 门控" "$C" 'kube_apiserver_admission_config_enabled'

echo "-- A4 validate：PodSecurity/路径/级别校验"
check_grep "validate 检查 PodSecurity 在启用插件中" "$V" "PodSecurity"
check_grep "validate 检查 admission config 路径" "$V" 'kube_apiserver_admission_config_path'
check_grep "validate 校验 enforce 级别" "$V" 'kube_apiserver_pod_security_enforce'

echo "-- A5 模板+渲染：AdmissionConfiguration/PodSecurity 默认 baseline"
run_py "模板渲染默认 baseline" render-default
run_py "模板渲染可覆盖级别/版本/豁免" render-override
run_py "facts 启用时含 admission-control-config-file" facts-enabled
run_py "facts 关闭时不含 admission-control-config-file" facts-disabled

echo "-- A6 文档"
check_grep "usage 文档提及 PodSecurity" docs/usage.md 'PodSecurity|admission-control-config-file|admission_config'
check_grep "usage 文档提及 NodeRestriction 保留" docs/usage.md 'NodeRestriction'

echo ""
echo "T064 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
