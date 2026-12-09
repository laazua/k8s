#!/usr/bin/env python3
"""T065 静态断言：systemd 资源护栏变量 + logging role（journald/logrotate）。

用法: check.py {defaults-guards|templates-guards|logging-defaults|logging-templates|logging-tasks|docs}
"""
import sys
from pathlib import Path

import yaml
from jinja2 import Environment, FileSystemLoader

ROOT = Path(__file__).resolve().parents[2]

# 关键组件： (role, prefix, extra_expected_defaults)
COMPONENTS = [
    ("etcd", "etcd"),
    ("kube-apiserver", "kube_apiserver"),
    ("kube-controller-manager", "kube_controller_manager"),
    ("kube-scheduler", "kube_scheduler"),
    ("kubelet", "kubelet"),
    ("kube-proxy", "kube_proxy"),
    ("containerd", "containerd"),
    ("haproxy", "haproxy"),
    ("keepalived", "keepalived"),
]

GUARD_KEYS = ["systemd_memory_max", "systemd_cpu_quota", "systemd_tasks_max"]


def read(p):
    return (ROOT / p).read_text(encoding="utf-8")


def load_yaml(p):
    return yaml.safe_load(read(p))


def defaults_guards():
    for role, prefix in COMPONENTS:
        text = read(f"roles/{role}/defaults/main.yml")
        for k in GUARD_KEYS:
            var = f"{prefix}_{k}"
            assert var in text, f"{role} defaults 缺少 {var}"
        # 默认必须保守：memory/cpu 默认空
        assert f'{prefix}_systemd_memory_max: ""' in text, f"{role} memory_max 默认必须为空"
        assert f'{prefix}_systemd_cpu_quota: ""' in text, f"{role} cpu_quota 默认必须为空"
        # tasks_max: containerd 保持现有 infinity；其它默认空
        if role == "containerd":
            assert f'{prefix}_systemd_tasks_max: "infinity"' in text, (
                f"{role} tasks_max 默认必须保持 infinity（不破坏现有）"
            )
        else:
            assert f'{prefix}_systemd_tasks_max: ""' in text, f"{role} tasks_max 默认必须为空"
    print("defaults-guards: ok")


def templates_guards():
    # service unit templates
    unit_map = {
        "etcd": "roles/etcd/templates/etcd.service.j2",
        "kube-apiserver": "roles/kube-apiserver/templates/kube-apiserver.service.j2",
        "kube-controller-manager": "roles/kube-controller-manager/templates/kube-controller-manager.service.j2",
        "kube-scheduler": "roles/kube-scheduler/templates/kube-scheduler.service.j2",
        "kubelet": "roles/kubelet/templates/kubelet.service.j2",
        "kube-proxy": "roles/kube-proxy/templates/kube-proxy.service.j2",
        "containerd": "roles/containerd/templates/containerd.service.j2",
        "haproxy": "roles/haproxy/templates/systemd-dropin.conf.j2",
        "keepalived": "roles/keepalived/templates/systemd-dropin.conf.j2",
    }
    for role, prefix in COMPONENTS:
        text = read(unit_map[role])
        # must reference the three guard vars under conditional
        assert f"{prefix}_systemd_memory_max" in text, f"{role} template 缺少 memory_max"
        assert f"{prefix}_systemd_cpu_quota" in text, f"{role} template 缺少 cpu_quota"
        assert f"{prefix}_systemd_tasks_max" in text, f"{role} template 缺少 tasks_max"
        # must be conditional (not unconditionally rendered)
        assert "if " in text and f"{prefix}_systemd_memory_max" in text
        # rendered form
        assert "MemoryMax={{" in text or "MemoryMax=" in text, f"{role} template 缺少 MemoryMax 行"
        assert "CPUQuota={{" in text or "CPUQuota=" in text, f"{role} template 缺少 CPUQuota 行"
        assert "TasksMax={{" in text or "TasksMax=" in text, f"{role} template 缺少 TasksMax 行"
    # containerd: keep existing OOMScoreAdjust/LimitNOFILE
    c = read("roles/containerd/templates/containerd.service.j2")
    assert "OOMScoreAdjust={{ containerd_oom_score_adjust }}" in c
    assert "LimitNOFILE={{ containerd_limit_nofile }}" in c
    print("templates-guards: ok")


