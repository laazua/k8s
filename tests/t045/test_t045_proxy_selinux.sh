#!/usr/bin/env bash
# T045 containerd 代理 + SELinux policy 可配置
# 牙齿：去掉 proxy drop-in/policy 接线会变红。
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2

pass_count=0; fail=0
ok()  { printf '  \033[32mPASS\033[0m %s\n' "$1"; pass_count=$((pass_count + 1)); }
bad() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; fail=$((fail + 1)); }
check() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }
check_not() { local d="$1"; shift; if "$@" >/dev/null 2>&1; then bad "$d"; else ok "$d"; fi; }

CD=roles/containerd
BASE=roles/base

echo "== T045 containerd 代理 + SELinux policy =="

echo "-- A1 containerd proxy defaults"
check "containerd defaults 存在 containerd_http_proxy" grep -q '^containerd_http_proxy:' "$CD/defaults/main.yml"
check "containerd defaults 存在 containerd_https_proxy" grep -q '^containerd_https_proxy:' "$CD/defaults/main.yml"
check "containerd defaults 存在 containerd_no_proxy" grep -q '^containerd_no_proxy:' "$CD/defaults/main.yml"
check "no_proxy 含 localhost" grep -q 'localhost' "$CD/defaults/main.yml"
check "no_proxy 含 127.0.0.1" grep -q '127.0.0.1' "$CD/defaults/main.yml"
check "no_proxy 含 Service CIDR 10.96.0.0/12" bash -c "grep -q '10.96.0.0/12' '$CD/defaults/main.yml' || grep -q 'k8s_service_cidr' '$CD/defaults/main.yml'"
check "no_proxy 含 Pod CIDR 10.244.0.0/16" bash -c "grep -q '10.244.0.0/16' '$CD/defaults/main.yml' || grep -q 'k8s_pod_cidr' '$CD/defaults/main.yml'"
check "no_proxy 含 k8s_vip" grep -q 'k8s_vip' "$CD/defaults/main.yml"

check "http_proxy 取值兼容 proxy_env 未定义（防御式）" bash -c "! grep -qE 'proxy_env\.http_proxy|proxy_env\.https_proxy' '$CD/defaults/main.yml'"
check "http_proxy 使用 default({})/get 防御式" bash -c "grep -q 'default({})' '$CD/defaults/main.yml'" 

echo "-- A2 containerd proxy drop-in 落盘"
check "config.yml 含 proxy drop-in 任务" bash -c "grep -q 'http-proxy.conf\|proxy drop-in\|Environment=.*HTTP_PROXY' '$CD/tasks/config.yml'"
check "config.yml 创建 containerd.service.d 目录" bash -c "grep -qE 'containerd\.service\.d|containerd_unit_name.*\.d' '$CD/tasks/config.yml'"
check "config.yml 渲染/写入包含 HTTP_PROXY" grep -q 'HTTP_PROXY' "$CD/tasks/config.yml"
check "config.yml 渲染/写入包含 NO_PROXY" grep -q 'NO_PROXY' "$CD/tasks/config.yml"
check "proxy drop-in 变更通知 restart" bash -c "awk '/渲染 proxy drop-in/{found=1} found && /tags:/{print; exit} found{print}' '$CD/tasks/config.yml' | grep -q 'notify.*containerd:restart'"

echo "-- A3 base SELinux policy 可配置"
check "base defaults 存在 base_selinux_policy" grep -q '^base_selinux_policy:' "$BASE/defaults/main.yml"
check "base system.yml 传 policy 给 selinux 模块" bash -c "awk '/设置 SELinux 状态/,/tags:/{print}' '$BASE/tasks/system.yml' | grep -q 'policy:'"
check "base system.yml policy 引用 base_selinux_policy" bash -c "awk '/设置 SELinux 状态/,/tags:/{print}' '$BASE/tasks/system.yml' | grep -q 'base_selinux_policy'"

echo "-- A4 不破坏既有语义"
check "base 仍保留 base_selinux_state" grep -q '^base_selinux_state:' "$BASE/defaults/main.yml"
check "base selinux 任务仍受 state 非空约束" bash -c "awk '/设置 SELinux 状态/,/tags:/{print}' '$BASE/tasks/system.yml' | grep -q 'base_selinux_state | length > 0'"
check "containerd 仍渲染 config.toml" grep -q 'config.toml' "$CD/tasks/config.yml"
check "containerd 仍渲染 systemd unit" grep -q 'containerd.service' "$CD/tasks/config.yml"

echo "-- A5 group_vars 文档/可配"
check "group_vars/all 含 containerd_http_proxy 或 proxy_url 注释/变量" bash -c "grep -qE 'containerd_http_proxy|containerd_https_proxy|proxy_url' inventory/group_vars/all/main.yml"

echo ""
printf 'T045 结果: %d PASS, %d FAIL\n' "$pass_count" "$fail"
[[ "$fail" -eq 0 ]]
