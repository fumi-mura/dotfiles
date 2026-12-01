---
name: pixellab
description: PixelLab の API で、手持ちのドット絵（1枚）から動きのコマや、今の絵を見本にした1枚絵の下書きを作る。生成前にgenの見込みを伝えて確認し、終わったら消費したgenを報告して、一覧画像とGIFを開く
---

道具は `~/Program/aseprite-art/tools/` にある。コマンドはそのリポジトリの直下で実行する。

## 前提

- APIトークンはキーチェーンの `pixellab-api`（`animate_sprite.py` が読む）
- 画像から動きを作るのは有料プラン（Tier 1 以上）だけ。料金は月のgenから引かれる。64×64 の動きは1回1 gen、1枚絵の下書き（`generate`）と描き直し（`edit`）は1回10 gen
- 同時に流せるのは9本まで（Tier 1）。超えた分は 429 で断られ、gen は減らない。9本以内で流し、429 のときは待って送り直す
- 効果音と音楽は Tier 2 以上で使う（資料は効果音を Tier 1 と書いているが、Tier 1 では 403 で断られた）
- 更新日はアカウント画面の「Resets」「Renewal」で確かめる。同じ画面にAPIトークン（`pixl_` で始まる）が出ているので、その2行だけを取り出して読む

## 手順

1. **元の絵を用意する**: 64×64 の透過PNG。原本が `.aseprite` なら、影と効果のレイヤーを外して書き出す（`./aseprite -b --ignore-layer shadow --ignore-layer effect --frame-range 0,0 <原本> --save-as temp/<作業名>/src/<名前>.png`）。拡大した絵は渡さない
2. **確認を取る**: 呼ぶ回数・使うgen・指示文をユーザーに見せ、了承を得てから流す。`python3 -B tools/animate_sprite.py --balance` で残りを確かめる（gen は減らない）
3. **生成する**:
   ```sh
   python3 -B tools/animate_sprite.py --first <元の絵> --last <元の絵> --action "<英語の指示文>" --frames 8 --out temp/<作業名>/out/<名前>
   ```
   - `--last` に元の絵を渡すと、元の姿勢で終わる。姿勢を移る動きは、移った先の絵を渡す
   - 1回1〜3分かかる。複数あるときは並べて流す。一度送ると、手元を止めても gen は戻らない
4. **報告する**: 表示されたコマ数・秒数・使ったgen・残りのgenを伝える。並べて流すと「使ったgen」と `generations_used` にほかの分が混ざるので、`request.json` の `usage` か `--balance` の差で数える
5. **見せる**: `python3 -B tools/preview_frames.py temp/<作業名>/out/<名前> --out temp/<作業名>/preview` で一覧画像とGIFを作る。一覧画像を `open` でプレビューに開き、GIFは `open -R` でFinderに出す

## 1枚絵の下書き

新しい姿勢や物の絵を、今の絵を見本に描かせる。

```sh
python3 -B tools/edit_sprite.py generate --reference <見本1> --reference <見本2> --palette <色の見本> --seed <番号> --description "<英語の指示文>" --out temp/<作業名>/out/<名前>
```

- 出力の大きさは1枚目の見本に合う。1回で返るのは、64×64 で16枚、32×32 と16×16 で64枚
- 1種1回ずつ試し、外れた指示文を直してから、残りの回数を流す。見本を1枚に絞ると、向きや姿勢の指示が効きやすい（DictCatの仰向けは、寝姿だけを見本にしたら床に寝た形になった）
- 縁が細いときは、手元の `dictcat/tools/thicken_outline.py` で外側へ1画素足す（`edit` は縁を太くできず、色も変わった）

## 指示文

- 柄や色を書く前に、元の絵を拡大して確かめる（猫の白い足先を「灰色の毛」と書き、合わない候補が大半になった）

- 短い英語で、1回に1つの動きを書く。立つ・膨らむ・爆発のような流れを1回に詰め込むと、大きな姿勢の変化が省かれた
- 長い流れは区切り、区切りごとに最初と最後の絵を渡す
