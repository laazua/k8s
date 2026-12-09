#!/usr/bin/env python3
"""校验 encryption-config 模板的 provider/key 顺序（轮换与回滚语义）。"""
import sys
import yaml
from jinja2 import Environment, FileSystemLoader

mode = sys.argv[1]
env = Environment(loader=FileSystemLoader("roles/kube-apiserver/templates"))
# Ansible 的 bool filter 不在原生 jinja2 中，按 Ansible 语义近似注册
env.filters["bool"] = lambda v: v if isinstance(v, bool) else str(v).strip().lower() in ("1", "true", "yes", "on", "y", "t")
tpl = env.get_template("encryption-config.yaml.j2")
out = tpl.render(
    kube_apiserver_encryption_provider="aescbc",
    kube_apiserver_encryption_identity_fallback=True,
    kube_apiserver_encryption_identity_first=(mode == "rollback"),
    kube_apiserver_encryption_keys_effective=[
        {"name": "newkey", "secret": "bmV3a2V5MTIzNDU2Nzg5MDEyMzQ1Njc4OTAxMjM0NTY="},
        {"name": "oldkey", "secret": "b2xka2V5MTIzNDU2Nzg5MDEyMzQ1Njc4OTAxMjM0NTY="},
    ],
)
providers = yaml.safe_load(out)["resources"][0]["providers"]
names = [next(iter(p)) for p in providers]
if mode == "rotate":
    assert names == ["aescbc", "identity"], f"rotate providers: {names}"
    keys = [k["name"] for k in providers[0]["aescbc"]["keys"]]
    assert keys == ["newkey", "oldkey"], f"rotate keys: {keys}"
else:
    assert names == ["identity", "aescbc"], f"rollback providers: {names}"
    assert providers[1]["aescbc"]["keys"][0]["name"] == "newkey"
print(f"{mode} ok")
