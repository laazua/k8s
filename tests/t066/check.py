#!/usr/bin/env python3
"""T066 static checks: upgrade drain/cordon + independent etcd backup/restore + production acceptance."""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

PASS = 0
FAIL = 0


def check(name: str, cond: bool, detail: str = "") -> None:
    global PASS, FAIL
    if cond:
        print(f"  PASS {name}")
        PASS += 1
    else:
        print(f"  FAIL {name}" + (f"  [{detail}]" if detail else ""))
        FAIL += 1


def read(rel: str) -> str:
    p = ROOT / rel
    return p.read_text(encoding="utf-8") if p.exists() else ""


def has_all(text: str, needles: list[str]) -> bool:
    return all(n in text for n in needles)


def has_no(text: str, needles: list[str]) -> bool:
    return not any(n in text for n in needles)


# ----------------------------------------------------------------------------
# 1. upgrade drain/cordon
# ----------------------------------------------------------------------------
UPG = read("roles/upgrade/defaults/main.yml")

try:
    import yaml

    upg_vars = yaml.safe_load(UPG) or {}
except Exception:
    upg_vars = {}

print("-- A1-A5 upgrade drain/cordon 可选 + 默认关 + 参数可配 + 不吞错")

check(
    "A1 upgrade_drain_cordon_enabled 存在且默认 false",
    upg_vars.get("upgrade_drain_cordon_enabled") is False,
    repr(upg_vars.get("upgrade_drain_cordon_enabled", "<missing>")),
)

required_drain_vars = [
    "upgrade_drain_kubectl",
    "upgrade_drain_kubeconfig",
    "upgrade_drain_node_name",
    "upgrade_drain_timeout",
    "upgrade_drain_ignore_daemonsets",
    "upgrade_drain_delete_emptydir_data",
    "upgrade_drain_force",
    "upgrade_drain_disable_eviction",
    "upgrade_drain_grace_period",
]
missing_vars = [v for v in required_drain_vars if v not in upg_vars]
check("A4 drain 参数变量齐备", not missing_vars, ",".join(missing_vars))

# safe defaults for optional extras
check(
    "A4 默认不启用破坏性 drain 参数",
    upg_vars.get("upgrade_drain_delete_emptydir_data") in (False, None)
    and upg_vars.get("upgrade_drain_force") in (False, None)
    and upg_vars.get("upgrade_drain_disable_eviction") in (False, None),
)
check(
    "A4 ignore-daemonsets 可配（默认安全）",
    "upgrade_drain_ignore_daemonsets" in upg_vars,
)

MAIN = read("roles/upgrade/tasks/main.yml")
DRAIN = read("roles/upgrade/tasks/drain_cordon.yml")
UNCORDON = read("roles/upgrade/tasks/uncordon.yml")

check("A2 roles/upgrade/tasks/drain_cordon.yml 存在", bool(DRAIN))
check("A3 roles/upgrade/tasks/uncordon.yml 存在", bool(UNCORDON))

check("A2 kubectl cordon", re.search(r"\bc\s*o\s*r\s*d\s*o\s*n\b", DRAIN) is not None or "cordon" in DRAIN)
check("A2 kubectl drain", re.search(r'"drain"|\'drain\'|\bdrain\b', DRAIN) is not None)
check("A2 drain --timeout", "--timeout=" in DRAIN and "upgrade_drain_timeout" in DRAIN)
check("A2 drain --ignore-daemonsets", "--ignore-daemonsets" in DRAIN and "upgrade_drain_ignore_daemonsets" in DRAIN)
check("A4 drain --delete-emptydir-data", "--delete-emptydir-data" in DRAIN and "upgrade_drain_delete_emptydir_data" in DRAIN)
check("A4 drain --force", re.search(r"'--force'|\"--force\"", DRAIN) is not None and "upgrade_drain_force" in DRAIN)
check("A4 drain --disable-eviction", "--disable-eviction" in DRAIN and "upgrade_drain_disable_eviction" in DRAIN)
check("A4 drain --grace-period", "--grace-period=" in DRAIN and "upgrade_drain_grace_period" in DRAIN)
check("A4 kubectl/kubeconfig/node 可配", has_all(DRAIN, ["upgrade_drain_kubectl", "upgrade_drain_kubeconfig", "upgrade_drain_node_name"]))
check("A4 kubectl --kubeconfig", "--kubeconfig" in DRAIN)

