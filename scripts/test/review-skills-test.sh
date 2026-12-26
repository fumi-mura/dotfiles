#!/bin/bash
# review-skills の集計が、実際に使った回数だけを数え、使ったあとのユーザーの発言を拾うかを検証する

set -uo pipefail

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "${TEST_DIR}/../.." && pwd)"
USAGE="${ROOT_DIR}/shared/ai/skills/review-skills/scripts/usage.py"
WORK="$(mktemp -d)"
trap 'rm -rf "${WORK}"' EXIT
export CLAUDE_PROJECTS_DIRS="${WORK}/projects"
export SKILLS_DIR="${WORK}/skills"
export TZ="Asia/Tokyo"

failures=0

check() {
  if [[ "$2" == *"$3"* ]]; then
    printf '  ok   %s\n' "$1"
  else
    failures=$((failures + 1))
    printf '  FAIL %s\n     -> %s\n' "$1" "$2"
  fi
}

mkdir -p "${WORK}/projects/app" "${SKILLS_DIR}"/{deploy,tidy,unused}
touch "${SKILLS_DIR}"/{deploy,tidy,unused}/SKILL.md
python3 - "${WORK}/projects/app" <<'PY'
import json, sys
def user(uid, minute, content, **extra):
    return {"type": "user", "uuid": uid, "timestamp": f"2026-12-01T01:{minute:02}:00.000Z", "message": {"role": "user", "content": content}, **extra}
def tool(uid, minute, name, given):
    return {"type": "assistant", "uuid": uid, "timestamp": f"2026-12-01T01:{minute:02}:00.000Z",
            "message": {"role": "assistant", "content": [{"type": "tool_use", "name": name, "input": given}]}}
first = [
    user("u0", 0, "使う前の発言"),
    user("u1", 1, "<command-message>deploy</command-message>\n<command-name>/deploy</command-name>"),
    user("u2", 2, [{"type": "text", "text": "Base directory for this skill: /x"}], isMeta=True),
    user("u3", 3, [{"type": "tool_result", "content": "道具の結果"}]),
    user("u6", 3, "This session is being continued from a previous conversation"),
    user("u4", 4, "そこは違う、先に確認して"),
    tool("a1", 5, "Skill", {"skill": "tidy"}),
    user("u5", 6, [{"type": "text", "text": "ありがとう"}]),
    tool("a2", 7, "Bash", {"command": "grep '<command-name>/deploy</command-name>' x"}),
]
with open(f"{sys.argv[1]}/one.jsonl", "w") as f:
    f.write("壊れた行\n" + "".join(json.dumps(x, ensure_ascii=False) + "\n" for x in first))
# 再開した会話には、前の会話と同じ行が写される
with open(f"{sys.argv[1]}/two.jsonl", "w") as f:
    f.write("".join(json.dumps(x, ensure_ascii=False) + "\n" for x in first[:6]))
PY

count="$(python3 "${USAGE}" count)"
check "コマンドで使った回数" "${count}" "| deploy | 1 | 2026-12-01 |"
check "AI が呼んだ回数" "${count}" "| tidy | 1 | 2026-12-01 |"
check "使っていないスキル" "${count}" "| unused | 0 | - |"
check "記録の期間" "${count}" "2026-12-01"

talk="$(python3 "${USAGE}" talk deploy)"
check "使ったあとの発言" "${talk}" "そこは違う、先に確認して"
check "使う前の発言は出さない" "$(grep -c '使う前' <<<"${talk}")" "0"
check "道具の結果と本文は出さない" "$(grep -cE '道具の結果|Base directory|being continued' <<<"${talk}")" "0"
check "次のスキルのあとは出さない" "$(grep -c 'ありがとう' <<<"${talk}")" "0"

[[ "${failures}" -eq 0 ]]
