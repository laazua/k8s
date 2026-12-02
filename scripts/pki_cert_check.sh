#!/usr/bin/env bash
# =============================================================================
#  K8s PKI 证书到期检查（T033）
#
#  用法:
#    scripts/pki_cert_check.sh [--dir <pki目录>] [--warn-days <N>]
#
#  行为:
#    - 递归扫描目录下 *.crt，输出 OK / WARN / EXPIRED / INVALID 与剩余天数；
#    - WARN = 剩余有效期进入 --warn-days 窗口（默认 30 天，对应 pki_renew_before_seconds）；
#    - 存在 WARN/EXPIRED/INVALID 时退出 1；目录缺失/无证书/参数错误退出 2。
#    - 只读检查，不修改任何文件。
# =============================================================================
set -euo pipefail

DIR="${K8S_PKI_DIR:-/etc/kubernetes/pki}"
WARN_DAYS=30

usage() {
  cat >&2 <<'USAGE'
用法: scripts/pki_cert_check.sh [--dir <pki目录>] [--warn-days <N>]

  --dir <path>       PKI 目录（默认 /etc/kubernetes/pki，或 $K8S_PKI_DIR）
  --warn-days <N>    剩余天数预警窗口（默认 30，对应 pki_renew_before_seconds=2592000）
  -h, --help         显示帮助

退出码: 0=全部在窗口外；1=存在 WARN/EXPIRED/INVALID；2=参数/目录/证书缺失。
USAGE
}

die() { echo "[pki_cert_check] ERROR: $*" >&2; exit 2; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)        DIR="${2:-}"; shift 2 ;;
    --warn-days)  WARN_DAYS="${2:-}"; shift 2 ;;
    -h|--help)    usage; exit 0 ;;
    *)            die "未知参数: $1" ;;
  esac
done

[[ -n "$DIR" ]] || die "--dir 不能为空"
[[ "$WARN_DAYS" =~ ^[0-9]+$ ]] || die "--warn-days 必须为非负整数: $WARN_DAYS"
command -v openssl >/dev/null 2>&1 || die "未找到 openssl；请先安装（base:deps 已覆盖）"
[[ -d "$DIR" ]] || die "证书目录不存在: $DIR（可用 --dir 指定；默认 /etc/kubernetes/pki）"

warn_seconds=$((WARN_DAYS * 86400))
count=0
bad=0
now=$(date +%s)

while IFS= read -r -d '' cert; do
  count=$((count + 1))
  if ! openssl x509 -in "$cert" -noout >/dev/null 2>&1; then
    printf '%-8s %5s  %s\n' "INVALID" "?" "$cert"
    bad=1
    continue
  fi

  enddate=$(openssl x509 -in "$cert" -noout -enddate | cut -d= -f2)
  end_epoch=$(date -d "$enddate" +%s 2>/dev/null || true)
  if [[ -n "$end_epoch" ]]; then
    days=$(( (end_epoch - now) / 86400 ))
  else
    days="?"
  fi

  if ! openssl x509 -in "$cert" -noout -checkend 0 >/dev/null; then
    printf '%-8s %5s  %s\n' "EXPIRED" "$days" "$cert"
    bad=1
  elif ! openssl x509 -in "$cert" -noout -checkend "$warn_seconds" >/dev/null; then
    printf '%-8s %5s  %s\n' "WARN" "$days" "$cert"
    bad=1
  else
    printf '%-8s %5s  %s\n' "OK" "$days" "$cert"
  fi
done < <(find "$DIR" -type f -name '*.crt' -print0 | sort -z)

[[ $count -gt 0 ]] || die "在 $DIR 下未找到 *.crt 证书"

if [[ $bad -ne 0 ]]; then
  echo "[pki_cert_check] 存在临期/过期/无效证书；续签流程见 docs/usage.md" >&2
  exit 1
fi

echo "[pki_cert_check] 全部证书在 ${WARN_DAYS} 天预警窗口外（共 ${count} 张）"