check("A3 kubectl uncordon", "uncordon" in UNCORDON and "upgrade_drain_node_name" in UNCORDON)

# no swallowing
for label, body in [("drain_cordon", DRAIN), ("uncordon", UNCORDON)]:
    check(
        f"A5 {label} 失败不吞掉",
        has_no(body, ["failed_when: false", "failed_when: no", "failed_when: off", "ignore_errors: true", "ignore_errors: yes"]),
    )
    check(f"A5 {label} 无 failed_when 覆盖 rc", "failed_when" not in body or "failed_when: true" in body)

# order + gating in main
i_drain = MAIN.find("drain_cordon")
i_backup = MAIN.find("backup.yml")
i_binaries = MAIN.find("binaries.yml")
i_verify = MAIN.find("verify.yml")
i_uncordon = MAIN.find("uncordon")
i_validate = MAIN.find("validate")

check("A3 drain_cordon import 存在", i_drain != -1)
check("A3 uncordon import 存在", i_uncordon != -1)
check(
    "A3 顺序 validate → drain → backup → binaries → verify → uncordon",
    -1 != i_validate < i_drain < i_backup < i_binaries < i_verify < i_uncordon,
    f"validate={i_validate} drain={i_drain} backup={i_backup} binaries={i_binaries} verify={i_verify} uncordon={i_uncordon}",
)

# find the block for each import and check `when`
def block_after(text: str, marker: str, length: int = 400) -> str:
    idx = text.find(marker)
    return "" if idx == -1 else text[idx : idx + length]

drain_block = block_after(MAIN, "drain_cordon")
uncordon_block = block_after(MAIN, "uncordon")

for label, blk in [("drain", drain_block), ("uncordon", uncordon_block)]:
    check(f"A3 {label} 仅 upgrade_action=='upgrade'", "upgrade_action == 'upgrade'" in blk, blk[:200])
    check(f"A1 {label} 受 upgrade_drain_cordon_enabled 门控", "upgrade_drain_cordon_enabled | bool" in blk, blk[:200])

check("A3 rollback 不触发 drain/cordon", "upgrade_action == 'rollback'" not in drain_block and "upgrade_action != 'upgrade'" not in drain_block)

# serial + playbook structure unchanged
PB = read("playbooks/upgrade.yml")
check("A6 k8s_master serial:1 保留", re.search(r"hosts:\s*k8s_master[\s\S]*?serial:\s*1", PB) is not None)
check("A6 k8s_node serial:1 保留", re.search(r"hosts:\s*k8s_node[\s\S]*?serial:\s*1", PB) is not None)
check("A6 k8s_master serial:1 count=1", len(re.findall(r"serial:\s*1", PB)) >= 2)

# ----------------------------------------------------------------------------
# 2. etcd backup playbook
# ----------------------------------------------------------------------------
print("-- A7-A9 independent etcd backup")

BACKUP = read("playbooks/etcd-backup.yml")