def logging_defaults():
    d = load_yaml("roles/logging/defaults/main.yml")
    assert d["logging_journald_enabled"] is False
    assert d["logging_logrotate_enabled"] is False
    # conservative defaults (values used when enabled)
    assert d["logging_journald_system_max_use"] == "1G"
    assert d["logging_journald_system_keep_free"] == "500M"
    assert d["logging_journald_max_retention_sec"] == "7day"
    assert d["logging_journald_runtime_max_use"] == "200M"
    assert d["logging_journald_rate_limit_interval_sec"] == "30s"
    assert d["logging_journald_rate_limit_burst"] == 10000
    # paths configurable
    assert "journald.conf.d" in d["logging_journald_dropin_dir"]
    assert d["logging_journald_dropin_name"] == "99-k8s-logging.conf"
    assert "logrotate.d" in d["logging_logrotate_dir"]
    assert d["logging_logrotate_name"] == "k8s-components"
    # logrotate defaults conservative
    assert d["logging_logrotate_rotate"] == 7
    assert d["logging_logrotate_maxsize"] == "100M"
    assert d["logging_logrotate_frequency"] == "daily"
    print("logging-defaults: ok")


def logging_templates():
    # journald
    env = Environment(loader=FileSystemLoader(str(ROOT / "roles/logging/templates")))
    j = env.get_template("journald-k8s.conf.j2").render(
        logging_journald_system_max_use="2G",
        logging_journald_system_keep_free="1G",
        logging_journald_runtime_max_use="300M",
        logging_journald_max_retention_sec="14day",
        logging_journald_rate_limit_interval_sec="60s",
        logging_journald_rate_limit_burst=5000,
    )
    assert "[Journal]" in j
    assert "SystemMaxUse=2G" in j
    assert "SystemKeepFree=1G" in j
    assert "RuntimeMaxUse=300M" in j
    assert "MaxRetentionSec=14day" in j
    assert "RateLimitIntervalSec=60s" in j
    assert "RateLimitBurst=5000" in j
    # logrotate
    lr = env.get_template("logrotate-k8s.conf.j2").render(
        logging_logrotate_paths=["/var/log/kubernetes/*.log", "/var/log/k8s-audit/*.log"],
        logging_logrotate_frequency="daily",
        logging_logrotate_rotate=7,
        logging_logrotate_maxsize="100M",
        logging_logrotate_create_mode="0640",
        logging_logrotate_create_owner="root",
        logging_logrotate_create_group="root",
        logging_logrotate_options=["missingok", "notifempty", "compress", "delaycompress", "copytruncate"],
    )
    assert "/var/log/kubernetes/*.log" in lr
    assert "/var/log/k8s-audit/*.log" in lr
    assert "daily" in lr
    assert "rotate 7" in lr
    assert "maxsize 100M" in lr
    assert "copytruncate" in lr
    print("logging-templates: ok")


def logging_tasks():
    tasks = load_yaml("roles/logging/tasks/main.yml")
    texts = [str(t) for t in tasks]
    joined = "\n".join(texts)
    assert "logging_journald_enabled" in joined
    assert "logging_logrotate_enabled" in joined
    # has template/copy/file modules
    mods = set()
    for t in tasks:
        for k in t.keys():
            if "." in k:
                mods.add(k)
    assert "ansible.builtin.template" in mods or "ansible.builtin.copy" in mods
    # journald task gated
    journald_tasks = [t for t in tasks if "journald" in str(t).lower()]
    assert journald_tasks, "缺少 journald 任务"
    for t in journald_tasks:
        w = str(t.get("when", ""))
        assert "logging_journald_enabled" in w, f"journald 任务未门控: {t.get('name')}"
    logrotate_tasks = [t for t in tasks if "logrotate" in str(t).lower()]
    assert logrotate_tasks, "缺少 logrotate 任务"
    for t in logrotate_tasks:
        w = str(t.get("when", ""))
        assert "logging_logrotate_enabled" in w, f"logrotate 任务未门控: {t.get('name')}"
    print("logging-tasks: ok")


def docs():
    text = read("docs/usage.md")
    for needle in [
        "logging_journald_enabled",
        "logging_logrotate_enabled",
        "systemd_memory_max",
        "systemd_cpu_quota",
        "systemd_tasks_max",
        "journald",
        "logrotate",
    ]:
        assert needle in text, f"docs/usage.md 缺少 {needle}"
    print("docs: ok")


CMDS = {
    "defaults-guards": defaults_guards,
    "templates-guards": templates_guards,
    "logging-defaults": logging_defaults,
    "logging-templates": logging_templates,
    "logging-tasks": logging_tasks,
    "docs": docs,
}

if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in CMDS:
        print(__doc__)
        sys.exit(2)
    CMDS[sys.argv[1]]()
