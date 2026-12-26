---
name: commit-push
description: commitして、pushする
---

## 手順

1. `git status` と `git diff` で変更内容を確認する
2. 今回の作業に関連するファイルのみを `git add [specific-files]` でステージングする
3. `git diff --cached` でステージング内容を確認する
4. `git log --oneline -5` で最近のコミットメッセージを確認する
5. Conventional Commits に従ったコミットメッセージを作る
6. `git commit` を実行する
7. `git pull --rebase --autostash` で取り込んでから、`git push` を実行する（GitHub Actions などがリモートに足したコミットで、push が断られないようにする）。リモートにまだないブランチは、取り込まずに `git push -u origin HEAD` で送る

## Format

```text
{type}: {description}
{optional body}
```

## Type

- `feat`: 新機能
- `fix`: バグ修正
- `docs`: ドキュメントのみの変更
- `style`: コードの意味に影響しない変更
- `refactor`: バグ修正や機能追加を伴わないコード変更
- `perf`: パフォーマンス改善
- `test`: テストの追加・修正
- `chore`: ビルドプロセスやツールの変更
- `ci`: CI 関連の変更
- `build`: ビルドシステムや依存関係の変更

## Guidelines

- Conventional Commits 形式に従う
- `description` も英語で書く
- 1 行で簡潔に説明する
- 現在形または命令形で書く
- 適切な単位に分割する
- 複数の変更がある場合は主要な変更に焦点を当てる

## Constraints

- `git add .` と `git add -A` は使わない
- 関係ない変更をコミットに含めない
- 自動生成ファイルや一時ファイルが含まれていないか確認する
- ステージング前後で必ず差分を確認する
- `.env` や認証情報ファイルは含めない
- `main` への push の確認は、リポジトリの `AGENTS.md` に決まりがあればそれに従う。なければ次のとおり
  - 個人のリポジトリ: 確認せずに進める。push で本番に自動で反映される変更（Worker のデプロイなど）を含むときだけ、反映されるものを伝えて確認する
  - AillisInc のリポジトリ: 事前に確認する
