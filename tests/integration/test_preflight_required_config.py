from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_preflight_checks_checksum_placeholder():
    s = (ROOT / "roles/preflight/tasks/main.yml").read_text()
    # data-model: RequiredConfig.artifact_checksums.*
    assert "REPLACE_ME" in s
    assert "artifact_checksums" in s
