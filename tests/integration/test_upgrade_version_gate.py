from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]

def test_upgrade_precheck_has_version_gate():
    t = (ROOT / "roles/upgrade/tasks/precheck.yml").read_text(encoding="utf-8")
    # ClusterConfig.kubernetes_version, OperationRun.action/target_version/source_version/result/failed_step
    assert "kubernetes_version" in t
    assert "target" in t.lower()
    assert "minor" in t.lower() or "patch" in t.lower()
