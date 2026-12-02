# Google カレンダーの MCP をつなぐ（必須）

秘書AI（`hisho-calendar`）が Google カレンダーに予定を書けるように、Google の公式リモート MCP サーバー（カレンダー）を、使う AI の道具につなぐ手順です。MCP は、AI が外のサービスを使うための共通の接続口です。リモートは、自分のパソコンではなく Google のサーバーで動くという意味です。

つなぐ前の秘書AI は、予定案の表と .ics ファイルまでしか作れません。つないだ後も、書き込むのは人が会話の中で「この行を登録して」と承認した予定だけです。

- 対象は個人の Google アカウントです。会社の Google Workspace のアカウントは、管理者の設定で止められていることがあります（[つまずいたとき](#つまずいたとき)）。
- Windows の人は WSL2 の Ubuntu の中で、すべて同じ手順で進めます。
- 画面の文言は Google が変えることがあります。違っていたら、近い名前のボタンを選んでください。

## 全体の流れ

1. Google Cloud で、Google カレンダーの MCP を使う許可証（OAuth クライアント）を作る。Client ID と Client Secret が出ます。
2. `scripts/calendar-mcp-setup.sh` で、使う道具（Codex・Claude Code・Antigravity）に登録する。
3. ブラウザで Google にログインする。
4. つながったか確かめる。

Client Secret は、パスワードと同じ秘密の値です。AI のチャット、メール、スクリーンショット、Git には載せないでください。

## 1. Google Cloud で許可証を作る

### 使うプロジェクト

[Google Cloud クレジット](google-cloud-credit.md) の準備で作ったプロジェクトを使います。プロジェクト ID は `work/gcp-project.txt` の `project=` の行にあります。まだ作っていない人は、先に「Google Cloud のクレジットの準備をして」と AI に頼むか、自分のプロジェクトを1つ作ってください。カレンダーの MCP は利用料がかかりません。

### 登録するリダイレクト URI

リダイレクト URI は、ログインが終わったあと、Google が結果を送り返す先の住所です。許可証には、使う道具の分だけ次を登録します。1文字でも違うとログインが止まります。

| 道具 | リダイレクト URI | 確かめた根拠 |
| --- | --- | --- |
| Antigravity | `https://antigravity.google/oauth-callback` | Google の公式ページに載っている値 |
| Claude Code | `http://localhost:8765/callback` | `claude mcp add --callback-port 8765` で、Claude Code が `http://localhost:<ポート>/callback` を使う |
| Codex | `http://127.0.0.1:8766/callback` | 設定の `callback_url` に書いた値が、ログイン用の URL の `redirect_uri` にそのまま入ることを `codex mcp login --no-browser` で確認 |

Claude Code と Codex の2行は、Google の公式ページには載っていません。それぞれの道具の動きを手元で確かめた値です。ポート 8765 と 8766 は、このキットのスクリプトが使う固定の番号です。ほかのソフトが使っていたら、スクリプトの `CLAUDE_PORT`・`CODEX_PORT` と、登録する URI を同じ番号に変えてください。

### いちばん簡単な作り方（個人向けの簡易設定）

1. ブラウザで次の URL を開き、Google アカウントでログインします。
   `https://console.cloud.google.com/auth/overview/personal?apis=ws,wsmcp,tasksmcp&clientType=web&isAgent=true`
2. 上のプロジェクト選択で、自分のプロジェクトを選びます。
3. 「承認済みのリダイレクト URI」に、使う道具の URI を足します（上の表）。
4. 「Use this client for an AI-powered agent」を選び、「API User Data Policy」に同意します。
5. 作成すると Client ID と Client Secret が出ます。Client Secret はこの画面でしか見られないことがあります。パスワードマネージャーに保存してください。1Password を使う人は、次の「登録する」で参照を使えます。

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
4. 「クライアント」で、種類を「ウェブ アプリケーション」にして作ります。リダイレクト URI に上の表の値を足し、「Use this client for an AI-powered agent」を選びます。
5. 出てきた Client ID と Client Secret を保存します。

## 2. 道具に登録する

キットのフォルダで、次を実行します。入っている道具すべてに登録します。`--tool codex` のように指定すると、その道具だけです。

```bash
bash scripts/calendar-mcp-setup.sh
```

Client ID の入力と、画面に出ない Client Secret の入力を聞かれます。聞かれずに済ませたい人は、環境変数 `CALENDAR_MCP_CLIENT_ID`・`CALENDAR_MCP_CLIENT_SECRET` か、1Password の参照で渡せます。

```bash
bash scripts/calendar-mcp-setup.sh --id-ref 'op://Private/GoogleCalendarMcp/client_id' --secret-ref 'op://Private/GoogleCalendarMcp/client_secret'
```

参照の使い方は [himitsu-1password](../skills/himitsu-1password/SKILL.md) と同じです。先に `--dry-run` を付けると、何も変えずに、やることだけを表示します。

道具ごとに、次のところへ書き込みます。手で登録したい人は、同じ内容を書いてください。

| 道具 | 登録先 | 内容 |
| --- | --- | --- |
| Codex | `~/.codex/config.toml` | `[mcp_servers.calendar]` に URL とスコープ、`[mcp_servers.calendar.oauth]` に Client ID・Client Secret・`callback_url = "http://127.0.0.1:8766/callback"` |
| Claude Code | 全プロジェクト共通の設定 | `MCP_CLIENT_SECRET=<Secret> claude mcp add --transport http --client-id <ID> --client-secret --callback-port 8765 -s user calendar https://calendarmcp.googleapis.com/mcp/v1` |
| Antigravity | `~/.gemini/config/mcp_config.json` | `mcpServers.calendar` に `serverUrl` と `oauth`（`clientId`・`clientSecret`） |

Codex と Antigravity は、Client Secret が設定ファイルに平文で入ります。スクリプトはファイルを本人だけが読める権限（600）で作ります。そのファイルを共有したり、Git に入れたりしないでください。Claude Code は、Client Secret をパソコンの安全な保管先（Mac はキーチェーン）に入れます。

登録できたかは、次で見られます。

```bash
bash install/install.sh --check
```

「Google カレンダー MCP」の行が、使う道具で ○ になれば登録済みです。ログインが済んでいるかは、この行では分かりません。次の3で確かめます。

## 3. ログインする

| 道具 | 操作 |
| --- | --- |
| Codex | `codex mcp login calendar` を実行し、ブラウザで Google にログインして許可する。ブラウザが開かない環境（WSL2 など）では `codex mcp login calendar --no-browser` を使い、表示された URL を自分のブラウザで開く。ログイン後に開けないページへ飛んだら、アドレス欄の URL 全体を端末に貼る |
| Claude Code | `claude` を起動し、`/mcp` から `calendar` を選んで Authenticate を選ぶ。ブラウザでログインして許可する |
| Antigravity | `agy` を起動し、`/mcp` から `calendar` を選んで Authenticate を選ぶ。ブラウザでログインして許可し、表示されたコードを端末に貼る |

「このアプリは Google で確認されていません」と出たら、自分で作ったアプリなので、「詳細」から続行できます。許可の画面では、カレンダーの予定を見る・作る・変える許可が求められます。

## 4. つながったか確かめる

使う道具で、次のように頼みます。読むだけで、何も書きません。

> Google カレンダーの calendar という MCP の list_calendars を呼んで、自分のカレンダーの名前だけを一覧にして

自分のカレンダーの名前が並べばつながっています。続けて秘書AIを試すときは、練習用のカレンダーを1つ作り、そのカレンダーだけを登録先に選んでください。

つながらないときは、次の表を見てください。

## つまずいたとき

| 症状 | 原因と直し方 |
| --- | --- |
| `redirect_uri_mismatch`（リダイレクト URI が一致しない） | 許可証に登録した URI と、道具が使う URI が1文字でも違います。上の表の値をそのまま登録し直します。Codex は `localhost` ではなく `127.0.0.1` です。末尾の `/callback` も要ります |
| 1時間ごとに再ログインを求められる | 更新用の鍵（refresh token）が出ていません。許可証が「ウェブ アプリケーション」か、ログイン時に `offline` のアクセスを求めているかを見ます。Codex は設定のスコープに `offline_access` を入れてあります。この値で `invalid_scope` と出たら、`~/.codex/config.toml` の `scopes` から `"offline_access"` を消してください |
| 約1週間で再ログインを求められる | 同意画面を「テスト」のままにしているためで、Google の仕様です。再ログインすれば使えます |
| 「アクセスをブロック」「このアプリは確認されていません」で進めない | 手動で作った場合は、同意画面の「テストユーザー」に、ログインする自分のアカウントが入っているかを見ます |
| 会社の Google Workspace のアカウントで、権限や組織ポリシーのエラーが出る | 管理者が、外部アプリの許可やプロジェクトの作成を止めています。個人の Gmail アカウントでやり直します（[会社のアカウントで使うとき](google-cloud-credit.md#会社の-google-workspace-のアカウントで使うとき)） |
| 「AI-powered agent」に関するエラーで拒否される | 許可証で「Use this client for an AI-powered agent」を選んでいません。許可証の設定でこれを選んで保存します |
| 登録時に「Client ID か Client Secret に使えない文字があります」 | コピーの前後に空白や引用符が入っています。入れ直します |
| Claude Code で「client secret couldn't be saved」と出る | 安全な保管先が使えません。`claude mcp remove -s user calendar` のあと、ログインしたふつうのターミナルでやり直します。WSL2 などで保管先が無い場合は、Codex か Antigravity を使います |
| ポートがすでに使われている | ほかのソフトが 8765 か 8766 を使っています。スクリプトの `CLAUDE_PORT`・`CODEX_PORT` と、許可証の URI を同じ別の番号に変えます |

Client Secret を作り直したときは、道具の登録を消してからやり直します（Codex は `codex mcp remove calendar`、Claude Code は `claude mcp remove -s user calendar`、Antigravity は `mcp_config.json` の `calendar` を消す）。

## このキットで使う範囲

- 使うのはカレンダーだけです。Gmail と Google ドライブにも同じ形の公式 MCP がありますが、このキットでは必須にしていません。使いたい人は、同じ手順で許可証にスコープと API を足します。
- 秘書AI が使う書き込みは `create_event`（予定の作成）と、自分が作った予定の `update_event`（直し）だけです。`delete_event`（削除）は使いません。ゲストは足さないので、招待メールは出ません。
- 出典: [Google Workspace の MCP サーバーの設定](https://developers.google.com/workspace/guides/configure-mcp-servers)・[MCP サーバーのツール一覧](https://developers.google.com/workspace/guides/mcp-server-tools)