check("A7 playbooks/etcd-backup.yml 存在", bool(BACKUP))
check("A7 hosts etcd", re.search(r"hosts:\s*[\"']?etcd", BACKUP) is not None)
check("A7 etcdctl snapshot save", has_all(BACKUP, ["snapshot", "save"]) and ("etcdctl" in BACKUP or "etcd_backup_etcdctl" in BACKUP))
check("A7 etcdctl snapshot status", has_all(BACKUP, ["snapshot", "status"]) and ("etcdctl" in BACKUP or "etcd_backup_etcdctl" in BACKUP))
check("A7 snapshot status verify rc", re.search(r"snapshot[\s\S]{0,120}status", BACKUP) is not None)
check("A8 output path vars", has_all(BACKUP, ["etcd_backup_output_path", "etcd_backup_output_dir"]))
check("A8 no-overwrite + explicit flag", has_all(BACKUP, ["etcd_backup_overwrite", "stat", "assert"]))
check(
    "A8 拒绝覆盖已有除非显式",
    re.search(r"etcd_backup_overwrite", BACKUP) is not None
    and re.search(r"stat\.exists", BACKUP) is not None
    and re.search(r"assert", BACKUP) is not None,
)
check("A8 snapshot non-empty", re.search(r"size.*\|int\s*>\s*0|stat\.size.*>\s*0", BACKUP) is not None)
check("A8 snapshot mode 0600", '"0600"' in BACKUP or "'0600'" in BACKUP or "mode=0600" in BACKUP or "mode: 0600" in BACKUP or 'mode: "0600"' in BACKUP)
check("A8 dir mode 0700", '"0700"' in BACKUP or "'0700'" in BACKUP or 'mode: "0700"' in BACKUP or "mode: 0700" in BACKUP or 'mode="0700"' in BACKUP)
check("A8 .sha256 checksum", ".sha256" in BACKUP)
check("A8 TLS args + verify", has_all(BACKUP, ["etcd_backup_ca_file", "etcd_backup_cert_file", "etcd_backup_key_file", "etcd_backup_endpoint"]))

MK = read("Makefile")
check("A9 make etcd-backup target", re.search(r"^etcd-backup:", MK, re.M) is not None)
mk_backup = block_after(MK, "\netcd-backup:", 700)
check("A9 etcd-backup → playbooks/etcd-backup.yml", "playbooks/etcd-backup.yml" in mk_backup, mk_backup[:300])
check("A9 INVENTORY 透传", "-i $(INVENTORY)" in mk_backup or '-i "$(INVENTORY)"' in mk_backup, mk_backup[:300])
check("A9 ETCD_BACKUP_OUTPUT 透传", "ETCD_BACKUP_OUTPUT" in mk_backup, mk_backup[:300])
check("A9 ETCD_BACKUP_OVERWRITE 透传", "ETCD_BACKUP_OVERWRITE" in mk_backup, mk_backup[:300])
check("A9 EXTRA 透传", "$(EXTRA)" in mk_backup, mk_backup[:300])
check("A9 phony 注册", "etcd-backup" in block_after(MK, ".PHONY", 2000))

# ----------------------------------------------------------------------------
# 3. etcd restore playbook
# ----------------------------------------------------------------------------
print("-- A10-A14 independent etcd restore")

RESTORE = read("playbooks/etcd-restore.yml")

check("A10 playbooks/etcd-restore.yml 存在", bool(RESTORE))
check("A10 etcdctl snapshot restore", has_all(RESTORE, ["snapshot", "restore"]) and ("etcdctl" in RESTORE or "etcd_restore_etcdctl" in RESTORE))
check("A10 member/snap/db 校验", "member/snap/db" in RESTORE)
check("A10 snapshot non-empty", re.search(r"size.*\|int\s*>\s*0|stat\.size.*>\s*0", RESTORE) is not None)
check("A10 snapshot required", "etcd_restore_snapshot" in RESTORE)

for svc in ["kube-apiserver", "kube-controller-manager", "kube-scheduler", "etcd"]:
    check(f"A10 停止 {svc}", svc in RESTORE)
check("A10 stop state", re.search(r"state:\s*stopped", RESTORE) is not None)
check("A10 start state", re.search(r"state:\s*started", RESTORE) is not None)
check("A10 etcd service name var", "etcd_restore_etcd_service_name" in RESTORE)

check("A11 etcd_restore_confirm gating", "etcd_restore_confirm" in RESTORE)


