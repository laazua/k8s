#!/usr/bin/env bash
# =============================================================================
#  T040 文档验收（docs-only，TDD：先红后绿）
#
#  用法: tests/t040/test_t040.sh
#
#  验收：docs/usage.md「SSH CA 免密登录与免密提权」章节给出一条可照做的端到端流程：
#    root 引导（密码仓库外传入）→ keygen 默认路径/权限 → 幂等 → 验证证据 →
#    证书续签命令/检查/过期症状/节奏 → 故障排查（fail fast/轮换）。
#  安全：文档不得含真实私钥块或明文密码。
# =============================================================================
set -uo pipefail

cd "$(dirname "$0")/../.." || exit 2
mkdir -p /tmp/opencode

pass_count=0
fail=0
ok()  { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() { local label="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$label"; else bad "$label"; fi; }
has() { grep -qF -- "$1" docs/usage.md; }
# 「CA 轮换」bullet 区域内（到下一个二级标题）压平成一行的断言辅助
rot_flat() { awk '/- \*\*CA 轮换\*\*/,/^## /' docs/usage.md | tr '\n' ' '; }
rot_has() { rot_flat | grep -qE -- "$1"; }

echo "== T040 ssh-ca 免密登录/提权实操 + 证书续签文档 =="

echo "-- A1 章节与 root 引导（密码仓库外传入）"
check "A1 保留章节标题（README anchor）" grep -qE '^## SSH CA 免密登录与免密提权' docs/usage.md
check "A1 含「从零开始」root 引导小节" grep -qE '^#{3} .*从零开始' docs/usage.md
check "A1 命令使用 -e @ 仓库外凭据文件" has '-e @'
check "A1 开启 ssh_ca_keygen=true" has 'ssh_ca_keygen=true'
check "A1 明确密码不写入被跟踪的 inventory/group_vars/all/main.yml" bash -c \
  "grep -q 'inventory/group_vars/all/main.yml' docs/usage.md && grep -qE '不要写进|不要写入|勿写入' docs/usage.md"
check "A1 提供 --ask-pass 或 vault 提示" bash -c "grep -qE -- '--ask-pass|ansible-vault|vault' docs/usage.md"
check "A1 说明 keygen 默认路径 <repo>/ssh_user_ca" has '<repo>/ssh_user_ca'
check "A1 说明私钥 0600 / 公钥 0644" bash -c "grep -q '0600' docs/usage.md && grep -q '0644' docs/usage.md"
check "A1 说明私钥不上节点/不入库" bash -c "grep -qE '不上节点.*不入库|不入库.*不上节点' docs/usage.md"
check "A1 幂等期望 changed=0" bash -c "grep -q 'changed=0' docs/usage.md"

echo "-- A2 验证证据（4 条可复制命令 + 期望输出）"
check "A2 ssh -v 出现 ED25519-CERT" has 'ED25519-CERT'
check "A2 出现 Server accepts key" has 'Server accepts key'
check "A2 出现 Authenticated ... publickey" has 'using "publickey"'
check "A2 证明节点无 authorized_keys" has 'authorized_keys'
check "A2 sudo -n id 验证提权" has 'sudo -n id'
check "A2 期望 uid=0" has 'uid=0'
check "A2 ansible ping 验证批量连通" has '-m ping'
check "A2 期望 pong" has 'pong'
check "A2 sshd -T 复核 TrustedUserCAKeys" bash -c "grep -q 'sshd -T' docs/usage.md && grep -qi 'trustedusercakeys' docs/usage.md"
check "A2 说明 role 只装信任、不签发证书" bash -c "grep -qE 'role.*(不发证书|不签发证书)|(不发证书|不签发证书).*role' docs/usage.md"
check "A2 文件清单含 sshd_config 的 Include 行" has 'Include /etc/ssh/sshd_config.d/*.conf'

echo "-- A3 证书续签（命令/检查/过期/节奏）"
check "A3 续签命令 ca-key ./ssh_user_ca" has '--ca-key ./ssh_user_ca'
check "A3 续签命令 pubkey ~/.ssh/id_ed25519.pub" has '--pubkey ~/.ssh/id_ed25519.pub'
check "A3 续签命令 principals zhangsan" has '--principals zhangsan'
check "A3 续签命令 identity zhangsan@k8s-cluster" has '--identity zhangsan@k8s-cluster'
check "A3 续签命令 validity +30d" has '--validity +30d'
check "A3 默认输出 ~/.ssh/id_ed25519-cert.pub" has '~/.ssh/id_ed25519-cert.pub'
check "A3 检查方式 ssh-keygen -L -f" has 'ssh-keygen -L -f'
check "A3 过期症状 Permission denied (publickey" has 'Permission denied (publickey'
check "A3 说明过期时不再出现 Server accepts key" bash -c \
  "grep -qE '不再出现.*Server accepts key|Server accepts key.*不再出现' docs/usage.md"
check "A3 续期节奏（2–3 周/到期前）" bash -c "grep -qE '2[–-]3 ?周|到期前' docs/usage.md"
check "A3 validity 取值 +8h/+30d" bash -c "grep -q '+8h' docs/usage.md && grep -q '+30d' docs/usage.md"
check "A3 identity 含日期/批次便于审计" bash -c "grep -qE 'identity.*(日期|批次)' docs/usage.md"
check "A3 覆盖 ssh_ca_keygen_path 时提示同步改 --ca-key" bash -c \
  "grep -qE 'ssh_ca_keygen_path.{0,120}--ca-key|--ca-key.{0,120}ssh_ca_keygen_path' docs/usage.md"

echo "-- A4 故障排查（fail fast / 轮换）"
check "A4 缺 CA 公钥 fail fast" bash -c "grep -qE '缺.{0,4}CA 公钥.*fail fast|fail fast.*缺.{0,4}CA 公钥' docs/usage.md"
check "A4 缺 ssh-keygen fail fast" bash -c "grep -qE 'ssh-keygen.*fail fast|fail fast.*ssh-keygen' docs/usage.md"
check "A4 公钥存在但私钥缺失拒绝半套" has '半套'
check "A4 反向半套（私钥在、公钥缺）如实说明" has '私钥在、公钥缺'
check "A4 轮换须显式 ssh_ca_keygen=false" rot_has 'ssh_ca_keygen=false'
check "A4 轮换说明 keygen=true 强制覆盖 CA 公钥输入" rot_has 'ssh_ca_keygen=true.{0,200}(强制覆盖|覆盖|忽略|失效)'
check "A4 轮换写明多行公钥写法" rot_has '多行'
check "A4 轮换写明每行一把" rot_has '每行一把'
check "A4 轮换写明新旧两把 CA 并存" rot_has '新旧两把'
check "A4 轮换顺序：先验证新证书再移除旧公钥" rot_has '(验证|确认)新证书.{0,60}再.{0,20}(移除|清理)'
check "A4 不再出现无条件表述「过渡期可同时信任新旧 CA」" bash -c \
  "! grep -qF '过渡期可同时信任新旧 CA' docs/usage.md"
check "A4 不再出现「改 ssh_ca_pubkey 后执行」的无条件写法" bash -c \
  "! grep -qE '改 .{0,40}ssh_ca_pubkey.{0,40}后执行' docs/usage.md"

echo "-- A5 安全：文档不含真实私钥块/明文密码"
check "A5 无私钥 PEM 块" bash -c "! grep -qE 'BEGIN (OPENSSH|RSA|EC|DSA) PRIVATE KEY' docs/usage.md"
check "A5 密码用占位符 <密码>" has '<密码>'

echo "-- A6 复跑幂等（同一断言集两次一致）"
if [[ $fail -eq 0 ]]; then
  second_fail=0
  for s in 'ED25519-CERT' '--validity +30d' '半套' '轮换'; do
    grep -qF -- "$s" docs/usage.md || second_fail=$((second_fail + 1))
  done
  if [[ $second_fail -eq 0 ]]; then ok "A6 二次抽取关键串一致"; else bad "A6 二次抽取不一致（$second_fail）"; fi
else
  bad "A6 首轮已失败，无法复跑"
fi

echo
echo "RESULT: PASS=$pass_count FAIL=$fail"
[[ $fail -eq 0 ]] || exit 1
