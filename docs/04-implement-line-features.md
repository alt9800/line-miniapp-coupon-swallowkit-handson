# Part 4：アンケート回答とクーポン発行を実装する

> [資料目次](README.md) ｜ [前へ：Part 3](03-configure-auth-and-liff.md) ｜ [次へ：Part 5](05-prepare-line-mini-app.md)

**目安：30 分**。LINEログインした利用者が固定 3 問へ回答し、本人用と友だち用のクーポンを受け取る機能を作ります。

## 10. このパートで追加する処理

Part 2 で作成した `shared/models/` の Zod スキーマは、Cosmos DB へ保存するデータの形を定義しています。このパートでは、そのスキーマを利用して、アンケート回答を受け付ける Azure Function を追加します。

リクエストの検証コードは、後ほど作成する `functions/src/complete-survey.ts` の先頭に記述します。この時点でコードを追加する必要はありません。

Zod で評価値・必須選択・文字数を検証し、さらに `goodPoints` が対象 Campaign に登録された選択肢かを Functions で照合します。ID トークンは JSON body へ入れず、`Authorization: Bearer <IDトークン>` ヘッダーで送ります。

## 11. External Token スキームを LINE Login に接続する

### 11.1 ブラウザーから LINE ID トークンを送る処理を作成する

`add-auth --scheme lineUser --provider external-token` で生成された `lib/auth/schemes/line-user/token-adapter.ts` を開き、ファイル全体を次の内容に置き換えます。

```ts
import {
  getLineIdToken,
  initializeLiff,
  liff,
} from '@/lib/line/liff-client';

export async function getToken(): Promise<string | null> {
  return getLineIdToken();
}

export async function login(): Promise<void> {
  await initializeLiff();

  if (!liff.isLoggedIn()) {
    liff.login({ redirectUri: window.location.href });
  }
}

export async function logout(): Promise<void> {
  await initializeLiff();

  if (liff.isLoggedIn()) {
    liff.logout();
  }
}
```

`authenticated-fetch.ts` は `getToken()`、`auth-context.tsx` は `login()` と `logout()` を使用します。3 つの関数を残したまま LIFF へ接続することで、LINE利用者向け API を呼び出すときに ID トークンが `Authorization` ヘッダーへ設定されます。

### 11.2 Functions で LINE ID トークンを検証する処理を作成する

`external-token` スキームの生成直後は、特定の ID プロバイダーに依存しない安全なスタブになっています。このままではすべての認証を拒否し、Azure 上では `External token verifier is not configured` というエラーになります。

`functions/src/auth/schemes/line-user/verifier.ts` を開き、ファイル全体を次の内容に置き換えます。

```ts
export interface ExternalAuthPrincipal {
  subject: string;
  issuer: 'https://access.line.me';
  roles: string[];
  claims: Record<string, unknown>;
  userDetails?: string;
}

export class ExternalTokenVerificationError extends Error {
  constructor(public status: 401 | 503, message: string) {
    super(message);
    this.name = 'ExternalTokenVerificationError';
  }
}

type LineVerifyResponse = {
  sub?: string;
  name?: string;
  picture?: string;
  aud?: string;
  exp?: number;
  error_description?: string;
};

export async function verifyExternalToken(
  token: string
): Promise<ExternalAuthPrincipal> {
  const channelId = process.env.LINE_MINIAPP_CHANNEL_ID;

  if (!channelId) {
    throw new ExternalTokenVerificationError(
      503,
      'LINEミニアプリの認証設定が完了していません。'
    );
  }

  const body = new URLSearchParams({
    id_token: token,
    client_id: channelId,
  });

  let response: Response;

  try {
    response = await fetch(
      'https://api.line.me/oauth2/v2.1/verify',
      {
        method: 'POST',
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body,
        signal: AbortSignal.timeout(5000),
      }
    );
  } catch {
    throw new ExternalTokenVerificationError(
      503,
      'LINE認証サービスに接続できません。'
    );
  }

  let value: LineVerifyResponse;

  try {
    value = await response.json() as LineVerifyResponse;
  } catch {
    throw new ExternalTokenVerificationError(
      503,
      'LINE認証サービスから不正な応答が返されました。'
    );
  }

  if (response.status >= 500) {
    throw new ExternalTokenVerificationError(
      503,
      'LINE認証サービスを利用できません。'
    );
  }

  if (!response.ok || !value.sub || value.aud !== channelId) {
    throw new ExternalTokenVerificationError(
      401,
      'LINE IDトークンが無効です。'
    );
  }

  return {
    subject: value.sub,
    issuer: 'https://access.line.me',
    roles: ['authenticated'],
    claims: {
      name: value.name,
      picture: value.picture,
      audience: value.aud,
      expiresAt: value.exp,
    },
    userDetails: value.name,
  };
}
```

