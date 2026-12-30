from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_preflight_role_exists():
    assert (ROOT / "roles/preflight/tasks/main.yml").exists()


def test_preflight_checks_key_constraints():
    t = (ROOT / "roles/preflight/tasks/main.yml").read_text(encoding="utf-8")
    # ClusterConfig.os_support_matrix / OS check
    assert "os_support_matrix" in t or "ansible_facts" in t
    # NodeInventory.hostname uniqueness / hostname
    assert "hostname" in t.lower()
    # ControlPlaneEndpoint.vip/port
    assert "control_plane_vip" in t
    assert "control_plane_port" in t
    # role check
    assert "master" in t.lower() or "node" in t.lower()


def test_preflight_defaults_exist():
    assert (ROOT / "roles/preflight/defaults/main.yml").exists()
