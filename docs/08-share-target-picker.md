# Part 8（発展）：シェアターゲットピッカーを実装する

> [資料目次](README.md) ｜ [前へ：Part 7（本編完了）](07-connect-and-test-core.md) ｜ [次へ：Part 9（発展）](09-claim-gift-coupon.md)

ここからは発展編です。

Part 8〜9 の変更は、Part 10 でまとめてコミット・プッシュし、2 回目の CI/CD を実行してミニアプリに反映します。

## 26. 友だち用クーポンを共有する

**シェアターゲットピッカー**は、送信先を LINE 上で利用者自身に選んでもらう機能です。送信する **Flex Message** は、テキストやボタンをカード状に配置できる LINEメッセージで、今回はクーポン名と受取ボタンを表示します。

最初に LINE Developers コンソールのウェブアプリ設定で、シェアターゲットピッカーを有効にします。

![LINE Developers のシェアターゲットピッカー有効化](images/08_enable_share_target_picker.png)

このパートでは、次の順に共有処理を実装します。

1. シェア画面で一時的な共有トークンを生成する
2. シェアターゲットピッカーを開く
3. 利用者が友だちを選び、共有に成功したことを確認する
4. 共有トークンのハッシュを Coupon へ保存する
5. 次回からは共有ボタンの代わりに**共有済み**と表示する

アンケート完了時には共有トークンを作っていないため、共有前に画面を閉じても、アンケート URL からクーポンを開き直して共有できます。シェアターゲットピッカーをキャンセルした場合も、ハッシュは保存されません。

### 26.1 キャンペーン API へ共有成功を記録する処理を追加する

新しい Function は増やさず、Part 4 で作成した `functions/src/get-line-campaign.ts` へ PUT 処理を追加します。同じ URL を HTTP メソッドで使い分けます。

| メソッド | 処理 |
|---|---|
| GET | キャンペーン、回答状態、発行済みクーポンを取得する |
| PUT | 共有成功後に `shareTokenHash` を保存する |

`functions/src/get-line-campaign.ts` を開き、ファイル全体を次の内容に置き換えます。

