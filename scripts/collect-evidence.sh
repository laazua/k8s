#!/usr/bin/env bash
set -euo pipefail
OUT_DIR="${1:-./evidence}"
mkdir -p "$OUT_DIR"
echo "收集集群证据到 $OUT_DIR"
kubectl get nodes -o wide > "$OUT_DIR/nodes.txt" 2>&1 || true
kubectl get pods -A -o wide > "$OUT_DIR/pods.txt" 2>&1 || true
echo "完成"
