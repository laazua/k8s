from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]

def test_scale_playbook_exists_and_targets_nodes():
    t = (ROOT / "playbooks/scale.yml").read_text(encoding="utf-8")
    assert "nodes" in t.lower() or "node" in t.lower()
    assert "kubernetes_node" in t
