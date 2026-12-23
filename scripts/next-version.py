#!/usr/bin/env python3
"""Reserve the next local build number; never publish or tag."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import re
import tempfile

ROOT = Path(__file__).resolve().parents[1]

def write_atomic(path, value):
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as f:
        f.write(value)
        temp = f.name
    os.replace(temp, path)

def reserve(base, stage):
    if not re.fullmatch(r"(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)", base):
        raise SystemExit("Use MAJOR.MINOR.PATCH")
    # One reservation at a time in the local repository.
    with (ROOT / ".git" / "tart-version.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        ledger_file = ROOT / "versions.json"
        ledger = json.loads(ledger_file.read_text())
        key = base + "-" + stage
        if stage == "stable" and key in ledger:
            raise SystemExit("Stable version already reserved; choose the next PATCH/MINOR/MAJOR.")
        number = ledger.get(key, 0) + 1
        version = base if stage == "stable" else f"{base}-{stage}.{number}"
        ledger[key] = number
        write_atomic(ledger_file, json.dumps(ledger, indent=2, sort_keys=True) + "\n")
        write_atomic(ROOT / "VERSION", version + "\n")
        print(f"v{version}")

if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("base")
    parser.add_argument("stage", choices=["alpha", "beta", "rc", "stable"])
    args = parser.parse_args()
    reserve(args.base, args.stage)
