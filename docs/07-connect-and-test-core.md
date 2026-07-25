# Part 7：Azure と LINE を接続して本編を確認する

> [資料目次](README.md) ｜ [前へ：Part 6](06-deploy-core-with-ci-cd.md) ｜ [次へ：Part 8（発展）](08-share-target-picker.md)

**目安：10 分**。Azure へ Campaign を登録し、LINEアプリで本編の完成を確認します。

## 23. Azure 環境へ Campaign を登録する

開いてある Azure Static Web Apps の URL の画面から、**Campaign** のリンクをクリックしキャンペーン設定画面を開きます。

なお、URL は次の形式です。

```text
https://<Static Web Appsのホスト名>/campaign
```

GitHub とのアカウント連携の画面へ移動することを確認します。

![GitHub ログイン画面](images/07_github_authorization.png)

**Authorize Azure-App-Service-Static-Web-Apps** をクリックし、続けて表示される画面で **Grant Consent** をクリックします。

![GitHub ログイン画面](images/07_grant_consent.png)


GitHub ログインが完了すると、Campaign 一覧画面が表示されます。

ログイン後に Campaign 一覧が表示されれば、Part 3 で設定した管理画面の保護が Azure 上でも有効です。一方、`/line` 以下はこの GitHub ログインの対象外で、LIFF と LINEログインを使用します。


続けて、ローカルでやったのと同じように、右上の **Create New** から新しいキャンペーンを作成します。

Part 2 と同じ内容の Campaign を作成します。ローカル Cosmos DB Emulator と Azure Cosmos DB は別のデータベースなので、Azure 側で再登録が必要です。新しく発行された `<campaignId>` を控え、以降のパーマネントリンクにはローカルで発行された ID ではなく、この ID を使用します。

先ほどと同様に、次の値を入力します。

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


登録できたら、詳細画面を開き、ID を `<campaignId>` として控えておきます。以降、資料中の `<campaignId>` は実際の ID へ置き換えてください。

![Campaign 詳細画面](images/07_campaign_detail.png)


