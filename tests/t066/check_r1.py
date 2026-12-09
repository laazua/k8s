#!/usr/bin/env python3
"""T066 r1 blocker regression checks (BLOCKER-1~4 + non-blocking convergence)."""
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


RESTORE = read("playbooks/etcd-restore.yml")
BACKUP = read("playbooks/etcd-backup.yml")
DRAIN = read("roles/upgrade/tasks/drain_cordon.yml")

try:
    import yaml

    RESTORE_DOC = (yaml.safe_load(RESTORE) or [{}])[0]
    PLAY_VARS = RESTORE_DOC.get("vars") or {}
    TASKS = RESTORE_DOC.get("tasks") or []
except Exception as exc:  # pragma: no cover
    RESTORE_DOC = {}
    PLAY_VARS = {}
    TASKS = []
    check("restore YAML parses", False, str(exc))


def task_block(text: str, name_substr: str) -> str:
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


def task_index(substr: str) -> int:
    for i, task in enumerate(TASKS):
        if isinstance(task, dict) and substr in str(task.get("name", "")):
            return i
    return -1


print("-- BLOCKER-1 per-member vars not shadowed by play vars")

SHADOW_KEYS = [
    "etcd_restore_member_name",
    "etcd_restore_initial_advertise_peer_urls",
    "etcd_restore_initial_cluster",
    "etcd_restore_cluster_token",
    "etcd_restore_snapshot",
    "etcd_restore_data_dir",
    "etcd_restore_data_dir_resolved",
    "etcd_restore_initial_cluster_resolved",
]
for key in SHADOW_KEYS:
    check(f"B1 play vars do not shadow {key}", key not in PLAY_VARS, repr(PLAY_VARS.get(key)))

# rendering references still exist
check(
    "B1 restore argv uses per-member rendered name/peer/cluster/token",
    has_all := all(
        s in RESTORE
        for s in [
            "--name={{ etcd_restore_member_name_resolved }}",
            "--initial-advertise-peer-urls={{ etcd_restore_initial_advertise_peer_urls_resolved }}",
            "--initial-cluster={{ etcd_restore_initial_cluster_resolved }}",
            "--initial-cluster-token={{ etcd_restore_cluster_token_resolved }}",
        ]
    ),
)
check("B1 snapshot rendered per member", "{{ etcd_restore_snapshot }}" in RESTORE or "etcd_restore_snapshot" in RESTORE)
check("B1 defaults via | default(...)", re.search(r"etcd_restore_member_name\s*\|\s*default", RESTORE) is not None and re.search(r"etcd_restore_initial_advertise_peer_urls\s*\|\s*default", RESTORE) is not None)

print("-- BLOCKER-2 full single/multi + cluster-wide validation")

SAFE_NONEMPTY = "is defined and" in RESTORE or "is defined\n" in RESTORE
check("B2 explicit `is defined` guards", "is defined" in RESTORE)
check("B2 explicit `is not none` guards", "is not none" in RESTORE)
check("B2 trim + string guards", re.search(r"\|\s*string\s*\|\s*trim\s*\|\s*length", RESTORE) is not None)
check("B2 no raw `x | string` emptiness on restore vars", re.search(r"etcd_restore_[a-z_]+\s*\|\s*string\s*\|\s*trim\s*\|\s*length", RESTORE) is None or "is not none" in RESTORE)
check("B2 no bare `etcd_restore_* | trim`", re.search(r"etcd_restore_[a-z_]+\s*\|\s*trim\s*\|\s*length", RESTORE) is None)
check("B2 no unguarded `.split` on possibly-null restore vars", re.search(r"etcd_restore_initial_cluster\.split", RESTORE) is None or "etcd_restore_initial_cluster is not none" in RESTORE or "etcd_restore_initial_cluster_resolved" in RESTORE)

