#!/usr/bin/env python3
"""Backup BLOCKER-3 runtime checks: `.db` + `.sha256` no-clobber, overwrite, failed save, parent dir."""
from __future__ import annotations

import json
import os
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
        print(f"  FAIL {name}" + (f"\n{detail[:3000]}" if detail else ""))
        FAIL += 1


def which_ansible() -> str:
    p = Path(ANSIBLE_PLAYBOOK)
    return str(p if p.is_absolute() else (shutil.which(ANSIBLE_PLAYBOOK) or p))


def transformed_playbook(tmp: Path) -> Path:
    import yaml

    def scrub(tasks):
        for task in tasks or []:
            if not isinstance(task, dict):
                continue
            for module in ("ansible.builtin.file", "ansible.builtin.copy"):
                if module in task and isinstance(task[module], dict):
                    task[module].pop("owner", None)
                    task[module].pop("group", None)
            for branch in ("block", "rescue", "always"):
                scrub(task.get(branch) or [])

    src = yaml.safe_load((ROOT / "playbooks" / "etcd-backup.yml").read_text(encoding="utf-8"))
    src[0]["become"] = False
    scrub(src[0].get("tasks") or [])
    out = tmp / "etcd-backup.sandbox.yml"
    out.write_text(yaml.safe_dump(src, allow_unicode=True, sort_keys=False), encoding="utf-8")
    return out


def make_fake_etcdctl(tmp: Path) -> Path:
    fakebin = tmp / "fakebin"
    fakebin.mkdir(parents=True, exist_ok=True)
    exe = fakebin / "etcdctl"
    exe.write_text(
        r"""#!/usr/bin/env bash
set -euo pipefail
LOG_FILE="${LOG_FILE:-/dev/null}"
case " $* " in
  *" snapshot save "*)
    out="${@: -1}"
    echo "SNAPSHOT-SAVE $out" >> "$LOG_FILE"
    if [ "${FAIL_SAVE:-}" = "1" ]; then
      echo SNAPSHOT-SAVE-FAIL >> "$LOG_FILE"
      exit 1
    fi
    if [ "${NO_CREATE:-}" != "1" ]; then
      mkdir -p "$(dirname "$out")"
      printf 'new snapshot\n' > "$out"
    fi
    exit 0
    ;;
  *" snapshot status "*)
    echo "SNAPSHOT-STATUS $*" >> "$LOG_FILE"
    echo '+----------+----------+----------+----------+'
    echo '|   HASH   | REVISION | TOTAL KEYS | TOTAL SIZE |'
    echo '+----------+----------+----------+----------+'
    exit 0
    ;;
esac
echo "OTHER $*" >> "$LOG_FILE"
exit 0
""",
        encoding="utf-8",
    )
    exe.chmod(exe.stat().st_mode | stat.S_IXUSR)
    return exe


def run_backup(tmp: Path, name: str, output_path: Path, *, overwrite: bool = False, env_extra: dict[str, str] | None = None) -> tuple[subprocess.CompletedProcess[str], str]:
    run_dir = tmp / name
    run_dir.mkdir(parents=True, exist_ok=True)
    inventory = run_dir / "inventory.ini"
    inventory.write_text(
        "[etcd]\netcd1 ansible_connection=local ansible_python_interpreter=" + sys.executable + "\n",
        encoding="utf-8",
    )
    transformed = transformed_playbook(run_dir)
    etcdctl = make_fake_etcdctl(run_dir)
    extra = {
        "etcd_backup_output_path": str(output_path),
        "etcd_backup_output_dir": str(output_path.parent),
        "etcd_backup_overwrite": "yes" if overwrite else "no",
        "etcd_backup_tls_enabled": False,
        "etcd_backup_etcdctl": str(etcdctl),
        "etcd_backup_command_timeout": "120s",
    }
    extra_file = run_dir / "extra.json"
    extra_file.write_text(json.dumps(extra), encoding="utf-8")
    env = os.environ.copy()
    ansible_home = str(Path(which_ansible()).resolve().parent.parent)
    env["PYTHONPATH"] = ansible_home + (os.pathsep + env["PYTHONPATH"] if env.get("PYTHONPATH") else "")
    env["LOG_FILE"] = str(run_dir / "events.log")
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
    return result, result.stdout


print("-- BLOCKER-3 backup `.db` + `.sha256` runtime")

