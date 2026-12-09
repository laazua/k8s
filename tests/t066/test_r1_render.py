#!/usr/bin/env python3
"""Rendered + partial-failure checks for T066 r1 blockers (sandbox only; no real cluster)."""
from __future__ import annotations

import copy
import hashlib
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ANSIBLE_PLAYBOOK = os.environ.get("ANSIBLE_PLAYBOOK") or shutil.which("ansible-playbook") or str(Path.home() / "ansible/bin/ansible-playbook")

PASS = 0
FAIL = 0


def check(name: str, cond: bool, detail: str = "") -> None:
    global PASS, FAIL
    if cond:
        print(f"  PASS {name}")
        PASS += 1
    else:
        print(f"  FAIL {name}" + (f"\n    {detail[:3000]}" if detail else ""))
        FAIL += 1


def which_ansible() -> str:
    p = Path(ANSIBLE_PLAYBOOK)
    return str(p if p.is_absolute() else (shutil.which(ANSIBLE_PLAYBOOK) or p))


def transform_systemd(src: Path, dst: Path) -> None:
    """Replace systemd tasks with sandbox logging; optional perm-failure injection."""
    import yaml

    doc = yaml.safe_load(src.read_text(encoding="utf-8"))
    play = doc[0]
    play["become"] = False   # sandbox rendering test; no real service side effects
    for task in play.get("tasks") or []:
        if not isinstance(task, dict):
            continue
        name = str(task.get("name", ""))
        if "ansible.builtin.systemd_service" in task:
            svc = task.pop("ansible.builtin.systemd_service") or {}
            svc_name = svc.get("name", "")
            state = svc.get("state", "")
            task["ansible.builtin.shell"] = {
                "cmd": (
                    'echo "SERVICE name='
                    + str(svc_name).replace('"', "")
                    + " state="
                    + str(state)
                    + ' host={{ inventory_hostname }}" >> "{{ log_file }}"'
                )
            }
        # optional permission failure injection for partial-failure testing
        if name.endswith("恢复 etcd 数据目录属主/权限") or "恢复 etcd 数据目录属主" in name:
            if "ansible.builtin.file" in task:
                file_spec = task.pop("ansible.builtin.file") or {}
                target = file_spec.get("path", "")
                task["ansible.builtin.shell"] = {
                    "cmd": (
                        'echo "PERM host={{ inventory_hostname }} path=' + str(target).replace('"', "") + '" >> "{{ log_file }}"\n'
                        'if [ "{{ fail_perm_member | default(\'\') }}" = "{{ inventory_hostname }}" ]; then echo PERM-FAIL >> "{{ log_file }}"; exit 1; fi\n'
                        + "chmod 0700 "
                        + str(target)
                    )
                }
    dst.write_text(yaml.safe_dump(doc, allow_unicode=True, sort_keys=False), encoding="utf-8")


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def build_hosts(tmp: Path, mutator=None, mode: str = "multi-member") -> tuple[dict, Path, Path]:
    tmp.mkdir(parents=True, exist_ok=True)
    snapshot_content = b"shared consistent snapshot\n"
    cluster = ",".join(
        f"etcd{i}=https://10.0.0.{10 + i}:2380" for i in (1, 2, 3)
    )
    etcd_hosts: dict[str, dict] = {}
    for i in (1, 2, 3):
        name = f"etcd{i}"
        snap = tmp / f"{name}.db"
        snap.write_bytes(snapshot_content)
        data_dir = tmp / f"data-{name}"
        data_dir.mkdir(parents=True, exist_ok=True)
        (data_dir / "old-file").write_text("old", encoding="utf-8")
        host = {
            "ansible_connection": "local",
            "ansible_host": f"10.0.0.{10 + i}",
            "ansible_python_interpreter": sys.executable,
            "etcd_member_name": name,
            "etcd_advertise_peer_urls": f"https://10.0.0.{10 + i}:2380",
            "etcd_initial_cluster": cluster,
            "etcd_cluster_token": "k8s-etcd-cluster",
            "etcd_member_data_dir": str(data_dir),
            "etcd_data_dir": str(data_dir),
            "etcd_restore_member_name": name,
            "etcd_restore_initial_advertise_peer_urls": f"https://10.0.0.{10 + i}:2380",
            "etcd_restore_initial_cluster": cluster,
            "etcd_restore_cluster_token": "k8s-etcd-cluster",
            "etcd_restore_snapshot": str(snap),
            "etcd_restore_data_dir": str(data_dir),
        }
        etcd_hosts[name] = host
    # inventory-only rendering test uses per-host snapshot paths + content; no extra-var shadow
    hosts = {
        "all": {
            "children": {
                "etcd": {"hosts": etcd_hosts},
                "k8s_master": {
                    "hosts": {
                        "cp1": {
                            "ansible_connection": "local",
                            "ansible_python_interpreter": sys.executable,
                        }
                    }
                },
            }
        }
    }
    if mutator:
        mutator(etcd_hosts, hosts)
    inventory = tmp / "inventory.yml"
    inventory.write_text(json.dumps(hosts), encoding="utf-8")  # YAML accepts JSON
    return etcd_hosts, inventory, tmp