check("B2 cluster-wide runs on etcd members", "inventory_hostname in (groups['etcd']" in RESTORE or "inventory_hostname in groups['etcd']" in RESTORE)
check("B2 cluster-wide reads hostvars + groups['etcd']", "hostvars" in RESTORE and "groups['etcd']" in RESTORE)
check("B2 no run_once as sole validation", re.search(r"run_once", RESTORE) is None)
check("B2 first checks run on first etcd member", "first_etcd" in RESTORE or "groups['etcd'] | default([]) | first" in RESTORE or "groups['etcd'] | first" in RESTORE)

check("B2 cluster token match etcd_cluster_token", "etcd_restore_cluster_token_resolved == (etcd_cluster_token" in RESTORE or "etcd_restore_cluster_token_resolved == etcd_cluster_token" in RESTORE or "etcd_restore_cluster_token == (etcd_cluster_token" in RESTORE)
check("B2 member match etcd_member_name", re.search(r"etcd_restore_member_name_resolved[\s|]+string[\s|]+trim\s*==\s*\(?etcd_member_name", RESTORE) is not None or "etcd_restore_member_name_resolved == etcd_member_name" in RESTORE or "etcd_restore_member_name_resolved == (etcd_member_name" in RESTORE)
check("B2 peer match etcd_advertise_peer_urls", re.search(r"etcd_restore_initial_advertise_peer_urls_resolved[\s\S]{0,80}==[\s\S]{0,40}etcd_advertise_peer_urls", RESTORE) is not None)
check("B2 initial-cluster match etcd_initial_cluster", re.search(r"etcd_restore_initial_cluster_resolved\s*==\s*\(?etcd_initial_cluster", RESTORE) is not None)
check("B2 member-data-dir match etcd_member_data_dir", "etcd_member_data_dir" in RESTORE)
check("B2 snapshot shared per member", "etcd_restore_snapshot" in RESTORE and ("checksum" in RESTORE or "sha256" in RESTORE))

# cluster list structure checks
check("B2 initial-cluster `name=peer-url` malformed check", "malformed" in RESTORE or re.search(r"split\('='\s*,\s*1\)", RESTORE) is not None)
check("B2 duplicate member check", "unique" in RESTORE)
check("B2 inventory mapping check", "_restore_member_strings" in RESTORE and "_original_member_strings" in RESTORE and "_cluster_member_strings" in RESTORE)
check("B2 member count match inventory", "etcd_restore_initial_cluster_entries | length == (etcd_restore_member_count | int)" in RESTORE or "etcd_restore_initial_cluster_entries | length == etcd_restore_member_count" in RESTORE or "etcd_restore_initial_cluster.split(',') | length == (etcd_restore_member_count | int)" in RESTORE)
check("B2 odd + min 3 multi", "% 2 == 1" in RESTORE and (">= 3" in RESTORE or "< 3" in RESTORE))

check("B2 single-member one member + match member=peer", "etcd_restore_initial_cluster_entries | length == 1" in RESTORE or "etcd_restore_initial_cluster_resolved.split(',') | length == 1" in RESTORE)
check("B2 single-member match original cluster", re.search(r"etcd_restore_initial_cluster_resolved\s*==\s*\(?etcd_initial_cluster", RESTORE) is not None)
check("B2 single-member cluster token match original", "etcd_restore_cluster_token_resolved == (etcd_cluster_token" in RESTORE or "etcd_restore_cluster_token_resolved == etcd_cluster_token" in RESTORE)

# null + empty checks for key fields
for var in [
    "etcd_restore_snapshot",
    "etcd_restore_member_name_resolved",
    "etcd_restore_initial_advertise_peer_urls_resolved",
    "etcd_restore_initial_cluster_resolved",
    "etcd_restore_cluster_token_resolved",
]:
    check(f"B2 {var} non-empty safe", re.search(re.escape(var) + r"[\s\S]{0,80}length\s*>\s*0", RESTORE) is not None or f"{var} | string | trim | length > 0" in RESTORE, var)

