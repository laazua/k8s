#!/usr/bin/env python3
"""T065 D1/D2：真实渲染各组件空/null/显式值场景。"""
import re
from pathlib import Path
from jinja2 import Environment

ROOT = Path(__file__).resolve().parents[2]
env = Environment()

COMPONENTS = [
    ("roles/etcd/templates/etcd.service.j2", "etcd"),
    ("roles/kube-apiserver/templates/kube-apiserver.service.j2", "kube_apiserver"),
    ("roles/kube-controller-manager/templates/kube-controller-manager.service.j2", "kube_controller_manager"),
    ("roles/kube-scheduler/templates/kube-scheduler.service.j2", "kube_scheduler"),
    ("roles/kubelet/templates/kubelet.service.j2", "kubelet"),
    ("roles/kube-proxy/templates/kube-proxy.service.j2", "kube_proxy"),
    ("roles/containerd/templates/containerd.service.j2", "containerd"),
    ("roles/haproxy/templates/systemd-dropin.conf.j2", "haproxy"),
    ("roles/keepalived/templates/systemd-dropin.conf.j2", "keepalived"),
]

GUARDS = [("systemd_memory_max", "MemoryMax"), ("systemd_cpu_quota", "CPUQuota"), ("systemd_tasks_max", "TasksMax")]


def extract_guard(text: str, var: str, keyword: str) -> str:
    pat = (
        r"\{%\s*if\s+" + re.escape(var) + r"[^\n]*%\}\s*\n"
        + re.escape(keyword) + r"=" + re.escape("{{ " + var + " }}") + r"\s*\n\{%\s*endif\s*%\}"
    )
    m = re.search(pat, text)
    assert m, f"guard block not found for {var} {keyword}"
    return m.group(0)


def render_block(block: str, var: str, value) -> str:
    return env.from_string(block).render(**{var: value}).strip()


def main():
    for path, prefix in COMPONENTS:
        text = (ROOT / path).read_text(encoding="utf-8")
        for suffix, keyword in GUARDS:
            var = f"{prefix}_{suffix}"
            if prefix == "containerd" and suffix == "systemd_tasks_max":
                # containerd TasksMax 为 inline 三元（空→infinity），非 {% if %} 块
                m = re.search(r"^TasksMax=.*$", text, re.M)
                assert m, "containerd TasksMax line not found"
                block = m.group(0)
                for empty in ("", None):
                    out = render_block(block, var, empty).strip()
                    assert out == "TasksMax=infinity", f"containerd tasks_max empty {empty!r} rendered {out!r}"
                out = render_block(block, var, "4096").strip()
                assert out == "TasksMax=4096", f"containerd tasks_max explicit rendered {out!r}"
                continue
            block = extract_guard(text, var, keyword)
            # containerd TasksMax uses separate inline template; skip here
            for empty in ("", None):
                out = render_block(block, var, empty)
                assert out == "", f"{path} {var} empty {empty!r} rendered {out!r}"
            out = render_block(block, var, "4G" if keyword == "MemoryMax" else "50%" if keyword == "CPUQuota" else "4096")
            assert out == f"{keyword}=" + ("4G" if keyword == "MemoryMax" else "50%" if keyword == "CPUQuota" else "4096"), (
                f"{path} {var} explicit rendered {out!r}"
            )
    print("render-per-component: ok")


if __name__ == "__main__":
    main()
