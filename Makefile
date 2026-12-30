INVENTORY ?= inventories/sample/hosts.ini
LIMIT ?=
TARGET_VERSION ?=
SSH_CA_KEY_PATH ?=
EXTRA_ARGS ?=

ANSIBLE_PLAYBOOK ?= ansible-playbook

.PHONY: help verify bootstrap deploy scale upgrade renew-k8s-certs renew-ssh-ca fetch-checksums

help: ## 显示可用命令
	@echo "可用目标:"
	@echo "  make verify"
	@echo "  make bootstrap INVENTORY=inventories/<env>/hosts.ini [EXTRA_ARGS='-u root -k']"
	@echo "  make deploy INVENTORY=inventories/<env>/hosts.ini"
	@echo "  make scale INVENTORY=inventories/<env>/hosts.ini LIMIT=<node>"
	@echo "  make upgrade INVENTORY=inventories/<env>/hosts.ini TARGET_VERSION=<version>"
	@echo "  make renew-k8s-certs INVENTORY=inventories/<env>/hosts.ini"
	@echo "  make renew-ssh-ca INVENTORY=inventories/<env>/hosts.ini SSH_CA_KEY_PATH=/secure/ssh_ca"
	@echo "  make fetch-checksums INVENTORY=inventories/<env>/hosts.ini [EXTRA_ARGS=...]"

verify: ## 运行本地验证
	bash scripts/verify.sh

bootstrap: ## 一次性引导普通部署用户（通常需要 -u root -k）
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) playbooks/bootstrap.yml $(EXTRA_ARGS)

deploy: ## 部署集群
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) playbooks/site.yml $(EXTRA_ARGS)

scale: ## 扩容节点（需要 LIMIT）
	@if [ -z "$(LIMIT)" ]; then echo "错误：请传入 LIMIT=<node>" >&2; exit 1; fi
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) playbooks/scale.yml --limit "masters[0]:$(LIMIT)" $(EXTRA_ARGS)

upgrade: ## 升级集群（需要 TARGET_VERSION）
	@if [ -z "$(TARGET_VERSION)" ]; then echo "错误：请传入 TARGET_VERSION=<version>" >&2; exit 1; fi
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) playbooks/upgrade.yml -e target_kubernetes_version=$(TARGET_VERSION) $(EXTRA_ARGS)

renew-k8s-certs: ## 续签 Kubernetes 证书
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) playbooks/renew-k8s-certs.yml $(EXTRA_ARGS)

renew-ssh-ca: ## 续签 SSH CA 用户证书（需要 SSH_CA_KEY_PATH）
	@if [ -z "$(SSH_CA_KEY_PATH)" ]; then echo "错误：请传入 SSH_CA_KEY_PATH=/path/to/ca" >&2; exit 1; fi
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) playbooks/renew-ssh-ca.yml -e ssh_ca_key_path=$(SSH_CA_KEY_PATH) $(EXTRA_ARGS)

fetch-checksums: ## 自动下载制品并生成 checksum manifest
	$(ANSIBLE_PLAYBOOK) -i $(INVENTORY) playbooks/fetch-checksums.yml $(EXTRA_ARGS)
