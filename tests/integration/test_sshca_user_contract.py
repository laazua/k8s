from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_renew_ssh_ca_targets_deploy_user_cert():
    defaults = (ROOT / "roles/renew_ssh_ca/defaults/main.yml").read_text()
    tasks = (ROOT / "roles/renew_ssh_ca/tasks/main.yml").read_text()
    # data-model: AccessCredential.user, AccessCredential.cert_path, AccessCredential.principal, AccessCredential.valid_until
    assert "deploy_user" in defaults or "deploy" in defaults
    assert "ssh_user_cert_path" in defaults
    assert "ssh_cert_principals" in defaults
    assert "ssh_cert_validity" in defaults
    assert "deploy_user" in tasks or "ansible_user" in tasks or "k8s-admin" in tasks