この検証器は、ブラウザーから受け取った ID トークンを LINE の検証 API へ送ります。レスポンスの `sub` を LINE利用者の識別子として使用し、`aud` が `LINE_MINIAPP_CHANNEL_ID` と一致することも確認します。これにより、別の LINEミニアプリチャネル向けに発行されたトークンを受け入れません。

> **重要**
>
> `auth-router.ts` だけを編集しても LINE ID トークンの検証は有効になりません。生成された `verifier.ts` のスタブを、上記の実装へ置き換える必要があります。また、再度認証コードを生成した場合は、`verifier.ts` がスタブへ戻っていないか確認してください。


以降の手順では、LINE向け BFF と Functions の認証処理に、生成済みの `authenticatedFetch`、`callFunction`、`requireAuth(request, 'lineUserOnly')` を使用します。

## 12. Cosmos DB クライアントを用意する

`functions/src/lib/cosmos-client.ts` を作成し、次のコードを記述します。ローカルでは Cosmos DB Emulator の接続文字列を使い、Azure では Function App の Managed Identity で Cosmos DB へ接続します。

```ts
import { CosmosClient, Database } from '@azure/cosmos';
import { DefaultAzureCredential } from '@azure/identity';

let client: CosmosClient | undefined;

function createClient(): CosmosClient {
  const connectionString = process.env.CosmosDBConnection;

  if (connectionString && connectionString.includes('AccountKey')) {
    return new CosmosClient(connectionString);
  }

  const endpoint =
    process.env.CosmosDBConnection__accountEndpoint;

  if (endpoint) {
    return new CosmosClient({
      endpoint,
      aadCredentials: new DefaultAzureCredential(),
    });
  }

  if (connectionString) {
    return new CosmosClient(connectionString);
  }

  throw new Error(
    'CosmosDBConnection または ' +
    'CosmosDBConnection__accountEndpoint が設定されていません。'
  );
}

export function getDatabase(): Database {
  client ??= createClient();

  const databaseName =
    process.env.COSMOS_DB_DATABASE_NAME || 'AppDatabase';

  return client.database(databaseName);
}
```

SwallowKit が生成するローカル設定では `CosmosDBConnection` と `COSMOS_DB_DATABASE_NAME` を使用します。Azure へのプロビジョニングでは、Bicep が `CosmosDBConnection__accountEndpoint` と `COSMOS_DB_DATABASE_NAME` を Function App へ設定し、Function App の Managed Identity へ Cosmos DB のアクセス権を付与します。そのため、Azure 用のキーをコードや環境変数へ追加する必要はありません。

> **環境変数名に注意**
>
> `COSMOS_ENDPOINT`、`COSMOS_KEY`、`COSMOS_DATABASE_NAME` は、このプロジェクトの生成物では使用しません。これらを参照すると、Azure 上でエンドポイントが `undefined` になり、`TypeError: Invalid URL` が発生します。Scaffold された CRUD と同じ設定名を使ってください。

## 13. LINE利用者向けのキャンペーン取得 API を作る

### 13.1 Azure Function を作る

`functions/src/get-line-campaign.ts` を作成し、ファイル全体を次の内容にします。

```ts
import { app, HttpRequest, HttpResponseInit, InvocationContext } from '@azure/functions';
import { Campaign, Coupon } from '@coupon-miniapp/shared';
import { handleAuthError, requireAuth } from './auth/auth-router';
import { getDatabase } from './lib/cosmos-client';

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
        jsonBody: { message: 'campaignIdが指定されていません。' },
      };
    }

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
        jsonBody: { message: 'キャンペーンが見つかりません。' },
      };
    }

    const campaign = Campaign.parse(campaignDocument);

    const responseId = `survey-${campaignId}-${principal.subject}`;
    const selfCouponId = `self-${campaignId}-${principal.subject}`;
    const giftCouponId = `gift-${campaignId}-${principal.subject}`;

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
          jsonBody: {
            message: '回答済みですが、発行されたクーポンを取得できませんでした。',
          },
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
  } catch (error: unknown) {
    context.error(error);

    const authResponse = handleAuthError(error);
    if (authResponse) return authResponse;

    const message =
      error instanceof Error
        ? error.message
        : 'キャンペーンの取得に失敗しました。';
    return { status: 500, jsonBody: { message } };
  }
}

app.http('get-line-campaign', {
  methods: ['GET'],
  authLevel: 'function',
  route: 'line/campaign/{campaignId}',
  handler: getLineCampaign,
});
```