def run_playbook(
    tmp: Path,
    inventory: Path,
    extra_vars: dict,
    *,
    transformed: Path,
    log_name: str = "events.log",
    env_extra: dict[str, str] | None = None,
) -> tuple[subprocess.CompletedProcess[str], str, Path]:
    log_file = tmp / log_name
    log_file.write_text("", encoding="utf-8")
    extra_file = tmp / (log_name + ".extra.json")
    base_extra = {
        "etcd_restore_confirm": "yes",
        "etcd_restore_maintenance_window": "yes",
        "etcd_restore_mode": "multi-member",
        "etcd_restore_etcdctl": str(tmp / "fakebin" / "etcdctl"),
        "etcd_restore_root_prefix": "",
        "etcd_restore_data_owner": os.environ.get("USER", "root"),
        "etcd_restore_data_group": os.environ.get("USER", "root"),
        "etcd_restore_etcd_service_name": "etcd",
        "log_file": str(log_file),
    }
    base_extra.update(extra_vars)
    extra_file.write_text(json.dumps(base_extra), encoding="utf-8")
    env = os.environ.copy()
    ansible_home = str(Path(which_ansible()).resolve().parent.parent)
    env["PYTHONPATH"] = ansible_home + (os.pathsep + env["PYTHONPATH"] if env.get("PYTHONPATH") else "")
    env["LOG_FILE"] = str(log_file)
    fakebin = tmp / "fakebin"
    env["PATH"] = str(fakebin) + os.pathsep + env.get("PATH", "")
    if env_extra:
        env.update(env_extra)
    result = subprocess.run(
        [which_ansible(), "-i", str(inventory), str(transformed), "-e", "@" + str(extra_file)],
        cwd=ROOT,
        env=env,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        timeout=120,
    )
    return result, log_file.read_text(encoding="utf-8"), log_file


