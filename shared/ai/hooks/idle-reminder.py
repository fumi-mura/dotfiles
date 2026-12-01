#!/usr/bin/env python3
# Claude Code の UserPromptSubmit フック。前の返答から1時間以上空いた大きな会話への依頼を、送る前に1回だけ止める。
# プロンプトのキャッシュは1時間で切れ、続けると会話全体を書き直す（1回で通常の返答の10回分ほど）。
# 送った後に知らせても書き直しは済んでいるため送る前に止め、同じ会話でもう一度送れば通す。
import json
import os
import sys
import tempfile
from datetime import datetime, timezone

IDLE_MINUTES = 60
# これより短い会話は書き直しても安く、止める手間のほうが大きい
MIN_CONTEXT_TOKENS = 100_000
# 人が打った依頼ではなく Claude Code が自分で始める依頼。作業の完了通知などはタグで始まるので is_auto で見分ける
AUTO_PREFIXES = ("Your claude.ai usage limit has reset",)


def last_reply(transcript_path):
    try:
        with open(transcript_path, encoding="utf-8") as file:
            lines = file.readlines()
    except OSError:
        return None
    for line in reversed(lines):
        try:
            entry = json.loads(line)
        except ValueError:
            continue
        message = entry.get("message") or {}
        usage = message.get("usage")
        if entry.get("type") != "assistant" or not usage or not entry.get("timestamp"):
            continue
        if message.get("model") == "<synthetic>":
            continue
        tokens = sum(usage.get(key, 0) for key in ("input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens"))
        return entry["timestamp"], tokens
    return None


def is_auto(prompt):
    if prompt.startswith("<"):
        return not prompt.startswith("<pasted_content")
    return prompt.startswith(AUTO_PREFIXES)


def main():
    try:
        payload = json.load(sys.stdin)
    except ValueError:
        return
    if is_auto(payload.get("prompt") or ""):
        return
    reply = last_reply(payload.get("transcript_path", ""))
    if not reply:
        return
    stamp, tokens = reply
    minutes = (datetime.now(timezone.utc) - datetime.fromisoformat(stamp.replace("Z", "+00:00"))).total_seconds() / 60
    if minutes < IDLE_MINUTES or tokens < MIN_CONTEXT_TOKENS:
        return

    state_dir = os.environ.get("IDLE_REMINDER_STATE_DIR") or os.path.join(tempfile.gettempdir(), "idle-reminder")
    marker = os.path.join(state_dir, payload.get("session_id") or "unknown")
    try:
        with open(marker, encoding="utf-8") as file:
            if file.read() == stamp:
                return
    except OSError:
        pass
    os.makedirs(state_dir, exist_ok=True)
    with open(marker, "w", encoding="utf-8") as file:
        file.write(stamp)

    reason = (
        f"前の返答から {int(minutes)} 分空いたため、この会話（{tokens // 1000}k トークン）を続けると全体を読み込み直します。"
        "別の作業なら /new で始めてください。続けるなら、同じ依頼をもう一度送ってください。"
        "/handoff もこの会話を読み込み直します。"
    )
    print(json.dumps({"decision": "block", "reason": reason}, ensure_ascii=False))


if __name__ == "__main__":
    main()