この Function は、次の順に処理します。

1. LINE の ID トークンを `requireAuth()` で検証する
2. URL からキャンペーン ID を取得する
3. Cosmos DB の `Campaigns` コンテナーから対象データを取得する
4. 利用者の回答 ID を組み立て、`SurveyResponses` に回答があるか確認する
5. 回答済みなら、本人用と友だち用の Coupon も取得する
6. LINE利用者向け画面で必要な項目だけを返す

回答 ID と Coupon ID にはキャンペーン ID と LINEユーザー ID を含めているため、クエリで全件を探さず、対象データを ID で直接取得できます。回答済みの場合は `participation` に 2 枚のクーポンを返し、未回答の場合は `null` を返します。`shareTokenHash` そのものはブラウザーへ返さず、共有済みかどうかを示す `shared` だけを返します。

### 13.2 BFF ルートを作る

`app/api/line/campaign/[id]/route.ts` を作成し、次のコードを記述します。この BFF ルートは、共通の `callFunction` を使って、先ほど作成した Function を呼び出します。

```ts
import { callFunction } from '@/lib/api/call-function';

export async function GET(
  _request: Request,
  context: { params: Promise<{ id: string }> }
) {
  const { id } = await context.params;
  return callFunction({
    method: 'GET',
    path: `/api/line/campaign/${encodeURIComponent(id)}`,
  });
}
```

## 14. アンケート完了 Function を作る

### 14.1 選択肢を検証する関数を作る

`functions/src/lib/survey-validation.ts` を作成し、ファイル全体を次の内容にします。

```ts
export function validateGoodPoints(
  allowedOptions: string[],
  selectedOptions: string[]
): string | undefined {
  if (new Set(selectedOptions).size !== selectedOptions.length) {
    return '同じ選択肢が重複しています。';
  }

  const allowed = new Set(allowedOptions);
  if (selectedOptions.some((option) => !allowed.has(option))) {
    return '不正な選択肢が含まれています。';
  }
}
```

この関数は、同じ選択肢の重複と、Campaign に登録されていない選択肢を検出します。

### 14.2 アンケート回答とクーポンを保存する Function を作る

`functions/src/complete-survey.ts` を作成し、ファイル全体を次の内容にします。