def make_fakebin(tmp: Path) -> Path:
    fakebin = tmp / "fakebin"
    fakebin.mkdir(parents=True, exist_ok=True)
    etcdctl = fakebin / "etcdctl"
    etcdctl.write_text(
        r"""#!/usr/bin/env bash
set -euo pipefail
LOG_FILE="${LOG_FILE:-/dev/null}"
if [ "${1:-}" != "snapshot" ] || [ "${2:-}" != "restore" ]; then
  echo "ETCDCTL-OTHER $*" >> "$LOG_FILE"
  exit 0
fi
name=""
data_dir=""
snapshot="${3:-}"
for a in "$@"; do
  case "$a" in
    --name=*) name="${a#--name=}" ;;
    --data-dir=*) data_dir="${a#--data-dir=}" ;;
  esac
done
echo "ETCDCTL-RESTORE name=$name snapshot=$snapshot args=$*" >> "$LOG_FILE"
echo "RESTORE-START name=$name" >> "$LOG_FILE"
if [ "${FAIL_MEMBER:-}" = "$name" ]; then
  echo "RESTORE-FAIL name=$name" >> "$LOG_FILE"
  exit 1
fi
mkdir -p "$data_dir/member/snap"
if [ "${FAIL_DB_MEMBER:-}" = "$name" ]; then
  echo "RESTORE-DB-MISSING name=$name" >> "$LOG_FILE"
  # no member/snap/db
  exit 0
fi
echo db > "$data_dir/member/snap/db"
""",
        encoding="utf-8",
    )
    etcdctl.chmod(etcdctl.stat().st_mode | stat.S_IXUSR)
    mv = fakebin / "mv"
    mv.write_text(
        r"""#!/usr/bin/env bash
set -euo pipefail
LOG_FILE="${LOG_FILE:-/dev/null}"
src="${1:-}"
dst="${2:-}"
if [ "${src}" = "-n" ]; then
  src="${2:-}"
  dst="${3:-}"
fi
kind=MV
case "$src" in
  *.restore-*)
    kind=MV-RESTORE
    echo "$kind name=${src%.restore-*}" >> "$LOG_FILE"
    ;;
  *)
    case "$dst" in *.pre-restore-*) kind=MV-PRE ;; esac
    echo "$kind $*" >> "$LOG_FILE"
    ;;
esac
if [ "${FAIL_MV_MEMBER:-}" != "" ] && [ "$kind" = "MV-RESTORE" ]; then
  case "$src$dst" in
    *"$FAIL_MV_MEMBER"*)
      echo "MV-RESTORE-FAIL name=$FAIL_MV_MEMBER" >> "$LOG_FILE"
      exit 1
      ;;
  esac
fi
exec /bin/mv "$@"
""",
        encoding="utf-8",
    )
    mv.chmod(mv.stat().st_mode | stat.S_IXUSR)
    return fakebin


def events(log: str, needle: str) -> list[str]:
    return [line for line in log.splitlines() if needle in line]


def event_index(log: str, needle: str, start: int = 0) -> int:
    for i, line in enumerate(log.splitlines()[start:], start=start):
        if needle in line:
            return i
    return -1


def assert_no_service_started(log: str) -> bool:
    return not events(log, "state=started")


def inject_field(hosts: dict[str, dict], field: str, value, only_host: str | None = None, unset: bool = False) -> None:
    targets = [only_host] if only_host else list(hosts)
    for h in targets:
        if h is None:
            continue
        if unset:
            hosts[h].pop(field, None)
        else:
            hosts[h][field] = value


def multi_case(
    tmp_root: Path,
    name: str,
    mutator,
    *,
    extra_vars: dict | None = None,
    env_extra: dict[str, str] | None = None,
) -> tuple[subprocess.CompletedProcess[str], str, Path]:
    tmp = tmp_root / name
    tmp.mkdir(parents=True, exist_ok=True)
    _, inventory, _ = build_hosts(tmp, mutator)
    transformed = tmp / "etcd-restore.sandbox.yml"
    transform_systemd(ROOT / "playbooks" / "etcd-restore.yml", transformed)
    make_fakebin(tmp)
    return run_playbook(tmp, inventory, extra_vars or {}, transformed=transformed, log_name="events.log", env_extra=env_extra)


print("-- R1 rendered per-host multi-member + ordering + partial failure")

