# PlaywrightでMessengerのメッセージを読む

Playwrightはブラウザを操作する道具です。インストーラーが入れた専用のChromiumを使います。普段使うGoogle Chromeやそのログイン情報には接続しません。Messengerの画面や利用条件は要確認です。

1. キットのディレクトリで次を実行します。専用Chromiumが開いたら、本人がログインし、対象の会話を開いてからターミナルでEnterを押します。
2. 表示中のページの読み上げ用の構造から、会話の表示を読みます。本人が結果を確認し、必要な発言だけを下書きに渡します。画面に秘密値がある場合は実行しません。AIにログインや送信ボタンの操作を任せません。

```bash
node -e '
const { chromium } = require("playwright");
(async () => {
  const browser = await chromium.launch({ headless: false });
  try {
    const page = await browser.newPage();
    await page.goto("https://www.messenger.com/");
    process.stderr.write("対象の会話を開いてからEnterを押してください。\n");
    await new Promise(resolve => process.stdin.once("data", resolve));
    const url = new URL(page.url());
    if (!["www.messenger.com", "messenger.com", "www.facebook.com"].includes(url.hostname) ||
        !/\/(messages\/)?(e2ee\/)?t\//.test(url.pathname)) {
      throw new Error("会話の画面を確認してください。");
    }
    const chat = page.getByRole("main");
    if (await chat.count() !== 1) throw new Error("会話の表示箇所を確認してください。");
    console.log(await chat.ariaSnapshot());
  } finally {
    await browser.close();
    process.stdin.pause();
  }
})().catch(() => { console.error("会話を読み取れませんでした。"); process.exitCode = 1; });
'
```

画面の構造が変わって読めない場合は、本人が対象の発言をコピーします。人の操作が要らず、専用ブラウザに必要な認証が済んでいる場合だけ `headless: true`（ウィンドウを出さない設定）を使います。認証の状態を保存する場合は秘密値と同じように扱います。