tmp = Path(tempfile.mkdtemp(prefix="t066-r1-backup-", dir="/tmp/opencode"))
try:
    # Orphan `.sha256`, output `.db` absent, no-overwrite → reject + checksum byte-identical
    out_dir = tmp / "orphan"
    out_dir.mkdir()
    output = out_dir / "prod.db"
    checksum = output.with_name(output.name + ".sha256")
    checksum.write_bytes(b"OLD-SHA256-CONTENT\n")
    result, stdout = run_backup(tmp, "orphan-no-overwrite", output, overwrite=False)
    check("orphan `.sha256` + `.db` absent + no-overwrite → FAIL", result.returncode != 0, stdout)
    check("orphan checksum byte-identical", checksum.read_bytes() == b"OLD-SHA256-CONTENT\n", checksum.read_bytes().decode(errors="replace"))
    check("orphan `.db` not created", not output.exists())

    # Output `.db` exists, no-overwrite → reject + checksum unchanged
    out_dir2 = tmp / "db-exists"
    out_dir2.mkdir()
    output2 = out_dir2 / "prod.db"
    output2.write_bytes(b"OLD-DB")
    checksum2 = output2.with_name(output2.name + ".sha256")
    checksum2.write_bytes(b"OLD-SHA256\n")
    result, stdout = run_backup(tmp, "db-exists-no-overwrite", output2, overwrite=False)
    check("`.db` exists + no-overwrite → FAIL", result.returncode != 0, stdout)
    check("`.db` unchanged", output2.read_bytes() == b"OLD-DB")
    check("`.sha256` unchanged when `.db` exists", checksum2.read_bytes() == b"OLD-SHA256\n")

    # Both `.db` + `.sha256`, no-overwrite → reject + unchanged
    result, stdout = run_backup(tmp, "both-exists-no-overwrite", output2, overwrite=False)
    check("`.db` + `.sha256` exists + no-overwrite → FAIL", result.returncode != 0, stdout)

    # Failed snapshot in explicit overwrite preserves old checksum; no checksum write before success
    out_dir3 = tmp / "failed-save"
    out_dir3.mkdir()
    output3 = out_dir3 / "prod.db"
    output3.write_bytes(b"OLD-DB")
    checksum3 = output3.with_name(output3.name + ".sha256")
    checksum3.write_bytes(b"OLD-SHA256-CONTENT\n")
    result, stdout = run_backup(tmp, "failed-save-overwrite", output3, overwrite=True, env_extra={"FAIL_SAVE": "1"})
    check("failed snapshot + explicit overwrite → FAIL", result.returncode != 0, stdout)
    check("failed snapshot does not clobber old `.db`", output3.read_bytes() == b"OLD-DB", output3.read_bytes().decode(errors="replace"))
    check("failed snapshot does not clobber old `.sha256`", checksum3.read_bytes() == b"OLD-SHA256-CONTENT\n", checksum3.read_bytes().decode(errors="replace"))

    # Failed snapshot on fresh output does not create checksum
    out_dir4 = tmp / "failed-save-fresh"
    out_dir4.mkdir()
    output4 = out_dir4 / "prod.db"
    result, stdout = run_backup(tmp, "failed-save-fresh", output4, overwrite=False, env_extra={"FAIL_SAVE": "1"})
    check("failed snapshot fresh → FAIL", result.returncode != 0, stdout)
    check("failed snapshot fresh does not write `.sha256`", not output4.with_name(output4.name + ".sha256").exists())

    # Explicit overwrite replaces `.db` + `.sha256`
    result, stdout = run_backup(tmp, "explicit-overwrite-success", output2, overwrite=True)
    check("explicit `etcd_backup_overwrite` replaces `.db` + `.sha256`", result.returncode == 0, stdout)
    check("`.db` replaced explicitly", output2.read_bytes() == b"new snapshot\n", output2.read_bytes().decode(errors="replace"))
    checksum_text = checksum2.read_text(encoding="utf-8")
    check("`.sha256` replaced explicitly + verified", "prod.db" in checksum_text and checksum_text != "OLD-SHA256\n", checksum_text)
    check("`.db` + `.sha256` mode 0600", (output2.stat().st_mode & 0o777) == 0o600 and (checksum2.stat().st_mode & 0o777) == 0o600, oct(output2.stat().st_mode & 0o777))

    # Existing shared output parent is not chmod/chowned; newly created parent is 0700
    shared = tmp / "shared"
    shared.mkdir()
    os.chmod(shared, 0o755)
    shared_output = shared / "x.db"
    result, stdout = run_backup(tmp, "existing-parent", shared_output, overwrite=False)
    check("existing shared parent backup succeeds", result.returncode == 0, stdout)
    check("existing shared parent mode not changed", (shared.stat().st_mode & 0o777) == 0o755, oct(shared.stat().st_mode & 0o777))

    new_dir = tmp / "new-parent" / "nested"
    result, stdout = run_backup(tmp, "new-parent", new_dir / "x.db", overwrite=False)
    check("new parent backup succeeds", result.returncode == 0, stdout)
    check("new output parent created 0700", (new_dir.stat().st_mode & 0o777) == 0o700, oct(new_dir.stat().st_mode & 0o777))
finally:
    pass

print(f"\nT066 r1 backup checks: {PASS} PASS, {FAIL} FAIL")
print(f"sandbox: {tmp}")
sys.exit(1 if FAIL else 0)
