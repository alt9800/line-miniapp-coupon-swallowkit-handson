# Part 2：スキーマから CRUD を生成し、Azure の作成を始める

> [資料目次](README.md) ｜ [前へ：Part 1](01-initialize-project.md) ｜ [次へ：Part 3](03-configure-auth-and-liff.md)

**目安：25 分**。先にスキーマと CRUD を生成して、Cosmos DB コンテナーの Bicep 定義を揃えます。ローカル確認後に Azure のプロビジョニングを開始します。

## 3. 3 つのデータモデルを作成する

**データモデル**は、アプリが扱うデータのまとまりと項目を表す設計図です。今回は次の 3 つを使用します。

| モデル | 用途 |
|---|---|
| Campaign | 設問文、選択肢、クーポン名などのキャンペーン設定 |
| SurveyResponse | LINE利用者が送信したアンケート回答 |
| Coupon | 回答時に発行する本人用・友だち用クーポン |

まず、3 モデルのひな型を生成します。

```bash
npx swallowkit create-model campaign survey-response coupon
```

`shared/models/` に、3 つのモデルの TypeScript ファイルが生成されます。

![SwallowKit のモデル生成](images/02_create_models.png)

次の手順で、各モデルのスキーマを定義します。

### 3.1 Campaign

`shared/models/campaign.ts` を置き換えます。

Zod では、`z.object({...})` でオブジェクトの項目、`z.string()` や `z.number()` で型、`.min()` などで入力条件を表します。`.optional()` は省略可能、`.default()` は未指定時の初期値です。`z.infer<typeof Campaign>` により、このスキーマから TypeScript の型も作られるため、同じ項目定義を別ファイルへ書き直す必要がありません。

```ts
import { z } from 'zod/v4';

export const Campaign = z.object({
  id: z.string(),
  name: z.string().min(1, 'キャンペーン名は必須です'),
  surveyTitle: z.string().min(1, 'アンケートタイトルは必須です'),
  surveyDescription: z.string().optional(),
  ratingQuestionLabel: z.string().min(1, '評価設問は必須です'),
  multiSelectQuestionLabel: z.string().min(1, '複数選択設問は必須です'),
  multiSelectOptions: z.array(z.string().min(1)).min(1),
  commentQuestionLabel: z.string().min(1, '自由記述設問は必須です'),
  selfCouponTitle: z.string().min(1, '本人用クーポン名は必須です'),
  giftCouponTitle: z.string().min(1, '友だち用クーポン名は必須です'),
  expiresAt: z.string().nullable().default(null),
  isActive: z.boolean().default(true),
  createdAt: z.string().optional(),
  updatedAt: z.string().optional(),
});

export type Campaign = z.infer<typeof Campaign>;
export const displayName = 'Campaign';
```

アンケートは、5 段階評価、複数選択、自由記述の 3 問に固定します。設問文と複数選択肢は Campaign ごとに変更できます。`z.object` へ属性を並べる基本形にすることで、「スキーマから型・検証・ CRUD が作られる」流れに集中します。

`expiresAt` は任意項目です。入力を省略すると `default(null)` により `null` となり、このハンズオンでは無期限として扱います。期限を設定する場合は、`2026-12-31T14:59:59.000Z` のような ISO 8601 形式で入力します。

### 3.2 SurveyResponse

`shared/models/survey-response.ts` を置き換えます。

```ts
import { z } from 'zod/v4';

export const SurveyResponse = z.object({
  id: z.string(),
  campaignId: z.string().min(1),
  lineUserId: z.string().min(1),
  rating: z.number().int().min(1).max(5),
  goodPoints: z.array(z.string().min(1)).min(1),
  comment: z.string().max(500).optional(),
  answeredAt: z.string(),
  createdAt: z.string().optional(),
  updatedAt: z.string().optional(),
});

export type SurveyResponse = z.infer<typeof SurveyResponse>;
export const displayName = 'Survey Response';
export const partitionKey = '/campaignId';
```

回答データには、どのキャンペーンへの回答かを示す ID、回答した LINE利用者の ID、固定 3 問の回答、回答日時を保存します。`rating` の `min(1).max(5)` や `comment` の `max(500)` は、画面だけでなくバックエンドでも不正な値を拒否するための条件です。

### 3.3 Coupon

`shared/models/coupon.ts` を置き換えます。