> **確認ポイント：Azure Cosmos DB Data Explorer**  
> 余裕があれば、Azure Portal で Cosmos DB アカウントを開き、Data Explorer から `Campaigns`、`SurveyResponses`、`Coupons` の 3 コンテナーを確認してみてください。この時点では Campaign ドキュメントだけが登録されています。RBAC 権限の制約でデータが表示できない場合は、[Data Explorer でデータを確認できない](90-troubleshooting.md#data-explorer-でデータを確認できない)を参照してください。

このハンズオンでは VNet 統合を選択していないため、Azure Portal の Data Explorer から確認しやすい構成です。別途ファイアウォール設定を追加した場合は、Azure Portal からのアクセスまたは現在の IP アドレスが許可されているか確認してください。

## 24. LINE Developers へ Azure の URL を設定する

ミニアプリチャネルの **ウェブアプリ設定** にある、**エンドポイント URL** の **開発用** を編集し、Static Web Apps の URL ＋ `/line` を設定します。

```text
https://<Static Web Appsのホスト名>/line
```

![LINE Developers のエンドポイント URL 設定](images/07_endpoint_url1.png)

![LINE Developers のエンドポイント URL 設定](images/07_endpoint_url2.png)


LIFF SDK は、この `/line` 以下のパスで初期化されるようになっています（今回の回答画面のパスは `/line/campaign/<campaignId>/survey` です）。

アプリ側の URL と、LINE から開く LIFF URL の対応は次のとおりです。

| 用途 | URL |
|---|---|
| 会員証を開く LIFF URL | `https://miniapp.line.me/<LIFF ID>` |
| アンケート画面の LIFF URL | `https://miniapp.line.me/<LIFF ID>/campaign/<campaignId>/survey` |

アンケート画面のパーマネントリンクは次の形式です。

```text
https://miniapp.line.me/<LIFF ID>/campaign/<campaignId>/survey
```

この URL をそれぞれブラウザーで開くと、スマートフォン用の QR コードが表示されます。

![QR コード](images/07_qrcode.png)

この QR コードをスマートフォンの LINEアプリで読み取ると、アンケート画面が直接開きます。そのため、実際にキャンペーンなどを行う際はこの手順で QR コードを生成し、それを配布するのが便利です。
    
> **パーマネントリンクを直接の Web URL と分ける理由**  
> `https://miniapp.line.me/<LIFF ID>/...` を使うと LINEアプリ内の対象ミニアプリとして開けます。LIFF URL に続けるパスは、エンドポイント URL`/line` からの相対パスです。そのため、アプリ側の `/line/campaign/...` を開く場合、LIFF URL 側では `/line` を重ねず `/campaign/...` とします。最初はエンドポイント URL へ `liff.state` 付きで遷移し、Part 3 で追加した `LiffStateInitializer` が LIFF を初期化した後に回答画面へ移動します。

## 25. スマートフォンの LINE でミニアプリを確認する

では、上記手順で表示した QR コードをスマートフォンの LINEアプリで読み取り、アンケート画面が開くことを確認します。

まずは会員証画面です。

会員証画面は、このような画面です。

![会員証画面](images/07_membership_card.png)

続けて、アンケート画面を確認してみます。

1. LINEアプリで QR コードを読み取る
2. 固定 3 問のアンケートへ回答する
3. 本人用と友だち用のクーポンが表示される
4. 同じアンケート URL を開き直し、回答フォームではなく 2 枚のクーポンが再表示される
5. `https://miniapp.line.me/<LIFF ID>` で会員証とプロフィールが表示される

![スマートフォンで表示したアンケート、2 枚のクーポン、会員証](images/07_line_app_view.png)

ここまで確認できれば、必須の本編は完了です。

> **確認ポイント：回答後のデータ**  
> 管理画面または Azure Cosmos DB Data Explorer で、`SurveyResponses` に回答が 1 件、`Coupons` に本人用と友だち用の 2 件が追加されたことを確認できます。友だち用は発展編で受け取るまで `issued` です。この時点ではまだ共有していないため、友だち用 Coupon に `shareTokenHash` はありません。

### 補足：Messaging API のクーポン機能との違い

このハンズオンの Coupon は、アプリが Cosmos DB で管理する独自のデータです。LINE公式アカウントや Messaging API チャネルは作成せず、Messaging API のクーポン機能も使用していません。

LINE公式アカウント（ボット）からクーポンを配信するシステムでは、Messaging API の公式クーポン機能を利用する方法もあります。`POST /v2/bot/coupon` でクーポンを作成し、返されたクーポン ID をクーポンメッセージに指定して、プッシュ、マルチキャスト、ブロードキャスト、ナローキャスト、応答メッセージなどで送信できます。

| 比較項目 | このハンズオン | Messaging API のクーポン機能 |
|---|---|---|
| クーポンの管理場所 | Azure Cosmos DB | LINEプラットフォーム |
| 利用者への提示 | LINEミニアプリの画面 | LINE公式アカウントから送るクーポンメッセージ |
| 必要な LINE側の構成 | LINEミニアプリチャネル | LINE公式アカウント、Messaging API チャネル、チャネルアクセストークン |
| このハンズオンでの扱い | 本編・発展編で実装する | 補足のみ。実装しない |

実際のサービスで LINE公式アカウントからクーポンを配信する場合は、独自実装だけでなく Messaging API のクーポン機能も比較してください。特典内容、獲得条件、利用回数などを LINE側で管理でき、送信後の表示回数や使用回数は LINE Official Account Manager で確認できます。一方、Messaging API で作成したクーポンは後から内容を修正できないため、変更するときは終了して作り直します。

- [クーポンを作成してユーザーに送る（LINE Developers）](https://developers.line.biz/ja/docs/messaging-api/send-coupons-to-users/)
- [クーポンを作成する API（Messaging API リファレンス）](https://developers.line.biz/ja/reference/messaging-api/#create-coupon)

Azure へデプロイできなかった場合だけ、[Codespaces を使う代替手順](91-codespaces-fallback.md)を使用します。

---

> 次は [Part 8（発展）：シェアターゲットピッカーを実装する](08-share-target-picker.md)へ進みます。発展編を行わない場合は、[Part 11：振り返りと Azure リソースの削除](11-wrap-up.md)へ進んでください。
