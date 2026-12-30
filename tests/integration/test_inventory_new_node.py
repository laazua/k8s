from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]

def test_scale_preflight_exists():
    t = (ROOT / "roles/preflight/tasks/scale.yml").read_text(encoding="utf-8")
    # NodeInventory.hostname/ansible_host/role
    assert "node_role" in t or "role" in t
    assert "hostname" in t.lower()