```ts
import { app, HttpRequest, HttpResponseInit, InvocationContext } from '@azure/functions';
import { z } from 'zod/v4';
import { Campaign, Coupon, SurveyResponse } from '@coupon-miniapp/shared';
import { handleAuthError, requireAuth } from './auth/auth-router';
import { getDatabase } from './lib/cosmos-client';
import { validateGoodPoints } from './lib/survey-validation';

const CompleteSurveyRequestSchema = SurveyResponse.pick({
  campaignId: true,
  rating: true,
  goodPoints: true,
  comment: true,
}).strict();

export async function completeSurvey(
  request: HttpRequest,
  context: InvocationContext
): Promise<HttpResponseInit> {
  try {
    const principal = await requireAuth(request, 'lineUserOnly');
    const input = CompleteSurveyRequestSchema.parse(await request.json());

    const database = getDatabase();
    const campaignContainer = database.container('Campaigns');
    const responseContainer = database.container('SurveyResponses');
    const couponContainer = database.container('Coupons');

    const { resource: campaignDocument } = await campaignContainer
      .item(input.campaignId, input.campaignId)
      .read();

    if (!campaignDocument) {
      return {
        status: 404,
        jsonBody: { message: 'キャンペーンが見つかりません。' },
      };
    }

    const campaign = Campaign.parse(campaignDocument);

    if (!campaign.isActive) {
      return {
        status: 400,
        jsonBody: { message: 'このキャンペーンは終了しています。' },
      };
    }

    if (
      campaign.expiresAt &&
      new Date(campaign.expiresAt).getTime() < Date.now()
    ) {
      return {
        status: 410,
        jsonBody: { message: 'このキャンペーンは期限切れです。' },
      };
    }

    const answerError = validateGoodPoints(
      campaign.multiSelectOptions,
      input.goodPoints
    );
    if (answerError) {
      return { status: 400, jsonBody: { message: answerError } };
    }

    const now = new Date().toISOString();
    const responseId = `survey-${input.campaignId}-${principal.subject}`;
    const selfCouponId = `self-${input.campaignId}-${principal.subject}`;
    const giftCouponId = `gift-${input.campaignId}-${principal.subject}`;

    const surveyResponse = SurveyResponse.parse({
      id: responseId,
      campaignId: input.campaignId,
      lineUserId: principal.subject,
      rating: input.rating,
      goodPoints: input.goodPoints,
      comment: input.comment,
      answeredAt: now,
      createdAt: now,
      updatedAt: now,
    });

    const selfCoupon = Coupon.parse({
      id: selfCouponId,
      campaignId: input.campaignId,
      kind: 'self',
      status: 'claimed',
      title: campaign.selfCouponTitle,
      issuedByLineUserId: principal.subject,
      ownerLineUserId: principal.subject,
      expiresAt: campaign.expiresAt,
      claimedAt: now,
      createdAt: now,
      updatedAt: now,
    });

    const giftCoupon = Coupon.parse({
      id: giftCouponId,
      campaignId: input.campaignId,
      kind: 'gift',
      status: 'issued',
      title: campaign.giftCouponTitle,
      issuedByLineUserId: principal.subject,
      expiresAt: campaign.expiresAt,
      createdAt: now,
      updatedAt: now,
    });

    await responseContainer.items.create(surveyResponse);
    await Promise.all([
      couponContainer.items.create(selfCoupon),
      couponContainer.items.create(giftCoupon),
    ]);

    return {
      status: 200,
      jsonBody: {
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
          shared: false,
        },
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

    const isConflict =
      typeof error === 'object' &&
      error !== null &&
      'code' in error &&
      (error as { code: unknown }).code === 409;

    return {
      status: isConflict ? 409 : 500,
      jsonBody: {
        message: isConflict
          ? 'このキャンペーンには回答済みです。'
          : 'アンケートの登録に失敗しました。',
      },
    };
  }
}

app.http('complete-survey', {
  methods: ['POST'],
  authLevel: 'function',
  route: 'line/actions/complete-survey',
  handler: completeSurvey,
});
```

この Function は、認証と入力検証を行い、SurveyResponse、本人用 Coupon、友だち用 Coupon を Cosmos DB へ保存します。`SurveyResponse.pick(...)` を使うことで、Part 2 のスキーマからブラウザーが送信する 4 項目だけを取り出しています。

回答 ID はキャンペーン ID と LINEユーザー ID から作成します。同じ利用者が同じキャンペーンへ再回答すると同じ ID になり、Cosmos DB の 409 を「回答済み」として返します。

この時点では、友だち用クーポンの `shareTokenHash` を設定しません。共有トークンは Part 8 で利用者が実際に共有したときに生成し、シェアターゲットピッカーで共有に成功したあとでハッシュを保存します。これにより、共有前に画面を閉じても、再びクーポン画面を開いて共有できます。

## 15. アンケート完了 BFF ルートを作る

`app/api/line/actions/complete-survey/route.ts` を作成し、ファイル全体を次の内容にします。

```ts
import { callFunction } from '@/lib/api/call-function';

export async function POST(request: Request) {
  return callFunction({
    method: 'POST',
    path: '/api/line/actions/complete-survey',
    body: await request.json(),
  });
}
```

この BFF ルートは、ブラウザーから受け取った JSON を先ほど作成した Function へ渡します。入力検証とクーポン発行は Function 側で行うため、BFF には同じ処理を書きません。

## 16. アンケート回答画面を作る

### 16.1 ルートページを作成する

`app/line/campaign/[id]/survey/page.tsx` を作成し、ファイル全体を次の内容にします。

```tsx
import SurveyForm from './SurveyForm';

type Props = {
  params: Promise<{ id: string }>;
};

export default async function Page({ params }: Props) {
  const { id } = await params;
  return <SurveyForm campaignId={id} />;
}
```