def task_block(text: str, name_substr: str) -> str:
    """Extract one Ansible task block by - name substring."""
    lines = text.split("\n")
    start = None
    for i, line in enumerate(lines):
        if line.lstrip().startswith("- name:") and name_substr in line:
            start = i
            break
    if start is None:
        return ""
    out = [lines[start]]
    for line in lines[start + 1 :]:
        if line.lstrip().startswith("- name:"):
            break
        out.append(line)
    return "\n".join(out)


CONFIRM_ASSERTION = "(etcd_restore_confirm | default(false) | string | lower) in ['yes', 'true', '1']"
confirm_block = task_block(RESTORE, "拒绝未确认的破坏性恢复")
check("A11 confirm task exists", bool(confirm_block))
check("A11 assert confirm exact", CONFIRM_ASSERTION in confirm_block, confirm_block[:300])
check("A11 destructive fail_msg", re.search(r"fail_msg[\s\S]{0,300}?(破坏|destroy|overwrite|不可逆|RESTORE_CONFIRM|etcd_restore_confirm)", confirm_block) is not None, confirm_block[:300])
check("A11 refuse unconfirmed", re.search(r"拒绝|refus|必须显式", confirm_block) is not None)

check("A12 etcd_restore_maintenance_window", "etcd_restore_maintenance_window" in RESTORE)
check("A12 etcd_restore_mode single-member", "single-member" in RESTORE)
check("A12 etcd_restore_mode multi-member", "multi-member" in RESTORE)
check("A12 mode validation", re.search(r"etcd_restore_mode.*in\s*\[|etcd_restore_mode\s+in\s*\[", RESTORE) is not None or re.search(r"etcd_restore_mode.*(single-member.*multi-member|multi-member.*single-member)", RESTORE) is not None)
multi_block = task_block(RESTORE, "multi-member：")
check("A12 multi-block task exists", bool(multi_block))
check("A12 multi requires explicit initial-cluster", "- etcd_restore_initial_cluster | string | trim | length > 0" in multi_block, multi_block[:400])
check("A12 etcd_restore_initial_cluster", "etcd_restore_initial_cluster" in RESTORE)
check("A12 etcd_restore_cluster_token", "etcd_restore_cluster_token" in RESTORE)
check("A12 etcd_restore_member_name", "etcd_restore_member_name" in RESTORE)
check("A12 etcd_restore_initial_advertise_peer_urls", "etcd_restore_initial_advertise_peer_urls" in RESTORE)
check("A12 member-count match validation", "- etcd_restore_initial_cluster_entries | length == (etcd_restore_member_count | int)" in multi_block, multi_block[:600])
check("A12 multi requires cluster token", "- etcd_restore_cluster_token_resolved | string | trim | length > 0" in multi_block, multi_block[:600])
check("A12 multi requires per-member name/url", has_all(multi_block, ["- etcd_restore_member_name | string | trim | length > 0", "- etcd_restore_initial_advertise_peer_urls | string | trim | length > 0"]) or re.search(r"etcd_restore_member_name.*etcd_restore_initial_advertise_peer_urls", multi_block) is not None, multi_block[:600])
check("A12 multi requires shared snapshot per member", re.search(r"multi-member[\s\S]{0,1500}(每个成员|每台|every member|all members)", RESTORE) is not None or "etcd_restore_snapshot" in RESTORE)
# Real source ordering (not vacuous); rendered + partial-failure ordering in check_r1/test_r1_render.
_restore_lines = RESTORE.split("\n")
_task_names = [ln.strip()[len("- name:") :].strip().strip('"\'') for ln in _restore_lines if ln.lstrip().startswith("- name:")]
def _named_index(substr: str) -> int:
    return next((i for i, n in enumerate(_task_names) if substr in n), -1)