```ts
import { z } from 'zod/v4';

export const Coupon = z.object({
  id: z.string(),
  campaignId: z.string().min(1),
  kind: z.enum(['self', 'gift']),
  status: z.enum(['issued', 'claimed']),
  title: z.string().min(1),
  issuedByLineUserId: z.string().min(1),
  ownerLineUserId: z.string().optional(),
  shareTokenHash: z.string().optional(),
  expiresAt: z.string().nullable(),
  claimedAt: z.string().optional(),
  createdAt: z.string().optional(),
  updatedAt: z.string().optional(),
});

export type Coupon = z.infer<typeof Coupon>;
export const displayName = 'Coupon';
export const partitionKey = '/campaignId';
```

`kind` で本人用（`self`）と友だち用（`gift`）を区別し、`status` で発行済み（`issued`）と受取済み（`claimed`）を表します。発展編で使う共有トークンはそのまま保存せず、共有に成功したあとでハッシュ値を `shareTokenHash` へ保存します。未共有の場合は `shareTokenHash` を省略します。`expiresAt` は Campaign から引き継ぎ、`null` ならクーポンも無期限です。

### パーティションキーについて

**パーティションキー**は、Cosmos DB がデータを分散配置するときのグループ分けに使う項目です。`SurveyResponse` と `Coupon` では `campaignId` をパーティションキーにします。同じキャンペーンの回答とクーポンが同じ論理パーティションへまとまり、キャンペーン単位の検索や更新を扱いやすくなります。

> パーティションキーはコンテナー作成後に簡単には変更できません。`scaffold` を初めて実行する前に設定してください。

## 4. CRUD を生成する

**CRUD** は、データの作成（Create）、参照（Read）、更新（Update）、削除（Delete）という基本操作です。`scaffold` コマンドを使うと、前の手順で定義したモデルから、これらの画面と API のひな型をまとめて生成できます。

```bash
npx swallowkit scaffold campaign
npx swallowkit scaffold survey-response
npx swallowkit scaffold coupon
```

スキーマから、主に次のコードが生成されます。

- Azure Functions の CRUD
- Next.js の BFF API Routes
- 一覧、詳細、作成、編集画面
- Cosmos DB コンテナーの Bicep 定義

ここで生成される **BFF（Backend for Frontend）**は、ブラウザーから Azure Functions を呼び出すための API の入口です。クーポン発行などの業務処理は BFF ではなく Functions 側へ置きます。

> **用語メモ：API Routes と Bicep**  
> **Next.js API Routes** は、`app/api/` 以下に作る HTTP API の入口です。この教材では BFF として使います。**Bicep** は Azure リソースの構成をコードで定義する言語で、IaC（Infrastructure as Code）とも呼ばれます。画面操作だけに頼らず、同じ Azure 構成を再現・レビューできるようにするために使います。

生成されたファイルをエクスプローラーで確認します。

```text
app/
  campaign/
  survey-response/
  coupon/
  api/
    campaign/
    survey-response/
    coupon/
functions/src/
  campaign.ts
  survey-response.ts
  coupon.ts
infra/containers/
  campaign-container.bicep
  survey-response-container.bicep
  coupon-container.bicep
```

![SwallowKit の CRUD 生成](images/02_scaffold_result.png)

## 5. ローカルで Campaign を登録する

`swallowkit dev` コマンドを使うと、Next.js と Azure Functions をまとめて起動し、ローカル用の **Cosmos DB Emulator** へ接続します。Emulator は Azure 上の Cosmos DB の代わりに Codespace 内で動く開発用データベースです。ここへ保存したデータは、Azure 環境には自動で移りません。

開発サーバーは

```bash
npx swallowkit dev
```

コマンドで起動できるほか、Codespace にインストール済みの VS Code 拡張機能からも起動できます。

画面左下にある「SwallowKit」ボタンをクリックすると、開発サーバーを起動できます。

![SwallowKit の開発サーバー起動](images/02_dev_vscode_extension.png)


開発サーバーが起動すると、ポート転送で `http://localhost:3000` へアクセスできるようになります。

管理画面の認証は Part 3 で追加するため、この時点ではローカルサインインは不要です。

Azure Functions の起動も完了していれば、「Test Connection」ボタンを押したときに「Connection successful!」と表示されます。もし失敗した場合は、Functions の起動を待ってください。

![SwallowKit のトップページ](images/02_swallow_top.png)

