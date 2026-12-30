from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]

def test_renew_k8s_certs_role_exists():
    t = (ROOT / "roles/renew_k8s_certs/tasks/main.yml").read_text(encoding="utf-8")
    # CertificateAsset.type/scope/not_after/renewable, OperationRun.action
    assert "cert" in t.lower()
    assert "kube" in t.lower() or "apiserver" in t.lower()
