#!/usr/bin/env python3
"""Claude の会話の記録から、スキルの使われ方を調べる。読み取り専用。

usage.py count                 スキルごとの使った回数と最後の日
usage.py talk SKILL [--turns N]  使ったあとのユーザーの発言（直しを頼まれた所を探す）
"""
import argparse
import collections
import datetime
import glob
import json
import os
import re

PROJECTS = os.environ.get("CLAUDE_PROJECTS_DIRS", "~/.claude/projects:~/.claude-team/projects")
SKILLS = os.environ.get("SKILLS_DIR", os.path.join(os.path.dirname(os.path.realpath(__file__)), "../.."))


def day(row):
    stamp = datetime.datetime.fromisoformat(row["timestamp"].replace("Z", "+00:00"))
    return stamp.astimezone().strftime("%Y-%m-%d")


def conversations():
    seen = set()
    for folder in PROJECTS.split(":"):
        for path in sorted(glob.glob(os.path.join(os.path.expanduser(folder), "*", "*.jsonl")), key=os.path.getmtime):
            rows = []
            with open(path, errors="replace") as file:
                for line in file:
                    if '"user"' not in line and '"Skill"' not in line:
                        continue
                    try:
                        row = json.loads(line)
                    except ValueError:
                        continue
                    if not isinstance(row, dict) or row.get("type") not in ("user", "assistant") or "timestamp" not in row:
                        continue
                    # 再開した会話には前の会話の行が写されるので、同じ行は1回だけ数える
                    if row.get("isSidechain") or row.get("isMeta") or row.get("uuid") in seen:
                        continue
                    seen.add(row.get("uuid"))
                    rows.append(row)
            yield path, rows


def events(row):
    content = row.get("message", {}).get("content")
    blocks = [{"type": "text", "text": content}] if isinstance(content, str) else content or []
    for block in blocks:
        if row["type"] == "assistant":
            if block.get("type") == "tool_use" and block.get("name") == "Skill":
                yield "skill", block["input"].get("skill", "")
        elif block.get("type") == "text":
            text = block["text"].strip()
            command = re.search(r"^<command-name>/?([^<]+)</command-name>", text, re.M)
            if command and text.startswith("<command-"):
                yield "skill", command.group(1)
            elif text and not text.startswith(("<", "This session is being continued")):
                yield "text", text


def count():
    uses, last, days = collections.Counter(), {}, []
    for _, rows in conversations():
        for row in rows:
            days.append(day(row))
            for kind, value in events(row):
                if kind == "skill":
                    uses[value] += 1
                    last[value] = max(last.get(value, ""), day(row))
    names = [os.path.basename(os.path.dirname(path)) for path in glob.glob(os.path.join(SKILLS, "*", "SKILL.md"))]
    print(f"記録の期間: {min(days, default='-')} 〜 {max(days, default='-')}"
          "（しばらく開いていない会話の記録は消えるので、古い時期ほど抜けている）\n")
    print("| スキル | 使った回数 | 最後 |\n|---|---|---|")
    for name in sorted(names, key=lambda n: (-uses[n], n)):
        print(f"| {name} | {uses[name]} | {last.get(name, '-')} |")


def talk(skill, turns):
    for path, rows in conversations():
        left = 0
        for row in rows:
            for kind, value in events(row):
                if kind == "skill":
                    left = turns if value == skill else 0
                    if left:
                        print(f"\n## {day(row)} {path}")
                elif left:
                    left -= 1
                    print("- " + " ".join(value.split())[:300])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("count")
    talking = commands.add_parser("talk")
    talking.add_argument("skill")
    talking.add_argument("--turns", type=int, default=3)
    args = parser.parse_args()
    count() if args.command == "count" else talk(args.skill, args.turns)


if __name__ == "__main__":
    main()
