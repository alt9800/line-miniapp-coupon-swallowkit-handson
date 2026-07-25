# 環境構築につまずかない！Azure × スキーマ駆動で作って学ぶ LINEミニアプリ（クーポン編）

> [資料目次](README.md) ｜ [すぐに始める：Part 1](01-initialize-project.md)

## このハンズオンで作るもの

飲食店やイベントの利用後にアンケートへ回答するとクーポンを受け取り、そのうち 1 枚を LINE の友だちへ贈れる LINEミニアプリを作ります。

完成すると、次の流れをスマートフォンで確認できます。

1. QR コードから LINEミニアプリを開く
2. アンケートへ回答する
3. 回答者本人用のクーポンを受け取る
4. 友だち用クーポンを LINE で送る
5. 受信者がクーポンを受け取る

最初からすべての技術や構成を覚える必要はありません。用語は、実際に登場する箇所でその都度説明を入れています。

## 始める前に確認するもの

次のアカウントを各自で用意してください。

- GitHub アカウント
- Azure サブスクリプション
- スマートフォンの LINEアプリ
- LINE Developers コンソールを利用できるアカウント

Azure サブスクリプションは、Azure 上に作るサービスとその料金を管理する単位です。このハンズオンでは、各自が契約しているサブスクリプションを使用します（無料試用版も可）。

### Azure のリソースプロバイダーを確認する

**リソースプロバイダー**は、Azure サブスクリプションで各サービスを作成・管理するための仕組みです。通常はリソース作成時に自動登録されますが、初めて使うサービスなどでは未登録のためプロビジョニングに失敗することがあります。

Azure Portal で **サブスクリプション** → 使用するサブスクリプション → **設定** → **リソース プロバイダー** を開き、次のプロバイダーが `Registered`（登録済み）になっていることを確認します。`NotRegistered` の場合は対象を選択して **登録** を押します。

| リソースプロバイダー | このハンズオンで使用するもの |
|---|---|
| `Microsoft.Web` | Azure Static Web Apps、Azure Functions |
| `Microsoft.DocumentDB` | Azure Cosmos DB for NoSQL |
| `Microsoft.Storage` | Functions 用ストレージ |
| `Microsoft.Insights` | Application Insights |
| `Microsoft.OperationalInsights` | Log Analytics |
| `Microsoft.Network`、`Microsoft.App` | Functions と Cosmos DB のネットワーク構成 |
| `Microsoft.Authorization`、`Microsoft.Resources` | ロール割り当て、Bicep デプロイ |

登録には数分かかることがあります。登録ボタンが押せない場合は、使用するサブスクリプションで `Contributor` または `Owner` のロールがあるか確認してください。

Azure CLI へログイン済みであれば、個別の状態確認と登録もできます。`Microsoft.Web` の部分は確認したいプロバイダー名へ置き換えます。

```bash
az provider show \
  --namespace Microsoft.Web \
  --query registrationState \
  --output tsv

az provider register --namespace Microsoft.Web
```

プロビジョニング時に `MissingSubscriptionRegistration` または `NoRegisteredProviderFound` が表示された場合は、エラーメッセージ内の `Microsoft.xxx` を確認し、同じ画面またはコマンドで登録状態を確認します。`NoRegisteredProviderFound` は、未登録だけでなく指定リージョンや API バージョンが未対応の場合にも表示されるため、登録済みならエラーに表示された対応リージョンも確認してください。

詳しい手順は Microsoft Learn の [Azure リソースプロバイダーと種類](https://learn.microsoft.com/azure/azure-resource-manager/management/resource-providers-and-types)と[リソースプロバイダー登録エラーの解決](https://learn.microsoft.com/azure/azure-resource-manager/troubleshooting/error-register-resource-provider)を参照してください。



> **終了時に Azure リソースを削除してください。**
> Cosmos DB、Azure Functions、Storage、Application Insights など、残しておくと費用が発生する可能性のあるリソースを作成します。Azure Static Web Apps は Free を使用しますが、継続利用しない場合はほかのリソースとまとめて、最後に [Part 11：Azure リソースの削除](11-wrap-up.md)を実施します。

## 当日の進め方

本編では、アプリの土台を生成し、Azure への初回デプロイ後、LINEログイン、会員証、アンケート回答、2 枚のクーポン発行まで確認します。友だちへのシェアとクーポン受取は、初回デプロイ後に取り組む発展編です。

| 区分 | 内容 | 目安 |
|---|---|---:|
| 本編 | Part 1〜7 | 約 2 時間 |
| 発展 | Part 8〜10 | 約 40 分＋デプロイ待ち時間 |
| 終了作業 | Part 11 で Azure リソースを削除 | 約 10 分 |

Azure へのデプロイが完了しない場合のみ、[Codespaces を使う代替手順](91-codespaces-fallback.md)を使用します。Data Explorer や診断コマンドは、各作業直後の「確認ポイント」と[トラブルシューティング](90-troubleshooting.md)に残しています。

> 次は [Part 1：Codespaces を起動して SwallowKit を初期化する](01-initialize-project.md)へ進みます。