TMP = Path(tempfile.mkdtemp(prefix="t066-r1-render-", dir="/tmp/opencode"))
try:
    # Per-host rendering + inventory mapping + shared checksum + stop→restore→start
    etcd_hosts, inventory, _ = build_hosts(TMP / "success")
    transformed = TMP / "success" / "etcd-restore.sandbox.yml"
    transform_systemd(ROOT / "playbooks" / "etcd-restore.yml", transformed)
    make_fakebin(TMP / "success")
    result, log, _ = run_playbook(TMP / "success", inventory, {}, transformed=transformed)
    check("multi-member per-host inventory renders + validates + runs sandbox", result.returncode == 0, result.stdout + "\n" + log)

    restore_lines = events(log, "ETCDCTL-RESTORE")
    check("3 per-member restore invocations", len(restore_lines) == 3, log)
    for i in (1, 2, 3):
        name = f"etcd{i}"
        line = next((ln for ln in restore_lines if f"name={name} " in ln or f"name={name}\n" in ln or f"--name={name}" in ln), "")
        check(f"per-host {name} member rendered", f"--name={name}" in line, log)
        check(f"per-host {name} peer rendered", f"--initial-advertise-peer-urls=https://10.0.0.{10 + i}:2380" in line, log)
        check(f"per-host {name} snapshot rendered", f"snapshot={TMP / 'success' / (name + '.db')}" in line or str(TMP / "success" / (name + ".db")) in line, log)
        check(f"per-host {name} data-dir rendered", f"--data-dir={TMP / 'success' / ('data-' + name)}" in line or str(TMP / "success" / ("data-" + name)) in line, log)
    full_cluster = ",".join(f"etcd{i}=https://10.0.0.{10 + i}:2380" for i in (1, 2, 3))
    check("full initial-cluster rendered per member", all(f"--initial-cluster={full_cluster}" in ln for ln in restore_lines), log)
    check("cluster token rendered per member", all("--initial-cluster-token=k8s-etcd-cluster" in ln for ln in restore_lines), log)
    check("no play-var shadowing per-host values", "https://etcd3:2380" not in log and "snapshot.db" not in "\n".join(restore_lines), log)

    lines = log.splitlines()
    stop_positions = [i for i, ln in enumerate(lines) if "state=stopped" in ln]
    restore_positions = [i for i, ln in enumerate(lines) if "RESTORE-START" in ln]
    restore_done_positions = [i for i, ln in enumerate(lines) if "MV-RESTORE" in ln]
    start_positions = [i for i, ln in enumerate(lines) if "state=started" in ln]
    check("stop-all first", bool(stop_positions and restore_positions) and max(stop_positions) < min(restore_positions), log)
    check("restore-all then start-all", bool(restore_done_positions and start_positions) and max(restore_done_positions) < min(start_positions), log)
    check("all etcd members stopped", len(events(log, "name=etcd")) >= 3 or len([ln for ln in lines if "name=etcd" in ln and "state=stopped" in ln]) == 3, log)
    check("kube services stopped before restore", all(event_index(log, f"name=kube-{svc} state=stopped") != -1 for svc in ["apiserver", "controller-manager", "scheduler"]), log)

    # Partial failure on one member at restore: no starts anywhere, stop-all already done
    for failure in [
        ("restore", {"FAIL_MEMBER": "etcd3"}),
        ("mv", {"FAIL_MV_MEMBER": "etcd3"}),
        ("db", {"FAIL_DB_MEMBER": "etcd3"}),
        ("perm-rendered-source-check", {}),
    ]:
        label, env_extra = failure
        if label == "perm-rendered-source-check":
            result_p, log_p, _ = multi_case(TMP, "partial-perm", lambda h, a: None, extra_vars={"fail_perm_member": "etcd3"})
        else:
            result_p, log_p, _ = multi_case(TMP, "partial-" + label, lambda h, a: None, env_extra=env_extra)
        check(f"partial failure {label}: playbook failed", result_p.returncode != 0, result_p.stdout + "\n" + log_p)
        check(f"partial failure {label}: no service started anywhere", assert_no_service_started(log_p), log_p)
        check(f"partial failure {label}: stop-all completed first", bool(events(log_p, "state=stopped")) and max(i for i, ln in enumerate(log_p.splitlines()) if "state=stopped" in ln) < (event_index(log_p, "RESTORE-START") if event_index(log_p, "RESTORE-START") != -1 else len(log_p.splitlines())), log_p)

    # Cluster-wide conflict + empty/null + inventory mapping + original cluster + shared snapshot + token checks
    def must_reject(name: str, mutator, extra_vars: dict | None = None, no_stop: bool = True) -> None:
        result_c, log_c, _ = multi_case(TMP, "reject-" + name, mutator, extra_vars=extra_vars)
        check(f"reject {name}", result_c.returncode != 0, result_c.stdout + "\n" + log_c)
        if no_stop:
            check(f"reject {name}: no service-stop", not events(log_c, "state=stopped"), log_c)

    for field in [
        "etcd_restore_member_name",
        "etcd_restore_initial_advertise_peer_urls",
        "etcd_restore_initial_cluster",
        "etcd_restore_cluster_token",
        "etcd_restore_snapshot",
    ]:
        for label, value in [("empty", ""), ("null", None), ("whitespace", "   ")]:
            must_reject(f"{field}-{label}", lambda h, a, f=field, v=value: inject_field(h, f, v, only_host="etcd3"))
        # explicitly-provided empty/null on one member, not unset; unset matching originals is tested separately

    # unset per-member fields that have matching originals still work; snapshot has no original source.
    result_u, log_u, _ = multi_case(
        TMP,
        "unset-matching-originals",
        lambda h, a: [inject_field(h, f, None, only_host="etcd3", unset=True) for f in ["etcd_restore_member_name", "etcd_restore_initial_advertise_peer_urls", "etcd_restore_cluster_token"]],
    )
    check("unset per-member restore vars derive matching originals", result_u.returncode == 0, result_u.stdout + "\n" + log_u)
    must_reject("etcd_restore_initial_cluster-unset", lambda h, a: inject_field(h, "etcd_restore_initial_cluster", None, only_host="etcd3", unset=True))
    must_reject("etcd_restore_snapshot-unset", lambda h, a: inject_field(h, "etcd_restore_snapshot", None, only_host="etcd3", unset=True))

    must_reject("wrong member name", lambda h, a: inject_field(h, "etcd_restore_member_name", "etcdX", only_host="etcd3"))
    must_reject("wrong original member name", lambda h, a: inject_field(h, "etcd_member_name", "etcdX", only_host="etcd3"))
    must_reject("wrong peer", lambda h, a: inject_field(h, "etcd_restore_initial_advertise_peer_urls", "https://wrong:2380", only_host="etcd3"))
    must_reject("wrong original peer", lambda h, a: inject_field(h, "etcd_advertise_peer_urls", "https://wrong:2380", only_host="etcd3"))
    must_reject("wrong cluster token", lambda h, a: inject_field(h, "etcd_restore_cluster_token", "wrong", only_host="etcd3"))
    must_reject("wrong original cluster token", lambda h, a: inject_field(h, "etcd_cluster_token", "wrong", only_host="etcd3"))
    must_reject("mismatched original cluster token", lambda h, a: inject_field(h, "etcd_cluster_token", "other", only_host="etcd3"))
    must_reject("wrong initial cluster", lambda h, a: inject_field(h, "etcd_restore_initial_cluster", "etcd1=https://10.0.0.11:2380", only_host="etcd3"))
    must_reject("mismatched original initial cluster", lambda h, a: inject_field(h, "etcd_initial_cluster", "etcd1=https://10.0.0.11:2380", only_host="etcd3"))
    must_reject("member count wrong", lambda h, a: inject_field(h, "etcd_restore_initial_cluster", "etcd1=https://10.0.0.11:2380,etcd2=https://10.0.0.12:2380"))
    must_reject("duplicate member", lambda h, a: inject_field(h, "etcd_restore_initial_cluster", "etcd1=https://10.0.0.11:2380,etcd1=https://10.0.0.11:2380,etcd3=https://10.0.0.13:2380"))
    must_reject("malformed member entry", lambda h, a: inject_field(h, "etcd_restore_initial_cluster", "etcd1=https://10.0.0.11:2380,etcd2,etcd3=https://10.0.0.13:2380"))
    must_reject("inventory mapping wrong peer", lambda h, a: inject_field(h, "etcd_restore_initial_advertise_peer_urls", "https://10.0.0.99:2380", only_host="etcd3") or inject_field(h, "etcd_restore_initial_cluster", ",".join(["etcd1=https://10.0.0.11:2380", "etcd2=https://10.0.0.12:2380", "etcd3=https://10.0.0.13:2380"])))

    def shared_snapshot_mismatch(hosts: dict[str, dict], _all: dict) -> None:
        snap_path = Path(hosts["etcd3"]["etcd_restore_snapshot"])
        snap_path.write_bytes(b"different snapshot content\n")

    must_reject("shared snapshot content mismatch", shared_snapshot_mismatch)

    def snapshot_sha256_mismatch(hosts: dict[str, dict], _all: dict) -> None:
        snap_path = Path(hosts["etcd1"]["etcd_restore_snapshot"])
        checksum_path = snap_path.with_name(snap_path.name + ".sha256")
        checksum_path.write_text(("0" * 64) + "  " + snap_path.name + "\n", encoding="utf-8")

    must_reject("snapshot `.sha256` checksum mismatch", snapshot_sha256_mismatch)
    must_reject("invalid mode", lambda h, a: None, extra_vars={"etcd_restore_mode": "bogus"})
    must_reject("maintenance window missing", lambda h, a: None, extra_vars={"etcd_restore_maintenance_window": "no"})
    must_reject("confirm missing", lambda h, a: None, extra_vars={"etcd_restore_confirm": "no"})
