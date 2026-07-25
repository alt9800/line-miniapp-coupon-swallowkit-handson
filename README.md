# 環境構築につまずかない！Azure × スキーマ駆動で作って学ぶ LINEミニアプリ（クーポン編）

GitHub Codespaces と SwallowKit を使い、アンケート回答をきっかけにクーポンを発行・共有する LINEミニアプリを作るハンズオン用テンプレートです。本編 Part 1〜7 は約 2 時間で、アンケート回答と本人用・友だち用クーポンの発行までを実装します。Part 8〜10 は、シェアとクーポン受取を追加する発展編です。

> Azure Static Web Apps は Free を使用しますが、Cosmos DB や Azure Functions など、課金対象になり得るリソースも作成されます。ハンズオン終了後は、資料 `11` の Azure リソース削除まで必ず実施してください。

## ハンズオンを始める

1. このリポジトリから **Use this template** を選び、自分のリポジトリを作成します。
2. 作成したリポジトリで **Code** → **Codespaces** → **Create codespace on main** を選びます。
3. Codespace の準備が完了したら、[ハンズオン資料](docs/README.md)を先頭から進めます。

Codespace には Node.js、Azure CLI、Azure Functions Core Tools、Azure Static Web Apps CLI、Cosmos DB Emulator など、ハンズオンで利用する開発環境が自動的に用意されます。

## 事前に必要なもの

- GitHub アカウント
- Azure サブスクリプション
- LINEアカウント
- LINE Developers コンソールを利用できるアカウント

詳しい構成、注意事項、当日の進め方は[概要・システム構成・事前準備](docs/00-overview-and-prerequisites.md)を参照してください。

## 資料一覧

### 学習者向け：本編

- `00` [概要・システム構成・事前準備](docs/00-overview-and-prerequisites.md)
- `01` [Part 1：Codespaces を起動して SwallowKit を初期化する](docs/01-initialize-project.md)
- `02` [Part 2：スキーマから CRUD を生成し、Azure の作成を始める](docs/02-schema-scaffold-and-provision.md)
- `03` [Part 3：認証・ LIFF ・会員証を実装する](docs/03-configure-auth-and-liff.md)
- `04` [Part 4：アンケート回答とクーポン発行を実装する](docs/04-implement-line-features.md)
- `05` [Part 5：LINEミニアプリチャネルを作成する](docs/05-prepare-line-mini-app.md)
- `06` [Part 6：本編を GitHub Actions で Azure へデプロイする](docs/06-deploy-core-with-ci-cd.md)
- `07` [Part 7：Azure と LINE を接続して本編を確認する](docs/07-connect-and-test-core.md)

### 学習者向け：発展編

- `08` [Part 8：シェアターゲットピッカーを実装する](docs/08-share-target-picker.md)
- `09` [Part 9：友だちがクーポンを受け取る処理を実装する](docs/09-claim-gift-coupon.md)
- `10` [Part 10：発展機能を CI/CD で反映する](docs/10-deploy-advanced-with-ci-cd.md)

### 終了作業（必須）

- `11` [振り返りと Azure リソースの削除](docs/11-wrap-up.md)

### 困ったとき

- `90` [トラブルシューティング](docs/90-troubleshooting.md)
- `91` [Azure へデプロイできなかった場合の代替手順](docs/91-codespaces-fallback.md)（必要な場合のみ）

### 注意事項・準備資料

- `99` [注意事項・事前準備・仕様確認・参考資料](docs/99-preparation-notes-and-references.md)

## ライセンス

このリポジトリは [MIT License](LICENSE) の下で公開されています。
