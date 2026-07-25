# 注意事項・事前準備・仕様確認・参考資料

> [資料目次](README.md)

このページには、ハンズオン開催前後の確認事項、途中でつまずいた場合の復帰方法、安全上の注意、実装の前提、関連する公式資料をまとめています。

## 事前準備

### 事前に確認・決定するもの

- SwallowKit 最新版で手順と生成結果が想定どおりになるか
- Node.js と npm のバージョン
- Cosmos DB Emulator の起動方法
- Azure リージョン
- QR コード作成サイト
- キャンペーン ID
- 参加者が使用するサブスクリプションで Cosmos DB Free Tier が利用可能か
- 参加者のリソースグループ名が基本の `rg-coupon-handson`、または同一サブスクリプション内で重複しない名前になっているか
- 終了時に全参加者がハンズオン用リソースグループを削除したか

### Codespaces へ事前導入するもの

- Node.js 22.x
- npm / npx
- Azure CLI
- Azure Functions Core Tools 4.x
- Azure Static Web Apps CLI
- SwallowKit VS Code 拡張機能
- Cosmos DB Emulator vNext（Codespaces 起動時に自動起動）
- GitHub CLI

### 当日の進行確認

- Part 2 末尾のプロビジョニングを開始したまま Part 3〜5 を進められているか
- Part 6 の初回 GitHub Actions が成功しているか
- Part 7 で回答と 2 枚のクーポン発行まで確認できたか
- 発展編を行う場合、Part 10 の 2 回目の GitHub Actions が成功したか
- 終了時に Part 11 のリソース削除を実施したか

### Codespaces 代替ルートの注意

Public ポートはインターネットから認証なしでアクセスできます。代替ルートを使用した場合は、終了時にポート 3000 が Private へ戻っていることを確認します。

## 仕様確認メモ

- SwallowKit `init` ではプロンプトで VNet 統合 `none` を選択する
- `create-model` でモデル雛形を作成し、編集後に `scaffold` する
- `swallowkit dev` は Next.js、Azure Functions、Cosmos DB Emulator をまとめて確認する
- `swallowkit provision` は Azure Static Web Apps、Functions、Cosmos DB などを作成する
- Azure Static Web Apps は `init` 時に `Free` を選択する
- Azure Static Web Apps のルートルールは上から順に評価される
- `anonymous` は未ログインを含む全ユーザー、`authenticated` は SWA でログイン済みのユーザーを表す
- LIFF の ID トークンを取得するには `openid` スコープが必要
- LINEミニアプリの個別ページを外部から開く場合はパーマネントリンクを使用する
- シェアターゲットピッカーの送信先ユーザー ID は取得できない
- Codespaces の Public ポートは URL を知る人が認証なしでアクセスできる

## 参考資料

- [Azure Cosmos DB Emulator vNext（Linux）](https://learn.microsoft.com/azure/cosmos-db/emulator-linux)
- [SwallowKit CLI リファレンス](https://himanago.github.io/swallowkit/ja/cli-reference)
- [SwallowKit 認証ガイド](https://himanago.github.io/swallowkit/ja/auth-guide)
- [Azure Static Web Apps の構成](https://learn.microsoft.com/azure/static-web-apps/configuration)
- [Azure Static Web Apps のホスティングプラン](https://learn.microsoft.com/azure/static-web-apps/plans)
- [Azure Static Web Apps の認証と認可](https://learn.microsoft.com/azure/static-web-apps/authentication-authorization)
- [LINEミニアプリの開発を始める](https://developers.line.biz/ja/docs/line-mini-app/develop/develop-overview/)
- [LIFF API リファレンス](https://developers.line.biz/ja/reference/liff/)
- [LINEミニアプリのパーマネントリンク](https://developers.line.biz/ja/docs/line-mini-app/develop/permanent-links/)
- [GitHub Codespaces のポート転送](https://docs.github.com/codespaces/developing-in-a-codespace/forwarding-ports-in-your-codespace)
- [Azure Cosmos DB の IP ファイアウォール](https://learn.microsoft.com/azure/cosmos-db/how-to-configure-firewall)
- [Azure Cosmos DB Free Tier](https://learn.microsoft.com/azure/cosmos-db/free-tier)
- [Azure Cosmos DB Serverless](https://learn.microsoft.com/azure/cosmos-db/serverless)
- [Azure Functions Flex Consumption の課金](https://learn.microsoft.com/azure/azure-functions/flex-consumption-plan#billing)
- [Azure リソースグループの削除](https://learn.microsoft.com/azure/azure-resource-manager/management/delete-resource-group)
