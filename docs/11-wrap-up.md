# Part 11：振り返りと Azure リソースの削除

> [資料目次](README.md) ｜ [前へ：Part 10（発展）](10-deploy-advanced-with-ci-cd.md) ｜ [Azure へデプロイできなかった場合](91-codespaces-fallback.md)

## SwallowKit が生成した部分

- Next.js 管理画面
- 管理用 BFF ルート
- Azure Functions CRUD
- Zod によるバリデーション
- Cosmos DB コンテナー定義
- Bicep による Azure リソース定義
- GitHub Actions ワークフロー

## 手動で実装した部分

- LINE利用者向けキャンペーン取得 API
- LIFF 初期化と LINEログイン
- アンケート回答画面
- アンケート回答とクーポン発行の業務アクション
- シェアターゲットピッカー
- クーポン受取処理
- Azure Static Web Apps の公開・保護ルート設定

## ハンズオン用 Azure リソースを削除する

> **ここまでがハンズオンの必須手順です。** Azure 上で継続利用しない場合は、費用が発生し続けないよう、作成したリソースグループを削除します。リソースグループを削除すると、その中の Cosmos DB データを含むリソースは元に戻せません。

今回作成したリソースのうち、特に Cosmos DB、Azure Functions、Storage、Application Insights、Log Analytics は課金対象になり得ます。Azure Static Web Apps は Free のためプラン利用料はかかりません。Cosmos DB で Serverless を選んだ場合は使用した RU とストレージ、Free Tier を選んだ場合でも無料枠を超えた分が課金対象です。詳しくは [Part 2 の課金が発生する可能性がある場所](02-schema-scaffold-and-provision.md#課金が発生する可能性がある場所)を確認してください。

費用情報は作成当日に確定・反映されるとは限りません。金額が表示されるのを待って削除を判断するのではなく、今後この環境を使用しない場合は、意図しない費用を防ぐためリソースグループごと削除します。

まず、Azure CLI が対象のサブスクリプションを向いていることを確認します。

```bash
az account show --output table
```

削除対象を変数へ設定し、リソース一覧を確認します。Part 2 で別の名前へ変更した場合は、`HANDSON_RESOURCE_GROUP` にも同じ名前を設定してください。

```bash
HANDSON_RESOURCE_GROUP="rg-coupon-handson"

az resource list \
  --resource-group "$HANDSON_RESOURCE_GROUP" \
  --output table
```

表示されたリソースがすべてこのハンズオン用であることを確認したら、リソースグループを削除します。

```bash
az group delete \
  --name "$HANDSON_RESOURCE_GROUP" \
  --yes
```

削除完了後、次のコマンドが `false` を返すことを確認します。

```bash
az group exists --name "$HANDSON_RESOURCE_GROUP"
```

Azure Portal から操作する場合は、**リソースグループ** → `rg-coupon-handson` → **リソース グループの削除**の順に選択し、画面の指示に従います。Part 2 で名前を変更した場合は、変更後のリソースグループを選択します。

### 削除後の確認

- Azure Portal のリソースグループ一覧から対象グループが消えている
- `az group exists` が `false` を返す
- LINE Developers に設定したエンドポイント URL を、必要に応じて空にするか別の URL へ戻す
- Codespaces を停止する。今後使わない場合は Codespace 自体も削除する

> リソースを削除しても、削除前に発生した利用分が後から請求される場合があります。削除は「以後の利用を止める」操作であり、すでに発生した費用を取り消す操作ではありません。

削除が失敗した場合は、まずサインイン中のアカウント、対象サブスクリプション、サブスクリプションの状態、削除ロックを自分で確認します。

```bash
az account show --query "{Name:name,State:state,User:user.name}" --output table
az lock list --resource-group "$HANDSON_RESOURCE_GROUP" --output table
```

誤ったサブスクリプションが選択されている場合は `az account set` で切り替えます。削除ロックが表示された場合は、自分で設定したロックであることを確認して Azure Portal から解除し、もう一度削除します。`AuthorizationFailed` が表示される場合は、自身が契約している Azure サブスクリプションの**アクセス制御（IAM）**で自分のアクセス権を確認してください。詳しくは [Azure Resource Manager のリソースグループ削除手順](https://learn.microsoft.com/azure/azure-resource-manager/management/delete-resource-group)を参照してください。

---

> これでハンズオンは終了です。[資料目次](README.md)へ戻ります。
