#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"
PASS=0; FAIL=0
check() { local n="$1"; shift; if "$@" >/dev/null 2>&1; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_grep() { local n="$1" f="$2" p="$3"; if [ ! -e "$f" ]; then echo "  FAIL $n (file missing)"; FAIL=$((FAIL+1)); return; fi; if grep -qE -- "$p" "$f"; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }
check_not() { local n="$1" f="$2" p="$3"; if [ ! -e "$f" ]; then echo "  FAIL $n (file missing)"; FAIL=$((FAIL+1)); return; fi; if grep -qE -- "$p" "$f"; then echo "  FAIL $n"; FAIL=$((FAIL+1)); else echo "  PASS $n"; PASS=$((PASS+1)); fi; }
check_py() { local n="$1"; shift; if python3 - "$@" 2>/tmp/opencode/t061-py.err; then echo "  PASS $n"; PASS=$((PASS+1)); else echo "  FAIL $n"; FAIL=$((FAIL+1)); fi; }

echo "== T061 CoreDNS 默认 in-cluster SA（去 admin kubeconfig）=="

echo "-- A1 defaults：默认 endpoint 为空（in-cluster SA，回退默认关）"
check_grep "endpoint 默认空串" roles/cluster-addons/defaults/main.yml '^cluster_addons_coredns_kubernetes_endpoint: ""'
check_not "默认不再指向 cluster_addons_server" roles/cluster-addons/defaults/main.yml '^cluster_addons_coredns_kubernetes_endpoint: "\{\{ cluster_addons_server \}\}"'

echo "-- A2 coredns.yaml.j2：kubeconfig/admin 凭据受 endpoint 开关门控"
check_py "admin 凭据块被 endpoint 开关门控" <<'PY'
from pathlib import Path
s = Path('roles/cluster-addons/templates/coredns.yaml.j2').read_text()
needle = 'client-certificate-data: {{ addons_admin_cert_b64 }}'
assert needle in s, 'admin cert data missing (template broken)'
pos = s.find(needle)
guard = "cluster_addons_coredns_kubernetes_endpoint | length > 0"
before = s[:pos]
after = s[pos:]
assert guard in before, 'admin cert not guarded by endpoint switch'
last_guard = before.rfind(guard)
between = before[last_guard:]
assert '{% endif %}' not in between, 'guard closed before admin cert block'
assert '{% endif %}' in after, 'guard not closed after admin cert block'
print('ok')
PY

echo "-- A3 coredns.yaml.j2：volume kubeconfig 挂载受 endpoint 开关门控"
check_py "kubeconfig volume item 受门控" <<'PY'
from pathlib import Path
s = Path('roles/cluster-addons/templates/coredns.yaml.j2').read_text()
needle = '- key: kubeconfig'
assert needle in s
pos = s.find(needle)
guard = "cluster_addons_coredns_kubernetes_endpoint | length > 0"
before = s[:pos]
last_guard = before.rfind(guard)
assert last_guard != -1, 'kubeconfig volume item not guarded'
between = before[last_guard:]
assert '{% endif %}' not in between, 'guard closed before volume item'
print('ok')
PY

echo "-- A4 默认模板无 admin.conf 引用/无无条件 admin 凭据嵌入"
check_not "模板无 admin.conf 字面量" roles/cluster-addons/templates/coredns.yaml.j2 'admin\.conf'
check_py "admin 凭据 token 全部位于受控门控块内" <<'PY'
from pathlib import Path
s = Path('roles/cluster-addons/templates/coredns.yaml.j2').read_text()
guard = "cluster_addons_coredns_kubernetes_endpoint | length > 0"
for tok in ['addons_admin_cert_b64', 'addons_admin_key_b64', 'client-certificate-data', 'client-key-data']:
    count = s.count(tok)
    assert count >= 1, f'{tok} missing (expected in guarded fallback)'
    start = 0
    for _ in range(count):
        pos = s.find(tok, start)
        before = s[:pos]
        lg = before.rfind(guard)
        assert lg != -1, f'{tok} occurrence not guarded'
        assert '{% endif %}' not in before[lg:], f'{tok} occurrence outside guard'
        start = pos + 1
print('ok')
PY

echo "-- A5 Corefile 默认不含 endpoint/kubeconfig 指令（走 in-cluster SA）"
ANSIBLE_BIN="${ANSIBLE_BIN:-/home/zhangsan/ansible/bin}"
export PATH="$ANSIBLE_BIN:$PATH"
export PYTHONPATH="/home/zhangsan/ansible${PYTHONPATH:+:$PYTHONPATH}"
TMP="$(mktemp -d /tmp/opencode/t061.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/render.yml" <<Y
- hosts: localhost
  gather_facts: false
  vars:
    cluster_addons_coredns_listen_port: 53
    cluster_addons_coredns_health_port: 8080
    cluster_addons_coredns_ready_port: 9153
    cluster_addons_cluster_domain: cluster.local
    cluster_addons_coredns_cache_ttl: 30
    cluster_addons_coredns_kubernetes_endpoint: ""
    cluster_addons_coredns_tls_cert: ""
    cluster_addons_coredns_tls_key: ""
    cluster_addons_coredns_tls_ca: ""
    cluster_addons_coredns_metrics_port: 9253
    cluster_addons_coredns_upstream: /etc/resolv.conf
    cluster_addons_coredns_cache_seconds: 30
  tasks:
    - ansible.builtin.template:
        src: "$ROOT/roles/cluster-addons/templates/Corefile.j2"
        dest: "$TMP/Corefile.default"
Y
ansible-playbook "$TMP/render.yml" >/tmp/opencode/t061-render-default.log 2>&1 || true
check "默认 Corefile 渲染成功" test -f "$TMP/Corefile.default"
check_not "默认 Corefile 不含 endpoint 指令" "$TMP/Corefile.default" '^[[:space:]]*endpoint '
check_not "默认 Corefile 不含 kubeconfig 指令" "$TMP/Corefile.default" '^[[:space:]]*kubeconfig '
check_not "默认 Corefile 不含 admin" "$TMP/Corefile.default" 'admin'

echo "-- A6 回退开关：显式 endpoint 时渲染 endpoint+kubeconfig（排障模式）"
cat > "$TMP/render-fb.yml" <<Y
- hosts: localhost
  gather_facts: false
  vars:
    cluster_addons_coredns_listen_port: 53
    cluster_addons_coredns_health_port: 8080
    cluster_addons_coredns_ready_port: 9153
    cluster_addons_cluster_domain: cluster.local
    cluster_addons_coredns_cache_ttl: 30
    cluster_addons_coredns_kubernetes_endpoint: "https://10.0.0.100:6443"
    cluster_addons_coredns_tls_cert: ""
    cluster_addons_coredns_tls_key: ""
    cluster_addons_coredns_tls_ca: ""
    cluster_addons_coredns_metrics_port: 9253
    cluster_addons_coredns_upstream: /etc/resolv.conf
    cluster_addons_coredns_cache_seconds: 30
  tasks:
    - ansible.builtin.template:
        src: "$ROOT/roles/cluster-addons/templates/Corefile.j2"
        dest: "$TMP/Corefile.fallback"
Y
ansible-playbook "$TMP/render-fb.yml" >/tmp/opencode/t061-render-fallback.log 2>&1 || true
check "回退 Corefile 渲染成功" test -f "$TMP/Corefile.fallback"
check_grep "回退 Corefile 含 endpoint" "$TMP/Corefile.fallback" '^[[:space:]]*endpoint https://10.0.0.100:6443'
check_grep "回退 Corefile 含 kubeconfig 路径" "$TMP/Corefile.fallback" '^[[:space:]]*kubeconfig /etc/coredns/kubeconfig'

echo "-- A7 RBAC/SA 不回退"
check_grep "coredns ServiceAccount 仍存在" roles/cluster-addons/templates/coredns.yaml.j2 'serviceAccountName: \{\{ cluster_addons_coredns_service_account \}\}'
check_grep "coredns RBAC 绑定 SA" roles/cluster-addons/templates/rbac.yaml.j2 'kind: ServiceAccount'
check_grep "coredns ClusterRole 只读 endpointslices" roles/cluster-addons/templates/rbac.yaml.j2 'endpointslices'

echo "-- A8 docs"
check_grep "usage 提到 in-cluster SA" docs/usage.md 'in-cluster ServiceAccount'
check_grep "usage 提到 endpoint 开关变量" docs/usage.md 'cluster_addons_coredns_kubernetes_endpoint'
check_grep "usage 提到不挂载 admin kubeconfig" docs/usage.md '不挂载 admin kubeconfig'

echo ""
echo "T061 结果: $PASS PASS, $FAIL FAIL"
[ "$FAIL" -eq 0 ]
