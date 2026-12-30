from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_download_defaults_define_checksum_mode_and_manifest_path():
    s = (ROOT / "roles/download/defaults/main.yml").read_text()
    # data-model: ChecksumMode.artifact_checksum_mode, ChecksumManifest.manifest_path
    assert "artifact_checksum_mode" in s
    assert "auto" in s
    assert "artifact_checksum_manifest" in s


def test_preflight_uses_checksum_mode_branches():
    s = (ROOT / "roles/preflight/tasks/main.yml").read_text()
    # data-model: ChecksumMode.artifact_checksum_mode, ChecksumManifest.artifact_checksums
    assert "artifact_checksum_mode" in s
    assert "strict" in s
    # auto 模式不应无条件阻断 REPLACE_ME（应有模式分支）
    assert "artifact_checksum_mode" in s


def test_preflight_strict_requires_complete_checksums():
    s = (ROOT / "roles/preflight/tasks/main.yml").read_text()
    # data-model: ChecksumMode.artifact_checksum_mode, ChecksumManifest.artifact_checksums
    assert "REPLACE_ME" in s
    assert "artifact_checksums" in s
    assert "strict" in s


def test_download_supports_auto_checksum_and_manifest():
    s = (ROOT / "roles/download/tasks/main.yml").read_text()
    # data-model: ChecksumManifest.artifact_checksums, ChecksumManifest.manifest_path, ChecksumManifest.generated_at, Artifact.name, Artifact.dest
    assert "sha256sum" in s or "checksum" in s
    assert "artifact_checksum_manifest" in s
    assert "artifact_checksums" in s

def test_strict_mode_blocks_placeholder_and_missing_checksums():
    preflight = (ROOT / "roles/preflight/tasks/main.yml").read_text()
    download = (ROOT / "roles/download/tasks/main.yml").read_text()
    # data-model: ChecksumMode.artifact_checksum_mode, ChecksumManifest.artifact_checksums
    assert "strict" in preflight
    assert "REPLACE_ME" in preflight
    assert "artifact_checksum_mode" in preflight
    # strict 分支应明确失败
    assert "fail_msg" in preflight
    # download 侧 strict 也应校验预置 checksum（Artifact.name）
    assert "strict" in download
    assert "REPLACE_ME" in download
