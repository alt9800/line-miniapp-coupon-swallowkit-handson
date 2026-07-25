# Part 3：認証・ LIFF ・会員証を実装する

> [資料目次](README.md) ｜ [前へ：Part 2](02-schema-scaffold-and-provision.md) ｜ [次へ：Part 4](04-implement-line-features.md)

**目安：20 分**。管理画面と LINE画面の認証を分け、LIFF ログインと会員証表示を作ります。

## 7. 管理画面と LINE画面のアクセス境界を設定する

### 7.1 ルート構成を確認する

このハンズオンでは、管理系と LINE利用者系を URL の先頭で分けます。

```text
管理系
  /campaign*
  /survey-response*
  /coupon*
  /api/*

LINE利用者系
  /line*
  /api/line*
```

`/line` を独立したプレフィックスにすることで、Azure Static Web Apps のルートルールを単純にできます。

### 7.2 swallowkit.config.js の扱い

SwallowKit の公式 CLI で、管理者用と LINE利用者用の名前付きスキームを生成します。

ここでいう**認証スキーム**は、利用者の本人確認に使う方式です。管理画面では Azure Static Web Apps の GitHub 認証、LINE画面では LINE が発行した ID トークンを使うため、2 つを分けて設定します。`adminOnly` と `lineUserOnly` は、認証後の利用者へどの処理を許可するかを表す認可ポリシーです。

```bash
npx swallowkit add-auth --scheme admin --provider swa
npx swallowkit add-auth --scheme lineUser --provider external-token
```

`swallowkit.config.js` の生成された `auth` を次の形に揃えます。

```js
auth: {
  schemes: {
    admin: {
      provider: 'swa',
      swa: {
        allowedProviders: ['github'],
        roleSource: 'swa-roles',
      },
    },
    lineUser: { provider: 'external-token' },
  },
  authorization: {
    defaultPolicy: 'anonymous',
    policies: {
      adminOnly: { schemes: ['admin'], roles: ['authenticated'] },
      lineUserOnly: { schemes: ['lineUser'], roles: ['authenticated'] },
    },
  },
},
```

`campaign.ts`、`survey-response.ts`、`coupon.ts` の 3 モデルの末尾に次を追加します。

```ts
export const authPolicy = { policy: 'adminOnly' };
```

Campaign、SurveyResponse、Coupon への追加後、`scaffold` コマンドでもう一度生成します。この時点では生成された UI をまだカスタマイズしていないため、UI を含めて上書きして問題ありません。

```bash
npx swallowkit scaffold campaign
npx swallowkit scaffold survey-response
npx swallowkit scaffold coupon
```

これにより管理 CRUD に `requireAuth(request, 'adminOnly')` が挿入され、`functions/src/auth/auth-router.ts` と複数の認証情報に対応した `call-function.ts` が生成されます。

### 7.3 staticwebapp.config.json を編集する

プロジェクトのルートにある `staticwebapp.config.json` を下記の内容で上書きします。

```json
{
  "routes": [
    {
      "route": "/.auth*",
      "allowedRoles": ["anonymous"]
    },
    {
      "route": "/login",
      "redirect": "/.auth/login/github"
    },
    {
      "route": "/logout",
      "redirect": "/.auth/logout"
    },
    {
      "route": "/",
      "allowedRoles": ["anonymous"]
    },
    {
      "route": "/line*",
      "allowedRoles": ["anonymous"]
    },
    {
      "route": "/api/line*",
      "allowedRoles": ["anonymous"]
    },
    {
      "route": "/.swa*",
      "allowedRoles": ["anonymous"]
    },
    {
      "route": "/_next*",
      "allowedRoles": ["anonymous"]
    },
    {
      "route": "/api*",
      "allowedRoles": ["authenticated"]
    },
    {
      "route": "/*",
      "allowedRoles": ["authenticated"]
    }
  ],
  "responseOverrides": {
    "401": {
      "statusCode": 302,
      "redirect": "/.auth/login/github?post_login_redirect_uri=.referrer"
    }
  }
}
```

ルールは上から順に評価され、最初に一致したルールが使用されます。そのため、公開するルート `/`、`/line*`、`/api/line*`、`/.swa*`、`/_next*` を、認証必須のワイルドカードより前に配置します。管理画面と管理 API は引き続き後続ルールで保護します。

