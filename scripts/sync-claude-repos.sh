#!/bin/bash
# Claude の設定・指示・スキル・hooks を、ai/claude-repos.txt に書いたリポジトリの .claude/ に写す。
# クラウドのセッションは ~/.claude を読まず、リンクも辿れないため、中身を写してコミットする。
# Mac ではホームの設定も読まれるので、写した hooks と指示はクラウドのときだけ動くようにする。

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=./lib.sh
source "${SCRIPT_DIR}/lib.sh"

# ai/claude/ の下は make link でホームに張られるため、一覧はその外に置く
REPOS_FILE="${CLAUDE_REPOS_FILE:-${ROOT_DIR}/ai/claude-repos.txt}"
SETTINGS="${ROOT_DIR}/ai/claude/.claude/settings.json"
# Mac の道具（terminal-notifier・sips・~/.local/bin/quiet）を使わない hooks だけを写す
PORTABLE_HOOKS=(japanese-reply.py idle-reminder.py)
CLOUD_ONLY='[ "$CLAUDE_CODE_REMOTE" = true ] || exit 0; '

repo_settings() {
  local names
  names="$(printf '%s\n' "${PORTABLE_HOOKS[@]}" | jq -R . | jq -s .)"
  # sandbox はクラウドで効くと通信が絞られるため外す
  jq --argjson names "${names}" --arg guard "${CLOUD_ONLY}" '
    del(.sandbox)
    | .hooks |= (
        with_entries(
          .value |= (
            map(.hooks |= map(select(.command as $c | $names | any(. as $n | $c | contains("~/.claude/hooks/" + $n)))))
            | map(select(.hooks | length > 0))
          )
        )
        | with_entries(select(.value | length > 0))
        | walk(if type == "object" and has("command")
               then .command |= ($guard + sub("~/\\.claude/hooks/"; "\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/"))
               else . end)
      )
    | .hooks.SessionStart += [{hooks: [{type: "command",
        command: ($guard + "cat \"$CLAUDE_PROJECT_DIR\"/.claude/shared/AGENTS.md")}]}]
  ' "${SETTINGS}"
}

sync_repo() {
  local repo="$1"
  local target="${repo}/.claude"
  local skill hook

  ensure_directory "${target}/skills"
  ensure_directory "${target}/hooks"
  ensure_directory "${target}/shared"

  repo_settings > "${target}/settings.json"
  # Mac では ~/.claude/CLAUDE.md と二重になるため、CLAUDE.md にはせず SessionStart でクラウドのときだけ読む
  cp "${ROOT_DIR}/shared/ai/AGENTS.md" "${target}/shared/AGENTS.md"
  for hook in "${PORTABLE_HOOKS[@]}"; do
    cp "${ROOT_DIR}/shared/ai/hooks/${hook}" "${target}/hooks/${hook}"
  done
  # リポジトリ独自のスキルは残し、dotfiles のスキルだけを置き換える
  for skill in "${ROOT_DIR}"/shared/ai/skills/*/; do
    rsync -a --delete --exclude .DS_Store "${skill}" "${target}/skills/$(basename "${skill}")/"
  done
  printf 'synced %s\n' "${target}"
}

main() {
  local line repo

  if [[ ! -f "${REPOS_FILE}" ]]; then
    return
  fi
  while IFS= read -r line || [[ -n "${line}" ]]; do
    line="${line%%#*}"
    line="$(printf '%s' "${line}" | sed 's/[[:space:]]*$//')"
    [[ -z "${line}" ]] && continue
    repo="${line/#\~/${HOME}}"
    if [[ ! -d "${repo}/.git" ]]; then
      warn "${repo} は git のリポジトリではないので写さない"
      continue
    fi
    sync_repo "${repo}"
  done < "${REPOS_FILE}"
}

main "$@"
