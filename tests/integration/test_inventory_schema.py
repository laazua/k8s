from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
INV = ROOT / "inventories/sample/group_vars/all.yml"
HOSTS = ROOT / "inventories/sample/hosts.ini"


def read(p: Path) -> str:
    assert p.exists(), f"missing {p}"
    return p.read_text(encoding="utf-8")


def test_inventory_files_exist():
    assert INV.exists()
    assert HOSTS.exists()


def test_all_yml_has_required_clusterconfig_fields():
    t = read(INV)
    # ClusterConfig.kubernetes_version, etcd_version, containerd_version, cilium_version
    for key in ["kubernetes_version", "etcd_version", "containerd_version", "cilium_version"]:
        assert re.search(rf"^{key}:\s*\S+", t, re.M), f"missing {key}"
    # ClusterConfig.pod_cidr, service_cidr
    for key in ["pod_cidr", "service_cidr"]:
        assert re.search(rf"^{key}:\s*\S+", t, re.M), f"missing {key}"
    # ClusterConfig.artifact_checksums
    assert re.search(r"^artifact_checksums:\s*", t, re.M), "missing artifact_checksums"
    # control_plane_endpoint / vip/port
    assert re.search(r"^control_plane_vip:\s*\S+", t, re.M), "missing control_plane_vip"
    assert re.search(r"^control_plane_port:\s*\d+", t, re.M), "missing control_plane_port"
    # proxy
    assert re.search(r"^artifact_download_proxy:\s*", t, re.M), "missing artifact_download_proxy"
    # taint_control_plane
    assert re.search(r"^taint_control_plane:\s*(true|false)", t, re.M), "missing taint_control_plane"


def test_hosts_has_master_and_node_groups():
    t = read(HOSTS)
    assert "[masters]" in t
    assert "[nodes]" in t
    # NodeInventory.role implied by group, hostname/ansible_host present
    assert re.search(r"ansible_host=\S+", t), "missing ansible_host"
