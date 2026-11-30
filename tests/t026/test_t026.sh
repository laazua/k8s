#!/usr/bin/env bash
# =============================================================================
#  T026 etcd 服务启动有界性（修清理后冷启动卡死）验收测试
#
#  TDD：先红后绿。修改 roles/etcd 前运行，A1/A2/A3 必须 FAIL。
#
#  用法: tests/t026/test_t026.sh [--static-only|-h|--help]
#
#  覆盖（契约 T026 A1–A6）：
#    A1 unit TimeoutStartSec 有限且非 0（模板变量化 + defaults 1–300 整数 + role 无 =0）
#    A2 service.yml 保留 systemd 启动并 include 有界健康闸门（until/retries/delay + quorum）
#    A3 超时诊断：is-active 成员状态 / 变量化 peer 端口可达性 / journalctl -u 定位命令 / fail_msg
#    A4 T023/T024/T025 不回退
#    A5 静态门禁（make lint / skeleton / full_flow static / syntax / varsdoc --check）
#    A6 牙齿：把 unit 改回无限超时 / 删闸门 include / 删诊断 → 对应断言判红（合成输入）
#
#  真机 A7/A8 由契约/handoff 留证（deploy 日志 + 读回），不在此静态脚本内。
#  输出协议：PASS/FAIL 逐条 + RESULT/PASS/FAIL/SKIP 汇总
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

for a in "$@"; do
  case "$a" in
    --static-only) ;;
    -h|--help) sed -n '2,24p' "$0"; exit 0 ;;
    *) echo "未知参数: $a" >&2; exit 2 ;;
  esac
done

