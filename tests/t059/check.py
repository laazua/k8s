#!/usr/bin/env python3
"""T059 静态/渲染断言：audit policy 模板、facts flag 门控、config 任务。

用法: check.py {policy-default|policy-override|facts-enabled|facts-disabled|config}
"""
import sys

import yaml
from jinja2 import Environment, FileSystemLoader
from jinja2.nativetypes import NativeEnvironment

ROLE = "roles/kube-apiserver"
AUDIT_FLAGS = (
    "--audit-policy-file=",
    "--audit-log-path=",
    "--audit-log-maxage=",
    "--audit-log-maxsize=",
    "--audit-log-maxbackup=",
)


def _bool(v):
    return v if isinstance(v, bool) else str(v).strip().lower() in ("1", "true", "yes", "on", "y", "t")


def policy_default():
    env = Environment(loader=FileSystemLoader(f"{ROLE}/templates"), keep_trailing_newline=True)
    out = env.get_template("audit-policy.yaml.j2").render(kube_apiserver_audit_policy="")
    doc = yaml.safe_load(out)
    assert doc["apiVersion"] == "audit.k8s.io/v1", doc.get("apiVersion")
    assert doc["kind"] == "Policy", doc.get("kind")
    assert "RequestReceived" in doc.get("omitStages", []), doc.get("omitStages")
    rules = doc["rules"]
    assert any(r.get("level") == "None" and any("healthz" in u for u in r.get("nonResourceURLs", [])) for r in rules), rules
    assert any(
        r.get("level") == "RequestResponse"
        and any("secrets" in res.get("resources", []) for res in r.get("resources", []))
        for r in rules
    ), rules
    assert rules[-1].get("level") == "Metadata", rules[-1]


def policy_override():
    env = Environment(loader=FileSystemLoader(f"{ROLE}/templates"), keep_trailing_newline=True)
    custom = "apiVersion: audit.k8s.io/v1\nkind: Policy\nrules:\n  - level: None\n"
    out = env.get_template("audit-policy.yaml.j2").render(kube_apiserver_audit_policy=custom)
    assert yaml.safe_load(out) == yaml.safe_load(custom), out


def _audit_expr():
    tasks = yaml.safe_load(open(f"{ROLE}/tasks/facts.yml", encoding="utf-8"))
    for t in tasks:
        for value in (t.get("ansible.builtin.set_fact") or {}).values():
            if isinstance(value, str) and "--audit-policy-file" in value:
                return value
    raise AssertionError("facts.yml 缺少 --audit-policy-file 参数表达式")


def _render_args(enabled):
    env = NativeEnvironment()
    env.filters["bool"] = _bool
    ctx = dict(
        kube_apiserver_args=[],
        kube_apiserver_enable_admission_plugins=["NodeRestriction"],
        kube_apiserver_disable_admission_plugins=[],
        kube_apiserver_enable_bootstrap_token_auth=True,
        kube_apiserver_encryption_enabled=False,
        kube_apiserver_audit_enabled=enabled,
        kube_apiserver_audit_policy_path="/etc/kubernetes/audit-policy.yaml",
        kube_apiserver_audit_log_path="/var/log/kubernetes/kube-apiserver-audit.log",
        kube_apiserver_audit_log_maxage=30,
        kube_apiserver_audit_log_maxsize=100,
        kube_apiserver_audit_log_maxbackup=10,
        kube_apiserver_extra_args=[],
    )
    expr = _audit_expr()
    tpl = expr if expr.lstrip().startswith("{{") else "{{ " + expr + " }}"
    return env.from_string(tpl).render(**ctx)


def facts_enabled():
    args = _render_args(True)
    for flag in AUDIT_FLAGS:
        assert any(a.startswith(flag) for a in args), f"缺少 {flag}: {args}"


def facts_disabled():
    args = _render_args(False)
    assert not [a for a in args if a.startswith("--audit-")], f"关闭时仍有审计 flag: {args}"


def config():
    tasks = yaml.safe_load(open(f"{ROLE}/tasks/config.yml", encoding="utf-8"))
    audit = [t for t in tasks if "审计" in t.get("name", "")]
    assert len(audit) >= 3, [t.get("name") for t in audit]
    for t in audit:
        when = str(t.get("when", ""))
        assert "kube_apiserver_audit_enabled" in when, f"任务未受开关门控: {t.get('name')}"
    dir_task = next(t for t in audit if "日志目录" in t["name"])
    file_task = next(t for t in audit if "日志文件" in t["name"])
    tpl_task = next(t for t in audit if "audit-policy.yaml" in t["name"])
    assert "kube_apiserver_audit_log_dir" in str(dir_task["ansible.builtin.file"]["path"])
    assert "kube_apiserver_audit_log_path" in str(file_task["ansible.builtin.file"]["path"])
    assert "kube_apiserver_audit_policy_path" in str(tpl_task["ansible.builtin.template"]["dest"])
    assert tpl_task["ansible.builtin.template"]["src"] == "audit-policy.yaml.j2"
    defaults = open(f"{ROLE}/defaults/main.yml", encoding="utf-8").read()
    for line in (
        'kube_apiserver_audit_log_dir_mode: "0750"',
        'kube_apiserver_audit_log_file_mode: "0600"',
        'kube_apiserver_audit_policy_mode: "0644"',
    ):
        assert line in defaults, line


MODES = {
    "policy-default": policy_default,
    "policy-override": policy_override,
    "facts-enabled": facts_enabled,
    "facts-disabled": facts_disabled,
    "config": config,
}

if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in MODES:
        raise SystemExit(f"用法: {sys.argv[0]} {{{'|'.join(MODES)}}}")
    MODES[sys.argv[1]]()
    print(sys.argv[1], "ok")