```ts
import {
  app,
  HttpRequest,
  HttpResponseInit,
  InvocationContext,
} from '@azure/functions';
import { createHash } from 'node:crypto';
import { z } from 'zod/v4';
import { Campaign, Coupon } from '@coupon-miniapp/shared';
import { handleAuthError, requireAuth } from './auth/auth-router';
import { getDatabase } from './lib/cosmos-client';

const SaveShareTokenRequestSchema = z.object({
  couponId: z.string().min(1),
  shareToken: z.string().min(1),
}).strict();

function sha256(value: string): string {
  return createHash('sha256').update(value).digest('hex');
}

function errorBody(message: string) {
  return {
    message,
    error: message,
  };
}

async function saveShareToken(
  request: HttpRequest,
  campaignId: string,
  lineUserId: string
): Promise<HttpResponseInit> {
  const input = SaveShareTokenRequestSchema.parse(await request.json());
  const couponContainer = getDatabase().container('Coupons');
  const item = couponContainer.item(input.couponId, campaignId);
  const { resource } = await item.read();

  if (!resource) {
    return {
      status: 404,
      jsonBody: errorBody('クーポンが見つかりません。'),
    };
  }

  const coupon = Coupon.parse(resource);

  if (coupon.kind !== 'gift') {
    return {
      status: 400,
      jsonBody: errorBody('共有できるクーポンではありません。'),
    };
  }

  if (coupon.issuedByLineUserId !== lineUserId) {
    return {
      status: 403,
      jsonBody: errorBody('このクーポンを共有する権限がありません。'),
    };
  }

  if (coupon.status !== 'issued') {
    return {
      status: 409,
      jsonBody: errorBody('このクーポンはすでに受け取られています。'),
    };
  }

  if (
    coupon.expiresAt &&
    new Date(coupon.expiresAt).getTime() < Date.now()
  ) {
    return {
      status: 410,
      jsonBody: errorBody('このクーポンは期限切れです。'),
    };
  }

  const tokenHash = sha256(input.shareToken);

  // 保存には成功したが応答を受け取れず、
  // 同じトークンで再試行された場合は成功扱いにする
  if (coupon.shareTokenHash === tokenHash) {
    return {
      status: 200,
      jsonBody: { shared: true },
    };
  }

  if (coupon.shareTokenHash) {
    return {
      status: 409,
      jsonBody: errorBody('このクーポンは共有済みです。'),
    };
  }

  const updated = Coupon.parse({
    ...coupon,
    shareTokenHash: tokenHash,
    updatedAt: new Date().toISOString(),
  });

  await item.replace(updated, {
    accessCondition: {
      type: 'IfMatch',
      condition: (resource as { _etag: string })._etag,
    },
  });

  return {
    status: 200,
    jsonBody: { shared: true },
  };
}

async function getCampaign(
  campaignId: string,
  lineUserId: string
): Promise<HttpResponseInit> {
  const database = getDatabase();
  const campaignContainer = database.container('Campaigns');
  const responseContainer = database.container('SurveyResponses');
  const couponContainer = database.container('Coupons');

  const { resource: campaignDocument } = await campaignContainer
    .item(campaignId, campaignId)
    .read();

  if (!campaignDocument) {
    return {
      status: 404,
      jsonBody: errorBody('キャンペーンが見つかりません。'),
    };
  }

  const campaign = Campaign.parse(campaignDocument);
  const responseId = `survey-${campaignId}-${lineUserId}`;
  const selfCouponId = `self-${campaignId}-${lineUserId}`;
  const giftCouponId = `gift-${campaignId}-${lineUserId}`;

  const { resource: responseDocument } = await responseContainer
    .item(responseId, campaignId)
    .read();

  let participation = null;

  if (responseDocument) {
    const [
      { resource: selfCouponDocument },
      { resource: giftCouponDocument },
    ] = await Promise.all([
      couponContainer.item(selfCouponId, campaignId).read(),
      couponContainer.item(giftCouponId, campaignId).read(),
    ]);

    if (!selfCouponDocument || !giftCouponDocument) {
      return {
        status: 500,
        jsonBody: errorBody(
          '回答済みですが、発行されたクーポンを取得できませんでした。'
        ),
      };
    }

    const selfCoupon = Coupon.parse(selfCouponDocument);
    const giftCoupon = Coupon.parse(giftCouponDocument);

    participation = {
      selfCoupon: {
        id: selfCoupon.id,
        campaignId: selfCoupon.campaignId,
        title: selfCoupon.title,
        expiresAt: selfCoupon.expiresAt,
      },
      giftCoupon: {
        id: giftCoupon.id,
        campaignId: giftCoupon.campaignId,
        title: giftCoupon.title,
        expiresAt: giftCoupon.expiresAt,
        shared: Boolean(giftCoupon.shareTokenHash),
      },
    };
  }

  return {
    status: 200,
    jsonBody: {
      id: campaign.id,
      name: campaign.name,
      surveyTitle: campaign.surveyTitle,
      surveyDescription: campaign.surveyDescription,
      ratingQuestionLabel: campaign.ratingQuestionLabel,
      multiSelectQuestionLabel: campaign.multiSelectQuestionLabel,
      multiSelectOptions: campaign.multiSelectOptions,
      commentQuestionLabel: campaign.commentQuestionLabel,
      selfCouponTitle: campaign.selfCouponTitle,
      giftCouponTitle: campaign.giftCouponTitle,
      expiresAt: campaign.expiresAt,
      isActive: campaign.isActive,
      participation,
    },
  };
}

export async function getLineCampaign(
  request: HttpRequest,
  context: InvocationContext
): Promise<HttpResponseInit> {
  try {
    const principal = await requireAuth(request, 'lineUserOnly');
    const campaignId = request.params.campaignId;

    if (!campaignId) {
      return {
        status: 400,
        jsonBody: errorBody('campaignIdが指定されていません。'),
      };
    }

    if (request.method === 'PUT') {
      return await saveShareToken(
        request,
        campaignId,
        principal.subject
      );
    }

    return await getCampaign(campaignId, principal.subject);
  } catch (error: unknown) {
    context.error(error);

    const authResponse = handleAuthError(error);
    if (authResponse) return authResponse;

    if (error instanceof z.ZodError) {
      return {
        status: 400,
        jsonBody: errorBody('リクエストの形式が正しくありません。'),
      };
    }

    const isPreconditionFailure =
      typeof error === 'object' &&
      error !== null &&
      'code' in error &&
      (error as { code: unknown }).code === 412;

    const message = isPreconditionFailure
      ? '共有状態が更新されています。画面を読み直してください。'
      : error instanceof Error
        ? error.message
        : 'キャンペーンの処理に失敗しました。';

    return {
      status: isPreconditionFailure ? 409 : 500,
      jsonBody: errorBody(message),
    };
  }
}

app.http('get-line-campaign', {
  methods: ['GET', 'PUT'],
  authLevel: 'function',
  route: 'line/campaign/{campaignId}',
  handler: getLineCampaign,
});
```

