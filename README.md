# AI 手離れキット

> **注意**
> - このキットのサンプルデータ（`samples/` と各スキルの例）は**すべて架空**です。実在の人・会社・口座・予約とは関係ありません。
> - AIは点検と下書きまでです。**メールやLINEの送信、カレンダーへの登録、仕訳の登録、支払、削除は、人が内容を確かめて行います。**
> - 秘密値（APIキー・パスワード）は、このリポジトリにも会話にも書きません。
> - ライセンス: [MIT](LICENSE)

2026年12月3日の沖縄の経営者向け勉強会で使うキットです。Mac を基本とし、Windows は WSL2（Ubuntu）で使えます。AIが繰り返し作業を進め、人は予定や仕訳の登録、返信の送信などを判断します。AIの実行役は、Codex・Claude Code・Antigravity のどれでも使えます（同じスキルを読みます。主にCodexで試しています）。

## スキルを呼ぶ（名前は覚えなくて大丈夫）

スキルは、AIが毎回読み直す手順書です。いちばん簡単なのは、ふつうの言葉で「〇〇のスキルで」と頼むことです。

> 秘書AIのスキルで、このメールから予定案を作って

名前で呼ぶときは、道具ごとに打ち方が違います。入力欄で `$` や `/` を打つと候補が出ます。

| 勉強会での呼び名 | スキル名 | Codex | Claude Code | Antigravity |
| --- | --- | --- | --- | --- |
| ① 秘書AI（予定） | hisho-calendar | `$hisho-calendar` | `/hisho-calendar` | `/ai-tebanare-kit:hisho-calendar` |
| ① 秘書AI（返信） | henshin-shitagaki | `$henshin-shitagaki` | `/henshin-shitagaki` | `/ai-tebanare-kit:henshin-shitagaki` |
| ② 会計 | mf-shiwake | `$mf-shiwake` | `/mf-shiwake` | `/ai-tebanare-kit:mf-shiwake` |
| ③ セキュリティ | himitsu-1password | `$himitsu-1password` | `/himitsu-1password` | `/ai-tebanare-kit:himitsu-1password` |
| ④ 記憶 | kioku-seiri | `$kioku-seiri` | `/kioku-seiri` | `/ai-tebanare-kit:kioku-seiri` |

Claude Code の短い形（`/hisho-calendar`）は、`bash install/install.sh` でスキルのリンクを付けたときに使えます。`--plugins` でプラグインだけを入れた人は、`/ai-tebanare-kit:hisho-calendar` の形で呼びます。候補に出てこないときは、①`bash install/install.sh --check` の「プラグイン」と「スキル」の行を見る（プラグインが登録済みなら、スキルの行が 0 件でも動きます）、②道具をいったん終了して起動し直す、の順に確かめます。

## プラグインとして入れる

配布したキットを展開し、そのディレクトリで次の1行を実行します。見つかった AI の道具（Claude Code・Codex・Antigravity）のそれぞれに、このキットのプラグイン（スキルと、任意の Google カレンダー MCP「calendar」）を登録します。すでに登録済みの道具は飛ばすので、何度実行しても同じです。道具そのものも足りないときは、次の「事前準備」の `bash install/install.sh` を使います（プラグインの登録も含みます）。

```bash
bash install/install.sh --plugins
```

入れたあとは、道具を起動し直してください。登録できたかは `bash install/install.sh --check` の「プラグイン」の行で見られます（Windows は WSL2 の Ubuntu の中で同じように実行します）。

手で入れる場合は、道具ごとに次を実行します（インストーラーが中でやっているのと同じ公式のコマンドです）。

- Claude Code（ターミナルで）: `claude plugin marketplace add GScale-jp/ai-tebanare-kit` → `claude plugin install ai-tebanare-kit@gscale-kits`
- Codex（ターミナルで）: `codex plugin marketplace add GScale-jp/ai-tebanare-kit` → `codex plugin add ai-tebanare-kit@gscale-kits`
- Antigravity（ターミナルで）: `agy plugin install https://github.com/GScale-jp/ai-tebanare-kit`

Google カレンダーの接続（任意）は、次の1行で、値の保存からログインまで進みます。手順は [docs/google-calendar-mcp.md](docs/google-calendar-mcp.md) にあります。Node.js 18 以上が要ります。

```bash
bash install/install.sh --calendar
```

