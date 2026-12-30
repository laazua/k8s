from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]

def test_renew_ssh_ca_role_exists():
    t = (ROOT / "roles/renew_ssh_ca/tasks/main.yml").read_text(encoding="utf-8")
    # CertificateAsset.type/owner/path/not_after, OperationRun.result
    assert "ssh" in t.lower()
    assert "ca" in t.lower()
