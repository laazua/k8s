from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_core_playbooks_exist_for_idempotency_scope():
    for name in ["site.yml", "scale.yml", "renew-k8s-certs.yml", "renew-ssh-ca.yml"]:
        assert (ROOT / "playbooks" / name).exists()


def test_roles_use_idempotent_patterns():
    # 代表性检查：关键角色使用 creates/state/幂等命令防护
    pki = (ROOT / "roles/pki/tasks/main.yml").read_text(encoding="utf-8")
    assert "creates:" in pki

    download = (ROOT / "roles/download/tasks/main.yml").read_text(encoding="utf-8")
    assert "checksum" in download.lower()

    renew = (ROOT / "roles/renew_k8s_certs/tasks/main.yml").read_text(encoding="utf-8")
    assert "changed_when" in renew or "failed_when" in renew
