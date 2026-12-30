from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_all_yml_has_required_optional_sections():
    s = (ROOT / "inventories/sample/group_vars/all.yml").read_text()
    # data-model: ConfigEntryPoint.vars_file
    assert "必填" in s
    assert "可选" in s
    # data-model: RequiredConfig.control_plane_vip, RequiredConfig.kubernetes_version
    assert "control_plane_vip" in s
    assert "kubernetes_version" in s
    # data-model: RequiredConfig.artifact_checksums.*
    assert "artifact_checksums" in s
    # data-model: RequiredConfig.deploy_user.name
    assert "deploy_user" in s and "name:" in s


def test_readme_has_minimal_config_checklist_and_no_role_defaults_edit():
    readme = (ROOT / "README.md").read_text()
    assert "最少配置" in readme or "最少配置清单" in readme
    assert "2 个文件" in readme or "两个文件" in readme
    assert "roles/*/defaults" in readme
    assert "不建议修改" in readme or "无需修改" in readme
