from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_bootstrap_playbook_exists_and_uses_bootstrap_role():
    p = ROOT / "playbooks" / "bootstrap.yml"
    assert p.exists()
    s = p.read_text()
    assert "bootstrap_user" in s
    assert "bootstrap_user" in s  # role/vars reference
    assert "role: bootstrap_user" in s or "bootstrap_user" in s


def test_readme_and_contract_show_root_bootstrap_then_deploy_user():
    readme = (ROOT / "README.md").read_text()
    contract = (ROOT / "specs/004-nonroot-sudo-deploy/contracts/bootstrap-contract.md").read_text()
    assert "root 仅" in readme
    assert "一次性引导" in readme
    assert "playbooks/bootstrap.yml" in readme
    assert "ansible_become" in readme
    assert "普通部署用户" in readme
    assert "阶段 A" in contract or "一次性引导" in contract


def test_readme_ops_use_deploy_user_after_bootstrap():
    readme = (ROOT / "README.md").read_text()
    ops = (ROOT / "docs/operations.md").read_text()
    assert "仅用于一次性引导" in ops
    assert "普通部署用户" in ops
    for cmd in ["playbooks/scale.yml", "playbooks/upgrade.yml", "playbooks/renew-k8s-certs.yml", "playbooks/renew-ssh-ca.yml"]:
        assert cmd in readme
    assert "切换到普通部署用户" in readme or "使用普通部署用户" in readme