外すときは、Claude Code は `claude plugin uninstall ai-tebanare-kit@gscale-kits`、Codex は `codex plugin remove ai-tebanare-kit@gscale-kits`、Antigravity は `agy plugin uninstall ai-tebanare-kit` です。

## 事前準備

配布したキットを展開し、そのディレクトリで次の1行を実行します。

```bash
bash install/install.sh
```

不足している道具を確認のうえで入れ、見つかった AI の道具にはプラグインも登録します。点検だけなら `bash install/install.sh --check`、確認を省くなら `--yes` を付けます。CLIはターミナルで使う道具です。Codex CLIはインストール後に人がサインインします。Claude Code と Antigravity（`agy`）は使う人だけ別途用意してサインインします（点検では「任意」と表示されます）。

スキルは、AIが毎回読み直せる手順書です。インストーラーは元ファイルを指すリンクを `~/.agents/skills` と `~/.claude/skills` に作ります。同名の既存ファイル・ディレクトリは残します。キットは使い続ける場所に置き、移動後に古いリンクが残った場合はリンク先を確認してから付け直してください。`~/.codex/skills` は公式ページに記載がなく、要確認です。既にこのディレクトリがある旧環境で必要な場合だけ `--also-codex-legacy` を付けます。既定では二重に見つからないようにします。[Codexのスキル配置](https://learn.chatgpt.com/docs/build-skills)

### 任意: Google カレンダーの MCP をつなぐ（当日は講師がデモ）

秘書AI（[hisho-calendar](skills/hisho-calendar/SKILL.md)）が Google カレンダーに予定を書くために、Google の公式リモート MCP サーバー（カレンダー）をつなぎます。MCP は、AI が外のサービスを使うための共通の接続口です。つながっていなくても、予定案の表と .ics ファイルまでは MCP なしで動きます。当日は講師がつないだ状態をデモするので、自分でつなぐのは任意です（家で試したい人向けの手順です）。

手順は [docs/google-calendar-mcp.md](docs/google-calendar-mcp.md) にあります。流れは、①Google Cloud で OAuth クライアントを作る（Client ID と Client Secret が出ます）、②`bash install/install.sh --calendar` を実行する（プラグインの登録、Client ID と Client Secret の保存、ブラウザでの Google ログインまでを1本で進めます。Client Secret は画面に出ません）、③つながったか確かめる、の3つです。`bash install/install.sh --check` の「プラグイン」の行に、カレンダー接続の状態（未設定（任意）・値あり・ログイン済み）が出ます。個人の Google アカウントでやってください。

## Google Cloud クレジット（当日配布）

勉強会の当日に配るクレジット（1人 $5）で、自分の Google Cloud プロジェクトから Vertex AI の Gemini を呼べます。受け取りリンクは会場で配るため、このリポジトリには載せていません。

会場で配るリンクから受け取ると、$5 のクレジットが入った請求先が自分の Google アカウントにできます。カード登録の要否と、上限を超えたときの扱いは、当日18:00の受け取り画面で講師と確かめます。プロジェクト・請求先・Vertex AI などの言葉の意味は[はじめに知っておくこと](docs/google-cloud-credit.md#はじめに知っておくこと)で説明しています。

ふだん使っている Gmail・Google ドライブ・Gemini アプリと Google Cloud は、同じ Google アカウントでログインしますが別のサービスで、支払いも別です。今回の $5 のクレジットは Google Cloud の請求先にだけ入り、Gemini アプリの有料プランや Google Workspace の支払いには使えません。詳しくは [Google と Google Cloud の違い](docs/google-cloud-credit.md#google-と-google-cloud-の違い) を見てください。

会社の Google Workspace のアカウントで、管理者の設定によって権限のエラーが出たときは、個人の Gmail アカウントでやり直してください（詳しくは [会社の Google Workspace のアカウントで使うとき](docs/google-cloud-credit.md#会社の-google-workspace-のアカウントで使うとき)）。

リンクを開いてクレジットを受け取ったら、キットのフォルダで AI（Codex・Claude Code・Antigravity）にこう頼みます。

> Google Cloud のクレジットの準備をして

終わったら、こう頼みます。

> クレジットの片付けをして

スキルは [kurejitto-junbi](skills/kurejitto-junbi/SKILL.md) です。手で実行する方法と、詰まったときの表は [docs/google-cloud-credit.md](docs/google-cloud-credit.md) にあります。

## 4部で試すこと

| 部 | スキル | その場で作るもの |
| --- | --- | --- |
| ① 秘書AI | [hisho-calendar](skills/hisho-calendar/SKILL.md)・[henshin-shitagaki](skills/henshin-shitagaki/SKILL.md) | 予約や日程打診から予定案、LINE・Messengerから返信案 |
| ② 会計自動化 | [mf-shiwake](skills/mf-shiwake/SKILL.md) | マネーフォワード クラウド会計の未仕訳明細の全件点検、仕訳案、要確認一覧 |
| ③ セキュリティ | [himitsu-1password](skills/himitsu-1password/SKILL.md) | 1Passwordの参照を使い、秘密値を画面に出さずに渡す設定 |
| ④ 記憶の管理 | [kioku-seiri](skills/kioku-seiri/SKILL.md) | 案件の記憶と手順の修正案 |

受講者は架空データから始めます。各スキルの `references/lesson.md` に先生向けの進め方があります。

## 自作のMFスキルで詰まったら

| 症状 | 直し方 |
| --- | --- |
| 定期実行で「接続を再開できませんでした」 | 毎回新しい会話を起動する。MFの接続先がalphaか、OAuthの有効期限や権限を見直す。betaで参照を試し、APIキー方式も必要に応じて確認する。今回の原因は要確認。 |
| 一度に3〜6件で止まる | 次ページを読み切り、明細IDで重複を除く。処理済み件数と残りを照合し、バッチごとに結果と再開位置を保存する。 |
| 同じチャットを使い続けて文脈が長くなる | 手順はスキルに置く。1ジョブ（自動で動かす作業）につき1回の新規会話を開き、引き継ぐのは `work/` の状態だけにする。 |
| Lunaで判断や手順が安定しない（MF以外のスキルや画面操作でも同じ） | Astraに替える。Codexの指定名は `gpt-6-luna`（Luna）と `gpt-6.2-astra`（Astra。1つ前の世代は `gpt-6-astra`）。`--model gpt-6.2-astra` を付ける。同じ架空データ（`--sample`）で処理件数と判断根拠を比べる。 |
| 停止時に承認画面で待つ | 読み取りに絞った権限を使う。対話で追加承認が必要な操作を点検し、定期実行は追加の許可なしで案を作れる範囲にする。登録は人が承認した後の別実行にする。 |

詳しくは [MFの認証](skills/mf-shiwake/references/mf-mcp.md)、[Codexの設定](skills/mf-shiwake/references/codex.md)、[会話の切り替え](harness/context-check.md) を参照してください。

## アプリと CLI の使い分け

試しながら対話するときはアプリ（Codex・Claude Code のアプリ画面）、毎日決まった仕事を回すときは CLI（ターミナルで打つ命令）を使います。

- アプリは、窓を閉じても会話が裏で動き続けることがあります。アプリが次に開けなくなったら、アプリのメニューから終了します。それでも残るときは、Mac は「強制終了」（`⌘ + ⌥ + Esc`）、Windows はタスク マネージャーで終了します。
- CLI の `run-fresh.sh` は、1回ごとに新しい会話を始めて、終わったら閉じます。裏に残りません。定期実行もこの形で動きます。

## AIに渡す権限の2つのつまみ

権限には、別々の2つのつまみがあります。勉強会で混ざりやすかったので分けて書きます。

| つまみ | 意味 | 選べるもの（Codex の例） |
| --- | --- | --- |
| ① 書き込める範囲 | AIがどこにファイルを書いたり、PCを操作したりできるか | 書かない（`read-only`）／作業フォルダにだけ書く（`workspace-write`、キットの既定）／PC全体（アプリの「フルアクセス」） |
| ② 聞くかどうか | AIが操作の前に、毎回人に「やっていい？」と聞くか | 毎回聞く／聞かない（定期実行は聞く人がいないので、聞かない設定で動かします） |

気をつけること:

- ①はおもに**書き込み**を絞るものです。作業フォルダの外のファイルを**読む**ことまでは止まりません。フォルダを離しても守りにはならないので、パスワードや API キーは PC のファイルに置かず 1Password の中に置きます。1Password 自体を開くための Emergency Kit だけは、1Password の外（印刷した紙など）に置きます（[1Password の準備](docs/1password-setup.md)）。
- アプリの「フルアクセス」は、道具によっては①を PC 全体に広げるのと同時に、②も「聞かない」に切り替えます。選ぶ前に画面の説明を読み、PC全体を任せてよいと自分で決めたときだけにします。
- Google カレンダーなどの外のサービス（MCP）は、①とは別の仕組みです。キットのカレンダー接続は、人が承認した予定を登録するために書き込みの許可を求めます。そのため、無人の定期実行では書き込まない決まりにし、登録は人がアプリで承認したときだけにしています（[hisho-calendar](skills/hisho-calendar/SKILL.md)）。会計など読むだけで足りるサービスは、つなぐときに読み取りに絞ります。
- 送信・登録・支払・削除をしない決まり（`AGENTS.md`）は、AIへの約束です。鍵のように物理的に止めるものではないので、①と外のサービスの権限で守りを重ねます。無人実行で使う専用の鍵（サービスアカウント）は [秘密の渡し方](skills/himitsu-1password/references/op.md#サービスアカウントとは) を見てください。

## 手動で起動する

実アカウントなしで試すなら、各スキルに `--sample` を付けます（架空の「やんばる珈琲合同会社」のデータ。[samples/README.md](samples/README.md)）。

```bash
bash harness/run-fresh.sh mf-shiwake --sample
```

実データでの起動は次のとおりです。

```bash
bash harness/run-fresh.sh mf-shiwake
bash harness/run-fresh.sh kioku-seiri --engine claude --workdir "templates/workspace/projects/案件名"
```

`--workdir` には実在する案件の場所を指定します。案件を分けるには [作業場所の雛形](templates/workspace/README.md) を使います。`--model` で利用可能なモデル名を指定できます。Codexの `--sandbox` はAIのローカル操作範囲を指定します。既定は `workspace-write`、点検だけなら `read-only` です。Claude Codeでは権限モードの `dontAsk` と `plan` に対応させています。MCPなど外部サービスの権限は接続側で読み取りに絞ります。

Antigravity は `--engine agy` で起動します（詳しくは下の「Antigravity で使う」）。権限は `--sandbox workspace-write` が `accept-edits`、`read-only` が `plan` に対応します（`plan` は書き込みが止まるため、作業ファイルを書くスキルでは最終メッセージが空になり失敗扱いになることがあります。点検だけの用途で、書き込みなしで答えるスキルに使ってください）。

起動用スクリプトが `logs/` に日時と成否を、`work/` に最終メッセージを残します。事前に作業場所とデータの保存先を確認します。CLIが成功しても、明細を取り切ったかは最終メッセージと状態ファイルを確認します。登録が必要な場合は、対象・内容を人が承認してから別の実行を始めます。

## Antigravity で使う

Google の Antigravity CLI（`agy`）でも、同じスキルが動きます。キットをプラグインとして入れます。

```bash
agy plugin install https://github.com/GScale-jp/ai-tebanare-kit
```

Antigravity の中では、スキルを `/ai-tebanare-kit:<スキル名>` で呼びます。たとえば `/ai-tebanare-kit:mf-shiwake` です（`/mf-shiwake` のような短い名前では動きません）。決まり（送信・登録・支払をしない）は `rules/AGENTS.md` として一緒に読み込まれます。

キットの起動用スクリプトから使うときは、`--engine agy` を付けます。中では `agy -p --mode accept-edits` を新しい会話で毎回起動します。

```bash
bash harness/run-fresh.sh mf-shiwake --engine agy --sample
bash harness/schedule.sh add kioku-seiri 09:00 --engine agy --weekday 1
```

## Windows の人（WSL2 の Ubuntu で使います）

Windows では Ubuntu（WSL2）の中でキットを動かします。スクリプトは Mac と同じものです。WSL2 の Ubuntu が既に動いている人は、次の 1. を飛ばして 2. から始めてください。

1. PowerShell（Windows に入っている 5.1 でも、PowerShell 7 の `pwsh` でもかまいません）を管理者として開き、キットの `install\windows-setup.ps1` を実行します（`-Check` を付けると表だけ出ます）。入ったら再起動して Ubuntu を一度開き、ユーザー名とパスワードを決めます。キットの入手前なら、GitHub の画面で `windows-setup.ps1` を開き、中身を貼って実行しても同じです。
2. Ubuntu を開き、`git clone https://github.com/GScale-jp/ai-tebanare-kit.git ~/ai-tebanare-kit` で取得して `cd ~/ai-tebanare-kit` します。作業は `~/` の下で行い、`/mnt/c` の下には置きません。
3. `bash install/install.sh --check` で表を見て、足りなければ `bash install/install.sh` で入れます。

Codex CLI のサインイン（`codex` を起動して案内に従う）も、Ubuntu の中で行います。定期実行は `harness/schedule.sh` が Windows のタスク スケジューラーに登録します（使い方は下の「定期実行する」と同じです。PC がスリープ中は動きません）。LINE の Mac アプリを AI に読ませる手順は Mac 専用です。Windows の人は会話を自分でコピーして貼り、返信の下書きだけ使います。

## 定期実行する（Mac は launchd、Windows は WSL からタスク スケジューラー）

`launchd` はmacOSの定期実行機能です。Windows（WSL2）では同じコマンドで、Windows のタスク スケジューラー（タスク名 `tebanare-kit-<スキル>`）に登録します。まず設定をプレビューし、時刻と対象が合っていることを人が確認してから登録します。

MFは [対象と再開位置の決め方](skills/mf-shiwake/references/batches.md) を参照して対象を書き、先に手動起動で明細の参照を試します。通常の定期実行はCLIに設定済みの認証を使います。1Passwordからの環境変数の受け渡しは端末で先に試し、定期実行での受け渡しは要確認です。

```bash
bash harness/schedule.sh add mf-shiwake 08:30 --dry-run
bash harness/schedule.sh add mf-shiwake 08:30
bash harness/schedule.sh add kioku-seiri 09:00 --weekday 1
bash harness/schedule.sh add hisho-calendar 08:00 --dry-run
bash harness/schedule.sh list
bash harness/schedule.sh remove mf-shiwake
```

時刻はMacまたはWindowsの現地時刻です。`--weekday 1` は月曜のみです。指定しなければ毎日動きます。秘書AIの毎朝の流れ（朝に案を作り、自分が行を選んで登録する）は [hisho-calendar の「毎朝の流れ」](skills/hisho-calendar/SKILL.md#毎朝の流れ) にあります。Macがスリープ中や閉じている間は指定時刻どおりに動きません。起床後にまとめて実行されることがあります。止めたくないときは、下の「スリープで止めないには」を設定します。Gmailから予定案を作る仕事は [GAS版](skills/hisho-calendar/gas/README.md) を使うとMacを閉じたまま進められます。ほかの仕事をクラウドで実行できるかは要確認です。[Appleの定期実行ガイド](https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPSystemStartup/Chapters/ScheduledJobs.html)

### スリープで止めないには

定期実行はPCが起きている間しか、時刻どおりに動きません。家に置いた PC で毎朝動かすなら、次のどれかを設定します。

- Mac
  - 電源につないでいる間は眠らせない: ノートは「システム設定」→「バッテリー」→「オプション」、デスクトップは「システム設定」→「エネルギー」を開き、「電源アダプタ接続時、ディスプレイがオフのときに自動でスリープさせない」（デスクトップは「ディスプレイがオフのときに自動でスリープさせない」）をオンにします。画面の言葉は macOS の版で少し違います。
  - 予約の少し前に起こす: 先に `pmset -g sched` で、すでに起動や停止の予約がないか見ます。予約が出たら、この設定はしません（1台に1組しか持てず、上書きされます）。なければ `sudo pmset repeat wakeorpoweron MTWRFSU 07:55:00` を実行します（毎日 7:55 に起きます。時刻は自分の予約の5分前に変えます。`sudo` のパスワードは本人が打ちます）。外すときの `sudo pmset repeat cancel` は、繰り返しの予約を全部消します。
  - その場だけ起こしておく: 電源につないだ状態で `caffeinate -s` を実行している間は眠りません（`Ctrl + C` で終わります。バッテリーだけのときは効きません）。
  - ノートの蓋を閉じると、外部ディスプレイにつないでいない限り眠ります。上の設定をしても、蓋を閉じたノートは起きないことがあります。持ち歩くときは、熱がこもらないよう、電源の設定を戻します。
- Windows: 「設定」→「システム」→「電源とバッテリー」で、電源接続時のスリープを「なし」にします。タスク スケジューラーでタスクを開き、「条件」タブの「タスクを実行するためにスリープを解除する」をオンにすると、眠っていても起こして動かします。

## 配布前の点検

`bash scripts/check.sh` でスキル、教材、シェルスクリプト、設定のプレビューを点検します。[実機で要確認のこと](docs/open-items.md)
