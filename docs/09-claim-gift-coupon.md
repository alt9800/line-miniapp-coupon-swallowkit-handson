# Part 9（発展）：友だちがクーポンを受け取る処理を実装する

> [資料目次](README.md) ｜ [前へ：Part 8（発展）](08-share-target-picker.md) ｜ [次へ：Part 10](10-deploy-advanced-with-ci-cd.md)

## 27. クーポン受取 Function を作る

この処理では、同じクーポンを 2 人がほぼ同時に受け取る場合に備えて **ETag** を使用します。ETag は Cosmos DB のデータに付く版番号のような値です。読み取り後に別の処理がデータを更新していた場合、古い ETag での更新を失敗させて二重受取を防ぎます。

受取 URL には Part 8 で生成した生の共有トークンが含まれます。Functions ではその値を SHA-256 でハッシュ化し、共有成功後に Coupon へ保存した `shareTokenHash` と一致する場合だけ受け取りを許可します。Cosmos DB には生の共有トークンを保存しません。

`functions/src/claim-gift.ts` を作成します。

```ts
import { app, HttpRequest, HttpResponseInit, InvocationContext } from '@azure/functions';
import { createHash } from 'node:crypto';
import { z } from 'zod/v4';
import { Coupon } from '@coupon-miniapp/shared';
import { getDatabase } from './lib/cosmos-client';
import { handleAuthError, requireAuth } from './auth/auth-router';

const ClaimGiftRequestSchema = z.object({
  campaignId: z.string().min(1),
  couponId: z.string().min(1),
  shareToken: z.string().min(1),
}).strict();

function sha256(value: string): string {
  return createHash('sha256').update(value).digest('hex');
}

export async function claimGift(
  request: HttpRequest,
  context: InvocationContext
): Promise<HttpResponseInit> {
  try {
    const principal = await requireAuth(request, 'lineUserOnly');
    const input = ClaimGiftRequestSchema.parse(await request.json());

    const couponContainer = getDatabase().container('Coupons');
    const item = couponContainer.item(input.couponId, input.campaignId);
    const { resource } = await item.read();

    if (!resource) {
      return {
        status: 404,
        jsonBody: { message: 'クーポンが見つかりません。' },
      };
    }

    const coupon = Coupon.parse(resource);

    if (coupon.kind !== 'gift') {
      return {
        status: 400,
        jsonBody: { message: '受け取り対象のクーポンではありません。' },
      };
    }

    if (
      !coupon.shareTokenHash ||
      coupon.shareTokenHash !== sha256(input.shareToken)
    ) {
      return {
        status: 403,
        jsonBody: { message: 'クーポンのURLが正しくありません。' },
      };
    }

    if (
      coupon.expiresAt &&
      new Date(coupon.expiresAt).getTime() < Date.now()
    ) {
      return {
        status: 410,
        jsonBody: { message: 'このクーポンは期限切れです。' },
      };
    }

    if (coupon.status !== 'issued') {
      return {
        status: 409,
        jsonBody: { message: 'このクーポンはすでに受け取られています。' },
      };
    }

    if (coupon.issuedByLineUserId === principal.subject) {
      return {
        status: 400,
        jsonBody: { message: '自分で贈ったクーポンは受け取れません。' },
      };
    }

    const now = new Date().toISOString();
    const updated = Coupon.parse({
      ...coupon,
      status: 'claimed',
      ownerLineUserId: principal.subject,
      claimedAt: now,
      updatedAt: now,
    });

    // 読み取り後に別ユーザーが先に受け取った場合は、ETag不一致で412になります。
    await item.replace(updated, {
      accessCondition: {
        type: 'IfMatch',
        condition: resource._etag,
      },
    });

    return {
      status: 200,
      jsonBody: {
        id: updated.id,
        title: updated.title,
        expiresAt: updated.expiresAt,
        status: updated.status,
      },
    };
  } catch (error: unknown) {
    context.error(error);

    const authResponse = handleAuthError(error);
    if (authResponse) return authResponse;

    if (error instanceof z.ZodError) {
      return {
        status: 400,
        jsonBody: { message: 'リクエストの形式が正しくありません。' },
      };
    }

    const isPreconditionFailure =
      typeof error === 'object' &&
      error !== null &&
      'code' in error &&
      (error as { code: unknown }).code === 412;

    return {
      status: isPreconditionFailure ? 409 : 500,
      jsonBody: {
        message: isPreconditionFailure
          ? 'ほかのユーザーが先にクーポンを受け取りました。'
          : 'クーポンの受け取りに失敗しました。',
      },
    };
  }
}

app.http('claim-gift', {
  methods: ['POST'],
  authLevel: 'function',
  route: 'line/actions/claim-gift',
  handler: claimGift,
});
```

