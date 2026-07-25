# トラブルシューティング

> [資料目次](README.md) ｜ [振り返りとリソース削除](11-wrap-up.md) ｜ [Codespaces 代替手順](91-codespaces-fallback.md)

## Cosmos DB Emulator が起動しない

Codespaces の作成時に Microsoft Container Registry への接続がタイムアウトしても、Codespace 自体は開けるようにしています。ターミナルが使用できるようになってから、次を実行してください。

```bash
bash .devcontainer/scripts/start-cosmos-emulator.sh
```

このスクリプトは Emulator イメージの取得を複数回試行します。起動後に接続を確認します。

```bash
docker ps --filter name=swallowkit-cosmos-emulator
curl -I http://localhost:8081
```

使用するイメージは、Microsoft の現行ドキュメントに記載されている `mcr.microsoft.com/cosmosdb/linux/azure-cosmos-emulator:vnext-latest` です。

- `TLS handshake timeout` や `i/o timeout` の場合は、Microsoft Container Registry への一時的な通信エラーです。少し時間を置いて起動スクリプトを再実行する
- `docker info` が失敗する場合は、Docker-in-Docker の準備が完了していない可能性があるため、Codespace を再起動する
- コンテナーが停止している場合は、`docker logs --tail 100 swallowkit-cosmos-emulator` で起動ログを確認する
- `Ready` と表示されても接続できない場合は、ポート 8081 を別のプロセスが使用していないか `docker ps` で確認する

## provision が完了しない

