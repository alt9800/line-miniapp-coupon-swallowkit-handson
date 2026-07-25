# Part 1：Codespaces を起動して SwallowKit を初期化する

> [資料目次](README.md) ｜ [前へ：概要と事前準備](00-overview-and-prerequisites.md) ｜ [次へ：Part 2](02-schema-scaffold-and-provision.md)

**目安：10 分**。Codespace を起動し、Azure サブスクリプションと Cosmos DB のモードを確認して、SwallowKit プロジェクトを初期化します。Azure リソースは、Part 2 でスキーマと CRUD を生成した後に作成します。

## 1. Codespace を起動する

ブラウザーで GitHub リポジトリ [https://github.com/himanago/line-miniapp-coupon-swallowkit-handson](https://github.com/himanago/line-miniapp-coupon-swallowkit-handson) を開きます。

このハンズオンでは **GitHub Codespaces** を用います。GitHub Codespaces は、必要な開発ツールが用意されたクラウド上の開発環境です。参加者ごとの PC 環境の違いを減らすために使用します。

下記の手順で、Codespace を起動します。

1. **Use this template** をクリックします
2. **Open in a codespace** を選択します

![Codespace の起動](images/01_open_codespace.png)

新しいタブが開き、Codespace の起動が始まります。起動には数分かかります。

右下の **Building codespace** をクリックすると、ターミナルで起動の進行状況を確認できます。

![Codespace の起動中](images/01_waiting_codespace.png)

しばらくすると `postStartCommand` の実行が始まります。`postStartCommand` は、Codespace 起動後に自動で実行されるコマンドです。ここでは、Cosmos DB Emulator の起動が行われます。

![Cosmos DB Emulator の起動中](images/01_post_start_command.png)

起動が完了したら、Cosmos DB Emulator のポート転送に関するメッセージが表示されます。**ブラウザーで開く**をクリックして、Cosmos DB Emulator の管理画面が開くことを確認してください。

![Cosmos DB Emulator の起動完了](images/01_open_data_explorer.png)

**ポート** タブの該当行（`Cosmos DB Data Explorer (1234)`）の地球アイコンから開くこともできます。

![Cosmos DB Emulator の起動完了](images/01_open_data_explorer2.png)

このようなタブがブラウザーに表示されれば OK です。

![Cosmos DB Emulator の Data Explorer](images/01_cosmos_explorer.png)

> **確認ポイント：ローカルデータの入口**  
> この Data Explorer はローカルで動作する Cosmos DB Emulator の機能のひとつで、後ほどローカルの Emulator 内に作成するデータベース、コンテナー、ドキュメントを確認できます。Azure 上の（本物の）Cosmos DB とは別のデータです。

もし Cosmos DB Emulator が起動しない場合は、表示されたエラーを控えて[トラブルシューティング](90-troubleshooting.md#cosmos-db-emulator-が起動しない)を確認してください。


次に、ターミナル（入力できるターミナルがない場合は `+` ボタンを押すなどで新しいターミナルを開いてください）で環境を確認します。

```bash
node --version
npm --version
npx --version
func --version
az version
swa --version
```

コマンドをターミナルに貼り付ける際、下記のように警告が出ることがあるので、`許可` を押してください。

![Codespace でコマンドを貼り付ける際の警告](images/01_allow_paste.png)

まとめて貼り付けて構いません。各コマンドの実行結果が表示されます。下記のようにエラーなくバージョンが表示されれば、Codespace の環境は問題ありません。

```bash
$ node --version
npm --version
npx --version
func --version
az version
swa --version
v22.23.1
10.9.8
10.9.8
4.12.1
{
  "azure-cli": "2.88.0",
  "azure-cli-core": "2.88.0",
  "azure-cli-telemetry": "1.1.0",
  "extensions": {}
}
2.0.9
```


## 2. SwallowKit プロジェクトを初期化する

### 2.1 Codespace のターミナルで Azure へサインインする

ターミナルで次のコマンドを実行し、Azure へサインインします。

```bash
az login --use-device-code
```

表示される URL を開き、表示されたコードを入力してサインインします。サインインに成功すると、ターミナルに Azure サブスクリプションの情報が表示されますので、使用するサブスクリプションを数字で選択します。

選択中のサブスクリプションを確認します。各参加者が自分で契約している、今回使用するサブスクリプションであることを確認してください。

```bash
az account show --output table
```

別のサブスクリプションが選択されている場合は切り替え、もう一度確認します。

```bash
az account set --subscription <サブスクリプションID>
az account show --output table
```

### 2.2 Cosmos DB のモードを決める

アプリ作成の初期化で、Azure Cosmos DB を `Free tier` または `Serverless` のどちらで作るか選択します。基本は `Free tier` を使用しますが、Free Tier を利用できるアカウントは **1 つの Azure サブスクリプションにつき 1 アカウントまで**です。また、Free Tier と Serverless を同じ Cosmos DB アカウントで併用することはできません。

そのサブスクリプションですでに Free Tier を使用しているか確認します。

```bash
az cosmosdb list \
  --query "[?enableFreeTier].{Account:name,ResourceGroup:resourceGroup}" \
  --output table
```

| 確認結果 | 初期化時の選択 | 理由 |
|---|---|---|
| 何も表示されない | `Free Tier` | このサブスクリプションで Free Tier を利用できる可能性が高いため |
| Cosmos DB アカウントが表示される | `Serverless` | サブスクリプション内の Free Tier がすでに使用済みのため |
| 権限がなく確認できない、または判断できない | まず `Free Tier` | 作成に失敗した場合は後述の手順で Serverless へ切り替えられるため |

Free Tier では最初の 1,000 RU/s と 25 GB のストレージが無料枠ですが、無料枠を超えた分は課金されます。Serverless には固定のプロビジョニング容量がなく、断続的な利用に向いていますが、使用した Request Unit（RU）と保存データ量に応じて課金されます。RU は、Cosmos DB に対する読み書きが消費する処理量の単位です。

### 2.3 SwallowKit プロジェクトを初期化する

**SwallowKit** は、データ定義をもとに Next.js の画面、API、Azure Functions、Cosmos DB などの土台を生成するツールです。ここでは、まずプロジェクト全体のひな型を作ります。

リポジトリのルートで初期化します。

```bash
npx swallowkit init coupon-miniapp-YYYYMMDD-<名前など任意の文字列>
```

`npx` は、npm で公開されたコマンドを必要なときに取得して実行する仕組みです。初回実行時に `Need to install the following packages` と確認された場合は、 `y` を入力して Enter キーを押します。SwallowKit を PC 全体や Codespace へ永続的にインストールする操作ではありません。

`init` コマンドは、プロジェクトのひな型を生成します。`coupon-miniapp-YYYYMMDD-<名前など任意の文字列>` は、生成されるアプリ名で、Azure のリソース名にも用いられます。`YYYYMMDD` は今日の日付、`<名前など任意の文字列>` は任意の文字列に置き換え、全世界で一意になるようにしてください。

対話形式では次を選びます（矢印キーの上下で選択し、Enter で次へ進みます。）。

- CI/CD Setup (choose deployment automation)：`GitHub Actions`
- Azure Functions backend language：`TypeScript`
- Azure Static Web Apps plan：`Free`
- Cosmos DB mode：上の確認結果に従う（`Free Tier` または `Serverless`）
- Network security：`None`

もし選択を誤ってしまった場合は、Ctrl+C で中断して、再度 `npx swallowkit init coupon-miniapp` を実行してください。

選択内容を確認し、問題なければ `y` を入力して Enter キーを押します。

![SwallowKit の初期化](images/01_swallowkit_selection.png)

> **用語メモ：CI/CD と GitHub Actions**  
> **CI/CD** は、コード変更時のビルド・テスト・デプロイを自動化する考え方です。**GitHub Actions** は GitHub 上でその処理を実行する仕組みで、この教材では `main` ブランチへ push したコードを Azure へデプロイするために使います。Part 6 で本編、Part 10 で発展機能のデプロイを確認します。

> **このハンズオンでは VNet 統合を選択しません。**  
> `Network security` を `None` にして、Azure Portal の Data Explorer からデータを確認しやすい構成にします。本番システムでは、ネットワーク要件に応じて VNet 統合や Private Endpoint を検討してください。

初期化が完了すると、次のようなメッセージが表示されます。

![SwallowKit の初期化完了](images/01_successfully.png)

初期化が完了したら、Codespace のワークスペースを生成されたアプリへ切り替えます。先ほど入力したアプリ名のディレクトリです。

```bash
code coupon-miniapp-YYYYMMDD-<名前など任意の文字列> -r
```

新しい Codespace 画面が開いたことを確認してターミナルを開き、現在地が `coupon-miniapp` になっていることを確認します。

```bash
pwd
```

LINE SDK を追加します。

```bash
npm install @line/liff
```

以降のコマンドは `coupon-miniapp` ディレクトリで実行します。

---

> 次は [Part 2：スキーマから CRUD を生成し、Azure の作成を始める](02-schema-scaffold-and-provision.md)へ進みます。
