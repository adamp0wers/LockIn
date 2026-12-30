"""Review Hyjal loot, then apply exactly the approved proposal. Never build or upload."""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import difflib
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tempfile

import loot_report
from loot_review import FILES, LUA, collect, compare, read_lua, updates
from loot_sources import BOSSES, check, fetch

ROOT = Path(__file__).resolve().parents[1]
REVIEW = Path("dist/loot-review")
TOC = "LockIn/LockIn.toc"
RUN = "Run python tools/loot_update.py review before packaging."


def digest(text):
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def encode(data):
    return json.dumps(data, sort_keys=True, indent=2, ensure_ascii=False, allow_nan=False) + "\n"


def read(path):
    return path.read_text(encoding="utf-8")


def atomic(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", newline="\n",
                                     dir=path.parent, delete=False, prefix=".loot-") as handle:
        temp = Path(handle.name)
        try:
            handle.write(text)
            handle.flush()
            os.fsync(handle.fileno())
        except BaseException:
            handle.close()
            temp.unlink(missing_ok=True)
            raise
    try:
        os.replace(temp, path)
    finally:
        temp.unlink(missing_ok=True)


def fingerprint(files):
    return {name: digest(content) for name, content in files.items()}


def inputs(root):
    files = {}
    for name in FILES:
        path = root / name
        check(not path.is_symlink() and root.resolve() in path.resolve().parents, f"unexpected path {name}")
        files[name] = read(path)
    match = re.search(r"^## Version: ([\d.]+)$", read(root / TOC), re.M)
    check(match, "Missing addon version")
    return match[1], files


def changes(files, edits):
    return "".join("".join(difflib.unified_diff(files[name].splitlines(True), edits[name].splitlines(True),
                                                 "a/" + name, "b/" + name))
                   for name in FILES if name in edits)


def review(root=ROOT, get=fetch, delay=.6, emit=print):
    version, files = inputs(root)
    folder = root / REVIEW
    # Invalidate any prior approval before network access, even if interrupted.
    atomic(folder / "decision.json", encode({"state": "collecting"}))
    before = read_lua(files[LUA])
    snapshot = re.match(r"-- WoW Forever [\d.]+, Hyjal Summit, ([^\n]+)\.\n", files[LUA])
    check(snapshot, "Missing snapshot date in LootData.lua")
    after, report = compare(before, *collect(get, delay, emit))
    stamp = datetime.now(timezone.utc).isoformat(timespec="microseconds").replace("+00:00", "Z")
    edits = updates(files, before, after, stamp)
    report.update(schema=1, version=version, checked=stamp, snapshot=snapshot[1], base=fingerprint(files),
                  files=edits, patch=changes(files, edits))
    check(inputs(root) == (version, files), f"Local loot changed during the review. {RUN}")
    data = encode(report)
    code = digest(data)[:12]
    page = loot_report.render(report, code, (root / "dist/LockIn-400.png").read_bytes())
    atomic(folder / "review.json", data)
    atomic(folder / "review.html", page)
    atomic(folder / "changes.diff", report["patch"])
    atomic(folder / "decision.json", encode(dict(state="pending", code=code, html=digest(page))))
    return code, report


def load_review(root, code, state):
    folder = root / REVIEW
    if not (folder / "decision.json").is_file():
        raise ValueError("Loot review missing. " + RUN)
    decision = json.loads(read(folder / "decision.json"))
    check(isinstance(decision, dict), "Invalid review decision. " + RUN)
    pending = decision.get("code")
    check(decision.get("state") == state,
          f"Loot review {pending or ''} is {decision.get('state')}. "
          + ("Review dist/loot-review/review.html before approval." if pending else RUN))
    check(not code or pending == code, "Review ID does not match the current report.")
    data = read(folder / "review.json")
    check(digest(data)[:12] == pending, "Review data changed. " + RUN)
    report = json.loads(data)
    check(isinstance(report, dict) and report["schema"] == 1 and isinstance(report["files"], dict)
          and set(report["files"]) <= set(FILES), "Unexpected review format.")
    check(digest(read(folder / "review.html")) == decision["html"]
          and read(folder / "changes.diff") == report["patch"], "Report or diff changed. " + RUN)
    version, files = inputs(root)
    check(version == report["version"], "Version changed. " + RUN)
    return decision, report, files