- `az account show` でサブスクリプションを確認する
- リソースプロバイダーの登録状況を確認する
- リージョンのクォータや Flex Consumption の利用可否を確認する
- Cosmos DB Free Tier がすでに使用済みというエラーの場合は、[Part 2 の Serverless への切り替え手順](02-schema-scaffold-and-provision.md#free-tier-の作成に失敗した場合)を実施する
- 当日は代替手順で LINE連携を確認する

## Data Explorer でデータを確認できない

このハンズオンで作成する Cosmos DB アカウントはキーベース認証を無効にしています。Azure Portal の Data Explorer でデータを確認する場合は、Portal へサインインしているユーザーに Cosmos DB のデータ読み取り権限が必要です。サブスクリプションの所有者または共同作成者であっても、Cosmos DB のデータプレーン権限は別に割り当てます。

次のようなエラーが表示された場合が該当します。

```text
Request is blocked because principal [...] does not have required RBAC permissions to perform action [Microsoft.DocumentDB/databaseAccounts/readMetadata]
```

まず、Portal へサインインしているユーザーのプリンシパル ID を確認します。

```bash
az ad signed-in-user show --query id --output tsv
```

表示された値を `<principal-id>` へ指定し、閲覧用の `Cosmos DB Built-in Data Reader` ロールを割り当てます。

```bash
az cosmosdb sql role assignment create \
  --resource-group rg-coupon-handson \
  --account-name cosmos-coupon-miniapp \
  --principal-id <principal-id> \
  --role-definition-id 00000000-0000-0000-0000-000000000001 \
  --scope "/"
```

Part 2 でリソースグループ名またはプロジェクト名を変更した場合は、`--resource-group` と `--account-name` を実際の名前へ置き換えてください。ロールの反映には数分かかる場合があります。反映後、Azure Portal の Data Explorer を再読み込みします。

## リソースグループを削除できない

- `az account show` で削除対象と同じサブスクリプションを選んでいるか確認する
- `az account show --query state --output tsv` が `Enabled` を返すか確認する
- 対象リソースグループに削除ロックが設定されていないか確認する
- Azure Portal で、自身が契約しているサブスクリプションの**アクセス制御（IAM）**から自分のアクセス権を確認する
- 一部のリソースが削除中の場合は、数分待ってから `az group exists --name rg-coupon-handson` で再確認する。Part 2 で名前を変更した場合は、変更後の名前を指定する

## 管理画面がログインなしで開く

- `staticwebapp.config.json` がデプロイ成果物のルートに含まれているか確認する
- `/line*` より前に `/*` を置いていないか確認する
- GitHub Actions のデプロイログを確認する

## LINE画面でも GitHub ログインを要求される

- `staticwebapp.config.json` で `/line*` が `/*` より前にあるか確認する
- `/api/line*` の公開ルールも追加されているか確認する
- `/_next*` と `/.swa*` の匿名公開ルールが `/*` より前にあるか確認する

## 「会員証を準備しています...」から進まない

会員証の文字は表示されるのにプロフィールやエラーへ切り替わらない場合、サーバーが返した HTML だけが表示され、React が起動していない可能性があります。

- ブラウザーの開発者ツールまたは Static Web Apps のログで、`/_next/*` へのリクエストが GitHub ログインへリダイレクトされていないか確認する
- `staticwebapp.config.json` で `/_next*` と `/.swa*` を `anonymous` にし、認証必須の `/*` より前へ置く
- 修正後に再デプロイし、古い画面が残る場合は LINEミニアプリを閉じて開き直す

`/_next/*` は Next.js の JavaScript や CSS です。`/line*` だけを匿名公開しても、これらが読み込めなければ LIFF の初期化やプロフィール取得は実行されません。

## LINEミニアプリが開かない

- LINE Developers のエンドポイント URL が `https://<SWAホスト>/line` になっているか
- LIFF ID が正しいか
- Scope に `openid` があるか
- 会員証は `https://miniapp.line.me/<LIFF ID>`、個別画面はエンドポイント `/line` からの相対パスを続けた URL になっているか

## アンケートを読み込めない

- `LINE_MINIAPP_CHANNEL_ID` が Functions の App Settings に設定されているか
- `functions/src/auth/schemes/line-user/verifier.ts` が生成直後のスタブのままになっていないか
- `/api/line/campaign/{id}` が 401 を返していないか
- Campaign が Azure Cosmos DB に登録されているか
- コンテナー名とパーティションキーが生成コードと一致しているか
- Functions ログに `TypeError: Invalid URL` と `input: 'undefined'` が出る場合は、`cosmos-client.ts` が SwallowKit の生成物と異なる環境変数名を参照していないか確認する

### HTTP ステータス別の切り分け

`/api/line/campaign/{id}` が返すステータスで原因を切り分けられます。

**HTTP ステータス**は、API の処理結果を 3 桁の番号で表す共通ルールです。4xx は入力・認証・対象データなど呼び出し側に関係する問題、5xx はサーバー側の設定や処理に関係する問題の目安です。**Application Insights** は Azure 上のリクエスト、エラー、ログを確認する監視サービスで、画面だけでは原因が分からない 5xx の調査に使います。

| ステータス | 原因 | 対処 |
|---|---|---|
| 401 | LINE ID トークンが無効/未送信 | LIFF ログインを再実行、Scope に `openid` を含めて再ビルド |
| 404 | 該当 `campaignId` が Cosmos DB に存在しない | 管理画面で Campaign を登録、または `campaignId` を確認 |
| 500 / 502 | Next.js (SWA) から Functions へ接続できない、または host key がない | SWA アプリ設定 `BACKEND_FUNCTIONS_BASE_URL` と `BACKEND_FUNCTIONS_KEY` の存在を確認（値は表示・共有しない） |
| 503 | `LINE_MINIAPP_CHANNEL_ID` が Functions 側で未設定 | `az functionapp config appsettings set` で設定 |
| 503 / `External token verifier is not configured` | External Token 検証器が生成直後のスタブ | Part 4 に従い `functions/src/auth/schemes/line-user/verifier.ts` を LINE 検証実装へ置き換えて再デプロイ |
| 500 / `TypeError: Invalid URL` / `input: 'undefined'` | Cosmos DB エンドポイントの環境変数名が不一致 | Part 4 の `cosmos-client.ts` へ置き換え、Azure では `CosmosDBConnection__accountEndpoint`、データベース名には `COSMOS_DB_DATABASE_NAME` を使用 |
| 500 | その他のサーバーエラー | Function App の Application Insights でログ確認 |

## パーマネントリンクからルートページに戻ってしまう

LINE Developers コンソールのエンドポイントは `https://<SWAホスト>/line` にします。会員証は `https://miniapp.line.me/<LIFF ID>`、アンケートは `https://miniapp.line.me/<LIFF ID>/campaign/<campaignId>/survey` で開きます。LIFF URL に続けるパスはエンドポイントからの相対パスなので、`/line` をもう一度付けません。

- `app/layout.tsx` に `LiffStateInitializer` が配置され、`?liff.state` を検知して `initializeLiff()` を呼ぶ実装になっているか
- 環境変数 `NEXT_PUBLIC_LIFF_ID` がビルド時に渡されているか（GitHub Actions の Repository variables）
- ブラウザの URL に `?liff.state=...` が付与されているか（付いていれば LIFF サーバーまでは到達している）

## シェアターゲットピッカーが開かない

- LINE Developers コンソールで機能を有効にしているか
- LINEアプリ内で開いているか
- `liff.isApiAvailable('shareTargetPicker')` が true か
- Flex Message の URI がパーマネントリンクになっているか

## 回答済みなのにアンケートフォームが表示される

- Part 4 の `get-line-campaign.ts` が、現在の LINEユーザーの `SurveyResponse` を決定的な ID で取得しているか確認する
- GET `/api/line/campaign/{campaignId}` の `participation` が `null` になっていないか確認する
- `SurveyResponses` と `Coupons` で、対象データの `campaignId` が同じか確認する
- `SurveyForm.tsx` が取得した `participation` を `result` へ設定しているか確認する
- 修正後の Functions と Static Web Apps が両方デプロイ済みか確認する

## 共有後も「共有済み」にならない

- `app/api/line/campaign/[id]/route.ts` に PUT が追加されているか確認する
- `get-line-campaign` Function の `methods` が `['GET', 'PUT']` になっているか確認する
- ブラウザーのネットワーク情報で、PUT `/api/line/campaign/{campaignId}` が 200 を返しているか確認する
- Azure Cosmos DB Data Explorer で、友だち用 Coupon に `shareTokenHash` が保存されているか確認する
- シェアターゲットピッカーをキャンセルした場合は未共有のままになるため、`shareTokenHash` がないことが正常です

## Codespaces 代替ルートが開かない

- ポート 3000 が Public か
- `swallowkit dev` が動作中か
- 組織ポリシーで Public ポートが禁止されていないか