pass_count=0
fail=0
skip_count=0
ok()   { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() {
  local label="$1"; shift
  if "$@" >/dev/null 2>&1; then ok "$label"; else bad "$label"; fi
}

UNIT=roles/etcd/templates/etcd.service.j2
DEFAULTS=roles/etcd/defaults/main.yml
SERVICE=roles/etcd/tasks/service.yml
WAIT=roles/etcd/tasks/wait_cluster_ready.yml

# --- A1 断言（参数化，牙齿复用）-----------------------------------------------
# 模板引用变量、defaults 给出有限整数（1..300）、模板内无写死 =0
unit_bounded_ok() {
  local unit="$1" defaults="$2"
  [[ -f "$unit" && -f "$defaults" ]] || return 1
  grep -qE '^TimeoutStartSec=[[:space:]]*\{\{[[:space:]]*etcd_start_timeout_sec[[:space:]]*\}\}[[:space:]]*$' "$unit" || return 1
  grep -qE '^TimeoutStartSec=[[:space:]]*0([^0-9]|$)' "$unit" && return 1
  local val
  val=$(grep -E '^etcd_start_timeout_sec:[[:space:]]*[0-9]+([[:space:]]|$)' "$defaults" | head -1 | awk '{print $2}')
  [[ -n "$val" && "$val" =~ ^[0-9]+$ ]] || return 1
  [[ "$val" -ge 1 && "$val" -le 300 ]] || return 1
  return 0
}

# --- A2 断言（参数化，牙齿复用）-----------------------------------------------
# service.yml 保留 systemd 启动 + include 闸门；闸门有界 until/retries/delay + quorum 判定
service_gate_ok() {
  local service="$1" wait="$2"
  [[ -f "$service" && -f "$wait" ]] || return 1
  grep -q 'ansible.builtin.systemd' "$service" || return 1
  grep -qF 'state: "{{ etcd_service_state }}"' "$service" || return 1
  grep -qE 'include_tasks:.*wait_cluster_ready\.yml' "$service" || return 1
  grep -q 'etcd_manage_service' "$service" || return 1
  grep -qE '^[[:space:]]*until:' "$wait" || return 1
  grep -qE '^[[:space:]]*retries:' "$wait" || return 1
  grep -qE '^[[:space:]]*delay:' "$wait" || return 1
  grep -qF "'endpoint', 'health', '--cluster'" "$wait" || return 1
  grep -qF 'etcd_quorum' "$wait" || return 1
  grep -qE '^[[:space:]]*failed_when:[[:space:]]*false' "$wait" || return 1
  return 0
}

# --- A3 断言（参数化，牙齿复用）-----------------------------------------------
# 本成员状态 / peer 端口可达性（变量化，禁硬编码 2380）/ journalctl 定位命令 / fail_msg
diagnostics_ok() {
  local wait="$1"
  [[ -f "$wait" ]] || return 1
  grep -qF 'systemctl' "$wait" || return 1
  grep -qF 'is-active' "$wait" || return 1
  grep -qF 'peer_port' "$wait" || return 1
  grep -qE '(^|[^0-9])2380([^0-9]|$)' "$wait" && return 1
  grep -qF 'journalctl' "$wait" || return 1
  grep -qF -- '-u' "$wait" || return 1
  grep -qE '^[[:space:]]*fail_msg:' "$wait" || return 1
  return 0
}

echo "== T026 etcd 服务启动有界性（冷启动不挂起）=="

# ---------------------------------------------------------------------------
echo "-- A1 unit TimeoutStartSec 有限且非 0"
# ---------------------------------------------------------------------------
check "A1 roles/etcd unit/defaults/service 资产存在" bash -c "[[ -f '$UNIT' && -f '$DEFAULTS' && -f '$SERVICE' ]]"
if unit_bounded_ok "$UNIT" "$DEFAULTS"; then
  ok "A1 TimeoutStartSec 变量化有限值（defaults 1–300）"
else
  bad "A1 TimeoutStartSec 变量化有限值（defaults 1–300）"
fi
if grep -rqE 'TimeoutStartSec=[[:space:]]*0([^0-9]|$)' roles/etcd/; then
  bad "A1 roles/etcd 内无 TimeoutStartSec=0（无限等待）"
else
  ok "A1 roles/etcd 内无 TimeoutStartSec=0（无限等待）"
fi

# ---------------------------------------------------------------------------
echo "-- A2 服务启动有界 / 有界健康闸门"
# ---------------------------------------------------------------------------
if service_gate_ok "$SERVICE" "$WAIT"; then
  ok "A2 systemd 启动保留 + include 有界 quorum 闸门"
else
  bad "A2 systemd 启动保留 + include 有界 quorum 闸门"
fi

# ---------------------------------------------------------------------------
echo "-- A3 超时可诊断信息"
# ---------------------------------------------------------------------------
if diagnostics_ok "$WAIT"; then
  ok "A3 成员状态 + peer 端口可达性 + journalctl 定位 + fail_msg"
else
  bad "A3 成员状态 + peer 端口可达性 + journalctl 定位 + fail_msg"
fi

# ---------------------------------------------------------------------------
echo "-- A4 T023/T024/T025 不回退"
# ---------------------------------------------------------------------------
check "A4 tests/t023 rc=0" bash -c "bash tests/t023/test_t023.sh >/dev/null 2>&1"
check "A4 tests/t024 rc=0" bash -c "bash tests/t024/test_t024.sh >/dev/null 2>&1"
check "A4 tests/t025 rc=0" bash -c "bash tests/t025/test_t025.sh >/dev/null 2>&1"

# ---------------------------------------------------------------------------
echo "-- A5 静态门禁不回退"
# ---------------------------------------------------------------------------
check "A5 make lint rc=0" bash -c "make lint >/dev/null 2>&1"
check "A5 tests/skeleton/test_skeleton.sh rc=0" bash -c "tests/skeleton/test_skeleton.sh >/dev/null 2>&1"
check "A5 tests/e2e/full_flow.sh --static-only rc=0" bash -c "bash tests/e2e/full_flow.sh --static-only >/dev/null 2>&1"
check "A5 make syntax INVENTORY=inventory/hosts.ini rc=0" bash -c "make syntax INVENTORY=inventory/hosts.ini >/dev/null 2>&1"
check "A5 python3 scripts/gen_vars_doc.py --check rc=0" bash -c "python3 scripts/gen_vars_doc.py --check >/dev/null 2>&1"

# ---------------------------------------------------------------------------
echo "-- A6 牙齿：回滚实现必判红（合成输入喂同一断言逻辑）"
# ---------------------------------------------------------------------------
teeth_dir="$(mktemp -d /tmp/opencode/t026_teeth.XXXXXX)"
trap 'rm -rf "$teeth_dir"' EXIT

# ① unit 改回 TimeoutStartSec=0 → A1 判红
sed -E 's/^TimeoutStartSec=.*/TimeoutStartSec=0/' "$UNIT" >"$teeth_dir/unit_inf.j2"
if unit_bounded_ok "$teeth_dir/unit_inf.j2" "$DEFAULTS"; then
  bad "A6 牙齿：unit 改回无限超时时 A1 判红"
else
  ok "A6 牙齿：unit 改回无限超时时 A1 判红"
fi

# ② 删掉闸门 include → A2 判红
grep -v 'wait_cluster_ready.yml' "$SERVICE" >"$teeth_dir/service_no_gate.yml"
if service_gate_ok "$teeth_dir/service_no_gate.yml" "$WAIT"; then
  bad "A6 牙齿：删掉健康闸门 include 时 A2 判红"
else
  ok "A6 牙齿：删掉健康闸门 include 时 A2 判红"
fi

# ③ 删掉诊断任务 → A3 判红
grep -vE 'systemctl|is-active|peer_port|journalctl|fail_msg' "$WAIT" >"$teeth_dir/wait_no_diag.yml"
if diagnostics_ok "$teeth_dir/wait_no_diag.yml"; then
  bad "A6 牙齿：删掉超时诊断时 A3 判红"
else
  ok "A6 牙齿：删掉超时诊断时 A3 判红"
fi

echo
echo "RESULT=$([[ $fail -eq 0 ]] && echo PASS || echo FAIL)"
echo "PASS=$pass_count"
echo "FAIL=$fail"
echo "SKIP=$skip_count"
[[ $fail -eq 0 ]]
