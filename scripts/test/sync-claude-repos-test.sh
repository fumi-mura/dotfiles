#!/bin/bash

set -uo pipefail

TEST_DIR="$(cd "$(dirname "$0")" && pwd)"
SYNC_SH="$(cd "${TEST_DIR}/.." && pwd)/sync-claude-repos.sh"
ROOT_DIR="$(cd "${TEST_DIR}/../.." && pwd)"
TEST_HOME="$(mktemp -d)"
trap 'rm -rf "${TEST_HOME}"' EXIT

REPO="${TEST_HOME}/repo"
mkdir -p "${REPO}/.git" "${REPO}/.claude/skills/own-skill"
touch "${REPO}/.claude/skills/own-skill/SKILL.md"
mkdir -p "${REPO}/.claude/skills/dotfiles"
touch "${REPO}/.claude/skills/dotfiles/stale.md"
printf '# comment\n~/repo  # trailing\n~/missing\n' > "${TEST_HOME}/repos.txt"

HOME="${TEST_HOME}" CLAUDE_REPOS_FILE="${TEST_HOME}/repos.txt" /bin/bash "${SYNC_SH}" >/dev/null 2>&1 || {
  echo 'FAIL 写すスクリプトが失敗した'
  exit 1
}

settings="${REPO}/.claude/settings.json"
fail() { echo "FAIL $1"; exit 1; }

cmp -s "${REPO}/.claude/shared/AGENTS.md" "${ROOT_DIR}/shared/ai/AGENTS.md" || fail '共通の指示を写していない'
cmp -s "${REPO}/.claude/skills/dotfiles/SKILL.md" "${ROOT_DIR}/shared/ai/skills/dotfiles/SKILL.md" || fail 'スキルを写していない'
[[ -e "${REPO}/.claude/skills/dotfiles/stale.md" ]] && fail 'dotfiles のスキルにない古いファイルを残した'
[[ -e "${REPO}/.claude/skills/own-skill/SKILL.md" ]] || fail 'リポジトリ独自のスキルを消した'
[[ -x "${REPO}/.claude/hooks/japanese-reply.py" ]] || fail 'hooks を写していない'
[[ -e "${REPO}/.claude/hooks/notify.sh" ]] && fail 'Mac でしか動かない hooks を写した'

jq -e 'has("sandbox") | not' "${settings}" >/dev/null || fail 'sandbox を外していない'
jq -e '.permissions.allow | length > 0' "${settings}" >/dev/null || fail '許可を写していない'
commands="$(jq -r '[.hooks[][].hooks[].command] | .[]' "${settings}")"
grep -q 'notify.sh\|quiet-commands\|shrink-image\|orca' <<< "${commands}" && fail 'Mac でしか動かない hooks を登録した'
grep -q '"$CLAUDE_PROJECT_DIR"/.claude/hooks/japanese-reply.py' <<< "${commands}" || fail 'hooks をリポジトリの中のパスにしていない'
grep -vq '^\[ "$CLAUDE_CODE_REMOTE" = true \] || exit 0; ' <<< "${commands}" && fail 'クラウドのときだけ動く条件のない hooks がある'
grep -q 'cat "$CLAUDE_PROJECT_DIR"/.claude/shared/AGENTS.md' <<< "${commands}" || fail '共通の指示を SessionStart で読んでいない'

# 条件はクラウドの外では何もせず、クラウドでは中身を動かす
guard_cmd="$(jq -r '.hooks.SessionStart[-1].hooks[0].command' "${settings}")"
[[ -z "$(CLAUDE_PROJECT_DIR="${REPO}" CLAUDE_CODE_REMOTE= /bin/sh -c "${guard_cmd}")" ]] || fail 'クラウドの外で共通の指示を出した'
CLAUDE_PROJECT_DIR="${REPO}" CLAUDE_CODE_REMOTE=true /bin/sh -c "${guard_cmd}" | cmp -s - "${ROOT_DIR}/shared/ai/AGENTS.md" || fail 'クラウドで共通の指示を出さなかった'

echo 'ok 一覧のリポジトリにだけ、クラウド向けに Claude の設定を写す'