トップ画面の下側に「Your Models」として Scaffold したモデルが並んでいます。このうち、「Campaign」をクリックします。

キャンペーンの一覧ページが開くので、右上の「Create New」から作成画面を開きます。

![Campaign 画面](images/02_campaign.png)

作成画面から次のデータを登録します。

| 項目 | 値の例 |
|---|---|
| name | `Swallow Café アンケートキャンペーン` |
| surveyTitle | `本日のご利用についてお聞かせください` |
| surveyDescription | `回答すると、次回来店時に利用できるクーポンを受け取れます。` |
| ratingQuestionLabel | `本日の満足度を教えてください` |
| multiSelectQuestionLabel | `特に良かった点を選んでください` |
| multiSelectOptions | `料理・商品,接客,雰囲気,価格` |
| commentQuestionLabel | `ご意見やご感想があればお聞かせください` |
| selfCouponTitle | `次回来店時 ドリンク1杯無料` |
| giftCouponTitle | `お友だちへ デザート1品無料` |
| expiresAt | 空欄（期限を設定する場合は `2026-12-31T14:59:59.000Z` のような ISO 8601 形式） |
| isActive | チェックを入れる |

`multiSelectOptions` はカンマ区切り文字列として入力欄へまとめて入力してください。

入力が完了したら、左下の「Create」ボタンを押して登録します。

![Campaign 作成画面](images/02_create_campaign.png)

作成後は一覧に戻り、登録したキャンペーンが表示されます。その行の「View」ボタンをクリックすると詳細画面が開きます。

![Campaign 一覧画面](images/02_campaign_list.png)

![Campaign 詳細画面](images/02_campaign_detail.png)

> **確認ポイント：Cosmos DB Emulator**  
> Part 1 で開いた Data Explorer から、`Campaigns` コンテナーと登録した Campaign ドキュメントを確認できます。

![Cosmos DB Emulator の Data Explorer](images/02_cosmos_explorer.png)


> **補足：管理用画面と LINE利用者向け画面の違い**  
> SwallowKit が生成したこの `/campaign/[id]` は管理用の詳細画面です。LINE利用者が QR コードから開く回答画面は、Part 4 で別の Next.js 画面として追加します。
> ```text
> /line/campaign/<campaignId>/survey
> ```
> Azure へデプロイした後の通常の Web URL と、LINEミニアプリのパーマネントリンクは次の形になります。
> ```text
> https://<Azure Static Web Apps のホスト名>/line/campaign/<campaignId>/survey
> https://miniapp.line.me/<LIFF ID>/campaign/<campaignId>/survey
> ```
> 管理用 CRUD と LINE利用者向け画面を分けることで、SwallowKit が生成した管理機能を保ちながら、LINEミニアプリ固有のユーザー体験だけを手動で実装できます。

確認が終わったら、いったん開発サーバーを停止します。

拡張機能から起動していた場合は同じ場所（画面右下）の「SwallowKit: Running」ボタンをクリックして停止し、ターミナルからコマンドで起動していた場合は `Ctrl+C` で停止します。

## 6. Azure リソースの作成を開始する

`scaffold` によって 3 つの Cosmos DB コンテナーを含む Bicep 定義が生成されました。この状態で**プロビジョニング**を実行すると、アプリの実行に必要なクラウドサービスと、`Campaigns`、`SurveyResponses`、`Coupons` のコンテナーが Azure 上に作成されます。

> `scaffold` より前に `provision` すると、まだコンテナー定義が存在しないため、Azure Cosmos DB アカウントは作られても 3 コンテナーは作られません。必ずこの位置で実行してください。

ここからはターミナルを 2 つ使用します。

- **ターミナル A**：`provision` を実行し、Azure リソースの作成状況を確認する
- **ターミナル B**：待ち時間中に Part 3 以降の実装を進める

新しいターミナルを開き、ターミナル A として次を実行します。

```bash
npx swallowkit provision --resource-group rg-coupon-handson
```

リージョンは次を選択します。

- Functions / Cosmos DB：`japaneast`
- Static Web Apps：`eastasia`

確認されるので、`Y` を入力して Enter キーを押します。

![SwallowKit のプロビジョニング](images/02_provisioning1.png)

作成される主なリソースは次のとおりです。

