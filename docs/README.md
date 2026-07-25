# ハンズオン資料

本編 Part 1〜7 は約 2 時間です。まず回答と 2 枚のクーポン発行までを初回デプロイし、その後、希望者は Part 8〜10 でシェアと受取を追加して 2 回目の CI/CD を確認します。Azure へプロビジョニングした場合は、最後に Part 11 のリソース削除まで必ず実施してください。

## 学習者向け：本編

- `00` [概要・システム構成・事前準備](00-overview-and-prerequisites.md)
- `01` [Part 1：Codespaces を起動して SwallowKit を初期化する](01-initialize-project.md)
- `02` [Part 2：スキーマから CRUD を生成し、Azure の作成を始める](02-schema-scaffold-and-provision.md)
- `03` [Part 3：認証・ LIFF ・会員証を実装する](03-configure-auth-and-liff.md)
- `04` [Part 4：アンケート回答とクーポン発行を実装する](04-implement-line-features.md)
- `05` [Part 5：LINEミニアプリチャネルを作成する](05-prepare-line-mini-app.md)
- `06` [Part 6：本編を GitHub Actions で Azure へデプロイする](06-deploy-core-with-ci-cd.md)
- `07` [Part 7：Azure と LINE を接続して本編を確認する](07-connect-and-test-core.md)

## 学習者向け：発展編

- `08` [Part 8：シェアターゲットピッカーを実装する](08-share-target-picker.md)
- `09` [Part 9：友だちがクーポンを受け取る処理を実装する](09-claim-gift-coupon.md)
- `10` [Part 10：発展機能を CI/CD で反映する](10-deploy-advanced-with-ci-cd.md)

## 終了作業（必須）

- `11` [振り返りと Azure リソースの削除](11-wrap-up.md)

## 困ったとき

- `90` [トラブルシューティング](90-troubleshooting.md)
- `91` [Azure へデプロイできなかった場合の代替手順](91-codespaces-fallback.md)（必要な場合のみ）

## 注意事項・準備資料

- `99` [注意事項・事前準備・仕様確認・参考資料](99-preparation-notes-and-references.md)

> Part 2 の最後でプロビジョニングを開始した後は、完了を待つ間に Part 3〜5 を進めます。発展編を行わない場合は Part 7 から Part 11 へ進みます。
