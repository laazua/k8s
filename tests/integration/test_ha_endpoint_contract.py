from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def test_ha_role_uses_control_plane_endpoint_fields():
    t = (ROOT / "roles/ha/tasks/main.yml").read_text(encoding="utf-8")
    defaults = (ROOT / "roles/ha/defaults/main.yml").read_text(encoding="utf-8")
    tpl = (ROOT / "roles/ha/templates/haproxy.cfg.j2").read_text(encoding="utf-8")
    # ControlPlaneEndpoint.vip/port/backend_members/health_check_path
    assert "control_plane_vip" in t
    assert "control_plane_port" in t
    assert "control_plane_vip" in defaults
    assert "haproxy_health_check_path" in defaults
    assert "health" in tpl.lower()
    assert "backend" in tpl.lower()
