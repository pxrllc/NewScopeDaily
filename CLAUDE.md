# CLAUDE.md — NewsScope Daily

## プロジェクト概要

**NewsScope Daily** は、世界中のRSSフィードから記事を収集し、Google Gemini APIで日本語に翻訳・要約して GitHub Pages に配信する自動ニュースアグリゲーター。

- Live: https://pxrllc.github.io/NewScopeDaily/
- 毎日 JST 0:00 (UTC 15:00) に GitHub Actions で自動実行（実際の開始は3〜9時間遅れることが多い）

## 技術スタック

- **Runtime**: Node.js 20 + TypeScript (ts-node)
- **AI**: Google Gemini API (`@google/generative-ai`)
- **Frontend**: Vanilla JS + Leaflet.js (地図) + Marked.js (Markdown)
- **CI/CD**: GitHub Actions → GitHub Pages
- **構成**: サーバーレス。GitリポジトリをDBとして使用

## ディレクトリ構成

```
src/backend/         # バックエンド処理 (TypeScript)
  batch-runner.ts    # メインエントリポイント (npm run batch)
  rss-fetcher.ts     # OPMLからRSSフィードを取得
  gemini-client.ts   # Gemini APIとのやりとり (翻訳・要約・分類)
  data-generator.ts  # 静的JSONファイルの生成
  types.ts           # 型定義

public/              # GitHub Pages で配信される静的ファイル
  index.html         # メインUI
  about.html
  js/app.js          # フロントエンドロジック
  js/map-renderer.js # Leaflet地図レンダリング
  css/style.css
  data/daily/YYYY-MM-DD/  # 日次生成データ
    feed.json        # 記事一覧
    map.json         # 地図用データ
    world-summary.md / regional-summary.md

doc/
  global-perspectives.opml  # RSSソースリスト

logs/
  execution.log      # バッチ実行ログ

.github/workflows/
  daily-update.yml   # 毎日自動実行のワークフロー
```

## よく使うコマンド

```bash
# バッチ処理の実行（RSS取得 → Gemini処理 → JSON生成）
npm run batch

# 開発サーバー起動（フロントエンド確認）
npm run dev
```

## 環境変数

`.env` ファイルに設定:

```
GEMINI_API_KEY=your_api_key_here
```

GitHub Actions では `secrets.GEMINI_API_KEY` を使用。

## バッチ処理の流れ

1. **Fetch**: OPMLからRSSソースを読み込み、記事取得
2. **Filter**: ソースごと最大10件に絞り込み（合計約150件）
3. **Process**: Gemini APIでバッチ処理（10件ずつ）— 翻訳・分類・重要度スコアリング
4. **Summarize**: 世界トップニュースと地域別サマリー（曜日ローテーション）を生成
5. **Generate**: `public/data/daily/YYYY-MM-DD/` に JSON + Markdown を出力
6. **Manifest**: `available-dates.json` を更新（フロントエンドの日付ナビ用）

## Gemini の thinking 設定（コスト方針）

- 記事処理（`enrichBatch`）と疎通確認は **thinking OFF**（`thinkingBudget: 0`）。2026-11 の A/B 検証で、ON にしても精度が上がらず費用が約 3.5 倍になることを確認
- 世界／地域サマリーは **thinking ON**（API デフォルト）。ON のほうが品質が明確に高い（地名の取り違えなどが減る）
- 月額の目安は約 $3。検証ツール: `npm run thinking-ab`（thinking ON/OFF の比較）、`npm run compare`（OpenRouter の他モデルとの比較）。結果は `compare-results/`（gitignore 済み）に出力
- サマリー内のリンクは Gemini の出力が不安定なため、`summary-links.ts` で記事タイトルと照合し、Markdown リンクに後から変換している

## データ品質方針

- Gemini処理済みの記事のみ最終データに含める（生データは含めない）
- バッチ失敗時は生データをフォールバックとして使用し処理継続

## GitHub Actions ワークフロー

- スケジュール: `17 15 * * *` (UTC) = JST 0:17。GitHub は毎時0分（特に UTC 0:00）の予定実行を大きく遅らせたり落としたりするため、分を半端にしている。GitHub の遅延で開始が JST 0時をまたぐと日付が欠ける／重複するため、この時刻にしている
- 予備の実行: JST 9:23 (`23 0 * * *`)・10:41 (`41 1 * * *`)。予定実行はその日（JST）の `feed.json` が既にあれば処理をスキップするので、Gemini の処理は1日1回だけ。手動実行（workflow_dispatch）は常に処理する
- PC 側の予備: GitHub の予定実行が数日止まることがある（2026-12）ため、保守担当の Windows PC のタスクスケジューラ（タスク名 `NewsScopeDaily ensure update`、JST 9:50・11:30）が `scripts/ensure-daily-update.ps1` を実行する。公開中の `available-dates.json` に今日の日付がなく、実行中の run もなければ `gh workflow run` で起動する。ログは `logs/local-trigger.log`（gitignore 済み）。登録は `scripts/register-daily-task.ps1`
- `npm run batch` 実行後、`peaceiris/actions-gh-pages@v3` でデプロイ
- ログと生成データを `main` ブランチにコミット（`[skip ci]` 付き）
- `permissions: contents: write` が必要

## 注意事項

- `tsconfig.json` の `rootDir` は `./src`、`outDir` は `./dist`（ts-node は直接実行）
- フロントエンドは `public/js/` 以下の Vanilla JS（TypeScript ではない）
- `package.json` の依存関係はすべて `devDependencies`（サーバーレス構成のため）