`/line*` を匿名公開するだけでは不十分です。Next.js の JavaScript や CSS は `/_next/*` から読み込まれるため、ここが認証必須の `/*` に一致すると、LINE利用者への HTML は表示されても画面を動かす JavaScript が GitHub ログインへリダイレクトされます。その場合、React が起動せず「会員証を準備しています...」から進みません。`/_next*` は画面を構成する静的ファイルであり、公開しても管理 API の認証は解除されません。`/.swa*` も Static Web Apps が使用する内部パスとして匿名でアクセスできるようにします。

`anonymous` は未ログインを含むすべての利用者、`authenticated` は Static Web Apps でログイン済みの利用者を表します。`authenticated` だけでは特定の管理者に限定されないため、本番運用ではカスタムロールなどを追加してください。また、URL のルールだけに頼らず、Functions 側でも `adminOnly` または `lineUserOnly` を検証します。

> `swallowkit dev` は SWA スキームを検出すると SWA CLI エミュレーターを使います。Azure 上での最終的な URL ルールは `staticwebapp.config.json` が適用されます。

## 8. LINE SDK 用の環境変数ファイルを準備する

プロジェクトのルートにある `.env.local` を編集します。値は LINEミニアプリチャネル作成後に設定します。

**環境変数**は、URL や ID など環境ごとに変わる設定値をコードの外から渡す仕組みです。ローカル、Azure、参加者ごとの差をソースコードへ直接書き込まずに切り替えられます。Next.js では `NEXT_PUBLIC_` で始まる値だけがブラウザーへ公開されるため、秘密にする必要がある Functions key にはこの接頭辞を付けません。

```dotenv
NEXT_PUBLIC_LIFF_ID=
BACKEND_FUNCTIONS_BASE_URL=http://localhost:7071
BACKEND_FUNCTIONS_KEY=
```

ローカルの Functions には host key が不要なので、`BACKEND_FUNCTIONS_KEY` は空のままにします。Azure では `provision` 時に Bicep が取得し、SWA のサーバー側 App Setting へ設定します。`NEXT_PUBLIC_` を付けるとブラウザーへ公開されるため、host key には付けません。

**Functions host key** は Azure Functions の呼び出しに使う鍵です。ただし、利用者本人を証明するものではないため、管理者の認証情報または LINE ID トークンも Functions 側で別に検証します。

`functions/local.settings.json` には、後ほど `LINE_MINIAPP_CHANNEL_ID` を追加します。

```json
{
  "Values": {
    ...,
    ...,
    "LINE_MINIAPP_CHANNEL_ID": ""
  }
}
```

既存の `Values` を削除せず、項目だけを追加してください（カンマを忘れないようにしてください）。

## 9. LIFF の初期化と LINEログイン必須化を実装する

**LIFF** は、Web アプリを LINE 内で動かし、LINEログインやプロフィール取得などを利用するための仕組みです。最初に LIFF を初期化し、LINE へログインしていない利用者をログイン画面へ移動させます。

`lib/line/liff-client.ts` を作成します。

```ts
import liff from '@line/liff';

let initialization: Promise<void> | undefined;

export function initializeLiff(): Promise<void> {
  if (initialization) {
    return initialization;
  }

  const liffId = process.env.NEXT_PUBLIC_LIFF_ID;

  if (!liffId) {
    return Promise.reject(
      new Error('NEXT_PUBLIC_LIFF_ID が設定されていません。')
    );
  }

  initialization = liff.init({
    liffId,
    withLoginOnExternalBrowser: true,
  });
  return initialization;
}

/**
 * LIFFを初期化し、未ログインならLINEログインへ遷移します。
 */
export async function requireLineLogin(): Promise<void> {
  await initializeLiff();

  if (liff.isLoggedIn()) return;

  if (liff.isInClient()) {
    throw new Error(
      'LIFFブラウザーでLINEログイン情報を取得できませんでした。'
    );
  }

  liff.login({ redirectUri: window.location.href });
  throw new Error(
    'LINEログインを開始しました。画面が切り替わらない場合は、エンドポイントURLとLIFF IDを確認してください。'
  );
}

export async function getLineIdToken(): Promise<string> {
  await requireLineLogin();

  const idToken = liff.getIDToken();

  if (!idToken) {
    throw new Error('LINE IDトークンを取得できませんでした。');
  }

  return idToken;
}

export { liff };
```

### 9.1 パーマネントリンクの初期遷移に対応する

LINEミニアプリのパーマネントリンクは、最初にエンドポイント URL`/line` へ `liff.state` 付きで遷移します。パーマネントリンクから個別ページを開く場合にも LIFF を初期化できるよう、`components/LiffStateInitializer.tsx` を作成します。

