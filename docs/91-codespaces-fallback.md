# 代替手順：Azure へデプロイできなかった場合

> [資料目次](README.md) ｜ [本編の実機確認](07-connect-and-test-core.md) ｜ [次へ：振り返り](11-wrap-up.md)

この手順は通常ルートでは使用しません。`provision` または GitHub Actions が完了しなかった参加者が、LINE連携部分だけを確認するための逃げ道です。

## F1. ローカル開発サーバーを起動する

```bash
npx swallowkit dev
```

Next.js がポート 3000、Azure Functions がポート 7071 で起動していることを確認します。

## F2. Codespaces のポート 3000 を一時的に Public にする

VS Code の **PORTS** タブを開き、ポート 3000 の可視性を **Public** へ変更します。

転送 URL をコピーします。

```text
https://<codespace-name>-3000.app.github.dev
```

> Public ポートは URL を知っている人なら認証なしでアクセスできます。ハンズオン終了後、必ず Private へ戻してください。

## F3. LINE Developers のエンドポイント URL を一時変更する

開発用内部チャネルのエンドポイント URL を Codespaces の転送 URL へ変更します。

```text
https://<codespace-name>-3000.app.github.dev/line
```

アンケート用パーマネントリンクは変わりません。

```text
https://miniapp.line.me/<LIFF ID>/campaign/<campaignId>/survey
```

QR コードから動作確認します。

### この代替ルートの制限

- `staticwebapp.config.json` による管理画面保護は再現されません
- Public にした Codespaces URL から Scaffold 画面へもアクセスできる状態になります
- Codespace 停止中は利用できません
- Azure Cosmos DB ではなく Cosmos DB Emulator のデータを使用します
- 本番構成の確認にはなりません

確認が終わったら、次を行います。

1. ポート 3000 を Private へ戻す
2. LINE Developers のエンドポイント URL を Azure Static Web Apps へ戻す、または空にする

---