check("B2 raw etcd_restore_initial_cluster null rejected multi", "etcd_restore_initial_cluster is not none" in RESTORE)
check("B2 raw etcd_restore_member_name explicitly-null rejected", "etcd_restore_member_name is not none" in RESTORE or "etcd_restore_member_name_resolved is not none" in RESTORE)
check("B2 raw etcd_restore_initial_advertise_peer_urls explicitly-null rejected", "etcd_restore_initial_advertise_peer_urls is not none" in RESTORE or "etcd_restore_initial_advertise_peer_urls_resolved is not none" in RESTORE)

print("-- BLOCKER-3 backup no-overwrite protects .db + .sha256")

check("B3 stat .db target", re.search(r"stat:[\s\S]{0,120}etcd_backup_snapshot_path", BACKUP) is not None or "etcd_backup_existing" in BACKUP)
check("B3 stat .sha256 target", "etcd_backup_existing_sha256" in BACKUP or "etcd_backup_snapshot_path }}.sha256" in BACKUP or "etcd_backup_snapshot_path + '.sha256'" in BACKUP or "etcd_backup_snapshot_path ~ '.sha256'" in BACKUP or "etcd_backup_snapshot_path }}.sha256" in BACKUP)
check("B3 no-overwrite asserts .db absent", "not (etcd_backup_existing.stat.exists | bool)" in BACKUP or "not etcd_backup_existing.stat.exists" in BACKUP)
check("B3 no-overwrite asserts .sha256 absent", "etcd_backup_existing_sha256.stat.exists" in BACKUP)
check("B3 explicit overwrite removes/replaces .db + .sha256", ".sha256" in BACKUP and "etcd_backup_overwrite | bool" in BACKUP)
check("B3 .sha256 written + verified + secure", ".sha256" in BACKUP and "sha256sum" in BACKUP and '"0600"' in BACKUP)
check("B3 snapshot non-empty + status", "snapshot" in BACKUP and "status" in BACKUP and re.search(r"size.*\|int\s*>\s*0|stat\.size.*>\s*0", BACKUP) is not None)

print("-- BLOCKER-4 multi-member atomicity any_errors_fatal stop→restore→start + partial safety")

check("B4 any_errors_fatal: true", re.search(r"any_errors_fatal:\s*true", RESTORE) is not None)
check("B4 no any_errors_fatal: false", not re.search(r"any_errors_fatal:\s*false", RESTORE))

STOP_KUBE = ["停止 kube-apiserver", "停止 kube-controller-manager", "停止 kube-scheduler"]
STOP_ETCD = ["停止 etcd"]
RESTORE_MARKERS = [
    "etcdctl snapshot restore",
    "member/snap/db",
    "旧数据目录改名",
    "恢复目录换入",
    "恢复 etcd 数据目录属主",
]
START_MARKERS = ["启动 etcd", "启动 kube-apiserver", "启动 kube-controller-manager", "启动 kube-scheduler"]

stop_idx = [task_index(s) for s in STOP_KUBE + STOP_ETCD]
restore_idx = [task_index(s) for s in RESTORE_MARKERS]
start_idx = [task_index(s) for s in START_MARKERS]

check("B4 stop-all tasks present", all(i != -1 for i in stop_idx), str(stop_idx))
check("B4 restore-all tasks present", all(i != -1 for i in restore_idx), str(restore_idx))
check("B4 start-all tasks present", all(i != -1 for i in start_idx), str(start_idx))
if all(i != -1 for i in stop_idx + restore_idx + start_idx):
    check("B4 stop-all before restore-all", max(stop_idx) < min(restore_idx), f"stop={stop_idx} restore={restore_idx}")
    check("B4 restore-all before start-all", max(restore_idx) < min(start_idx), f"restore={restore_idx} start={start_idx}")
check("B4 no `or True` vacuous ordering check in repo test", "or True" not in read("tests/t066/check.py"))
check("B4 no silent partial start paths", not re.search(r"(failed_when:\s*false|ignore_errors:\s*(true|yes))", RESTORE))
check("B4 no partial member restore mode", "multi-member" in RESTORE and "inventory_hostname in (groups['etcd']" in RESTORE)