PUT では、ログイン中の LINE利用者が発行した友だち用 Coupon であること、未受取・期限内・未共有であることを確認してからハッシュを保存します。`_etag` を条件に更新するため、複数の端末から同時に更新された場合も、後から実行された更新を検出できます。

### 26.2 既存の BFF ルートへ PUT を追加する

`app/api/line/campaign/[id]/route.ts` を開き、ファイル全体を次の内容に置き換えます。

```ts
import { callFunction } from '@/lib/api/call-function';

type Context = {
  params: Promise<{ id: string }>;
};

export async function GET(
  _request: Request,
  context: Context
) {
  const { id } = await context.params;

  return callFunction({
    method: 'GET',
    path: `/api/line/campaign/${encodeURIComponent(id)}`,
  });
}

export async function PUT(
  request: Request,
  context: Context
) {
  const { id } = await context.params;

  return callFunction({
    method: 'PUT',
    path: `/api/line/campaign/${encodeURIComponent(id)}`,
    body: await request.json(),
  });
}
```

ブラウザーは Function を直接呼ばず、この BFF ルートを経由します。`authenticatedFetch()` が付けた LINE ID トークンを、`callFunction()` が Functions へ転送します。

### 26.3 シェア画面を作る

`app/line/share/page.tsx` を作成し、ファイル全体を次の内容にします。

```tsx
'use client';

import { Suspense, useState } from 'react';
import { useSearchParams } from 'next/navigation';
import { initializeLiff, liff } from '@/lib/line/liff-client';
import { authenticatedFetch } from '@/lib/auth/schemes/line-user/authenticated-fetch';

type CampaignState = {
  participation: {
    giftCoupon: {
      id: string;
      shared: boolean;
    };
  } | null;
};

async function readError(
  response: Response,
  fallback: string
): Promise<string> {
  try {
    const body = await response.json() as {
      message?: string;
      error?: string;
    };
    return body.message ?? body.error ?? fallback;
  } catch {
    return fallback;
  }
}

async function saveShareToken(
  campaignId: string,
  couponId: string,
  shareToken: string
): Promise<void> {
  let lastError = new Error('共有情報を保存できませんでした。');

  for (let attempt = 0; attempt < 3; attempt++) {
    let response: Response;

    try {
      response = await authenticatedFetch(
        `/api/line/campaign/${encodeURIComponent(campaignId)}`,
        {
          method: 'PUT',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ couponId, shareToken }),
        }
      );
    } catch (cause: unknown) {
      lastError = new Error(
        cause instanceof Error
          ? cause.message
          : '共有情報を保存できませんでした。'
      );

      if (attempt < 2) {
        await new Promise((resolve) => setTimeout(resolve, 500));
      }
      continue;
    }

    if (response.ok) return;

    lastError = new Error(
      await readError(response, '共有情報を保存できませんでした。')
    );

    // 入力、権限、現在の状態に関するエラーは再試行しない
    if (response.status < 500) throw lastError;

    if (attempt < 2) {
      await new Promise((resolve) => setTimeout(resolve, 500));
    }
  }

  throw lastError;
}

function ShareView() {
  const searchParams = useSearchParams();
  const campaignId = searchParams.get('campaignId');
  const couponId = searchParams.get('couponId');
  const title = searchParams.get('title') ?? 'クーポン';

  const [message, setMessage] = useState('');
  const [sharing, setSharing] = useState(false);
  const [shared, setShared] = useState(false);

  async function shareCoupon() {
    if (!campaignId || !couponId) {
      setMessage('クーポン情報が不足しています。');
      return;
    }

    setSharing(true);
    setMessage('');

    try {
      await initializeLiff();

      if (!liff.isLoggedIn()) {
        liff.login({ redirectUri: window.location.href });
        return;
      }

      if (!liff.isApiAvailable('shareTargetPicker')) {
        throw new Error('この環境ではシェア機能を利用できません。');
      }

      // URLを直接開き直した場合も、共有済みなら再共有させない
      const stateResponse = await authenticatedFetch(
        `/api/line/campaign/${encodeURIComponent(campaignId)}`,
        { cache: 'no-store' }
      );

      if (!stateResponse.ok) {
        throw new Error(
          await readError(stateResponse, '共有状態を確認できませんでした。')
        );
      }

      const state = await stateResponse.json() as CampaignState;

      if (
        !state.participation ||
        state.participation.giftCoupon.id !== couponId
      ) {
        throw new Error('共有対象のクーポンを確認できませんでした。');
      }

      if (state.participation.giftCoupon.shared) {
        setShared(true);
        setMessage('このクーポンは共有済みです。');
        return;
      }

      const liffId = process.env.NEXT_PUBLIC_LIFF_ID;

      if (!liffId) {
        throw new Error('NEXT_PUBLIC_LIFF_ID が未設定です。');
      }

      // この時点ではトークンをデータベースへ保存しない
      const shareToken = crypto.randomUUID();
      const miniAppBaseUrl = `https://miniapp.line.me/${liffId}`;
      const giftUrl =
        `${miniAppBaseUrl}/gift` +
        `?campaignId=${encodeURIComponent(campaignId)}` +
        `&couponId=${encodeURIComponent(couponId)}` +
        `&shareToken=${encodeURIComponent(shareToken)}`;

      const result = await liff.shareTargetPicker(
        [
          {
            type: 'flex',
            altText: `${title}が届きました`,
            contents: {
              type: 'bubble',
              body: {
                type: 'box',
                layout: 'vertical',
                spacing: 'md',
                contents: [
                  {
                    type: 'text',
                    text: 'クーポンが届きました',
                    weight: 'bold',
                    size: 'lg',
                  },
                  {
                    type: 'text',
                    text: title,
                    wrap: true,
                    size: 'xl',
                    weight: 'bold',
                  },
                  {
                    type: 'text',
                    text: '下のボタンからクーポンを受け取ってください。',
                    wrap: true,
                    color: '#666666',
                    size: 'sm',
                  },
                ],
              },
              footer: {
                type: 'box',
                layout: 'vertical',
                contents: [
                  {
                    type: 'button',
                    style: 'primary',
                    action: {
                      type: 'uri',
                      label: 'クーポンを受け取る',
                      uri: giftUrl,
                    },
                  },
                ],
              },
            },
          },
        ],
        { isMultiple: false }
      );

      if (!result) {
        setMessage('送信をキャンセルしました。');
        return;
      }

      // シェア成功後に初めてハッシュを保存する
      await saveShareToken(campaignId, couponId, shareToken);

      setShared(true);
      setMessage('クーポンを送信しました。');
    } catch (error: unknown) {
      setMessage(
        error instanceof Error ? error.message : 'シェアに失敗しました。'
      );
    } finally {
      setSharing(false);
    }
  }

  return (
    <main className="mx-auto min-h-screen max-w-md bg-slate-50 p-6">
      <p className="text-sm text-slate-500">友だちへのプレゼント</p>
      <h1 className="mt-2 text-2xl font-bold">{title}</h1>

      {shared ? (
        <p className="mt-8 rounded-xl bg-slate-100 px-4 py-3 text-center font-bold text-slate-600">
          共有済み
        </p>
      ) : (
        <>
          <p className="mt-4 text-slate-700">
            LINEの友だちを1人選んでクーポンを贈ります。
          </p>

          <button
            type="button"
            onClick={shareCoupon}
            disabled={sharing}
            className="mt-8 w-full rounded-xl bg-green-600 px-4 py-3 font-bold text-white disabled:opacity-50"
          >
            {sharing ? '準備中...' : 'LINEの友だちに贈る'}
          </button>
        </>
      )}

      {message && <p className="mt-4 text-center">{message}</p>}
    </main>
  );
}

