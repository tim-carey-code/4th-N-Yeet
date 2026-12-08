#!/usr/bin/env python3
"""Post 4th N Yeet studio activity from GitHub to a Telegram chat.

Reads GitHub through the `gh` CLI and sends with the Telegram Bot API
`sendMessage` only. It never calls `getUpdates`, so the Claude Code Telegram
plugin, which long-polls the same bot, keeps working.

See tools/telegram_status/README.md for setup.
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
CHECK_NAME = "Import and test"
PLUGIN_ENV = Path.home() / ".claude" / "channels" / "telegram" / ".env"
CONFIG_FILE = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "4th-n-yeet" / "telegram-status.env"
STATE_FILE = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local" / "state")) / "4th-n-yeet" / "telegram-status.json"
TELEGRAM_LIMIT = 4000  # Telegram allows 4096 characters; keep a margin.


# ---------- config ----------

def read_env_file(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    if not path.is_file():
        return values
    for line in path.read_text().splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip().strip('"').strip("'")
    return values


def load_config() -> tuple[str, str]:
    config = read_env_file(CONFIG_FILE)
    token = (os.environ.get("TELEGRAM_BOT_TOKEN")
             or config.get("TELEGRAM_BOT_TOKEN")
             or read_env_file(PLUGIN_ENV).get("TELEGRAM_BOT_TOKEN", ""))
    chat_id = os.environ.get("TELEGRAM_STATUS_CHAT_ID") or config.get("TELEGRAM_STATUS_CHAT_ID", "")
    return token, chat_id


# ---------- GitHub ----------

def gh_json(*args: str):
    out = subprocess.run(["gh", *args], cwd=REPO_ROOT, check=True,
                         capture_output=True, text=True).stdout
    return json.loads(out)


def check_result(rollup: list[dict]) -> str | None:
    """Conclusion of the CI check, or None while it is missing or running."""
    for check in rollup or []:
        if check.get("name") == CHECK_NAME and check.get("status") == "COMPLETED":
            return check.get("conclusion")
    return None


def short_title(title: str) -> str:
    """Drop the issue template prefix, such as "[Feature] "."""
    return re.sub(r"^\[[^\]]+\]\s*", "", title)


def snapshot() -> dict:
    issues = gh_json("issue", "list", "--label", "in-progress", "--state", "open",
                     "--limit", "100", "--json", "number,title,url")
    prs = gh_json("pr", "list", "--state", "open", "--limit", "100", "--json",
                  "number,title,url,isDraft,reviewDecision,headRefOid,statusCheckRollup")
    return {
        "issues": {str(i["number"]): {"title": short_title(i["title"]), "url": i["url"]} for i in issues},
        "prs": {
            str(p["number"]): {
                "title": p["title"],
                "url": p["url"],
                "draft": p["isDraft"],
                "review": p.get("reviewDecision") or "",
                "sha": p["headRefOid"],
                "check": check_result(p.get("statusCheckRollup")),
            }
            for p in prs
        },
    }


# ---------- diff ----------

def diff(old: dict, new: dict) -> list[str]:
    events: list[str] = []
    old_issues, new_issues = old.get("issues", {}), new["issues"]
    old_prs, new_prs = old.get("prs", {}), new["prs"]

    for num, issue in new_issues.items():
        if num not in old_issues:
            events.append(f"🛠️ Started #{num} {issue['title']}")
    for num, issue in old_issues.items():
        if num not in new_issues:
            state = gh_json("issue", "view", num, "--json", "state")["state"]
            verb = "Closed" if state == "CLOSED" else "Put down"
            events.append(f"{'✅' if state == 'CLOSED' else '⏸️'} {verb} #{num} {issue['title']}")

    for num, pr in new_prs.items():
        before = old_prs.get(num)
        if before is None:
            kind = "draft PR" if pr["draft"] else "PR"
            events.append(f"📝 Opened {kind} #{num} {pr['title']}\n{pr['url']}")
        else:
            if before["draft"] and not pr["draft"]:
                events.append(f"👀 Ready for review: PR #{num} {pr['title']}\n{pr['url']}")
            if pr["review"] != before["review"]:
                if pr["review"] == "APPROVED":
                    events.append(f"👍 Approved: PR #{num} {pr['title']}")
                elif pr["review"] == "CHANGES_REQUESTED":
                    events.append(f"✋ Changes requested: PR #{num} {pr['title']}")
        # Report CI when a result arrives that differs from the last one reported.
        last = (before or {}).get("reported_check")
        pr["reported_check"] = last
        if pr["check"] and pr["check"] != last:
            icon = "🟢" if pr["check"] == "SUCCESS" else "🔴"
            events.append(f"{icon} {CHECK_NAME} {pr['check'].lower()} on PR #{num} {pr['title']}")
            pr["reported_check"] = pr["check"]
    for num, pr in old_prs.items():
        if num not in new_prs:
            state = gh_json("pr", "view", num, "--json", "state")["state"]
            if state == "MERGED":
                events.append(f"🎉 Merged PR #{num} {pr['title']}")
            else:
                events.append(f"🗑️ Closed without merging: PR #{num} {pr['title']}")
    return events


def summary(snap: dict) -> str:
    lines = ["🏈 4th N Yeet: what we're working on now", ""]
    if snap["issues"]:
        lines.append("In progress:")
        lines += [f"• #{n} {i['title']}" for n, i in sorted(snap["issues"].items(), key=lambda x: int(x[0]))]
    else:
        lines.append("Nothing claimed right now.")
    if snap["prs"]:
        lines += ["", "Open PRs:"]
        for n, p in sorted(snap["prs"].items(), key=lambda x: int(x[0])):
            tags = ["draft" if p["draft"] else "ready for review"]
            if p["review"] == "APPROVED":
                tags.append("approved")
            if p["check"]:
                tags.append(f"CI {p['check'].lower()}")
            lines.append(f"• #{n} {p['title']} ({', '.join(tags)})")
    lines += ["", "I'll post updates here as they happen."]
    return "\n".join(lines)


# ---------- Telegram ----------

def split_message(text: str) -> list[str]:
    parts, current = [], ""
    for line in text.split("\n"):
        if len(current) + len(line) + 1 > TELEGRAM_LIMIT and current:
            parts.append(current)
            current = ""
        current = f"{current}\n{line}" if current else line[:TELEGRAM_LIMIT]
    if current:
        parts.append(current)
    return parts


def send(token: str, chat_id: str, text: str) -> None:
    for part in split_message(text):
        body = urllib.parse.urlencode({
            "chat_id": chat_id,
            "text": part,
            "link_preview_options": json.dumps({"is_disabled": True}),
        }).encode()
        request = urllib.request.Request(f"https://api.telegram.org/bot{token}/sendMessage", data=body)
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                if not json.load(response).get("ok"):
                    raise RuntimeError("Telegram refused the message")
        except urllib.error.HTTPError as error:
            # Never print the URL: it holds the token.
            detail = json.loads(error.read() or b"{}").get("description", "")
            raise RuntimeError(f"Telegram error {error.code}: {detail}") from None


# ---------- main ----------

def load_state() -> dict | None:
    if STATE_FILE.is_file():
        return json.loads(STATE_FILE.read_text())
    return None


def save_state(state: dict) -> None:
    STATE_FILE.parent.mkdir(parents=True, exist_ok=True)
    tmp = STATE_FILE.with_suffix(".tmp")
    tmp.write_text(json.dumps(state, indent=1))
    tmp.replace(STATE_FILE)


def poll(token: str, chat_id: str, dry_run: bool) -> None:
    new = snapshot()
    old = load_state()
    if old is None:
        for pr in new["prs"].values():
            pr["reported_check"] = pr["check"]
        message = summary(new)
    else:
        events = diff(old, new)
        message = "🏈 4th N Yeet update\n\n" + "\n\n".join(events) if events else ""
    if message:
        if dry_run:
            print(message, end="\n\n", flush=True)
        else:
            send(token, chat_id, message)
    if not dry_run:
        save_state(new)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--watch", action="store_true", help="keep running and post changes")
    parser.add_argument("--interval", type=int, default=60,
                        help="seconds between checks in --watch; changes in one check go in one message (default 60)")
    parser.add_argument("--dry-run", action="store_true", help="print messages instead of sending; state is not saved")
    parser.add_argument("--reset", action="store_true", help="forget saved state, so the next run posts the summary again")
    args = parser.parse_args()

    if args.reset and STATE_FILE.exists():
        STATE_FILE.unlink()

    token, chat_id = load_config()
    if not args.dry_run and not (token and chat_id):
        print(f"Missing bot token or chat id. Set TELEGRAM_STATUS_CHAT_ID in {CONFIG_FILE} "
              "(see tools/telegram_status/README.md).", file=sys.stderr)
        return 2

    while True:
        try:
            poll(token, chat_id, args.dry_run)
        except (subprocess.CalledProcessError, RuntimeError, urllib.error.URLError, OSError) as error:
            # Skip this round; state is not saved, so the changes are posted next time.
            print(f"[telegram_status] {type(error).__name__}: {error}", file=sys.stderr)
            if not args.watch:
                return 1
        if not args.watch:
            return 0
        time.sleep(max(args.interval, 30))


if __name__ == "__main__":
    sys.exit(main())
