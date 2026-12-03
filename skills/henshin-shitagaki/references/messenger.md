# PlaywrightでMessengerのメッセージを読む

Playwrightはブラウザを操作する道具です。インストーラーが入れた専用のChromiumを使います。普段使うGoogle Chromeやそのログイン情報には接続しません。Messengerの画面や利用条件は要確認です。

既定では、ログイン状態（Cookie など）を残しません。読み終わってブラウザを閉じると消えるので、毎回本人がログインします。毎回のログインを省きたい人は、下の「ログイン状態（Cookie）について」を読んで、危なさを分かったうえで、実行の前に `export KIT_KEEP_LOGIN=1` を付けます。そのときだけ、キット専用のフォルダ `~/.ai-tebanare-kit/browser/messenger` に残し、2回目からはログインし直さずに読めます（Facebook 側の期限が切れたら、もう一度本人がログインします）。この手順は本人がブラウザで会話を開いて Enter を押すので、定期実行では使えません。

1. キットのディレクトリで次を実行します。専用Chromiumが開いたら、本人がログインし（2回目からは不要）、対象の会話を開いてからターミナルでEnterを押します。
2. 表示中のページの読み上げ用の構造から、会話の表示を読みます。本人が結果を確認し、必要な発言だけを下書きに渡します。画面に秘密値がある場合は実行しません。AIにログインや送信ボタンの操作を任せません。

```bash
mkdir -p ~/.ai-tebanare-kit/browser/messenger && chmod 700 ~/.ai-tebanare-kit ~/.ai-tebanare-kit/browser ~/.ai-tebanare-kit/browser/messenger && \
node -e '
const os = require("os");
const path = require("path");
const { chromium } = require("playwright");
(async () => {
  const keep = process.env.KIT_KEEP_LOGIN === "1";
  const profile = path.join(os.homedir(), ".ai-tebanare-kit", "browser", "messenger");
  const browser = keep ? null : await chromium.launch({ headless: false });
  const context = keep
    ? await chromium.launchPersistentContext(profile, { headless: false })
    : await browser.newContext();
  try {
    const page = context.pages()[0] || await context.newPage();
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
    await context.close();
    if (browser) await browser.close();
    process.stdin.pause();
  }
})().catch(() => { console.error("会話を読み取れませんでした。前に開いた専用ブラウザが残っていれば閉じてから、もう一度実行してください。"); process.exitCode = 1; });
'
```

画面の構造が変わって読めない場合は、本人が対象の発言をコピーします。人の操作が要らず、専用ブラウザに必要な認証が済んでいる場合だけ `headless: true`（ウィンドウを出さない設定）を使います。

## ログイン状態（Cookie）について

`KIT_KEEP_LOGIN=1` を付けたときだけの話です。

- Cookie は、サイトが「この人はログイン済み」と覚えておくための通行証です。パスワードそのものではありませんが、持っている人はログインしたのと同じことができます。パスワードと同じように扱います。
- このフォルダは暗号化されていません。同じ PC で動くほかのプログラム（AI の定期実行を含む）からも読めます。共用の PC では残さないでください。
- 置き場所は `~/.ai-tebanare-kit/browser/messenger` だけです。このフォルダを人に渡したり、GitHub やクラウドのドライブに入れたりしません。
- 期限はサイトが決めます。切れたら、上の手順で本人がもう一度ログインします。AI にログインや二段階認証の入力を任せません。
- 本人が 1Password でパスワードを自動入力するのはよい使い方です。避けるのは、AI に無人でログインさせるために二段階認証を外すことと、確認コードを AI に渡すことです。
- やめるとき: 専用ブラウザで Messenger からログアウトし、専用ブラウザを閉じます。`ls ~/.ai-tebanare-kit/browser/messenger` で消すフォルダがこのキット専用のものか確かめてから、`rm -rf ~/.ai-tebanare-kit/browser/messenger` をそのままコピーして実行します。ログアウトしないと、Facebook 側の「ログイン中の端末」に残ります。
