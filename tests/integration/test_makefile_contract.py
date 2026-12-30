from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]


def test_makefile_has_required_targets():
    s = (ROOT / "Makefile").read_text()
    # data-model: MakeTarget.name
    for target in ["help", "verify", "bootstrap", "deploy", "scale", "upgrade", "renew-k8s-certs", "renew-ssh-ca", "fetch-checksums"]:
        assert f"{target}:" in s or f".PHONY" in s and target in s


def test_makefile_declares_required_variables():
    s = (ROOT / "Makefile").read_text()
    # data-model: MakeVariable.INVENTORY, MakeVariable.LIMIT, MakeVariable.TARGET_VERSION, MakeVariable.SSH_CA_KEY_PATH
    for v in ["INVENTORY", "LIMIT", "TARGET_VERSION", "SSH_CA_KEY_PATH"]:
        assert v in s


def test_makefile_rejects_missing_required_vars():
    # data-model: MakeTarget.required_vars
    for args in (["make", "scale"], ["make", "upgrade"], ["make", "renew-ssh-ca"]):
        r = subprocess.run(args, cwd=ROOT, capture_output=True, text=True)
        assert r.returncode != 0