```tsx
'use client';

import { useEffect, useState } from 'react';
import { initializeLiff } from '@/lib/line/liff-client';

export default function LiffStateInitializer() {
  const [error, setError] = useState('');

  useEffect(() => {
    const params = new URLSearchParams(window.location.search);
    if (!params.has('liff.state')) return;

    void initializeLiff().catch((cause: unknown) => {
      setError(
        cause instanceof Error ? cause.message : 'LIFFの初期化に失敗しました。'
      );
    });
  }, []);

  return error ? (
    <p className="bg-red-50 p-3 text-red-700">{error}</p>
  ) : null;
}
```

`app/layout.tsx` でこのコンポーネントを import し、`<body>` の先頭へ追加します。

```tsx
import LiffStateInitializer from '../components/LiffStateInitializer';

// 既存のRootLayout内
<body className="min-h-full flex flex-col">
  <LiffStateInitializer />
  {children}
</body>
```

このハンズオンでは、アンケート回答画面を LINEログイン必須にします。画面を開いた時点で `requireLineLogin()` を実行し、ログインが完了するまでキャンペーンやアンケートを表示しません。

LINEアプリ内からミニアプリを開いた場合は通常ログイン済みです。外部ブラウザーで開かれ、未ログインだった場合は `liff.login()` によって LINEログインへ遷移します。

> `liff.init()` は、LINE Developers コンソールに設定したエンドポイント URL と同じ URL、またはその下の階層で実行する必要があります。このハンズオンではエンドポイント URL を Azure Static Web Apps の `/line` に設定し、その配下に `/line/campaign/[id]/survey` を作成します。

この処理では、サーバーへユーザー ID そのものを送らず、LINE から発行された ID トークンを送信します。ユーザー ID は Azure Functions 側で ID トークンを検証したあとに取得します。

### 9.2 LINEホームに会員証を表示する

Part 5 で LINEミニアプリチャネルの Scope に `openid` と `profile` を設定します。`openid` は Functions へ送る ID トークン、`profile` は会員証に表示する名前とプロフィール画像の取得に使用します。プロフィール情報は画面表示だけに使い、LINEユーザー ID そのものは画面へ表示しません。

`app/line/page.tsx` を作成します。`requireLineLogin()` の完了後に `liff.getProfile()` を呼び、読み込み中、プロフィール表示、エラーと再試行の 3 状態を持たせます。

```tsx
'use client';

import { useCallback, useEffect, useState } from 'react';
import { liff, requireLineLogin } from '@/lib/line/liff-client';

type Profile = Awaited<ReturnType<typeof liff.getProfile>>;

export default function LineHomePage() {
  const [profile, setProfile] = useState<Profile>();
  const [error, setError] = useState('');

  const load = useCallback(async () => {
    setError('');
    try {
      await requireLineLogin();
      setProfile(await liff.getProfile());
    } catch (cause: unknown) {
      const message = cause instanceof Error ? cause.message : 'プロフィールを取得できませんでした。';
      setError(message);
    }
  }, []);

  useEffect(() => { void load(); }, [load]);

  if (error) return (
    <main className="mx-auto max-w-md p-6 text-center">
      <p className="rounded bg-red-50 p-3 text-red-700">{error}</p>
      <button className="mt-4 rounded bg-green-600 px-4 py-2 text-white" onClick={() => void load()}>
        もう一度試す
      </button>
    </main>
  );

  if (!profile) return <main className="p-6 text-center">会員証を準備しています...</main>;

  return (
    <main className="mx-auto max-w-md p-6">
      <section className="rounded-3xl bg-slate-900 p-6 text-white">
        <p className="text-sm text-green-300">SWALLOW CAFE MEMBER</p>
        {profile.pictureUrl && <img src={profile.pictureUrl} alt="プロフィール" className="mt-5 h-16 w-16 rounded-full" />}
        <h1 className="mt-4 text-2xl font-bold">{profile.displayName}</h1>
        <p className="mt-2 text-sm text-white/70">LINEプロフィールと連携済み</p>
      </section>
    </main>
  );
}
```

LINEユーザー ID は画面に表示しません。Part 5 で LIFF ID を設定した後、Part 7 で実機確認します。

実機では次を確認します。

- 読み込み中に「会員証を準備しています...」と表示される
- 自分の表示名と、設定されている場合はプロフィール画像が表示される
- LINEユーザー ID は表示されない
- 通信失敗時にエラーと再試行ボタンが表示される

---

> 次は [Part 4：アンケート回答とクーポン発行を実装する](04-implement-line-features.md)へ進みます。