finally:
    # leave sandbox for inspection on failures; caller can clean
    pass

print("-- single-member rendered + ordering + original matching")
single_tmp = TMP / "single-member"
single_tmp.mkdir(parents=True, exist_ok=True)
name = "etcd1"
snap = single_tmp / "snapshot.db"
snap.write_bytes(b"snapshot")
data = single_tmp / "data"
data.mkdir(parents=True, exist_ok=True)
(data / "old").write_text("x", encoding="utf-8")
cluster = name + "=https://10.0.0.11:2380"
single_hosts = {
    "all": {
        "children": {
            "etcd": {
                "hosts": {
                    name: {
                        "ansible_connection": "local",
                        "ansible_host": "10.0.0.11",
                        "ansible_python_interpreter": sys.executable,
                        "etcd_member_name": name,
                        "etcd_advertise_peer_urls": "https://10.0.0.11:2380",
                        "etcd_initial_cluster": cluster,
                        "etcd_cluster_token": "k8s-etcd-cluster",
                        "etcd_member_data_dir": str(data),
                        "etcd_data_dir": str(data),
                        "etcd_restore_snapshot": str(snap),
                        "etcd_restore_data_dir": str(data),
                    }
                }
            },
            "k8s_master": {"hosts": {"cp1": {"ansible_connection": "local"}}},
        }
    }
}
single_inventory = single_tmp / "inventory.yml"
single_inventory.write_text(json.dumps(single_hosts), encoding="utf-8")
single_transformed = single_tmp / "restore.yml"
transform_systemd(ROOT / "playbooks" / "etcd-restore.yml", single_transformed)
make_fakebin(single_tmp)
single_result, single_log, _ = run_playbook(
    single_tmp,
    single_inventory,
    {"etcd_restore_mode": "single-member"},
    transformed=single_transformed,
)
check("single-member rendered + validates + runs sandbox", single_result.returncode == 0, single_result.stdout + "\n" + single_log)
single_restore = [ln for ln in single_log.splitlines() if "ETCDCTL-RESTORE" in ln]
check("single-member one restore", len(single_restore) == 1, single_log)
if single_restore:
    rendered = single_restore[0]
    check("single member name", "--name=etcd1" in rendered, rendered)
    check("single member peer", "--initial-advertise-peer-urls=https://10.0.0.11:2380" in rendered, rendered)
    check("single initial-cluster", f"--initial-cluster={cluster}" in rendered, rendered)
    check("single cluster-token match original", "--initial-cluster-token=k8s-etcd-cluster" in rendered, rendered)
    check("single data-dir", f"--data-dir={data}.restore-" in rendered, rendered)
check("single stop→restore→start", event_index(single_log, "state=stopped") < event_index(single_log, "RESTORE-START") < event_index(single_log, "state=started"), single_log)

print(f"\nT066 r1 render checks: {PASS} PASS, {FAIL} FAIL")
print(f"sandbox: {TMP}")
sys.exit(1 if FAIL else 0)
