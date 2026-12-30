# CLAUDE.md — chartjs2img

Chart.js の設定 JSON を受け取り、サーバーサイドで画像にレンダリングする。
HTTP API・CLI・TypeScript ライブラリの3形態で配布し、レンダリングエンジンは
`skia`（既定、ブラウザ不要）と `browser`（headless Chromium）の2つを持つ。
CLI のコマンド名は `chartjs2img`。

## 変更時の必須手順

**機能を追加した、オプションを増やした、既存の挙動を変えた — このいずれかをしたら、
3か所すべてを更新してから終わること。** どれか1つでも欠けると、人間か
エージェントのどちらかが古い情報で動くことになる。

| 更新先 | 対象 | やり方 |
| --- | --- | --- |
| ① ドキュメント | `README.md` | 手で更新。使い方が変わったときのみ |
| | `docs/en/**` と `docs/ja/**` | **両方**。片方だけ直すと翻訳がずれる |
| ② ヘルプ | `src/index.ts` の `printUsage()` | CLI のフラグ説明。人間もエージェントもまずここを読む |
| ③ **LLMナレッジ** | `src/llm-docs/<module>.ts` | 手書き。プラグイン1つにつき1ファイル |
| | `src/llm-docs/index.ts` | 章の登録と並び順 |
| | `plugins/chartjs2img/skills/*/SKILL.md` | 手順や前提が変わったとき |
| | `context7.json` の `rules` | 新しい落とし穴が生まれたとき |
| | `docs/public/llms*.txt` | **生成物。手編集しない** → `bun run ai:regen` |

③ を忘れやすい。ドキュメントとヘルプは人間が読んで気づくが、**LLMナレッジが
古いことには誰も気づかない** — エージェントが黙って間違えるだけで、症状は
「なぜかうまく使えない」という形でしか現れない。

判断に迷ったときの目安:

- **Chart.js プラグインを追加・更新した** → `src/template.ts` の `LIBS`、
  対応する `src/llm-docs/<plugin>.ts`、`src/llm-docs/index.ts` への登録。
  バージョン番号は README とドキュメントにも出る
- **CLI のフラグを足した** → `printUsage()` と `docs/en`・`docs/ja` の該当ページ。
  使い方が非自明なら `src/llm-docs/usage.ts` にも
- **既定値・出力形式・エラーの返し方を変えた** → ①②③ すべて。特に
  `usage.ts` と `context7.json` の該当 rule
- **エージェントが間違えやすい罠を見つけた** → `src/llm-docs/` の該当章と
  `context7.json` の `rules`
- **`src/examples.ts` / `src/template.ts` を触った** → `bun run docs:examples` で
  `docs/public/examples/*.png` を作り直す
- **エンジン（skia / browser）の挙動を変えた** → 両エンジンで差が出るなら
  必ず明記する。ここは利用者が最も混乱する

## 確認

CI と同じ順序で回す:

```bash
bun install --frozen-lockfile
bun run ai:regen                 # 生成物を作り直す（llms.txt / llms-full.txt）
bun run validate-plugin-skills   # SKILL.md の frontmatter とバージョン整合
bun run typecheck                # 型
bun test                         # ユニットテスト
```

生成物は `.gitignore` 済みでビルド時に毎回作るため、`git diff` で差分を追う必要はない
（Go 側の CLI とはここだけ方針が逆。詳細は下記「参照」の標準を見ること）。

CI も同じことをする。ローカルで通してから push すること。

CI の install は `scripts/ci-install.sh`（`bun install --frozen-lockfile` を最大3回）。
skia-canvas の install スクリプトはネイティブモジュールを GitHub Releases から1回だけ取りに行き、
504 などで失敗すると再試行せずに落ちる（2026-11-09 に全ジョブがこれで落ちた）。
ワークフローに install を足すときは、直接 `bun install` を書かずにこのスクリプトを呼ぶ。

## バイナリ（AOT）

配布するバイナリは `bun run build`（`bun build --compile --aot`）で事前コンパイルする。Bun ではまだ実験的な機能なので、
**起動するだけで良しとせず、`bash scripts/test-binary.sh ./chartjs2img` で全 example をソースからの描画と比べる。** CI とリリースが4環境で回す。

- クロスコンパイルできない。各 OS のランナーでビルドする（skia-canvas のためにもともとそうしている）
- `--minify` を付けない。skia-canvas がクラス名でネイティブの関数を引くので、`TypeError`（`this.native[...]`）で落ちる
- Bun の版は test / release / docs / publish の4つのワークフローで揃える。上げるときは `build` ジョブの比較が通ることを確かめる

