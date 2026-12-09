# =============================================================================
#  Kubernetes 二进制部署 · 开发入口
#  用法: make help
# =============================================================================
SHELL := /bin/bash

# --- Ansible 探测：优先 $ANSIBLE_PLAYBOOK，其次 PATH，最后 $HOME/ansible 本地安装 ---
ANSIBLE_PLAYBOOK ?= $(shell command -v ansible-playbook 2>/dev/null || echo "$$HOME/ansible/bin/ansible-playbook")
ANSIBLE_HOME     := $(patsubst %/bin/ansible-playbook,%,$(ANSIBLE_PLAYBOOK))
ifneq ($(wildcard $(ANSIBLE_PLAYBOOK)),)
export PYTHONPATH := $(ANSIBLE_HOME)$(if $(PYTHONPATH),:$(PYTHONPATH),)
endif

INVENTORY ?= inventory/hosts.ini
SITE      ?= playbooks/site.yml
PKI_DIR   ?= /etc/kubernetes/pki
PKI_WARN_DAYS ?= 30
PLAYBOOKS ?= $(wildcard playbooks/*.yml)
YAMLLINT  ?= yamllint
.DEFAULT_GOAL := help
.PHONY: help syntax yamllint smoke deploy lint test test-download test-pki test-etcd test-ha test-control-plane test-node test-kube-proxy test-cilium test-cluster-addons test-taints test-add-node test-upgrade test-e2e test-e2e-full test-t020 test-t022 test-t023 pki-check pki-renew smoke-e2e clean ssh-ca ssh-cert-renew add-node reset etcd-backup etcd-restore upgrade rollback

help: ## 显示可用目标
	@echo "可用目标:"
	@grep -hE '^[a-zA-Z0-9_-]+:.*?## ' $(MAKEFILE_LIST) | \
		awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2}'

syntax: ## 校验全部 playbook 语法 (ansible-playbook --syntax-check)
	@set -e; for p in $(PLAYBOOKS); do \
		echo "  syntax-check $$p"; \
		$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) --syntax-check $$p >/dev/null; \
	done
	@echo "  all playbooks OK"

yamllint: ## YAML 风格检查
	$(YAMLLINT) -c .yamllint .

smoke: ## 真实执行冒烟（localhost，验证配置可加载且可运行）
	$(ANSIBLE_PLAYBOOK) -i localhost, -c local $(SITE)

ssh-ca: ## 部署前置：SSH CA 信任 + 普通用户 sudo（CA 私钥不入库/不上节点）
	@echo "[提醒] ssh-ca 是部署前置（先于 deploy）；仅分发 CA 公钥，CA 私钥不入库/不上节点。"
	@echo "[提醒] 首次引导 BOOTSTRAP=root（密码不入库，--ask-pass 交互输入）：make ssh-ca INVENTORY=inventory/hosts.ini BOOTSTRAP=root [LIMIT=k8s-node-02]"
	@echo "[提醒] 也可手动透传：EXTRA='-e ansible_user=root --ask-pass'；密码仅通过 --ask-pass/-K 交互传入，不写入 Makefile/仓库。"
	@$(if $(SSH_CA_KEYGEN),,$(if $(SSH_CA_PUBKEY_FILE),,$(if $(wildcard $(CURDIR)/ssh_user_ca.pub),,$(if $(wildcard $(CURDIR)/ssh_user_ca),,echo "[提醒] 未检测到本地 ssh_user_ca.pub；可传 SSH_CA_PUBKEY_FILE=/path/to/ca.pub 或 SSH_CA_KEYGEN=true（首次生成）"))))
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) $(if $(LIMIT),-l $(LIMIT),) playbooks/ssh-ca.yml \
		$(if $(SSH_CA_KEYGEN),-e ssh_ca_keygen=true,) \
		$(if $(SSH_CA_PUBKEY_FILE),-e ssh_ca_pubkey_file=$(SSH_CA_PUBKEY_FILE),$(if $(SSH_CA_KEYGEN),,$(if $(wildcard $(CURDIR)/ssh_user_ca.pub),-e ssh_ca_pubkey_file=$(CURDIR)/ssh_user_ca.pub,))) \
		$(if $(BOOTSTRAP),-e ansible_user=$(BOOTSTRAP) --ask-pass,) \
		$(EXTRA)

ssh-cert-renew: ## 续签 SSH 用户证书（封装 scripts/ssh_user_cert.sh）
	@test -n "$(CA_KEY)" && test -n "$(PUBKEY)" && test -n "$(PRINCIPALS)" || (echo "用法: make ssh-cert-renew CA_KEY=./ssh_user_ca PUBKEY=~/.ssh/id_ed25519.pub PRINCIPALS=zhangsan IDENTITY=zhangsan@k8s-cluster VALIDITY=+30d"; echo "[提醒] CA 私钥不入库；证书私钥权限应为 0600；过期会导致 Permission denied (publickey)"; exit 2)
	bash scripts/ssh_user_cert.sh --ca-key "$(CA_KEY)" --pubkey "$(PUBKEY)" --principals "$(PRINCIPALS)" --identity "$(or $(IDENTITY),$(PRINCIPALS)@k8s-cluster)" --validity "$(or $(VALIDITY),+30d)"

reset: ## 破坏性清理 K8s 组件（需 RESET_CONFIRM=yes；保留 SSH/sudo/CA）
	@test "$(RESET_CONFIRM)" = "yes" || (echo "拒绝：请显式传入 RESET_CONFIRM=yes（可选 RESET_SCOPE=k8s_cluster）"; exit 2)
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) playbooks/reset.yml -e reset_confirm=yes -e reset_scope=$(or $(RESET_SCOPE),k8s_cluster)

deploy: ## 一条命令部署整个集群（控制面 + 工作节点）
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) playbooks/site.yml

add-node: ## 新增 worker 节点（需 NODE=<name>；仅作用于该节点）
	@echo "[提醒] 注册新 worker 节点前：新节点已加入 inventory [k8s_node]，SSH 免密+sudo 可用，网络/时间同步正常。"
	@echo "[提醒] 长期外部主机 kubectl 访问 VIP 的手工前置（ip route replace <k8s_vip>/32 dev <k8s_vip_interface> + admin.conf 拷贝）不是注册新 worker 节点前提；add-node 会自动处理节点侧 admin.conf 分发与 VIP 路由救急（仅本节点）。"
	@echo "[提醒] 外部主机路由/admin.conf 属“外部主机通过 VIP 使用 kubectl”场景，仓库不自动处理外部主机。"
	@test -n "$(NODE)" || (echo "用法: make add-node INVENTORY=inventory/hosts.ini NODE=k8s-node-02 [EXTRA='-e k8s_vip_interface=ens192']"; exit 2)
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) playbooks/add-node.yml -l $(NODE) $(EXTRA)

etcd-backup: ## 独立 etcd 快照备份 + snapshot status（ETCD_BACKUP_OUTPUT=...；已存在需 ETCD_BACKUP_OVERWRITE=yes；EXTRA=...）
	@echo "[提醒] 快照含集群敏感数据：父目录 0700 / 文件 0600；不覆盖已有；不入库。"
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) playbooks/etcd-backup.yml \
		$(if $(ETCD_BACKUP_OUTPUT),-e etcd_backup_output_path=$(ETCD_BACKUP_OUTPUT),) \
		$(if $(ETCD_BACKUP_OVERWRITE),-e etcd_backup_overwrite=$(ETCD_BACKUP_OVERWRITE),) \
		$(EXTRA)

etcd-restore: ## 破坏性 etcd 恢复（RESTORE_CONFIRM=yes + ETCD_RESTORE_SNAPSHOT=... + ETCD_RESTORE_MODE=single-member|multi-member + ETCD_RESTORE_MAINTENANCE_WINDOW=yes [+multi 完整参数] + EXTRA）
	@echo "[警告] **破坏性**：停 kube-apiserver/kube-controller-manager/kube-scheduler + etcd；恢复到快照时刻，快照之后的写入会丢失；旧数据目录改名 .pre-restore-* 保留（不删除）。"
	@echo "[提醒] 维护窗口；先 etcd-backup；单成员/多成员约束见 docs/usage.md；多成员必须全员停 + 全员 restore 同一快照 + 全员启动。"
	@test "$(RESTORE_CONFIRM)" = "yes" || (echo "拒绝：必须显式传入 RESTORE_CONFIRM=yes（破坏性 etcd 恢复）"; exit 2)
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) playbooks/etcd-restore.yml \
		-e etcd_restore_confirm=yes \
		-e etcd_restore_maintenance_window=$(or $(ETCD_RESTORE_MAINTENANCE_WINDOW),no) \
		$(if $(ETCD_RESTORE_SNAPSHOT),-e etcd_restore_snapshot=$(ETCD_RESTORE_SNAPSHOT),) \
		$(if $(ETCD_RESTORE_MODE),-e etcd_restore_mode=$(ETCD_RESTORE_MODE),) \
		$(if $(ETCD_RESTORE_INITIAL_CLUSTER),-e etcd_restore_initial_cluster=$(ETCD_RESTORE_INITIAL_CLUSTER),) \
		$(if $(ETCD_RESTORE_CLUSTER_TOKEN),-e etcd_restore_cluster_token=$(ETCD_RESTORE_CLUSTER_TOKEN),) \
		$(EXTRA)

pki-renew: ## K8s 证书续签闭环（检查->续签->分发->重启收敛；提醒滚动顺序）
	@echo "[提醒] 将执行证书续签闭环：检查/续签(pki) + 运行时分发/配置收敛(etcd,kube-apiserver,kube-controller-manager,kube-scheduler,kubelet,kube-proxy)。"
	@echo "[提醒] 先备份 etcd/PKI；在维护窗口执行；受影响组件按控制面(etcd->apiserver->controller-manager/scheduler)->节点(kubelet/kube-proxy)滚动重启。"
	@echo "[提醒] SAN 变化需显式 PKI_FORCE_REGEN=true（维护窗口）。续签后请验证：make pki-check && kubectl get nodes"
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) playbooks/site.yml --tags pki,etcd,kube-apiserver,kube-controller-manager,kube-scheduler,kubelet,kube-proxy $(if $(PKI_FORCE_REGEN),-e pki_force_regen=$(PKI_FORCE_REGEN),)

upgrade: ## 升级 K8s（需 UPGRADE_VERSION=x.y.z；可选 LIMIT/EXTRA）
	@test -n "$(UPGRADE_VERSION)" || (echo "用法: make upgrade INVENTORY=inventory/hosts.ini UPGRADE_VERSION=1.32.13 [LIMIT=k8s_master|k8s_node] [EXTRA='-e upgrade_drain_cordon_enabled=true']"; exit 2)
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) $(if $(LIMIT),--limit $(LIMIT),) playbooks/upgrade.yml -e upgrade_version=$(UPGRADE_VERSION) $(EXTRA)

rollback: ## 回滚 K8s（需 ROLLBACK_DIR=...；可选 LIMIT/EXTRA）
	@test -n "$(ROLLBACK_DIR)" || (echo "用法: make rollback INVENTORY=inventory/hosts.ini ROLLBACK_DIR=/var/backups/kubernetes/upgrade/<ts> [LIMIT=k8s_master|k8s_node] [EXTRA=...]"; exit 2)
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) $(if $(LIMIT),--limit $(LIMIT),) playbooks/upgrade.yml -e upgrade_action=rollback -e upgrade_rollback_dir=$(ROLLBACK_DIR) $(EXTRA)

lint: yamllint syntax ## 静态检查 (yamllint + syntax-check)

test: lint smoke ## 运行测试套件（含真实执行冒烟）
	tests/skeleton/test_skeleton.sh
	tests/base/test_base_role.sh
	tests/download/test_download_role.sh
	tests/pki/test_pki_role.sh
	tests/etcd/test_etcd_role.sh
	tests/ha/test_ha_role.sh
	tests/control-plane/test_control_plane_roles.sh
	tests/node/test_node_roles.sh
	tests/kube-proxy/test_kube_proxy_role.sh
	tests/cilium/test_cilium_role.sh
	tests/cluster-addons/test_cluster_addons_role.sh
	tests/taints/test_taints_role.sh
	tests/add-node/test_add_node_flow.sh
	tests/upgrade/test_upgrade_flow.sh
	tests/e2e/test_smoke_contract.sh
	tests/t020/test_t020.sh
	tests/t022/test_t022.sh
	tests/t023/test_t023.sh

test-download: ## 运行 download role 测试套件（全离线 mock 源/代理）
	tests/download/test_download_role.sh

test-pki: ## 运行 pki role 测试套件（离线 + 沙箱真实签发，宿主零污染）
	tests/pki/test_pki_role.sh

test-etcd: ## 运行 etcd role 测试套件（单机 3 实例真实集群 + 故障恢复，宿主零污染）
	tests/etcd/test_etcd_role.sh

test-ha: ## 运行 HA role 测试套件（netns 真实 VRRP 漂移 + haproxy 负载均衡）
	tests/ha/test_ha_role.sh

test-control-plane: ## 运行控制平面 role 测试套件（真实 etcd + 三组件进程，宿主零污染）
	tests/control-plane/test_control_plane_roles.sh

test-node: ## 运行节点运行时 role 测试套件（真实 containerd + kubelet + 控制面，宿主零污染）
	tests/node/test_node_roles.sh

test-kube-proxy: ## 运行 kube-proxy role 测试套件（netns 真实 apiserver+kube-proxy，ClusterIP 实测）
	tests/kube-proxy/test_kube_proxy_role.sh

test-cilium: ## 运行 Cilium role 测试套件（离线渲染 + netns/VXLAN 真实内核数据面）
	tests/cilium/test_cilium_role.sh

test-cluster-addons: ## 运行 cluster-addons 测试套件（kubeconfig/RBAC 真实认证 + CoreDNS 真实解析）
	tests/cluster-addons/test_cluster_addons_role.sh

test-taints: ## 运行调度约束测试套件（真实 apiserver/CM/scheduler/kubelet + 真实调度判定）
	tests/taints/test_taints_role.sh

test-add-node: ## 运行加节点流程测试套件（真实 kubelet 注册 node2 + 幂等/零影响/fail-fast）
	tests/add-node/test_add_node_flow.sh

test-upgrade: ## 运行版本升级/回滚测试套件（真实 etcd 快照备份 + 1.31→1.32 升级 + 回滚）
	tests/upgrade/test_upgrade_flow.sh

test-e2e: ## 运行 e2e 冒烟脚本契约验收（静态 + 沙箱全链路，约 6 分钟）
	tests/e2e/test_smoke_contract.sh

test-e2e-full: ## 运行端到端全流程验收（干净 inventory → 集群 → 调度/加节点/升级/回滚，约 30 分钟）
	tests/e2e/full_flow.sh

test-t020: ## 运行 T020 执行身份验收测试（静态守卫 + 沙箱 become 实测）
	tests/t020/test_t020.sh

test-t022: ## 运行 T022 真实部署环境项收口验收测试（静态断言 + 门禁接线）
	tests/t022/test_t022.sh

test-t023: ## 运行 T023 控制面组件归属收口验收测试（静态断言 + 门禁不回退）
	tests/t023/test_t023.sh

pki-check: ## 检查 K8s PKI 证书到期（PKI_DIR/PKI_WARN_DAYS 可覆盖）
	scripts/pki_cert_check.sh --dir $(PKI_DIR) --warn-days $(PKI_WARN_DAYS)

smoke-e2e: ## 对当前集群执行冒烟（需 KUBECONFIG；无镜像环境用 --mode sandbox 见 tests/e2e/README.md）
	tests/e2e/smoke.sh --mode real --kubeconfig "$${KUBECONFIG:-/etc/kubernetes/admin.conf}"

clean: ## 清理运行产物
	@rm -f *.retry