export default function SharePage() {
  return (
    <Suspense fallback={<main className="p-6">読み込み中...</main>}>
      <ShareView />
    </Suspense>
  );
}
```

### シェアターゲットピッカーのポイント

- `liff.isApiAvailable('shareTargetPicker')` で利用可否を確認します
- `isMultiple: false` で選択先を 1 つに制限します
- Flex Message のボタンにはクーポン受取用のパーマネントリンクを設定します
- LIFF のエンドポイントが `/line` なので、受取 URL は `https://miniapp.line.me/<LIFF ID>/gift?...` です。LIFF URL へ `/line` を重ねません
- 共有トークンはブラウザーで一時的に生成し、シェアターゲットピッカーが成功するまで保存しません
- 共有成功後は `shareTokenHash` だけを保存し、生のトークンは Cosmos DB へ保存しません
- 共有情報の保存は、一時的な通信エラーを考慮して最大 3 回まで同じトークンで再試行します
- `shareTokenHash` があるクーポンは共有済みとして扱い、2 回目の共有を許可しません
- アプリから送信相手のユーザー ID は取得できません。クーポンの受取人は Part 9 で、受取操作を行った LINE利用者として記録します

> **確認ポイント：共有後のデータ**
>
> Azure Cosmos DB Data Explorer で友だち用 Coupon を開くと、共有前にはなかった `shareTokenHash` が保存されています。アンケート完了直後や、シェアターゲットピッカーをキャンセルした場合は保存されません。

---

> 次は [Part 9（発展）：友だちがクーポンを受け取る処理を実装する](09-claim-gift-coupon.md)へ進みます。
