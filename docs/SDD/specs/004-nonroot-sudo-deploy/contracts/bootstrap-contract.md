# 契约：Bootstrap 与用户切换

## 阶段 A：一次性引导（root）

```bash
ansible-playbook -i inventories/<env>/hosts.ini playbooks/bootstrap.yml
```

前提：inventory 使用 root（或等效初始管理账号）登录。  
结果：目标主机存在部署用户，具备免密 sudo，SSH 信任已配置。

## 阶段 B：切换到普通部署用户

更新 inventory/group_vars：
- `ansible_user: <deploy_user>`
- `ansible_become: true`
- 确保 SSH CA 用户证书已签发给该用户

## 阶段 C：后续运维（普通用户）

```bash
ansible-playbook -i inventories/<env>/hosts.ini playbooks/site.yml
ansible-playbook -i inventories/<env>/hosts.ini playbooks/scale.yml --limit <new-node>
ansible-playbook -i inventories/<env>/hosts.ini playbooks/upgrade.yml -e target_kubernetes_version=<version>
ansible-playbook -i inventories/<env>/hosts.ini playbooks/renew-k8s-certs.yml
ansible-playbook -i inventories/<env>/hosts.ini playbooks/renew-ssh-ca.yml -e ssh_ca_key_path=/secure/ssh_ca
```
