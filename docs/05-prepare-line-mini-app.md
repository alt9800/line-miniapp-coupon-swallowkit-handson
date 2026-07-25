# Part 5：LINEミニアプリチャネルを作成する

> [資料目次](README.md) ｜ [前へ：Part 4](04-implement-line-features.md) ｜ [次へ：Part 6](06-deploy-core-with-ci-cd.md)

**目安：10 分**。LINE Developers コンソールで、このハンズオン専用の LINEミニアプリチャネルを作成します。

## 17. LINEミニアプリチャネルを作成する
[LINE Developers](https://developers.line.biz/ja/) を開き、「コンソールにログイン」からコンソールに入ります。

**プロバイダー**は、サービスを提供する組織または個人をまとめる単位です。今回使用する自分のプロバイダーを選び、その中にハンズオン用チャネルを作成します（ない場合は、作成してください）。


 使用するプロバイダーを選択し、**新規チャネル作成**をクリックします。そして、**LINEミニアプリ**を選択します。

![LINEミニアプリチャネルの新規作成](images/05_create_miniapp_channel.png)

以下の通り入力します。

1. サービスを提供する地域：`日本`
2. チャネルアイコン：設定不要です
3. チャネル名：`クーポンハンズオン`（任意の名前で構いません）
4. 説明：`ハンズオン用のLINEミニアプリチャネルです`（任意の説明で構いません）
5. メールアドレス：ご自身のメールアドレス
6. サービス利用規約 URL：空欄で構いません
7. 各種規約への同意：すべてにチェックを入れます

入力・チェックが終わったら、作成ボタンを押します。

![LINEミニアプリチャネルの新規作成](images/05_create_miniapp_channel2.png)

このあとに表示される確認にも、「同意する」を押して進めます。

## 18. ミニアプリ連携用の環境変数を設定する

作成したチャネルの詳細画面より、ミニアプリ連携用の環境変数に使用する値を取得します。なお、今回はすべて「開発用」の値を使用します。

次の値を使用します。

- チャネル ID：チャネル基本設定タブ > チャネル ID
- LIFF ID：ウェブアプリ設定タブ > LIFF URL の `https://miniapp.line.me/` の後ろの文字列


**チャネル ID** は Functions が LINE の ID トークンの発行先を検証するために使います。**LIFF ID** はブラウザー側で LIFF SDK を初期化するために使います。似た名前ですが用途が異なるため、入れ替えないでください。



`.env.local` へ設定します。

```dotenv
NEXT_PUBLIC_LIFF_ID=<LIFF ID>
```

LINEミニアプリの URL を環境変数へ別途設定する必要はありません。パーマネントリンクが必要な箇所では、`NEXT_PUBLIC_LIFF_ID` から `https://miniapp.line.me/<LIFF ID>` を組み立てます。

`functions/local.settings.json` の既存の `Values` を残したまま、チャネル ID を設定します。

```json
{
  "Values": {
    "LINE_MINIAPP_CHANNEL_ID": "<チャネルID>"
  }
}
```

`.env.local` は Next.js のローカル実行、`functions/local.settings.json` は Azure Functions のローカル実行で読み込まれます。どちらも環境固有の値を持つため、Git へ誤って commit しないことを確認してください。

> **発展編で設定するもの**  
> シェアターゲットピッカーは Part 8 で有効にします。本編ではまだ設定する必要はありません。

---

> 次は [Part 6：本編を GitHub Actions で Azure へデプロイする](06-deploy-core-with-ci-cd.md)へ進みます。
