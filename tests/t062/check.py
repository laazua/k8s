#!/usr/bin/env python3
"""T062 静态/渲染断言：kubelet-certificate-authority 默认启用、可配置。"""
import sys, yaml
from jinja2.nativetypes import NativeEnvironment

ROLE = "roles/kube-apiserver"
FLAG = "--kubelet-certificate-authority="


def _bool(v):
    return v if isinstance(v, bool) else str(v).strip().lower() in ("1", "true", "yes", "on", "y", "t")


def load_defaults():
    return yaml.safe_load(open(f"{ROLE}/defaults/main.yml", encoding="utf-8"))


def required():
    defaults = open(f"{ROLE}/defaults/main.yml", encoding="utf-8").read()
    validate = open(f"{ROLE}/tasks/validate.yml", encoding="utf-8").read()
    # 变量必须被 required_files 或 validate 显式覆盖（自定义路径时也能 fail-fast）
    assert ("kube_apiserver_kubelet_certificate_authority" in defaults), "defaults 缺少变量"
    in_required = "kube_apiserver_kubelet_certificate_authority" in defaults.split("kube_apiserver_required_files:")[1] if "kube_apiserver_required_files:" in defaults else False
    in_validate = "kube_apiserver_kubelet_certificate_authority" in validate
    assert in_required or in_validate, "kubelet CA 未被 required_files/validate 覆盖"


def _facts_expr():
    tasks = yaml.safe_load(open(f"{ROLE}/tasks/facts.yml", encoding="utf-8"))
    # flag may be in base args list item or in conditional append expression
    for t in tasks:
        sf = t.get("ansible.builtin.set_fact") or {}
        for key, value in sf.items():
            if isinstance(value, str) and FLAG in value:
                return key, value
            if isinstance(value, list):
                for item in value:
                    if isinstance(item, str) and FLAG in item:
                        # return a synthetic expression that builds the list
                        return key, value
    raise AssertionError("facts.yml 缺少 --kubelet-certificate-authority")


def _render_args(kubelet_ca):
    key, val = _facts_expr()
    env = NativeEnvironment()
    env.filters["bool"] = _bool
    ctx = dict(
        kube_apiserver_args=[
            "--advertise-address=10.0.0.1",
            "--kubelet-client-certificate=/etc/kubernetes/pki/apiserver-kubelet-client.crt",
            "--kubelet-client-key=/etc/kubernetes/pki/apiserver-kubelet-client.key",
        ],
        kube_apiserver_kubelet_certificate_authority=kubelet_ca,
        kube_apiserver_kubelet_client_certificate="/etc/kubernetes/pki/apiserver-kubelet-client.crt",
        kube_apiserver_kubelet_client_key="/etc/kubernetes/pki/apiserver-kubelet-client.key",
        kube_apiserver_kubelet_preferred_address_types="InternalIP,ExternalIP,Hostname",
        kube_apiserver_enable_admission_plugins=["NodeRestriction"],
        kube_apiserver_disable_admission_plugins=[],
        kube_apiserver_enable_bootstrap_token_auth=True,
        kube_apiserver_audit_enabled=False,
        kube_apiserver_encryption_enabled=False,
        kube_apiserver_extra_args=[],
    )
    if isinstance(val, list):
        # base list: render each item
        out = []
        for item in val:
            tpl = item if item.lstrip().startswith("{{") else ("{{ " + item + " }}" if "{{" in item else item)
            rendered = env.from_string(tpl).render(**ctx) if "{{" in tpl else item
            out.append(rendered)
        return out
    # string expression
    tpl = val if val.lstrip().startswith("{{") else "{{ " + val + " }}"
    return env.from_string(tpl).render(**ctx)


def render_default():
    args = _render_args("/etc/kubernetes/pki/ca.crt")
    matches = [a for a in args if isinstance(a, str) and a.startswith(FLAG)]
    assert matches == [FLAG + "/etc/kubernetes/pki/ca.crt"], f"unexpected: {matches} all={args}"


def render_disabled():
    args = _render_args("")
    matches = [a for a in args if isinstance(a, str) and a.startswith(FLAG)]
    assert matches == [], f"置空后仍渲染: {matches}"


MODES = {
    "required": required,
    "render-default": render_default,
    "render-disabled": render_disabled,
}

if __name__ == "__main__":
    if len(sys.argv) != 2 or sys.argv[1] not in MODES:
        raise SystemExit(f"用法: {sys.argv[0]} {{{'|'.join(MODES)}}}")
    MODES[sys.argv[1]]()
    print(sys.argv[1], "ok")
