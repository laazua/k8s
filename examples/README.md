# Helm Chart 示例

本目录提供可复用的 Helm Chart（Helm 包）示例，覆盖**无状态**与**有状态**两种常见部署形态，并说明打包、发布、使用流程。

> Kustomize 示例见：[`examples/kustomize/README.md`](kustomize/README.md)。

## 示例清单

| 示例 | 类型 | 路径 | 说明 |
|------|------|------|------|
| `stateless-web` | 无状态（Stateless） | `examples/stateless-web/` | Deployment + Service，适合 Web/API 等无本地持久状态服务 |
| `stateful-service` | 有状态（Stateful） | `examples/stateful-service/` | StatefulSet + Headless Service + PVC，适合需要稳定标识/持久化数据的服务 |

## 前置条件

- 已安装 `helm` v3+（本仓库验证环境为 Helm v4.x，chart 使用 `apiVersion: v2`）
- 已安装 `kubectl`（安装到集群时需要）
- 有可访问的 Kubernetes 集群（仅渲染/打包时不强制）
- 有状态示例安装到集群时，需要可用的 StorageClass（`storageClass` 留空则使用集群默认）

检查命令：

```bash
helm version
kubectl version --client
```

> 安全提示：仓库/Registry 凭据、kubeconfig、token、私钥等敏感信息由本地环境提供，禁止写入仓库。

## 目录结构

```text
examples/
├── README.md
├── stateless-web/
│   ├── Chart.yaml
│   ├── values.yaml
│   ├── .helmignore
│   └── templates/
└── stateful-service/
    ├── Chart.yaml
    ├── values.yaml
    ├── .helmignore
    └── templates/
```

## 1. 本地校验（打包前）

```bash
cd /opt/codes/k8s

# 语法/规范检查
helm lint examples/stateless-web
helm lint examples/stateful-service

# 渲染模板（不安装到集群）
helm template stateless-web examples/stateless-web
helm template stateful-service examples/stateful-service
```

## 2. 打包 Helm Chart

```bash
mkdir -p /tmp/helm-out
helm package examples/stateless-web -d /tmp/helm-out
helm package examples/stateful-service -d /tmp/helm-out
ls -lh /tmp/helm-out
```

产物命名规则：`<chart-name>-<version>.tgz`（例如 `stateless-web-0.1.0.tgz`），其中 `name/version` 来自各 chart 的 `Chart.yaml`。

可选校验：

```bash
helm show chart /tmp/helm-out/stateless-web-0.1.0.tgz
# 如需摘要可使用 sha256sum
sha256sum /tmp/helm-out/stateless-web-0.1.0.tgz
```

## 3. 发布 Helm Chart

### 3.1 OCI 镜像仓库（主示例）

适用于支持 OCI Artifact 的镜像仓库（如 Harbor、GHCR、ACR 等）。

```bash
# 登录（凭据通过交互/环境提供，不要写入仓库）
helm registry login <oci-registry>

# 推送
helm push /tmp/helm-out/stateless-web-0.1.0.tgz oci://<oci-registry>/<namespace>/charts

# 可选：拉取验证
helm pull oci://<oci-registry>/<namespace>/charts/stateless-web --version 0.1.0 -d /tmp/helm-out
```

### 3.2 HTTP Chart 仓库（备选）

适用于传统 Helm Repository（Nginx/对象存储/ChartMuseum 等静态托管）。

```bash
# 在已有仓库目录中生成/更新索引
helm repo index /path/to/chart-repo --url https://<your-chart-repo-host>/charts

# 使用仓库
helm repo add myrepo https://<your-chart-repo-host>/charts
helm repo update
helm search repo myrepo/
```

### 版本与冲突处理

- 每次变更 chart 后递增 `Chart.yaml` 的 `version`（SemVer）。
- `appVersion` 表示应用版本，可与 chart version 分开管理。
- 发布前先 `helm lint` + `helm template`；同版本已存在时不要覆盖，改为发布新版本。

## 4. 使用 Helm Chart

### 4.1 安装（本地目录）

```bash
kubectl create namespace examples --dry-run=client -o yaml | kubectl apply -f -

# 无状态示例
helm upgrade --install stateless-web examples/stateless-web -n examples

# 有状态示例（需要可用 StorageClass）
helm upgrade --install stateful-service examples/stateful-service -n examples
```

### 4.2 查看状态

```bash
helm list -n examples
helm status stateless-web -n examples
kubectl get pods,svc -n examples
kubectl get pods,svc,pvc -n examples
```

### 4.3 自定义配置（values）

```bash
# 通过 --set
helm upgrade --install stateless-web examples/stateless-web -n examples --set replicaCount=3

# 通过自定义 values 文件（推荐，文件不要提交敏感信息）
helm upgrade --install stateful-service examples/stateful-service -n examples -f my-values.yaml
```

### 4.4 升级与回滚

```bash
helm upgrade stateless-web examples/stateless-web -n examples --set image.tag=1.27-alpine
helm history stateless-web -n examples
helm rollback stateless-web 1 -n examples
```

### 4.5 卸载

```bash
helm uninstall stateless-web -n examples
helm uninstall stateful-service -n examples
```

> 注意：StatefulSet 的 PVC 默认不会随 `helm uninstall` 自动删除（取决于集群/回收策略）；如需清理请单独确认后删除 PVC。

## 5. 无状态 vs 有状态关键差异

| 维度 | 无状态（`stateless-web`） | 有状态（`stateful-service`） |
|------|--------------------------|------------------------------|
| 工作负载 | Deployment | StatefulSet |
| 网络标识 | 普通 Service | Headless Service（`clusterIP: None`） |
| 存储 | 无持久化卷 | `volumeClaimTemplates` + PVC |
| 扩缩容语义 | Pod 可随意替换 | Pod 标识/存储更稳定 |
| 前置条件 | 无特殊存储要求 | 需要可用 StorageClass（或先 template 渲染） |

## 6. 仅渲染/不安装（参考模板）

```bash
helm template stateless-web examples/stateless-web > /tmp/stateless.yaml
helm template stateful-service examples/stateful-service > /tmp/stateful.yaml
```

## 7. 常见问题

- **`helm`/`kubectl` 未安装**：先执行 `helm version`/`kubectl version --client` 检查；按官方安装文档安装对应平台版本。
- **PVC Pending**：检查 StorageClass 与存储配额；可先用 `helm template` 验证模板。
- **镜像拉取失败**：调整 `values.yaml` 中 `image.repository`/`image.tag` 或镜像代理配置。
- **发布鉴权失败**：确认 `helm registry login`/仓库凭据正确；凭据不要写入 values 或仓库文件。
