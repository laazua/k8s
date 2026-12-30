from pathlib import Path
import yaml

ROOT = Path(__file__).resolve().parents[2]


def test_sample_group_vars_define_deploy_user_and_become():
    data = yaml.safe_load((ROOT / "inventories/sample/group_vars/all.yml").read_text())
    # data-model: DeployUser.name, DeployUser.sudo_nopasswd
    deploy_user = data.get("deploy_user") or {}
    assert deploy_user.get("name")
    assert deploy_user.get("sudo_nopasswd") is True
    # post-bootstrap execution uses become
    assert data.get("ansible_become") is True


def test_sample_inventory_uses_nonroot_deploy_user():
    hosts = (ROOT / "inventories/sample/hosts.ini").read_text()
    assert "ansible_user=root" not in hosts
    # 使用可配置部署用户（deploy_user.name），不写死 deploy
    # Ansible 2.20 的 INI 解析器要求含空格的模板值加引号
    assert (
        "ansible_user={{ deploy_user.name }}" in hosts
        or 'ansible_user="{{ deploy_user.name }}"' in hosts
    )
