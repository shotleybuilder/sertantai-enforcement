#!/usr/bin/env python3
"""Session docs: a SQLite index of their YAML frontmatter, and a validator.

Copied from sertantai-hub's (2026-11-27), itself adapted from sertantai-sif's
(from fractalaw, via sertantai-legal): no feedback registers or archiving;
`lessons` items may be plain strings or {title, detail, tag}.

The markdown is the source of truth and is committed. `sessions.db` is derived,
rebuilt from scratch on every run, and gitignored.

Usage:
    scripts/maintenance/session_index.py              # rebuild .claude/sessions/sessions.db
    scripts/maintenance/session_index.py --check      # validate every session doc
    scripts/maintenance/session_index.py --check F..  # validate these files (pre-commit)

Query, e.g.:
    sqlite3 .claude/sessions/sessions.db "select id, status, outcome from sessions order by opened"
"""

import argparse
import re
import sqlite3
import sys
from pathlib import Path

import yaml

REPO = Path(__file__).resolve().parents[2]
SESSIONS = REPO / ".claude" / "sessions"
DB = SESSIONS / "sessions.db"

# Enforcement adopted this format on 2026-11-27; its 41 older docs were given frontmatter on 2026-11-28.
# Any pre-format doc without frontmatter is indexed from its filename, not flagged.
FORMAT_START = "2026-11-27"
LEGACY_NAME = re.compile(r"^(\d{4}-\d{2}-\d{2})-(.+)\.md$")

STATUSES = {"active", "pending", "suspended", "closed"}
OUTCOMES = {"success", "partial", "failed", "deferred"}

SCHEMA = """
CREATE TABLE sessions (
    id TEXT PRIMARY KEY, path TEXT NOT NULL, title TEXT NOT NULL, type TEXT,
    status TEXT NOT NULL, outcome TEXT, opened TEXT, closed TEXT, plan TEXT,
    issue TEXT, summary TEXT
);
CREATE TABLE decisions (
    id INTEGER PRIMARY KEY AUTOINCREMENT, session_id TEXT NOT NULL REFERENCES sessions(id),
    what TEXT NOT NULL, why TEXT, result TEXT
);
CREATE TABLE lessons (
    id INTEGER PRIMARY KEY AUTOINCREMENT, session_id TEXT NOT NULL REFERENCES sessions(id),
    title TEXT NOT NULL, detail TEXT, tag TEXT
);
CREATE TABLE artifacts (
    id INTEGER PRIMARY KEY AUTOINCREMENT, session_id TEXT NOT NULL REFERENCES sessions(id),
    path TEXT NOT NULL
);
CREATE TABLE dependencies (
    id INTEGER PRIMARY KEY AUTOINCREMENT, session_id TEXT NOT NULL REFERENCES sessions(id),
    direction TEXT NOT NULL, target TEXT NOT NULL
);
CREATE INDEX idx_sessions_status ON sessions(status);
CREATE INDEX idx_sessions_opened ON sessions(opened);
"""


class FrontmatterError(Exception):
    pass


def frontmatter(text: str) -> dict:
    """The YAML between the leading --- fences; raises FrontmatterError."""
    match = re.match(r"^---\s*\n(.*?)\n---\s*\n", text, re.DOTALL)
    if not match:
        raise FrontmatterError("no --- frontmatter at the top")
    try:
        data = yaml.safe_load(match.group(1))
    except yaml.YAMLError as e:
        raise FrontmatterError(f"YAML does not parse: {e}".replace("\n", " ")) from e
    if not isinstance(data, dict):
        raise FrontmatterError("frontmatter is not a mapping")
    return data


def problems(fm: dict) -> list[str]:
    """What's missing or wrong for the session format (.claude/sessions/README.md)."""
    out = [f"missing `{k}`" for k in ("session", "status", "opened") if not fm.get(k)]
    status = fm.get("status")
    if status and status not in STATUSES:
        out.append(f"status `{status}` is not one of {sorted(STATUSES)}")
    if status == "closed":
        out += [f"closed session missing `{k}`" for k in ("closed", "outcome") if not fm.get(k)]
        if fm.get("outcome") and fm["outcome"] not in OUTCOMES:
            out.append(f"outcome `{fm['outcome']}` is not one of {sorted(OUTCOMES)}")
    return out


def is_session_doc(path: Path) -> bool:
    return path.suffix == ".md" and path.name != "README.md"


