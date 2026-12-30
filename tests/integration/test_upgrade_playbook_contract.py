from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]

def test_upgrade_playbook_exists():
    t = (ROOT / "playbooks/upgrade.yml").read_text(encoding="utf-8")
    assert "upgrade" in t
    assert "precheck" in t
