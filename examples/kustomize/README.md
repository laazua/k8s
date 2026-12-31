# Kustomize 示例

本目录提供可复用的 Kustomize（声明式配置定制）示例，覆盖**无状态**与**有状态**两种常见部署形态，并说明渲染、打包、发布、使用流程。

## 示例清单

| 示例 | 类型 | 路径 | 说明 |
|------|------|------|------|
| `stateless-web` | 无状态（Stateless） | `examples/kustomize/stateless-web/` | Deployment + Service，overlay 演示 namespace/namePrefix/replicas/image 定制 |
| `stateful-service` | 有状态（Stateful） | `examples/kustomize/stateful-service/` | StatefulSet + Headless Service + PVC（volumeClaimTemplates），overlay 演示 namespace/namePrefix/image 定制 |

## 前置条件

- 已安装 `kubectl`（建议支持 `kubectl kustomize` / `kubectl apply -k`）
- 可选：`kustomize` CLI、`oras`（OCI 发布）、`tar`（打包）
- 安装到集群时需要可访问的 Kubernetes 集群
- 有状态示例实际部署需要可用 StorageClass（留空使用集群默认）

检查命令：

```bash
kubectl version --client
kubectl kustomize --help | head -1
```

> 安全提示：仓库/Registry 凭据、kubeconfig、token、私钥等敏感信息由本地环境提供，禁止写入仓库。

## 目录结构

```text
examples/kustomize/
├── README.md
├── stateless-web/
│   ├── base/
│   │   ├── deployment.yaml
│   │   ├── service.yaml
│   │   └── kustomization.yaml
│   └── overlays/
│       └── dev/
│           └── kustomization.yaml
└── stateful-service/
    ├── base/
    │   ├── service.yaml
    │   ├── statefulset.yaml
    │   └── kustomization.yaml
    └── overlays/
        └── dev/
            └── kustomization.yaml
```

## 1. 渲染校验（不需要集群）

```bash
cd /opt/codes/k8s
kubectl kustomize examples/kustomize/stateless-web/overlays/dev
kubectl kustomize examples/kustomize/stateful-service/overlays/dev
```

也可输出到文件：

```bash
kubectl kustomize examples/kustomize/stateless-web/overlays/dev > /tmp/kustomize-stateless.yaml
kubectl kustomize examples/kustomize/stateful-service/overlays/dev > /tmp/kustomize-stateful.yaml
```

## 2. 打包

Kustomize 无固定打包格式，推荐使用 `tar.gz` 归档分发：

```bash
mkdir -p /tmp/kustomize-out
tar -czf /tmp/kustomize-out/stateless-web-kustomize.tar.gz -C examples/kustomize stateless-web
tar -czf /tmp/kustomize-out/stateful-service-kustomize.tar.gz -C examples/kustomize stateful-service
ls -lh /tmp/kustomize-out
```

校验产物：

```bash
tar -tzf /tmp/kustomize-out/stateless-web-kustomize.tar.gz | head
sha256sum /tmp/kustomize-out/*.tar.gz
```

## 3. 发布

### 3.1 OCI 制品仓库（主示例，使用 oras）

```bash
# 登录（凭据通过交互/环境提供，不要写入仓库）
oras login <oci-registry>

# 推送
oras push <oci-registry>/<namespace>/stateless-web-kustomize:0.1.0 \
  /tmp/kustomize-out/stateless-web-kustomize.tar.gz:application/gzip

# 拉取验证
oras pull <oci-registry>/<namespace>/stateless-web-kustomize:0.1.0 -o /tmp/kustomize-pull
```

### 3.2 Git/HTTP 静态分发（备选）

- **Git**：将 `examples/kustomize/<name>/` 放入 Git 仓库，使用者通过 `git clone` 或 `kustomize build` 远程引用获取。
- **HTTP**：将 `tar.gz` 上传到对象存储/静态文件服务，提供下载地址与 sha256 校验值。

发布前建议：先执行渲染校验，确认产物与版本/文件名一致。

## 4. 使用

### 4.1 应用（overlay）

```bash
kubectl apply -k examples/kustomize/stateless-web/overlays/dev
kubectl apply -k examples/kustomize/stateful-service/overlays/dev
```

### 4.2 查看状态

```bash
kubectl get pods,svc -n demo-stateless
kubectl get pods,svc,pvc -n demo-stateful
kubectl diff -k examples/kustomize/stateless-web/overlays/dev
```

### 4.3 调整 overlay 配置

常见定制在 `overlays/dev/kustomization.yaml`：
- `namespace`：部署命名空间
- `namePrefix`：资源名前缀
- `images`：覆盖镜像 tag
- `replicas`：调整副本数
- `patches`：按需增补字段（如 StorageClass、资源限制）

修改后重新执行 `kubectl apply -k ...` 即可。

### 4.4 清理

```bash
kubectl delete -k examples/kustomize/stateless-web/overlays/dev
kubectl delete -k examples/kustomize/stateful-service/overlays/dev
```

> 注意：StatefulSet 的 PVC 可能不会随删除自动回收（取决于策略）；清理前请确认数据。

## 5. 无状态 vs 有状态关键差异

| 维度 | 无状态（`stateless-web`） | 有状态（`stateful-service`） |
|------|--------------------------|------------------------------|
| 工作负载 | Deployment | StatefulSet |
| 网络标识 | 普通 Service | Headless Service（`clusterIP: None`） |
| 存储 | 无持久化卷 | `volumeClaimTemplates` + PVC |
| 扩缩容语义 | Pod 可随意替换 | Pod 标识/存储更稳定 |
| 前置条件 | 无特殊存储要求 | 需要可用 StorageClass（或先渲染查看） |

## 6. 常见问题

- **`kubectl kustomize` 不可用**：升级 kubectl，或安装 `kustomize` CLI 后使用 `kustomize build ...`。
- **PVC Pending**：检查 StorageClass 与存储配额；先用渲染命令确认清单。
- **镜像拉取失败**：在 overlay 中调整 `images` 或镜像仓库。
- **发布鉴权失败**：确认 `oras login`/仓库凭据；凭据不要写入仓库文件。
