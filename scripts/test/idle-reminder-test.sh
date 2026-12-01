#!/bin/bash
# idle-reminder.py が、前の返答から1時間以上空いた大きな会話の依頼を、送る前に1回だけ止めるかを検証する

set -uo pipefail

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "${TEST_DIR}/../.." && pwd)"
HOOK="${ROOT_DIR}/shared/ai/hooks/idle-reminder.py"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
export IDLE_REMINDER_STATE_DIR="${WORK}/state"

failures=0

check() {
  if [[ "$2" == "ok" ]]; then
    printf '  ok   %s\n' "$1"
  else
    failures=$((failures + 1))
    printf '  FAIL %s\n     -> %s\n' "$1" "$3"
  fi
}

# 最後の返答が $1 分前で、その返答の会話の長さが $2 トークンの transcript を作る
write_transcript() {
  python3 - "${WORK}/transcript.jsonl" "$1" "$2" <<'PY'
import json, sys
from datetime import datetime, timedelta, timezone
path, minutes, tokens = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
now = datetime.now(timezone.utc)
stamp = lambda m: (now - timedelta(minutes=m)).strftime("%Y-%m-%dT%H:%M:%S.000Z")
usage = {"input_tokens": 2, "cache_creation_input_tokens": 1000, "cache_read_input_tokens": tokens - 1002, "output_tokens": 300}
lines = [
    {"type": "user", "timestamp": stamp(minutes + 1), "message": {"role": "user", "content": "直して"}},
    {"type": "assistant", "timestamp": stamp(minutes), "message": {"role": "assistant", "content": [{"type": "text", "text": "直しました"}], "usage": usage}},
]
with open(path, "w") as f:
    for line in lines:
        f.write(json.dumps(line, ensure_ascii=False) + "\n")
PY
}

# 今の transcript に依頼 $1 を送ったときのフックの出力
send() {
  python3 -c 'import json, sys; print(json.dumps({"session_id": "s1", "transcript_path": sys.argv[1], "prompt": sys.argv[2]}, ensure_ascii=False))' \
    "${WORK}/transcript.jsonl" "$1" | python3 "${HOOK}"
}

blocked() {
  [[ "$1" == *'"decision": "block"'* && "$1" == *"/new"* ]]
}

write_transcript 90 200000
out="$(send "次")"
blocked "${out}" && check "90分空いた20万の会話は止める" ok || check "90分空いた20万の会話は止める" ng "${out}"
[[ "${out}" == *"200k"* ]] && check "止めるときに会話の長さを出す" ok || check "止めるときに会話の長さを出す" ng "${out}"

out="$(send "次")"
[[ -z "${out}" ]] && check "止めた後にもう一度送れば通す" ok || check "止めた後にもう一度送れば通す" ng "${out}"

write_transcript 70 200000
out="$(send "次")"
blocked "${out}" && check "通した後にまた1時間空いたら、また止める" ok || check "通した後にまた1時間空いたら、また止める" ng "${out}"

rm -rf "${IDLE_REMINDER_STATE_DIR}"
write_transcript 10 200000
out="$(send "次")"
[[ -z "${out}" ]] && check "10分なら止めない" ok || check "10分なら止めない" ng "${out}"

write_transcript 90 50000
out="$(send "次")"
[[ -z "${out}" ]] && check "5万の会話なら止めない" ok || check "5万の会話なら止めない" ng "${out}"

write_transcript 90 200000
out="$(send $'<task-notification>\n<task-id>b1</task-id>')"
[[ -z "${out}" ]] && check "作業の完了通知は止めない" ok || check "作業の完了通知は止めない" ng "${out}"

out="$(send "Your claude.ai usage limit has reset. Continue the task you were working on.")"
[[ -z "${out}" ]] && check "使用上限が戻った後の自動の続行は止めない" ok || check "使用上限が戻った後の自動の続行は止めない" ng "${out}"

out="$(send $'<pasted_content id="a">\nログ\n</pasted_content id="a">\nこれを見て')"
blocked "${out}" && check "貼り付けで始まる依頼は止める" ok || check "貼り付けで始まる依頼は止める" ng "${out}"

out="$(printf '{"session_id":"s1","transcript_path":"%s/none.jsonl","prompt":"x"}' "${WORK}" | python3 "${HOOK}")"
[[ -z "${out}" ]] && check "記録がなければ止めない" ok || check "記録がなければ止めない" ng "${out}"

if [[ ${failures} -gt 0 ]]; then
  exit 1
fi