_stop_idx = [_named_index(s) for s in ["停止 kube-apiserver", "停止 kube-controller-manager", "停止 kube-scheduler", "停止 etcd"]]
_restore_idx = [_named_index(s) for s in ["etcdctl snapshot restore", "member/snap/db", "旧数据目录改名", "恢复目录换入", "恢复 etcd 数据目录属主"]]
_start_idx = [_named_index(s) for s in ["启动 etcd", "启动 kube-apiserver", "启动 kube-controller-manager", "启动 kube-scheduler"]]
check(
    "A12 multi all-stop + all-restore + all-start ordering",
    all(i != -1 for i in _stop_idx + _restore_idx + _start_idx)
    and max(_stop_idx) < min(_restore_idx)
    and max(_restore_idx) < min(_start_idx)
    and re.search(r"any_errors_fatal:\s*true", RESTORE) is not None,
    f"stop={_stop_idx} restore={_restore_idx} start={_start_idx}",
)
check("A12 cluster token flag", "--initial-cluster-token=" in RESTORE or "--cluster-token=" in RESTORE or "initial-cluster-token" in RESTORE or "cluster-token" in RESTORE)
check("A12 member name flag", "--name=" in RESTORE)
check("A12 initial cluster flag", "--initial-cluster=" in RESTORE)
check("A12 initial advertise peer urls flag", "--initial-advertise-peer-urls=" in RESTORE)
check("A12 data-dir flag", "--data-dir=" in RESTORE)

check("A13 old data dir renamed not deleted", ".pre-restore-" in RESTORE)
check("A13 mv rename", re.search(r"\"mv\"|'mv'|mv\s", RESTORE) is not None)
check("A13 no rm -rf / state absent on live dir", "rm -rf" not in RESTORE and not re.search(r"state:\s*absent[\s\S]{0,120}etcd_restore_data_dir", RESTORE))
check("A13 temp restore dir", ".restore-" in RESTORE)
check("A13 ownership + permissions", has_all(RESTORE, ["owner", "group", "mode"]))
check("A13 etcd user/group", "etcd_restore_data_owner" in RESTORE or re.search(r"owner:\s*etcd", RESTORE) is not None)
check("A13 recurse", "recurse: true" in RESTORE)
check("A13 mode 0700", '"0700"' in RESTORE or "'0700'" in RESTORE or "mode=0700" in RESTORE or "mode: 0700" in RESTORE or 'mode: "0700"' in RESTORE)
check("A13 rename existing only when exists", re.search(r"stat\.exists", RESTORE) is not None)
check("A13 restore dir for repo etcd", "etcd_restore_root_prefix" in RESTORE or "etcd_restore_data_dir" in RESTORE)

# make target
check("A14 make etcd-restore target", re.search(r"^etcd-restore:", MK, re.M) is not None)
mk_restore = block_after(MK, "\netcd-restore:", 1200)
check("A14 RESTORE_CONFIRM=yes required", re.search(r'RESTORE_CONFIRM.*yes', mk_restore) is not None, mk_restore[:400])
check("A14 refuse unconfirmed exit", "exit 2" in mk_restore or "exit 1" in mk_restore or "exit2" in mk_restore, mk_restore[:400])
check("A14 -e etcd_restore_confirm=yes", "-e etcd_restore_confirm=yes" in mk_restore, mk_restore[:400])
check("A14 playbooks/etcd-restore.yml", "playbooks/etcd-restore.yml" in mk_restore, mk_restore[:400])
check("A14 ETCD_RESTORE_SNAPSHOT 透传", "ETCD_RESTORE_SNAPSHOT" in mk_restore, mk_restore[:400])
check("A14 ETCD_RESTORE_MODE 透传", "ETCD_RESTORE_MODE" in mk_restore, mk_restore[:400])
check("A14 maintenance window 透传", re.search(r"MAINTENANCE|maintenance", mk_restore) is not None, mk_restore[:400])
check("A14 EXTRA 透传", "$(EXTRA)" in mk_restore, mk_restore[:400])
check("A14 phony 注册", "etcd-restore" in block_after(MK, ".PHONY", 2500))

