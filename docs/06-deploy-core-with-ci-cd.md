# Part 6：本編を GitHub Actions で Azure へデプロイする

> [資料目次](README.md) ｜ [前へ：Part 5](05-prepare-line-mini-app.md) ｜ [次へ：Part 7](07-connect-and-test-core.md)

**目安：15 分**。本編を初めて push し、GitHub Actions による自動デプロイを確認します。

**デプロイ**は、作成したコードを Azure の実行環境へ配置し、利用できる状態にすることです。Part 2 のプロビジョニングが「実行場所を作る」操作、ここで行うデプロイが「その場所へアプリを載せる」操作です。

## 19. GitHub Actions のワークフロー定義に LIFF ID を設定する

`.github/workflows/deploy-swa.yml` の最終行に、`NEXT_PUBLIC_LIFF_ID: ${{ vars.NEXT_PUBLIC_LIFF_ID || secrets.NEXT_PUBLIC_LIFF_ID }}` を追加します。

これにより、GitHub Actions のビルド時に LIFF ID が環境変数として渡されます。

```yml
- name: Deploy to Azure Static Web Apps
  if: (github.event_name == 'push' || github.event_name == 'workflow_dispatch') && github.ref == 'refs/heads/main'
  uses: Azure/static-web-apps-deploy@v1
  with:
    azure_static_web_apps_api_token: ${{ secrets.AZURE_STATIC_WEB_APPS_API_TOKEN }}
    repo_token: ${{ secrets.GITHUB_TOKEN }}
    action: 'upload'
    app_location: '/'
    api_location: ''
    output_location: ''
    app_build_command: 'npm ci && npm run build'
  env:
    NEXT_TURBOPACK_EXPERIMENTAL_USE_SYSTEM_TLS_CERTS: '1'
    # 下記を追加（インデントに注意！）
    NEXT_PUBLIC_LIFF_ID: ${{ vars.NEXT_PUBLIC_LIFF_ID || secrets.NEXT_PUBLIC_LIFF_ID }}
```

## 20. リポジトリを GitHub へ発行する

ここまで作ってきたコードを GitHub へ発行します。

ソース管理のメニューから、適当なコミットメッセージを入力し、（ステージと）コミットをします。

![commit](images/06_commit.png)

コミットができたら「Branch の発行」をクリックします。

![publish](images/06_publish.png)

GitHub アカウントのサインインを促された場合はサインインしてください。

![サインイン](images/06_github_signin.png)

リポジトリ名はそのまま、「Publish to GitHub private repository」を選択します。

![プライベートリポジトリを選択](images/06_select_private.png)

発行が完了すると、右下にメッセージが表示されるので、「GitHub 上で開く」をクリックします。

![メッセージ](images/06_published_message.png)

リポジトリが開くので、軽く確認しつつ「Actions」タブを開きます。

Static Web Apps と Functions のビルド・デプロイのワークフローが動いてしまっているので、いったん止めます（まだ Azure の情報が設定されていないため、このままではデプロイに失敗します）。

それぞれの「…」から「Cancel run」をクリックします。

![Cancel run](images/06_cancel_run.png)


## 21. GitHub Actions 用の変数を設定する

GitHub Actions で Azure へデプロイするために、リポジトリのシークレットを設定します。

ターミナル A で `swallowkit provision` が成功していることを確認します。

成功していれば、下記の CI/CD に必要な設定値が表示されます。

- Azure Static Web Apps デプロイトークン
- Function App 名
- Function App Publish Profile


**Settings** → **Secrets and variables** → **Actions** → **New repository secret** をクリックします。

![シークレットの設定](images/06_repository_secret.png)

ターミナル A に表示されている通りに、3 つのシークレットを登録してください。

- `AZURE_STATIC_WEB_APPS_API_TOKEN`: Azure Static Web Apps デプロイトークン
- `AZURE_FUNCTIONAPP_NAME`: Function App 名
- `AZURE_FUNCTIONAPP_PUBLISH_PROFILE`: Function App Publish Profile

さらにもう 1 つ、LIFF ID を GitHub Actions の変数として登録します。

- `NEXT_PUBLIC_LIFF_ID`: LINE Developers コンソールで取得した LIFF ID (LIFF URL の `https://miniapp.line.me/` の後ろの文字列)


## 22. Azure へ LINE チャネル ID を設定する

下記のコマンドを使って、Azure Functions の環境変数に LINE チャネル ID を設定します。

```bash
az functionapp config appsettings set \
  --resource-group rg-coupon-handson \
  --name <Function App名> \
  --settings LINE_MINIAPP_CHANNEL_ID=<チャネルID>
```

もしくは、Azure Portal の Function App の「設定」→「構成」→「アプリケーション設定」から、`LINE_MINIAPP_CHANNEL_ID` という名前でチャネル ID を追加します。

`LINE_MINIAPP_CHANNEL_ID` が未設定だと、LINE利用者向け API は 503 を返します。

この値は、Functions が受け取った LINE ID トークンの `aud`（発行先）を照合するために使います。別チャネル向けのトークンを誤って受け入れないための設定です。

Azure Static Web Apps 上の Next.js（BFF）から Azure Functions を呼び出すには、Function App のベース URL と host key が必要です。SwallowKit が生成する Bicep は、`provision` 時に両方を Static Web Apps のサーバー側 App Setting へ設定します。host key をブラウザー向けの環境変数へ入れたり、コマンド出力からコピーしてコードへ書いたりする必要はありません。

> **エラー時の確認：Functions 接続設定**  
> `/api/line/*` が 502 になる場合は、次のコマンドで `BACKEND_FUNCTIONS_BASE_URL` と `BACKEND_FUNCTIONS_KEY` という設定名が存在することを確認します。値、特に host key は画面共有やログへ出さないでください。
>
> ```bash
> az staticwebapp appsettings list \
>   --name <Static Web Apps 名> \
>   --query "properties | keys(@)[?starts_with(@, 'BACKEND_FUNCTIONS_')]"
> ```

## 23. CI/CD を再実行する

すべての設定が完了したら、GitHub Actions のワークフローを再実行します。

**Actions** タブの、`Deploy Azure Functions` のワークフローおよび `Deploy Static Web App` のワークフローを順番に開き、右上の **Run workflow** → **Run workflow** をクリックします。

![再実行](images/06_rerun_workflow.png)

2 つのワークフローが完了するまで待ちます。

![待機](images/06_waiting.png)


完了すると、Static Web Apps の URL が 「Deploy Static Web App 」のワークフロー実行結果内に表示されます。

![完了](images/06_swa_url.png)

ブラウザーで開いておきましょう（簡略化のため、このページの権限制御は省略しています）。


---

> 次は [Part 7：Azure と LINE を接続して本編を確認する](07-connect-and-test-core.md)へ進みます。
