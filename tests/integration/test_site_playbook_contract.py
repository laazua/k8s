from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_site_playbook_exists():
    p = ROOT / "playbooks/site.yml"
    assert p.exists()
    t = p.read_text(encoding="utf-8")
    assert "preflight" in t
    assert "containerd" in t
    assert "kubernetes_control_plane" in t
    assert "kubernetes_node" in t
    assert "cilium" in t