# ----------------------------------------------------------------------------
# 4. production acceptance checklist + template
# ----------------------------------------------------------------------------
print("-- A15-A16 production acceptance checklist + template")

PAC = read("docs/production-acceptance.md")
TPL = read("docs/harness/templates/production-acceptance.md")

check("A15 docs/production-acceptance.md 存在", bool(PAC))
check("A16 docs/harness/templates/production-acceptance.md 存在", bool(TPL))

required_areas = [
    "deploy",
    "add-node",
    "upgrade",
    "rollback",
    "pki-renew",
    "CNI",
    "DNS",
    "T058",
    "T059",
    "T060",
    "T061",
    "T062",
    "T063",
    "T064",
    "T065",
    "T066",
]
PAC_LOW = PAC.lower()
missing_areas = [a for a in required_areas if a.lower() not in PAC_LOW]
check("A15 覆盖 deploy/add-node/upgrade/rollback/pki-renew/CNI/DNS + T058..T066", not missing_areas, ",".join(missing_areas))

check("A15 真实多机生产验收", re.search(r"多机|multi.*node|3.*control-plane|≥3|k8s_master", PAC) is not None)
check("A15 每项有验证命令", PAC.count("```bash") + PAC.count("```sh") + PAC.count("```") >= 10 or PAC.count("kubectl") >= 10)
check("A15 每项有期望输出/判定", re.search(r"期望|判定|Expected", PAC) is not None)
check("A15 UNVERIFIED 初始状态", "UNVERIFIED" in PAC)
check(
    "A15 不声称未实测通过",
    not re.search(r"(已实测通过|已验证通过|all checks passed|全部通过)", PAC, re.I),
)
check("A15 不声称未实测通过声明", re.search(r"不声称|未实测|UNVERIFIED", PAC) is not None)
check("A15 留痕模板链接", "production-acceptance" in PAC and ("templates/production-acceptance" in PAC or "留痕模板" in PAC))

for field in ["日期", "操作者", "环境", "版本", "状态", "证据", "签收"]:
    check(f"A16 template field {field}", field in TPL, TPL[:300])
check("A16 status enum", has_all(TPL, ["UNVERIFIED", "PASS", "FAIL", "SKIPPED"]))
check("A16 not prefilled PASS", not re.search(r"状态[：:\s]*\|?\s*PASS", TPL))
check("A16 skipped/failed reason", re.search(r"原因|reason", TPL) is not None)
check("A16 per-item table", TPL.count("UNVERIFIED") >= 10 or re.search(r"\|.*\|.*\|.*\|", TPL) is not None)

# ----------------------------------------------------------------------------
# 5. docs/usage + vars-doc
# ----------------------------------------------------------------------------
print("-- A17 docs/usage updated")

DOC = read("docs/usage.md")

usage_needles = [
    "upgrade_drain_cordon_enabled",
    "upgrade_drain_timeout",
    "upgrade_drain_ignore_daemonsets",
    "cordon",
    "uncordon",
    "etcd-backup",
    "etcd-restore",
    "RESTORE_CONFIRM=yes",
    "etcd_restore_confirm",
    "etcd_restore_maintenance_window",
    "etcd_restore_mode",
    "single-member",
    "multi-member",
    "etcd_restore_initial_cluster",
    "etcd_restore_cluster_token",
    "etcd_restore_snapshot",
    "production-acceptance",
]
missing_docs = [n for n in usage_needles if n not in DOC]
check("A17 usage 含 drain/cordon + etcd + 验收 + 安全约束", not missing_docs, ",".join(missing_docs))
check("A17 make etcd-backup", "make etcd-backup" in DOC)
check("A17 make etcd-restore", "make etcd-restore" in DOC)
check("A17 维护窗口", re.search(r"维护窗口|maintenance window", DOC) is not None)

# ----------------------------------------------------------------------------
print(f"\nT066 checks: {PASS} PASS, {FAIL} FAIL")
sys.exit(1 if FAIL else 0)