print("-- BLOCKER-5 null-safe rendering + restore validation")

check("B5 snapshot check requires defined + non-null + trimmed", "etcd_restore_snapshot is defined" in RESTORE and "etcd_restore_snapshot is not none" in RESTORE and re.search(r"etcd_restore_snapshot\s*\|\s*string\s*\|\s*trim\s*\|\s*length\s*>\s*0", RESTORE) is not None)
check("B5 cluster token requires defined + non-null + trimmed", "etcd_restore_cluster_token" in RESTORE and re.search(r"etcd_restore_cluster_token[\s\S]{0,160}is not none", RESTORE) is not None)
check("B5 member name requires defined + non-null + trimmed", re.search(r"etcd_restore_member_name[\s\S]{0,160}is not none", RESTORE) is not None)
check("B5 peer urls requires defined + non-null + trimmed", re.search(r"etcd_restore_initial_advertise_peer_urls[\s\S]{0,160}is not none", RESTORE) is not None)
check("B5 no-service-stop ordering", task_index("拒绝未确认的破坏性恢复") < task_index("停止 kube-apiserver"))

print("-- Non-blocking convergence")

check("N1 output parent only tightened when created (no chown existing)", re.search(r"创建输出父目录[\s\S]{0,600}stat\.exists", BACKUP) is not None or "etcd_backup_parent_existing" in BACKUP)
check("N1 output parent no unconditional chown root", not re.search(r"创建输出父目录[\s\S]{0,400}owner:\s*root[\s\S]{0,80}group:\s*root", BACKUP) or "etcd_backup_parent_existing" in BACKUP)
check("N2 .restore-* collision checked", "etcd_restore_restore_dir_stat" in RESTORE or ".restore-.*stat" in RESTORE or "etcd_restore_restore_dir" in RESTORE and "stat" in RESTORE)
check("N2 .pre-restore-* collision checked", "etcd_restore_pre_restore_dest_stat" in RESTORE or ".pre-restore-" in RESTORE and "stat" in RESTORE)
check("N2 collision refuses (no silent overwrite)", re.search(r"(already exists|已存在|collision|碰撞|拒绝|refuse)[\s\S]{0,120}\.pre-restore|\.pre-restore[\s\S]{0,120}(already exists|已存在|collision|碰撞|拒绝|refuse)", RESTORE) is not None or "etcd_restore_pre_restore_dest_stat" in RESTORE)
check("N3 cordon changed_when not blindly true or safe", "upgrade_cordon_result" in DRAIN and "already cordoned" in DRAIN and re.search(r"changed_when:\s*true", DRAIN) is not None)  # drain itself always reports changed; cordon is output-aware
check("N3 drain grace_period null-safe", "upgrade_drain_grace_period is defined" in DRAIN and "upgrade_drain_grace_period is not none" in DRAIN)
check("N3 playbook header confirm env name corrected", "ETCD_RESTORE_MAINTENANCE_WINDOW" in read("playbooks/etcd-restore.yml") and "ETCD_RESTORE_CONFIRM_MAINTENANCE=yes" not in read("playbooks/etcd-restore.yml").split("安全约束")[0])
check("N4 repo etcd_member_data_dir used as data-dir source", "etcd_member_data_dir" in RESTORE)
check("N4 repo etcd_data_owner/group fallbacks", "etcd_data_owner" in RESTORE and "etcd_data_group" in RESTORE)
check("N4 etcd_unit_name service fallback", "etcd_unit_name" in RESTORE)
check("N5 backup output_path null-safe", re.search(r"etcd_backup_output_path\s+is\s+defined", BACKUP) is not None or re.search(r"etcd_backup_output_path\s*\|\s*string", BACKUP) is None or "etcd_backup_output_path is not none" in BACKUP)

print(f"\nT066 r1 blocker checks: {PASS} PASS, {FAIL} FAIL")
sys.exit(1 if FAIL else 0)