- Azure Static Web Apps Free：Next.js アプリを公開する
- Azure Functions Flex Consumption：クーポン発行などのバックエンド処理を実行する
- Azure Cosmos DB for NoSQL：キャンペーン、回答、クーポンを保存する
- Azure Storage：Functions の動作やデプロイに必要なファイルと内部状態を保持する
- Application Insights と Log Analytics：アプリのログやエラーを記録する
- マネージド ID と Cosmos DB のロール割り当て：接続文字列をコードへ保存せず Functions から Cosmos DB へ接続する


**リソースグループ**は、関連する Azure リソースをまとめて管理する入れ物です。今回のリソースを同じグループへ作ることで、一覧確認や終了時の削除をまとめて行えます。名前の先頭の `rg-` は Resource Group を表す接頭辞です。

リソースグループ名は `rg-coupon-handson` を基本とします。各参加者が自分の Azure サブスクリプションを使用する前提なので、名前を付け足す必要はありません。同じサブスクリプション内で同時に複数作成する場合だけ、`rg-coupon-handson-01` など重複しない名前へ変更し、以降も同じ名前を使用してください。

プロビジョニングにはしばらくかかります。

![SwallowKit のプロビジョニング](images/02_provisioning2.png)

プロビジョニングはターミナル A で動かしたまま、ターミナル B（これまで使用していた、「bash」と書いてあるターミナル）で Part 3 へ進みます。


### 課金が発生する可能性がある場所

このハンズオンの利用量では少額に収まることが多いものの、**無料であることは保証されません**。価格は契約やリージョンで異なるため、具体的な金額ではなく、どの操作や状態が課金につながるかを把握してください。

| リソース | この教材の構成 | 主な課金要因 |
|---|---|---|
| Azure Static Web Apps | Free | プラン利用料はかかりません。Free の利用上限を超えた場合は、超過課金ではなくサイトを提供できなくなる可能性があります |
| Azure Functions | Flex Consumption | 実行回数、実行時間、インスタンスのメモリ。Always Ready を追加した場合は待機中も課金対象です |
| Azure Cosmos DB（Free Tier） | Provisioned throughput + Free Tier 割引 | 最初の 1,000 RU/s と 25 GB を超えたスループットとストレージ |
| Azure Cosmos DB（Serverless） | 従量課金 | 使用した RU とストレージ。アクセスがなくても保存データにはストレージ料金がかかる場合があります |
| Azure Storage | Standard_LRS | Functions が使用する保存容量とトランザクション |
| Application Insights / Log Analytics | Pay-as-you-go | ログの取り込み量と、条件によっては保持期間 |

Static Web Apps は Free を選択するためプラン利用料はかかりません。一方、Cosmos DB の Serverless は Free Tier ではありません。Free Tier を選んだ場合も無料枠を超えれば課金対象です。金額が当日中に表示されるとは限らないため、費用表示を待って判断せず、ハンズオン終了後は選択したモードにかかわらず Part 11 でリソースグループを削除します。

### Free Tier の作成に失敗した場合

エラーに「Free Tier はサブスクリプション内で 1 アカウントのみ」などの内容が含まれる場合は、既存の Free Tier アカウントを削除せず、このハンズオン側を Serverless へ切り替えます。`infra/main.parameters.json` の `cosmosDbMode` を変更します。

```json
"cosmosDbMode": {
  "value": "serverless"
}
```

同じリソースグループを指定して再実行します。

```bash
npx swallowkit provision --resource-group rg-coupon-handson
```

`swallowkit init` や `scaffold` をやり直す必要はありません。再実行しても失敗する場合は、[プロビジョニングのトラブルシューティング](90-troubleshooting.md#provision-が完了しない)を確認してください。

> **用語メモ：Flex Consumption／Storage／マネージド ID**  
> **Flex Consumption** は Azure Functions の実行プランで、アクセス量に応じて実行環境を増減できるサーバーレス構成です。**Azure Storage** は Functions の動作やデプロイに必要なファイル・内部状態を保持します。**マネージド ID** は Azure が管理するアプリ用 ID で、接続文字列やパスワードをコードへ保存せず、Functions へ Cosmos DB の権限を与えるために使います。

> **この段階では LINE Developers のエンドポイント URL を Codespaces へ設定しません。**  
> 通常ルートでは、Azure Static Web Apps への初回デプロイが完了した後に LINE と接続します。

---

> 次は [Part 3：認証・ LIFF ・会員証を実装する](03-configure-auth-and-liff.md)へ進みます。
