# 0004: Claude Code は npm ではなく Homebrew の安定版で入れる

- 日付: 2026-11-21
- 状態: 有効
- 対象: `Brewfile` の `cask "claude-code"`

## 決定

Claude Code は Homebrew の `claude-code`（安定版）だけで入れ、npm（`npm install -g @anthropic-ai/claude-code`）では入れない。更新は `brew upgrade` で行う。消すときに `--zap` は付けない。

## 理由

- `.zshrc` で nodebrew の場所を PATH の先頭に足すので、両方入っていると npm 版が起動する。Homebrew で入れても効かないように見える。
- npm 版は Claude Code が自分で更新する。2026-11-20 に更新が途中で止まり、起動する本体がエラーを出すだけの仮のファイルのまま残った。Claude Code が `grep` を自分の本体で動かすので、開いていたセッションの `grep` も止まった。
- `claude-code@latest`（最新版）とは同時に入れられない。安定版は少し遅れて出るぶん、壊れた版を避けやすい。
- `brew uninstall --zap --cask claude-code` は `~/.claude.json`（ログインと設定）もゴミ箱に移す。
