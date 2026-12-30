from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_bootstrap_role_creates_user_and_sudo():
    s = (ROOT / "roles/bootstrap_user/tasks/main.yml").read_text()
    # data-model: DeployUser.name, DeployUser.groups, DeployUser.sudo_nopasswd
    assert "deploy_user" in s
    assert "user" in s.lower() or "ansible.builtin.user" in s
    assert "sudo" in s.lower()
    assert "NOPASSWD" in s