このページは URL からキャンペーン ID を取得し、次の手順で作成する `SurveyForm` へ渡します。

### 16.2 固定 3 問のフォームを作成する

`app/line/campaign/[id]/survey/SurveyForm.tsx` を作成し、ファイル全体を次の内容にします。

```tsx
'use client';

import Link from 'next/link';
import { FormEvent, useEffect, useState } from 'react';
import type { Campaign } from '@coupon-miniapp/shared';
import { authenticatedFetch } from '@/lib/auth/schemes/line-user/authenticated-fetch';
import { initializeLiff } from '@/lib/line/liff-client';

type CouponSummary = {
  id: string;
  campaignId: string;
  title: string;
  expiresAt: string | null;
};

type Result = {
  selfCoupon: CouponSummary;
  giftCoupon: CouponSummary & {
    shared: boolean;
  };
};

type CampaignResponse = Campaign & {
  participation: Result | null;
};

export default function SurveyForm({ campaignId }: { campaignId: string }) {
  const [campaign, setCampaign] = useState<Campaign>();
  const [rating, setRating] = useState(1);
  const [goodPoints, setGoodPoints] = useState<string[]>([]);
  const [comment, setComment] = useState('');
  const [result, setResult] = useState<Result>();
  const [error, setError] = useState('');
  const [loading, setLoading] = useState(true);
  const [submitting, setSubmitting] = useState(false);

  useEffect(() => {
    let cancelled = false;

    async function loadCampaign() {
      try {
        await initializeLiff();
        const response = await authenticatedFetch(
          `/api/line/campaign/${encodeURIComponent(campaignId)}`,
          { cache: 'no-store' }
        );

        const body = (await response.json()) as CampaignResponse & {
          message?: string;
          error?: string;
        };

        if (!response.ok) {
          throw new Error(
            body.message ?? body.error ?? 'キャンペーンを読み込めませんでした。'
          );
        }

        if (!cancelled) {
          setCampaign(body);

          if (body.participation) {
            setResult(body.participation);
          }
        }
      } catch (cause: unknown) {
        if (!cancelled) {
          setError(
            cause instanceof Error ? cause.message : '読み込みに失敗しました。'
          );
        }
      } finally {
        if (!cancelled) setLoading(false);
      }
    }

    void loadCampaign();
    return () => {
      cancelled = true;
    };
  }, [campaignId]);

  function toggleOption(option: string) {
    setGoodPoints((current) =>
      current.includes(option)
        ? current.filter((value) => value !== option)
        : [...current, option]
    );
  }

  async function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setSubmitting(true);
    setError('');

    try {
      const response = await authenticatedFetch(
        '/api/line/actions/complete-survey',
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            campaignId,
            rating,
            goodPoints,
            comment: comment.trim() || undefined,
          }),
        }
      );

      const body = (await response.json()) as Result & {
        message?: string;
        error?: string;
      };

      if (!response.ok) {
        throw new Error(
          body.message ?? body.error ?? '回答を登録できませんでした。'
        );
      }

      setResult(body);
    } catch (cause: unknown) {
      setError(
        cause instanceof Error ? cause.message : '回答を登録できませんでした。'
      );
    } finally {
      setSubmitting(false);
    }
  }

  if (loading) {
    return (
      <main className="mx-auto min-h-screen max-w-md bg-slate-50 p-6">
        読み込み中...
      </main>
    );
  }

  if (!campaign) {
    return (
      <main className="mx-auto min-h-screen max-w-md bg-slate-50 p-6">
        <p className="rounded-lg bg-red-50 p-3 text-red-700">
          {error || 'キャンペーンを読み込めませんでした。'}
        </p>
      </main>
    );
  }

  if (result) {
    const shareHref =
      `/line/share?campaignId=${encodeURIComponent(result.giftCoupon.campaignId)}` +
      `&couponId=${encodeURIComponent(result.giftCoupon.id)}` +
      `&title=${encodeURIComponent(result.giftCoupon.title)}`;

    return (
      <main className="mx-auto min-h-screen max-w-md bg-slate-50 p-6">
        <h1 className="text-2xl font-bold">ご回答ありがとうございました</h1>

        <section className="mt-6 rounded-2xl bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">あなたへのクーポン</p>
          <h2 className="mt-2 text-xl font-bold">{result.selfCoupon.title}</h2>
          <p className="mt-2 text-sm">
            有効期限：
            {result.selfCoupon.expiresAt
              ? new Date(result.selfCoupon.expiresAt).toLocaleDateString('ja-JP')
              : '無期限'}
          </p>
        </section>

        <section className="mt-4 rounded-2xl bg-white p-5 shadow-sm">
          <p className="text-sm text-slate-500">友だちへのプレゼント</p>
          <h2 className="mt-2 text-xl font-bold">{result.giftCoupon.title}</h2>
          {result.giftCoupon.shared ? (
            <p className="mt-4 rounded-xl bg-slate-100 px-4 py-3 text-center font-bold text-slate-600">
              共有済み
            </p>
          ) : (
            <Link
              href={shareHref}
              className="mt-4 block rounded-xl bg-green-600 px-4 py-3 text-center font-bold text-white"
            >
              友だちに贈る
            </Link>
          )}
        </section>
      </main>
    );
  }

  return (
    <main className="mx-auto min-h-screen max-w-md bg-slate-50 p-6">
      <h1 className="text-2xl font-bold">{campaign.surveyTitle}</h1>
      {campaign.surveyDescription && (
        <p className="mt-2 text-sm text-slate-600">
          {campaign.surveyDescription}
        </p>
      )}
      {error && (
        <p className="mt-4 rounded-lg bg-red-50 p-3 text-red-700">{error}</p>
      )}

      <form className="mt-6 space-y-6" onSubmit={submit}>
        <fieldset>
          <legend className="font-bold">{campaign.ratingQuestionLabel} *</legend>
          <div className="mt-3 flex gap-2">
            {[1, 2, 3, 4, 5].map((value) => (
              <button
                key={value}
                type="button"
                className={`h-11 w-11 rounded-full border ${
                  rating === value ? 'bg-slate-900 text-white' : 'bg-white'
                }`}
                onClick={() => setRating(value)}
              >
                {value}
              </button>
            ))}
          </div>
        </fieldset>

        <fieldset>
          <legend className="font-bold">
            {campaign.multiSelectQuestionLabel} *
          </legend>
          <div className="mt-3 grid grid-cols-2 gap-2">
            {campaign.multiSelectOptions.map((option) => (
              <label key={option} className="rounded-xl border bg-white p-3">
                <input
                  type="checkbox"
                  checked={goodPoints.includes(option)}
                  onChange={() => toggleOption(option)}
                />{' '}
                {option}
              </label>
            ))}
          </div>
        </fieldset>

        <label className="block">
          <span className="font-bold">
            {campaign.commentQuestionLabel}（任意）
          </span>
          <textarea
            className="mt-3 min-h-28 w-full rounded-xl border bg-white p-3"
            value={comment}
            maxLength={500}
            onChange={(event) => setComment(event.target.value)}
          />
        </label>

        <button
          type="submit"
          disabled={submitting || goodPoints.length === 0}
          className="w-full rounded-xl bg-slate-900 px-4 py-3 font-bold text-white disabled:opacity-50"
        >
          {submitting ? '送信中...' : '回答してクーポンを受け取る'}
        </button>
      </form>
    </main>
  );
}
```

このコンポーネントは、画面表示時にキャンペーンと現在の利用者の回答状態を取得します。未回答なら固定 3 問のフォームを表示し、回答後は本人用と友だち用のクーポンを表示します。回答済みの利用者が同じ URL を開き直した場合もフォームへ戻らず、発行済みのクーポンを再表示します。

友だち用クーポンは、未共有なら**友だちに贈る**リンクを表示し、`shareTokenHash` が保存済みなら**共有済み**と表示します。共有画面と共有成功後のハッシュ保存は、発展編の Part 8 で実装します。

### 本編チェックポイント：業務アクションをビルドする

```bash
npm run build --workspace shared
npm run build --workspace functions
npm run build
```

ビルドに失敗した場合は、次を確認します。

- Campaign と SurveyResponse が Part 2 の固定 3 問スキーマになっている
- `goodPoints` の選択肢照合を Functions 側で行っている
- BFF と Functions のパスが一致している
- `functions/src/auth/schemes/line-user/verifier.ts` が生成直後のスタブのままになっていない

---

> 次は [Part 5：LINEミニアプリチャネルを作成する](05-prepare-line-mini-app.md)へ進みます。
