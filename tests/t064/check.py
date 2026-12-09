#!/usr/bin/env python3
"""T064 静态/渲染断言：PodSecurity admission config 模板、facts flag 门控、config 门控。

用法: check.py {render-default|render-override|facts-enabled|facts-disabled}
"""
import sys

import yaml
from jinja2 import Environment, FileSystemLoader
from jinja2.nativetypes import NativeEnvironment

ROLE = "roles/kube-apiserver"


def _bool(v):
    return v if isinstance(v, bool) else str(v).strip().lower() in ("1", "true", "yes", "on", "y", "t")


def _render_template(**overrides):
    env = Environment(loader=FileSystemLoader(f"{ROLE}/templates"), keep_trailing_newline=True)
    ctx = dict(
        kube_apiserver_pod_security_enforce="baseline",
        kube_apiserver_pod_security_enforce_version="latest",
        kube_apiserver_pod_security_audit="baseline",
        kube_apiserver_pod_security_audit_version="latest",
        kube_apiserver_pod_security_warn="baseline",
        kube_apiserver_pod_security_warn_version="latest",
        kube_apiserver_pod_security_exempt_namespaces=["kube-system"],
        kube_apiserver_pod_security_exempt_usernames=[],
        kube_apiserver_pod_security_exempt_runtime_classes=[],
    )
    ctx.update(overrides)
    out = env.get_template("admission-config.yaml.j2").render(**ctx)
    return out, yaml.safe_load(out)


def render_default():
    out, doc = _render_template()
    assert doc["apiVersion"] == "apiserver.config.k8s.io/v1", doc
    assert doc["kind"] == "AdmissionConfiguration", doc
    plugins = doc["plugins"]
    assert len(plugins) == 1, plugins
    ps = plugins[0]
    assert ps["name"] == "PodSecurity", ps
    cfg = ps["configuration"]
    assert cfg["apiVersion"] == "pod-security.admission.config.k8s.io/v1", cfg
    assert cfg["kind"] == "PodSecurityConfiguration", cfg
    d = cfg["defaults"]
    assert d["enforce"] == "baseline"
    assert d["enforce-version"] == "latest"
    assert d["audit"] == "baseline"
    assert d["audit-version"] == "latest"
    assert d["warn"] == "baseline"
    assert d["warn-version"] == "latest"
    ex = cfg["exemptions"]
    assert "kube-system" in ex["namespaces"], ex
    assert ex["usernames"] == [], ex
    assert ex["runtimeClasses"] == [], ex


def render_override():
    out, doc = _render_template(
        kube_apiserver_pod_security_enforce="restricted",
        kube_apiserver_pod_security_enforce_version="v1.31",
        kube_apiserver_pod_security_audit="baseline",
        kube_apiserver_pod_security_audit_version="v1.30",
        kube_apiserver_pod_security_warn="privileged",
        kube_apiserver_pod_security_warn_version="latest",
        kube_apiserver_pod_security_exempt_namespaces=["kube-system", "monitoring"],
        kube_apiserver_pod_security_exempt_usernames=["admin"],
        kube_apiserver_pod_security_exempt_runtime_classes=["kata"],
    )
    d = doc["plugins"][0]["configuration"]["defaults"]
    assert d["enforce"] == "restricted"
    assert d["enforce-version"] == "v1.31"
    assert d["audit"] == "baseline"
    assert d["audit-version"] == "v1.30"
    assert d["warn"] == "privileged"
    assert d["warn-version"] == "latest"
    ex = doc["plugins"][0]["configuration"]["exemptions"]
    assert ex["namespaces"] == ["kube-system", "monitoring"]
    assert ex["usernames"] == ["admin"]
    assert ex["runtimeClasses"] == ["kata"]


def _admission_expr():
    tasks = yaml.safe_load(open(f"{ROLE}/tasks/facts.yml", encoding="utf-8"))
    for t in tasks:
        for value in (t.get("ansible.builtin.set_fact") or {}).values():
            if isinstance(value, str) and "--admission-control-config-file" in value:
                return value
    raise AssertionError("facts.yml 缺少 --admission-control-config-file 参数表达式")


def _render_args(enabled):
    env = NativeEnvironment()
    env.filters["bool"] = _bool
    ctx = dict(
        kube_apiserver_args=[],
        kube_apiserver_enable_admission_plugins=["NodeRestriction", "PodSecurity"],
        kube_apiserver_disable_admission_plugins=[],
        kube_apiserver_enable_bootstrap_token_auth=True,
        kube_apiserver_encryption_enabled=False,
        kube_apiserver_audit_enabled=False,
        kube_apiserver_admission_config_enabled=enabled,
        kube_apiserver_admission_config_path="/etc/kubernetes/admission-config.yaml",
        kube_apiserver_extra_args=[],
    )
    expr = _admission_expr()
    tpl = expr if expr.lstrip().startswith("{{") else "{{ " + expr + " }}"
    return env.from_string(tpl).render(**ctx)


def facts_enabled():
    args = _render_args(True)
    assert any(a == "--admission-control-config-file=/etc/kubernetes/admission-config.yaml" for a in args), args
    # NodeRestriction must remain
    enable = [a for a in args if a.startswith("--enable-admission-plugins=")]
    assert enable, args
    assert "NodeRestriction" in enable[0]
    assert "PodSecurity" in enable[0]


def facts_disabled():
    args = _render_args(False)
    assert not [a for a in args if a.startswith("--admission-control-config-file")], args


MODES = {
    "render-default": render_default,
    "render-override": render_override,
    "facts-enabled": facts_enabled,
    "facts-disabled": facts_disabled,
}

if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in MODES:
        raise SystemExit(f"用法: {sys.argv[0]} {{{'|'.join(MODES)}}}")
    MODES[sys.argv[1]]()
    print(sys.argv[1], "ok")