def approve(code, keep=False, root=ROOT):
    """No network or packaging. Commit only the reviewed files, with rollback on write failure."""
    check(re.fullmatch(r"[a-f0-9]{12}", code), "Expected the 12-character ID in the review.")
    decision, report, files = load_review(root, code, "pending")
    check(fingerprint(files) == report["base"], "Loot or attribution changed after review. " + RUN)
    edits = report["files"]
    check(changes(files, edits) == report["patch"], "Edits no longer match the diff. " + RUN)
    check(keep or not report["errors"], "Incomplete source check. Retry, or explicitly keep the installed data.")
    if keep:
        edits = {}
    if LUA in edits:
        read_lua(edits[LUA])
    written = {}
    try:
        for name in FILES:
            if name in edits:
                path = root / name
                check(read(path) == files[name], f"Concurrent edit to {name}. {RUN}")
                original = path.read_bytes()
                atomic(path, edits[name])
                written[name] = original
        version, result = inputs(root)
        check(version == report["version"] and result == {**files, **edits}, "Unexpected edit during approval.")
        receipt = root / REVIEW / "decision.json"
        check(json.loads(read(receipt)) == decision, "Another review started during approval. " + RUN)
        decision.update(state="approved", choice="keep" if keep else "apply")
        atomic(receipt, encode(decision))
    except BaseException:
        for name, original in written.items():
            if read(root / name) == edits[name]:
                atomic(root / name, original.decode("utf-8"))
        raise
    return list(written)


def require_approval(root=ROOT):
    """Offline gate shared by the ZIP builder and the CurseForge file check."""
    try:
        decision, report, files = load_review(root, None, "approved")
        check(decision["choice"] in ("apply", "keep"), "Missing review decision.")
        expected = report["base"].copy()
        if decision["choice"] == "apply":
            check(not report["errors"], "Incomplete source check.")
            expected.update(fingerprint(report["files"]))
        check(fingerprint(files) == expected, "Loot or attribution changed after approval. " + RUN)
        return decision["code"]
    except (OSError, ValueError, KeyError, TypeError) as exc:
        raise SystemExit(f"Packaging paused. {exc}") from exc


def show(code, report):
    print(f"\nLock In! {report['version']}   Loot review {code}")
    print(f"Wowhead {report['wowhead']}/14   Icy Veins {report['icy']}/13   Method {report['method']}/13")
    print(f"{report['current']} installed   {report['proposed']} proposed")
    differences = [row for row in report["rows"] if row["status"] not in ("Same", "Quest")]
    for row in differences:
        def detail(item):
            if not item or not item["count"]:
                return "unmeasured" if item else "-"
            return f"{item['count']}/{item['sample']} ({loot_report.percent(item):.2f}%)"
        print(f"  {row['status']}   {BOSSES[row['boss']]}   {row['name']} #{row['id']}   "
              f"{detail(row['old'])} -> {detail(row['new'])}")
    for issue in report["findings"]:
        print(f"  Check   {BOSSES[issue['boss']]}   {issue['name']}   {issue['message']}")
    print(f"{len(differences)} differences, {len(report['findings'])} issues, "
          f"{len(report['known'])} known exceptions, {len(report['errors'])} unavailable pages.")
    print(f"Review {ROOT / REVIEW / 'review.html'}")
    print("No changes applied. No ZIP created.")
    if not report["errors"]:
        print(f"After review only: python tools/loot_update.py approve {code}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("review", help="Read public tables and write a local comparison")
    accept = commands.add_parser("approve", help="Accept one reviewed comparison, without packaging")
    accept.add_argument("code", help="ID shown in the report")
    accept.add_argument("--keep-current", action="store_true", help="Explicitly keep all installed data")
    commands.add_parser("status", help="Check the release gate offline")
    args = parser.parse_args()
    try:
        if args.command == "review":
            code, report = review()
            show(code, report)
            if report["errors"]:
                return 2
        elif args.command == "approve":
            changed = approve(args.code, args.keep_current)
            print(f"Approved {args.code}.", "Updated " + ", ".join(changed) if changed else "Kept installed data.")
            print("No ZIP created.")
        else:
            print("Approved loot review", require_approval())
    except (OSError, ValueError, KeyError, TypeError) as exc:
        parser.exit(1, f"Loot review stopped. {exc}\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
