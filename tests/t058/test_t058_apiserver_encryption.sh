#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_grep() { local n="$1" f="$2" p="$3"; if grep -qE -- "$p" "$f"; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }

echo "-- A1 defaults 加密开关/路径"
check_grep "encryption enabled 默认 true" roles/kube-apiserver/defaults/main.yml '^kube_apiserver_encryption_enabled: true'
check_grep "encryption config 路径变量" roles/kube-apiserver/defaults/main.yml '^kube_apiserver_encryption_config_path:'
check_grep "encryption key 文件变量" roles/kube-apiserver/defaults/main.yml '^kube_apiserver_encryption_key_file:'
check_grep "encryption provider 默认 aescbc" roles/kube-apiserver/defaults/main.yml '^kube_apiserver_encryption_provider:.*aescbc'

echo "-- A2 facts 参数"
check_grep "facts 含 --encryption-provider-config" roles/kube-apiserver/tasks/facts.yml '--encryption-provider-config='

echo "-- A3 模板与渲染"
check_grep "模板存在 aescbc" roles/kube-apiserver/templates/encryption-config.yaml.j2 'aescbc'
check_grep "模板存在 identity 兜底" roles/kube-apiserver/templates/encryption-config.yaml.j2 'identity'
check_grep "模板遍历 keys_effective" roles/kube-apiserver/templates/encryption-config.yaml.j2 'for k in kube_apiserver_encryption_keys_effective'
check_grep "模板 identity_first 分支" roles/kube-apiserver/templates/encryption-config.yaml.j2 'kube_apiserver_encryption_identity_first'
check_grep "config 任务渲染 encryption config" roles/kube-apiserver/tasks/config.yml 'encryption-config.yaml.j2|encryption_config'
check_grep "config 权限 0600" roles/kube-apiserver/tasks/config.yml '0?600'
check_grep "config 确保配置目录存在" roles/kube-apiserver/tasks/config.yml '确保配置目录存在'

echo "-- A6 轮换/回滚渲染语义（模板实渲染）"
PY=(python3)
python3 -c 'import jinja2' >/dev/null 2>&1 || PY=(env "PYTHONPATH=/home/zhangsan/ansible${PYTHONPATH:+:$PYTHONPATH}" python3)
for m in rotate rollback; do
  if "${PY[@]}" tests/t058/render_check.py "$m" >/dev/null 2>&1; then
    echo "  PASS 渲染语义 $m"; PASS=$((PASS+1))
  else
    echo "  FAIL 渲染语义 $m"; FAIL=$((FAIL+1))
  fi
done

echo "-- A4 密钥不入库/no_log"
# 每个涉及 encryption 的任务都必须 no_log（缺任一即红）
if python3 - <<'PY'
import sys, yaml
tasks = yaml.safe_load(open("roles/kube-apiserver/tasks/config.yml"))
missing = [t.get("name", "?") for t in tasks if "encryption" in t.get("name", "") and not t.get("no_log")]
if missing:
    print("缺 no_log: " + "; ".join(missing))
    sys.exit(1)
PY
then echo "  PASS 每个 encryption 任务均 no_log"; PASS=$((PASS+1)); else echo "  FAIL 每个 encryption 任务均 no_log"; FAIL=$((FAIL+1)); fi
check_grep "默认不写死密钥" roles/kube-apiserver/defaults/main.yml '^kube_apiserver_encryption_key: ""'
check_grep "defaults 含 keys 列表" roles/kube-apiserver/defaults/main.yml '^kube_apiserver_encryption_keys: \[\]'
check_grep "defaults 含 identity_first" roles/kube-apiserver/defaults/main.yml '^kube_apiserver_encryption_identity_first: false'

echo "-- A5 文档"
check_grep "usage 含 encryption-provider-config" docs/usage.md 'encryption-provider-config|secrets at-rest|静态加密'
check_grep "usage 轮换用 keys 列表" docs/usage.md 'kube_apiserver_encryption_keys'
check_grep "usage 回滚用 identity_first" docs/usage.md 'kube_apiserver_encryption_identity_first'

echo ""
echo "T058 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