## 28. クーポン受取用 BFF を作る

`app/api/line/actions/claim-gift/route.ts` を作成します。

```ts
import { NextRequest } from 'next/server';
import { callFunction } from '@/lib/api/call-function';

export async function POST(request: NextRequest) {
  const body = await request.json();
  return callFunction({
    method: 'POST',
    path: '/api/line/actions/claim-gift',
    body,
  });
}
```

## 29. クーポン受取画面を作る

`app/line/gift/page.tsx` を作成します。

```tsx
'use client';

import { useSearchParams } from 'next/navigation';
import { Suspense, useState } from 'react';
import { authenticatedFetch } from '@/lib/auth/schemes/line-user/authenticated-fetch';

type ClaimedCoupon = {
  id: string;
  title: string;
  expiresAt: string | null;
  status: 'claimed';
};

function GiftView() {
  const searchParams = useSearchParams();
  const campaignId = searchParams.get('campaignId');
  const couponId = searchParams.get('couponId');
  const shareToken = searchParams.get('shareToken');

  const [coupon, setCoupon] = useState<ClaimedCoupon>();
  const [message, setMessage] = useState('');
  const [claiming, setClaiming] = useState(false);

  async function claim() {
    if (!campaignId || !couponId || !shareToken) {
      setMessage('クーポンURLが正しくありません。');
      return;
    }

    setClaiming(true);
    setMessage('');

    try {
      const response = await authenticatedFetch('/api/line/actions/claim-gift', {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
        },
        body: JSON.stringify({
          campaignId,
          couponId,
          shareToken,
        }),
      });

      const body = await response.json();

      if (!response.ok) {
        throw new Error(
          body.message ?? body.error ?? 'クーポンを受け取れませんでした。'
        );
      }

      setCoupon(body as ClaimedCoupon);
    } catch (error: unknown) {
      setMessage(
        error instanceof Error
          ? error.message
          : 'クーポンを受け取れませんでした。'
      );
    } finally {
      setClaiming(false);
    }
  }

  if (coupon) {
    return (
      <main className="mx-auto min-h-screen max-w-md bg-slate-50 p-6">
        <p className="text-sm text-green-700">クーポンを受け取りました</p>
        <section className="mt-4 rounded-2xl bg-white p-6 shadow-sm">
          <h1 className="text-2xl font-bold">{coupon.title}</h1>
          <p className="mt-3 text-sm text-slate-600">
            有効期限：
            {coupon.expiresAt
              ? new Date(coupon.expiresAt).toLocaleDateString('ja-JP')
              : '無期限'}
          </p>
          <p className="mt-6 rounded-lg bg-slate-100 p-3 text-center font-bold">
            店頭でこの画面を提示してください
          </p>
        </section>
      </main>
    );
  }

  return (
    <main className="mx-auto min-h-screen max-w-md bg-slate-50 p-6">
      <h1 className="text-2xl font-bold">クーポンが届いています</h1>
      <p className="mt-3 text-slate-700">
        ボタンを押すと、このLINEアカウントにクーポンが割り当てられます。
      </p>

      <button
        type="button"
        onClick={claim}
        disabled={claiming}
        className="mt-8 w-full rounded-xl bg-slate-900 px-4 py-3 font-bold text-white disabled:opacity-50"
      >
        {claiming ? '受け取り中...' : 'クーポンを受け取る'}
      </button>

      {message && (
        <p className="mt-4 rounded-lg bg-white p-3 text-center">{message}</p>
      )}
    </main>
  );
}

export default function GiftPage() {
  return (
    <Suspense fallback={<main className="p-6">読み込み中...</main>}>
      <GiftView />
    </Suspense>
  );
}
```



---

> 次は [Part 10（発展）：発展機能を CI/CD で反映する](10-deploy-advanced-with-ci-cd.md)へ進みます。