## 依存

- `bun.lock` はコミットする（以前は .gitignore していた）。無いと CI の `--frozen-lockfile` が効かず毎回最新を解決し、
  Dependabot も推移的依存を見られない（アラート 0 のまま利用者側の `npm audit` で High 14 だった）
- `puppeteer-core` は 25 以上。24 系は最新の 24.43 でも `extract-zip`・`basic-ftp`・`zod` 3 が残る。25 は Node 22.12 以上を要るので
  `engines.node` もそれに合わせている
- `chartjs-chart-venn` は 4.3.7 以上。4.3.3 は `@upsetjs/venn.js` 1 → `fmin` 0.0.2 → `rollup` 0.25 を引き込んでいた。
  版を上げたら `src/template.ts` の `LIBS`（browser エンジンが CDN から読む版）も揃える
- 利用者に届くのはランタイム依存だけ。確認は `npm pack` した tarball を空のプロジェクトに入れて `npm audit`

## Node で動くこと（npm パッケージ）

npm の利用者は Bun ではなく Node で動かす。0.6.0〜0.7.1 は Bun でしか動かなかった（dist の import に拡張子が無く
`ERR_MODULE_NOT_FOUND`、bin は tarball に無い `src/index.ts`）のに、CI が Bun だけだったので誰も気づかなかった。

- **`src/` の相対 import は `./x.ts` と拡張子付きで書く。** tsc が dist で `./x.js` に書き換える
  （`module: nodenext` + `rewriteRelativeImportExtensions`）。拡張子を省くと `typecheck` が落ちる
- **ランタイムのコード（ライブラリ・CLI・サーバー）で `Bun.*` を使わない。** `node:fs` / `node:child_process` /
  `node:http` を使う。サーバーは Bun なら `Bun.serve`、Node なら `node:http`（`src/server.ts` の `listen`）
- **確認は `bun run test:pack`。** tarball を空のプロジェクトに入れて Node で import・CLI・serve を動かし、
  全 example を Bun の描画とピクセル比較する。CI の `test-node-package` が Node 22.12 / 24 / 26 で回す。
  `CHARTJS2IMG_TEST_BROWSER=1` で browser エンジンも試す
- 描画が時間に依存すると Node と Bun で結果が割れる（forceDirectedGraph がそうだった）。skia エンジンでは
  タイマー任せにせず同期的に決める

## バージョン

`package.json` の `version` が唯一の原本。`src/version.ts` がそれを読み、
`plugins/chartjs2img/.claude-plugin/plugin.json` の `version` は
これと一致していなければならない（`validate-plugin-skills` が検査し、
リリースワークフローがタグとの一致も検査する）。上げるときは同じコミットで両方。

## npm への公開

`v*` のタグを push すると `.github/workflows/publish.yml` がテストとビルドのあと npm に**そのまま公開する**
（承認待ちにしない）。認証は npm の Trusted Publishing（GitHub Actions の OIDC）で、`NPM_TOKEN` などのシークレットは使わない。
provenance は自動で付く。

```bash
# package.json の version を上げてコミット・push してから
git tag vX.Y.Z && git push origin vX.Y.Z
```

同じタグで release.yml（バイナリ・Docker）も動く。npm は publish.yml が出す（以前は手元から出していた）。
タグは plugin.json の version とも突き合わせる。

- タグと package.json の version が違えば落ちる。npm に同じ版があれば何もしない
- プレリリース（`1.2.0-beta.0`）は `latest` ではなく識別子の dist-tag（`beta`）で出る
- 手元から `npm publish` しない（トークンを置かない）
- タグを打ち直さずに出し直すときは、Actions の「Publish to npm」を workflow_dispatch で起動する（選んだブランチの package.json の版を出す）
- PR で `publish.yml` を変えると、公開せずにビルドと `npm pack --dry-run` までが走る
- package.json の `repository` はこのリポジトリを指すこと。provenance の検証で照合され、違うと公開が `E422` で落ちる（ワークフローが先に検査する）
- 前提: npmjs.com の `chartjs2img` の設定で、Trusted Publisher に GitHub Actions・`ideamans/chartjs2img`・`publish.yml`・権限 **publish** を登録してあること。
  stage publish の権限だけだと `npm publish` は `E403 OIDC permission denied` になる

## 参照

- 標準: <https://github.com/ideamans/go-llm-cli-kit/blob/main/LLM.md>
- 生成物と原本の対応: `.claude/rules/ai-artifacts-policy.md`
- 再生成のトリガー: `.claude/rules/regen-triggers.md`
- 再生成: `/regen-ai`
