# Part 10（発展）：発展機能を CI/CD で反映する

> [資料目次](README.md) ｜ [前へ：Part 9（発展）](09-claim-gift-coupon.md) ｜ [次へ：Part 11](11-wrap-up.md)

Part 8〜9 で追加したシェアと受取をまとめて push し、コード変更が GitHub Actions によって Azure へ反映される流れを確認します。

## 30. 発展機能をローカルで検証する

```bash
npm run build --workspace shared
npm run build --workspace functions
npm run build
```

ビルドが成功したら差分を確認します。

```bash
git status --short
git diff --stat
```

## 31. 発展実装を commit して push する

GitHub へプッシュし、GitHub Actions による CI/CD が実行させます。

コミット・プッシュをしてください。下記コマンドでも実行可能です。

```bash
git add .
git commit -m "Add coupon sharing and claiming"
git push origin main
```

GitHub の **Actions** タブで 2 回目のワークフローが開始されることを確認し、Static Web Apps と Functions のデプロイ完了を待ちます。Part 6 の初回デプロイと見比べ、同じ CI/CD が追加変更にも適用されることを確認します。


## 32. 本編の回帰と発展機能を確認する

最初に本編が壊れていないことを確認します。

1. パーマネントリンクからアンケートを開ける
2. 回答すると本人用と友だち用の 2 枚が表示される
3. アンケート URL を開き直しても回答フォームへ戻らず、2 枚のクーポンが表示される
4. 会員証ページでプロフィールが表示される

続けて発展機能を確認します。

1. **友だちに贈る**を選択する
2. 一度シェアターゲットピッカーをキャンセルし、もう一度共有を開始できることを確認する
3. シェアターゲットピッカーで送信先を選び、共有する
4. 送信側で**共有済み**と表示され、同じクーポンを再共有できないことを確認する
5. 別の LINEアカウントで受信したリンクを開く
6. クーポンを受け取る
7. 同じクーポンを再度受け取れないことを確認する

![クーポン共有画面](images/10_share_coupon.png)

共有されたクーポンは、Flex Message で表示されます。

![共有されたクーポンの Flex Message](images/10_shared.png)

> **確認ポイント：受取後のデータ**  
> Azure Cosmos DB Data Explorer で友だち用 Coupon を開き、共有成功後に `shareTokenHash` が追加されていることを確認します。受取後は `status` が `issued` から `claimed` へ変わり、`ownerLineUserId` と `claimedAt` が設定されたことも確認できます。生の共有トークンは保存されません。


発展編を行わない場合は Part 7 から直接 Part 11 へ進みます。どちらの場合も、最後に Azure リソースを削除してください。

---

> 次は [Part 11：振り返りと Azure リソースの削除](11-wrap-up.md)へ進みます。
