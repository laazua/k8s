from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_download_role_uses_proxy_vars():
    t = (ROOT / "roles/download/tasks/main.yml").read_text(encoding="utf-8")
    # ClusterConfig.proxy.http_proxy/https_proxy/no_proxy
    assert "http_proxy" in t
    assert "https_proxy" in t
    assert "no_proxy" in t


def test_download_role_checks_checksums():
    t = (ROOT / "roles/download/tasks/main.yml").read_text(encoding="utf-8")
    # ClusterConfig.artifact_checksums
    assert "checksum" in t.lower() or "sha256" in t.lower()
