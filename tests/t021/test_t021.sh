#!/bin/bash
# T021: 开源协议 MIT（A1/A2）—— LICENSE 存在且含 MIT 文本、README 含 MIT 声明
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
fail=0
[[ -f "$REPO/LICENSE" ]] || { echo "FAIL 开源协议 LICENSE 不存在"; fail=1; }
grep -qi 'MIT License' "$REPO/LICENSE" 2>/dev/null || { echo "FAIL LICENSE 未含 MIT License"; fail=1; }
grep -qi 'Permission is hereby granted' "$REPO/LICENSE" 2>/dev/null || { echo "FAIL LICENSE 未含 MIT 授权文本"; fail=1; }
grep -qi 'MIT License' "$REPO/README.md" 2>/dev/null || { echo "FAIL README 未声明 MIT License"; fail=1; }
if [[ "$fail" -eq 0 ]]; then
  echo "PASS 开源协议 MIT（LICENSE + README）"
  exit 0
fi
echo "FAIL 开源协议 MIT 断言未通过"
exit 1
