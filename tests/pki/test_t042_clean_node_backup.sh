#!/usr/bin/env bash
# =============================================================================
# T042 PKI clean-node 备份守卫（bugfix，fresh deploy blocker）
#   断言：cluster_backup.yml 在源目录不存在时跳过该项备份与对应断言（不制造假备份）；
#         源目录存在时仍备份并断言非空；不吞真实备份错误。
#   牙齿：去掉源目录存在守卫后本测试变红；保留守卫变绿。
# 用法: tests/pki/test_t042_clean_node_backup.sh
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2

pass_count=0
fail=0
ok()  { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }
check_not() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then bad "$d"; else ok "$d"; fi; }

ROLE=roles/pki
TARGET="$ROLE/tasks/cluster_backup.yml"

echo "== T042 pki cluster_backup：源目录不存在时跳过备份/不断言失败 =="

echo "-- A1 资产存在"
check "存在 $TARGET" test -f "$TARGET"

echo "-- A2 PKI 源目录存在性探测（干净节点无 /etc/kubernetes/pki）"
# 探测 pki_dir 源目录（不是备份产物）
check "存在 pki_dir 源目录 stat 探测" \
  bash -c "awk '/pki:cluster:.*pki_target_host.*探测 PKI 源目录|探测 pki_dir 源目录/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -qE \"path:.*pki_dir\\\"|path:.*\\{\\{ pki_dir \\}\\}\""
check "pki_dir 源目录探测 register 变量" \
  bash -c "grep -qE 'register:[[:space:]]*pki_pki_backup_source_stat' '$TARGET'"
check "pki_dir 源目录探测 delegate_to target + check_mode safe" \
  bash -c "awk '/register:[[:space:]]*pki_pki_backup_source_stat/{found=1} found && /tags:.*pki:cluster/{print; exit} found{print}' '$TARGET' | grep -q 'delegate_to:.*pki_target_host'"

echo "-- A3 PKI 备份/校验/断言在源目录不存在时跳过"
check "PKI 备份任务受源目录存在守卫" \
  bash -c "awk '/备份 PKI 目录/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_pki_backup_source_stat.stat.exists'"
check "PKI 备份校验受源目录存在守卫" \
  bash -c "awk '/校验 PKI 备份非空/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_pki_backup_source_stat.stat.exists'"
check "PKI 断言受源目录存在守卫（不制造假备份断言失败）" \
  bash -c "awk '/断言 PKI 备份可用/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_pki_backup_source_stat.stat.exists'"

echo "-- A4 etcd 源目录存在性探测（master，干净节点无数据目录）"
check "存在 etcd 数据目录源目录 stat 探测" \
  bash -c "awk '/探测 etcd 数据目录源目录|探测 pki_cluster_etcd_data_dir 源目录/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -qE \"path:.*pki_cluster_etcd_data_dir\""
check "etcd 源目录探测 register 变量" \
  bash -c "grep -qE 'register:[[:space:]]*pki_etcd_backup_source_stat' '$TARGET'"

echo "-- A5 etcd 备份/校验/断言在源目录不存在时跳过"
check "etcd 备份任务受源目录存在守卫" \
  bash -c "awk '/备份 etcd 数据目录（master）/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_etcd_backup_source_stat.stat.exists'"
check "etcd 备份校验受源目录存在守卫" \
  bash -c "awk '/校验 etcd 备份非空/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_etcd_backup_source_stat.stat.exists'"
check "etcd 断言受源目录存在守卫" \
  bash -c "awk '/断言 etcd 备份可用/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_etcd_backup_source_stat.stat.exists'"

echo "-- A6 源目录存在时行为不变（仍备份并断言非空）"
check "PKI 备份 tar 任务仍存在" \
  grep -q 'tar -czf {{ pki_dir }}.bak-pre-pki-sync-' "$TARGET"
check "etcd 备份 tar 任务仍存在" \
  grep -q 'tar -czf {{ pki_cluster_etcd_data_dir }}.bak-pre-pki-sync-' "$TARGET"
check "PKI 断言仍校验 exists" \
  bash -c "awk '/断言 PKI 备份可用/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_pki_backup_stat.stat.exists'"
check "PKI 断言仍校验 size > 0" \
  bash -c "awk '/断言 PKI 备份可用/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'stat.size | int > 0'"
check "etcd 断言仍校验 exists+size>0" \
  bash -c "awk '/断言 etcd 备份可用/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_etcd_backup_stat.stat.exists' && awk '/断言 etcd 备份可用/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'stat.size | int > 0'"

echo "-- A7 不吞真实备份错误（源存在但备份坏→断言仍触发）"
# 断言任务本身仍存在且有 fail_msg；守卫是“存在才检查”，不是“存在且成功才检查”。
check "PKI 断言仍有 fail_msg" \
  bash -c "awk '/断言 PKI 备份可用/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'fail_msg:'"
check "etcd 断言仍有 fail_msg" \
  bash -c "awk '/断言 etcd 备份可用/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'fail_msg:'"
# 守卫不得把 tar rc/backup success 作为跳过条件（那会吞错）；只允许基于 source exists
check_not "PKI 守卫不依赖 tar rc（吞真实错误风险）" \
  bash -c "awk '/断言 PKI 备份可用/,/tags:.*pki:cluster/{print}' '$TARGET' | grep -q 'pki_pki_backup_result'"

echo "-- A8 探测只读"
check "pki_dir 源探测 changed_when: false" \
  bash -c "awk '/register:[[:space:]]*pki_pki_backup_source_stat/{found=1} found && /tags:.*pki:cluster/{print; exit} found{print}' '$TARGET' | grep -q 'changed_when: false'"

echo ""
printf 'T042 结果: %d PASS, %d FAIL\n' "$pass_count" "$fail"
[[ "$fail" -eq 0 ]]
