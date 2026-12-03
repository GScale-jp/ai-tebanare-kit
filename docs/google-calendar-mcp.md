# Google カレンダーの MCP をつなぐ（任意）

秘書AI（`hisho-calendar`）が Google カレンダーに予定を書けるように、Google の公式リモート MCP サーバー（カレンダー）を、使う AI の道具につなぐ手順です。MCP は、AI が外のサービスを使うための共通の接続口です。リモートは、自分のパソコンではなく Google のサーバーで動くという意味です。

この接続は任意です。当日は講師がつないだ状態をデモします。つながっていなくても、予定案の表と .ics ファイルまでは MCP なしで動きます。つないだ後も、書き込むのは人が会話の中で「この行を登録して」と承認した予定だけです。

- 対象は個人の Google アカウントです。会社の Google Workspace のアカウントは、管理者の設定で止められていることがあります（[つまずいたとき](#つまずいたとき)）。
- Windows の人は WSL2 の Ubuntu の中で、すべて同じ手順で進めます。
- 画面の文言は Google が変えることがあります。違っていたら、近い名前のボタンを選んでください。

## 全体の流れ

1. Google Cloud で、Google カレンダーの MCP を使う許可証（OAuth クライアント）を作る。Client ID と Client Secret が出ます。
2. 使う道具（Claude Code・Codex・Antigravity）に、このキットのプラグインを入れる。プラグインが `calendar` を一緒に入れます。
3. Client ID と Client Secret を渡して、ブラウザで Google にログインする。
4. つながったか確かめる。

プラグインに同梱している `bin/calendar-mcp-proxy.mjs` が、Google のカレンダー MCP との間に入り、ログインと更新（OAuth）を代わりに行います。道具ごとに設定を書き分けなくて済み、1回ログインすれば、3つの道具で同じログインを使えます。Node.js 18 以上が必要です（`bash install/install.sh` で入ります）。

Client Secret は、パスワードと同じ秘密の値です。AI のチャット、メール、スクリーンショット、Git には載せないでください。

## 1. Google Cloud で許可証を作る

### 使うプロジェクト

[Google Cloud クレジット](google-cloud-credit.md) の準備で作ったプロジェクトを使います。プロジェクト ID は `work/gcp-project.txt` の `project=` の行にあります。まだ作っていない人は、先に「Google Cloud のクレジットの準備をして」と AI に頼むか、自分のプロジェクトを1つ作ってください。カレンダーの MCP は利用料がかかりません。

### 登録するリダイレクト URI

リダイレクト URI は、ログインが終わったあと、Google が結果を送り返す先の住所です。許可証には、次の1つを登録します。1文字でも違うとログインが止まります。

```text
http://localhost:8765/callback
```

ログインの間だけ、中継が自分のパソコンのポート 8765 で結果を受け取ります。ほかのソフトが 8765 を使っているときは、環境変数 `CALENDAR_MCP_CALLBACK_PORT` に別の番号を入れ、許可証の URI も同じ番号にします。

### いちばん簡単な作り方（個人向けの簡易設定）

1. ブラウザで次の URL を開き、Google アカウントでログインします。
   `https://console.cloud.google.com/auth/overview/personal?apis=ws,wsmcp,tasksmcp&clientType=web&isAgent=true`
2. 上のプロジェクト選択で、自分のプロジェクトを選びます。
3. 「承認済みのリダイレクト URI」に、上の URI を足します。
4. 「Use this client for an AI-powered agent」を選び、「API User Data Policy」に同意します。
5. 作成すると Client ID と Client Secret が出ます。Client Secret はこの画面でしか見られないことがあります。パスワードマネージャーに保存してください。1Password を使う人は、次の「3.」で参照を使えます。

### 手動で作る場合（簡易設定が使えないとき）

1. API を有効にします。`<プロジェクトID>` は自分のものに置き換えます。
   ```bash
   gcloud services enable calendarmcp.googleapis.com calendar-json.googleapis.com --project=<プロジェクトID>
   ```
2. Google Cloud コンソールの「Google Auth Platform」で、OAuth 同意画面を作ります。ユーザーの種類は「外部」にします。公開はせず、「テストユーザー」に自分の Google アカウントを足します。
3. 「データアクセス」で、次のスコープ（許可する操作の範囲）を足します。予定を書くには `calendar.events` が必須です。
   - `https://www.googleapis.com/auth/calendar.events`
   - `https://www.googleapis.com/auth/calendar.calendarlist.readonly`
   - `https://www.googleapis.com/auth/calendar.events.freebusy`
   - `https://www.googleapis.com/auth/calendar.events.readonly`
4. 「クライアント」で、種類を「ウェブ アプリケーション」にして作ります。リダイレクト URI に上の値を足し、「Use this client for an AI-powered agent」を選びます。
5. 出てきた Client ID と Client Secret を保存します。

## 2. プラグインを入れる

使う道具ごとに、次を実行します（README の「プラグインとして入れる」と同じです）。入れ方がちがうだけで、同梱される `calendar` は同じです。

| 道具 | 入れ方 |
| --- | --- |
| Claude Code | Claude Code の中で `/plugin marketplace add GScale-jp/ai-tebanare-kit` → `/plugin install ai-tebanare-kit@gscale-kits` |
| Codex | `codex plugin marketplace add GScale-jp/ai-tebanare-kit` → `codex plugin add ai-tebanare-kit@gscale-kits` |
| Antigravity | `agy plugin install https://github.com/GScale-jp/ai-tebanare-kit` |

入れたあと、道具を起動し直します。calendar は、ログインするまでは `calendar_login` というツールだけが見える状態です（ほかのツールは、ログイン後に出ます）。

## 3. 値を渡してログインする

Client ID と Client Secret を渡す方法は、道具によって違います。ログインは、どの道具でも次の2通りのどちらかです。

- **AI に頼む**: 「calendar の calendar_login を呼んで」と頼みます。ログイン用の URL が出る（ブラウザが自動で開くこともあります）ので、Google にログインして許可します。終わると、calendar の本来のツールが使えるようになります。出ないときは、道具を起動し直します。
- **ターミナルで実行する**: 次のコマンドです。表示された URL をブラウザで開いて、許可します。`<キット>` は、このキットのフォルダです（プラグインだけを入れた人は、`calendar_login` の返事に、実行するコマンドが書いてあります）。

  ```bash
  node <キット>/bin/calendar-mcp-proxy.mjs login
  ```

### Claude Code

プラグインを有効にするとき（`/plugin` の画面、または `/plugin configure ai-tebanare-kit@gscale-kits`）、Client ID と Client Secret を聞かれます。Client Secret は画面に出ず、パソコンの安全な保管先（Mac はキーチェーン）に入ります。入れたあと Claude Code を起動し直し、AI に「calendar_login を呼んで」と頼みます。

### Codex と Antigravity

この2つには、値を聞く画面がありません。次のどちらかで渡します。

1. **ファイルに保存する（おすすめ）**: 一度だけ、ターミナルで次を実行します。Client ID を入力し、Client Secret は画面に出ない入力で入れます。本人だけが読める権限（600）のファイル `~/.config/ai-tebanare-kit/calendar-mcp-client.json` に保存されます。

   ```bash
   node <キット>/bin/calendar-mcp-proxy.mjs setup
   ```

2. **環境変数で渡す**: 道具を起動するシェルで、`CALENDAR_MCP_CLIENT_ID` と `CALENDAR_MCP_CLIENT_SECRET` を設定してから起動します。1Password を使う人は、値をファイルに残さずに渡せます。

   ```bash
   CALENDAR_MCP_CLIENT_ID="$(op read 'op://Private/GoogleCalendarMcp/client_id')" \
   CALENDAR_MCP_CLIENT_SECRET="$(op read 'op://Private/GoogleCalendarMcp/client_secret')" \
   codex
   ```

   参照の使い方は [himitsu-1password](../skills/himitsu-1password/SKILL.md) と同じです。Antigravity は `codex` のところを `agy` にします。

どちらの方法でも、そのあと上の「AI に頼む」か「ターミナルで実行する」でログインします。ログイン情報（更新用の鍵）は `~/.config/ai-tebanare-kit/calendar-mcp-token.json` に保存され、3つの道具で共通です。1つの道具でログインすれば、ほかの道具では値を渡すだけで使えます。

「このアプリは Google で確認されていません」と出たら、自分で作ったアプリなので、「詳細」から続行できます。許可の画面では、カレンダーの予定を見る・作る・変える許可が求められます。

状態は `node <キット>/bin/calendar-mcp-proxy.mjs status`、`bash install/install.sh --check` の「Google カレンダー MCP」の行で見られます（○ は登録済みでログイン情報あり、△ は登録済みでログイン情報なし。実際につながるかは次の「4.」で確かめます）。ログアウトは `node <キット>/bin/calendar-mcp-proxy.mjs logout` です。

## 4. つながったか確かめる

使う道具で、次のように頼みます。読むだけで、何も書きません。

> Google カレンダーの calendar という MCP の list_calendars を呼んで、自分のカレンダーの名前だけを一覧にして

自分のカレンダーの名前が並べばつながっています。続けて秘書AIを試すときは、練習用のカレンダーを1つ作り、そのカレンダーだけを登録先に選んでください。

つながらないときは、次の表を見てください。

## つまずいたとき

| 症状 | 原因と直し方 |
| --- | --- |
| `redirect_uri_mismatch`（リダイレクト URI が一致しない） | 許可証に登録した URI と、中継が使う URI が1文字でも違います。`http://localhost:8765/callback` をそのまま登録し直します（`127.0.0.1` ではなく `localhost` です。末尾の `/callback` も要ります） |
| calendar_login 以外のツールが出ない | ログインが済んでいません。「3.」でログインします。ログインしたのに出ないときは、道具を起動し直します |
| 「Client ID と Client Secret が見つかりません」 | 「3.」の値の渡し方がまだです。Claude Code は `/plugin configure`、Codex と Antigravity は `setup` か環境変数です |
| 1時間ごとに再ログインを求められる | 更新用の鍵（refresh token）が出ていません。許可証が「ウェブ アプリケーション」か確かめます |
| 約1週間で再ログインを求められる | 同意画面を「テスト」のままにしているためで、Google の仕様です。もう一度ログインすれば使えます |
| 「アクセスをブロック」「このアプリは確認されていません」で進めない | 手動で作った場合は、同意画面の「テストユーザー」に、ログインする自分のアカウントが入っているかを見ます |
| 会社の Google Workspace のアカウントで、権限や組織ポリシーのエラーが出る | 管理者が、外部アプリの許可やプロジェクトの作成を止めています。個人の Gmail アカウントでやり直します（[会社のアカウントで使うとき](google-cloud-credit.md#会社の-google-workspace-のアカウントで使うとき)） |
| 「AI-powered agent」に関するエラーで拒否される | 許可証で「Use this client for an AI-powered agent」を選んでいません。許可証の設定でこれを選んで保存します |
| 「ポート 8765 を使えません」 | ほかのソフトが 8765 を使っています。`CALENDAR_MCP_CALLBACK_PORT` に別の番号を入れ、許可証の URI も同じ番号にします |
| ブラウザが開かない（WSL2 など） | 表示された URL を自分のブラウザで開きます。ログイン後に開けないページへ移ったら、アドレス欄の URL 全体をターミナルに貼って Enter を押します |
| 「認証に失敗しました（HTTP 401）」 | ログインの期限切れです。calendar_login で、もう一度ログインします |

Client Secret を作り直したときは、`setup`（または環境変数・`/plugin configure`）を入れ直し、`logout` のあと、もう一度ログインします。

## 旧方式（プラグインを使わない場合）

プラグインを入れられない事情があるときだけ、`scripts/calendar-mcp-setup.sh` で、各道具の設定ファイルへ直接登録できます（Google が配る公式の接続方法そのままです）。この方式は、道具ごとに許可証のリダイレクト URI が違い（Antigravity `https://antigravity.google/oauth-callback`、Claude Code `http://localhost:8765/callback`、Codex `http://127.0.0.1:8766/callback`）、Codex と Antigravity は Client Secret が設定ファイルに平文で入ります。プラグインと同時には使わないでください（どちらも `calendar` という名前で、取り合いになります）。

```bash
bash scripts/calendar-mcp-setup.sh --dry-run   # 何も変えずに、やることだけを表示
bash scripts/calendar-mcp-setup.sh
```

## このキットで使う範囲

- 使うのはカレンダーだけです。Gmail と Google ドライブにも同じ形の公式 MCP がありますが、このキットでは扱いません。使いたい人は、同じ手順で許可証にスコープと API を足します。
- 秘書AI が使う書き込みは `create_event`（予定の作成）と、自分が作った予定の `update_event`（直し）だけです。`delete_event`（削除）は使いません。ゲストは足さないので、招待メールは出ません。
- 出典: [Google Workspace の MCP サーバーの設定](https://developers.google.com/workspace/guides/configure-mcp-servers)・[MCP サーバーのツール一覧](https://developers.google.com/workspace/guides/mcp-server-tools)