def legacy_date(path: Path, text: str) -> str | None:
    """The opened date of a pre-format session doc with no frontmatter, else None."""
    m = LEGACY_NAME.match(path.name)
    if m and m.group(1) < FORMAT_START and not text.startswith("---"):
        return m.group(1)
    return None


def check(paths: list[Path]) -> int:
    bad = 0
    for path in paths:
        if not is_session_doc(path):
            continue
        text = path.read_text(encoding="utf-8")
        if legacy_date(path, text):
            continue
        try:
            issues = problems(frontmatter(text))
        except FrontmatterError as e:
            issues = [str(e)]
        for issue in issues:
            print(f"{path}: {issue}", file=sys.stderr)
        bad += bool(issues)
    return 1 if bad else 0


def as_text(value) -> str | None:
    return None if value is None else " ".join(str(value).split())


def build() -> int:
    DB.unlink(missing_ok=True)
    conn = sqlite3.connect(DB)
    conn.executescript(SCHEMA)
    indexed = warned = 0
    for path in sorted(SESSIONS.rglob("*.md")):
        if not is_session_doc(path):
            continue
        sid = path.relative_to(SESSIONS).with_suffix("").as_posix()
        text = path.read_text(encoding="utf-8")
        opened = legacy_date(path, text)
        if opened:
            title = LEGACY_NAME.match(path.name).group(2).replace("-", " ")
            conn.execute("INSERT INTO sessions (id, path, title, status, opened) VALUES (?,?,?,?,?)",
                         (sid, str(path.relative_to(REPO)), title, "legacy", opened))
            indexed += 1
            continue
        try:
            fm = frontmatter(text)
        except FrontmatterError as e:
            print(f"  WARN: {path.relative_to(REPO)}: {e}", file=sys.stderr)
            warned += 1
            continue
        for issue in problems(fm):
            print(f"  WARN: {path.relative_to(REPO)}: {issue}", file=sys.stderr)
            warned += 1
        conn.execute(
            "INSERT INTO sessions VALUES (?,?,?,?,?,?,?,?,?,?,?)",
            (sid, str(path.relative_to(REPO)), as_text(fm.get("session")) or sid,
             as_text(fm.get("type")), as_text(fm.get("status")) or "unknown",
             as_text(fm.get("outcome")), as_text(fm.get("opened")), as_text(fm.get("closed")),
             as_text(fm.get("plan")), as_text(fm.get("issue")), as_text(fm.get("summary"))),
        )
        for d in fm.get("decisions") or []:
            if isinstance(d, dict) and d.get("what"):
                conn.execute("INSERT INTO decisions (session_id, what, why, result) VALUES (?,?,?,?)",
                             (sid, as_text(d["what"]), as_text(d.get("why")), as_text(d.get("result"))))
        for item in fm.get("lessons") or []:
            if isinstance(item, dict):
                row = (as_text(item.get("title")), as_text(item.get("detail")), as_text(item.get("tag")))
            else:
                row = (as_text(item), None, None)
            if row[0]:
                conn.execute("INSERT INTO lessons (session_id, title, detail, tag) VALUES (?,?,?,?)",
                             (sid, *row))
        for a in fm.get("artifacts") or []:
            conn.execute("INSERT INTO artifacts (session_id, path) VALUES (?,?)", (sid, as_text(a)))
        for direction in ("depends_on", "enables"):
            for target in fm.get(direction) or []:
                conn.execute("INSERT INTO dependencies (session_id, direction, target) VALUES (?,?,?)",
                             (sid, direction, as_text(target)))
        indexed += 1
    conn.commit()
    counts = {t: conn.execute(f"SELECT COUNT(*) FROM {t}").fetchone()[0]
              for t in ("sessions", "decisions", "lessons", "artifacts", "dependencies")}
    conn.close()
    print(f"Indexed {indexed} sessions into {DB.relative_to(REPO)} ({warned} warnings)")
    for table, count in counts.items():
        print(f"  {table}: {count}")
    return 1 if warned else 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--check", action="store_true", help="validate instead of building")
    parser.add_argument("files", nargs="*", type=Path, help="with --check: the files to validate")
    args = parser.parse_args()
    if args.check:
        return check(args.files or sorted(SESSIONS.rglob("*.md")))
    return build()


if __name__ == "__main__":
    sys.exit(main())
