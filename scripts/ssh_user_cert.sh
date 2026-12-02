#!/usr/bin/env bash
# =============================================================================
#  SSH 用户证书签发/续签（受控入口）
#
#  用法:
#    scripts/ssh_user_cert.sh \
#      --ca-key <CA私钥外部路径> --pubkey <用户公钥> \
#      --principals <p1,p2> --identity <id> \
#      [--validity +8h] [--out <user-cert.pub>]
#
#  说明:
#    - CA 私钥仅从外部路径读取，不复制进仓库、不写入 git。
#    - 默认有效期 +8h，可通过 --validity 覆盖。
#    - 续签=用同一参数重新签发，覆盖旧证书；节点 TrustedUserCAKeys 不变。
# =============================================================================
set -euo pipefail

usage() {
  cat >&2 <<'USAGE'
用法: scripts/ssh_user_cert.sh --ca-key <path> --pubkey <path> --principals <p1,p2> --identity <id> [--validity +8h] [--out <cert.pub>]

必填:
  --ca-key       SSH User CA 私钥外部路径（不入库）
  --pubkey       用户公钥路径（.pub）
  --principals   证书 principals，逗号分隔
  --identity     证书 identity（-I），建议含用户/时间戳

可选:
  --validity     证书有效期（ssh-keygen -V 格式），默认 +8h
  --out          输出证书路径，默认 <pubkey>-cert.pub
  -h, --help     显示帮助
USAGE
}

die() { echo "[ssh_user_cert] ERROR: $*" >&2; exit 1; }

CA_KEY=""
PUBKEY=""
PRINCIPALS=""
IDENTITY=""
VALIDITY="+8h"
OUT=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --ca-key)      CA_KEY="${2:-}"; shift 2 ;;
    --pubkey)      PUBKEY="${2:-}"; shift 2 ;;
    --principals)  PRINCIPALS="${2:-}"; shift 2 ;;
    --identity)    IDENTITY="${2:-}"; shift 2 ;;
    --validity)    VALIDITY="${2:-}"; shift 2 ;;
    --out)         OUT="${2:-}"; shift 2 ;;
    -h|--help)     usage; exit 0 ;;
    *)             die "未知参数: $1" ;;
  esac
done

# 依赖检查
command -v ssh-keygen >/dev/null 2>&1 || die "未找到 ssh-keygen；请安装 openssh-client/openssh"

# 必填校验
[[ -n "$CA_KEY" ]]     || die "缺少必填参数 --ca-key（CA 私钥外部路径，不入库）"
[[ -n "$PUBKEY" ]]     || die "缺少必填参数 --pubkey（用户公钥路径）"
[[ -n "$PRINCIPALS" ]] || die "缺少必填参数 --principals（逗号分隔）"
[[ -n "$IDENTITY" ]]   || die "缺少必填参数 --identity（证书标识）"
[[ -n "$VALIDITY" ]]   || die "--validity 不能为空（默认 +8h）"

# 文件存在性检查
[[ -f "$CA_KEY" ]] || die "CA 私钥文件不存在: $CA_KEY（请提供外部 CA 私钥路径；CA 私钥不得入库）"
[[ -r "$CA_KEY" ]] || die "CA 私钥文件不可读: $CA_KEY"
[[ -f "$PUBKEY" ]] || die "用户公钥文件不存在: $PUBKEY"
[[ -r "$PUBKEY" ]] || die "用户公钥文件不可读: $PUBKEY"

# 默认输出路径：ssh-keygen 默认写 <pubkey-without-.pub>-cert.pub
DEFAULT_CERT="${PUBKEY%.pub}-cert.pub"
CERT_PATH="${OUT:-$DEFAULT_CERT}"

# 若输出目录不存在则创建
mkdir -p "$(dirname "$CERT_PATH")"

# 签发（续签时覆盖旧证书）
TMP_CERT="$DEFAULT_CERT"
ssh-keygen -s "$CA_KEY" -I "$IDENTITY" -n "$PRINCIPALS" -V "$VALIDITY" "$PUBKEY" >/dev/null

# ssh-keygen 写入默认位置；如指定 --out 且不同则移动
if [[ "$TMP_CERT" != "$CERT_PATH" ]]; then
  mv -f "$TMP_CERT" "$CERT_PATH"
fi

# 权限 0600
chmod 600 "$CERT_PATH"

# 输出可判定信息
echo "[ssh_user_cert] OK"
echo "  cert:       $CERT_PATH"
echo "  identity:   $IDENTITY"
echo "  principals: $PRINCIPALS"
echo "  validity:   $VALIDITY"
echo "  ca_key:     $CA_KEY (external, not copied)"
echo
ssh-keygen -L -f "$CERT_PATH"
