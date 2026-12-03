# 実機で要確認のこと

## 2026-12-02 にこのMacで確定したこと

| 対象 | 結果 |
| --- | --- |
| Codexのモデル名 | Codex CLI 0.169.0。`gpt-6-luna`（Luna）と `gpt-6.2-astra`（Astra）は `codex exec -m` で通った。ほかに `gpt-6.2-sol`・`gpt-6-astra`・`gpt-6.1-terra` などが一覧にある |
| `-c approval_policy="never"` | 効く。起動時の表示が `approval: never`、`workspace-write` と組み合わせて実行できた。不正な値は `unknown variant` で止まる。`codex exec` に `-a` は無い |
| Claude Codeの `claude -p`（2.1.333） | `--no-session-persistence --permission-mode dontAsk --allowedTools=...` で動いた。`dontAsk` は許可リスト外を聞かずに断るので、キット外の手順書は `--add-dir`、実行するスクリプトは `Bash(...)` で許可が要る（`run-fresh.sh` に反映）。`plan` は読み取りのみ |
| launchd | `schedule.sh add kioku-seiri ... --dry-run` のplistが `plutil -lint` を通る（`scripts/check.sh` で毎回確認）。実登録はしていない |
| `--sample` での5本 | 5本ともCodexで最後まで通った。結果は [sample-runs.md](sample-runs.md) |
| 1Password CLI | `op` 2.39.0 は導入済み、このMacは未サインイン。`op-dryrun.sh` は未サインインでも「どう渡すか」を表示する |

## まだ要確認のこと

| 対象 | 要確認の内容 |
| --- | --- |
| MFの接続 | 元の接続エラーの原因と接続先。betaのOAuthで手動の参照と定期実行が続くか。APIキーのヘッダー表記、ユーザーに付与された権限、1Passwordから環境変数で渡した場合の接続（この方式ではキーがCodexの子プロセスにも継承される） |
| MFの全件取得 | 明細一覧の実ツール名、未仕訳の絞り方、ID・次ページの形式と最後のページの判定。実の練習データでの件数と別会話からの再開（`--sample` の疑似一覧では確認済み） |
| CLIとモデル | 講師の環境でのモデル名の利用可否（このMacでは確認済み）。Claude CodeでのMF MCP設定、対話画面での `/context`・`/compact`・`/clear` |
| 返信 | Messenger の手順の `KIT_KEEP_LOGIN=1`（ログイン状態を残す）での2回目の起動。LINEのComputer Useが当日の会話で使えるか、アプリの許可画面。Messengerの利用条件、専用Chromiumでのログインと画面の構造 |
| GAS | 使用アカウントでのGeminiモデル名・利用条件・料金・データの扱い。Gmail、承認シート、Calendar、時間主導トリガーの一連の動作とGoogle側の上限。登録の承認境界（未承認は登録しない・再実行で二重登録しない）の自動テストは未作成 |
| 1Password（12/3 勉強会の後に追加） | 画面の言葉（アカウントパスワード・QR の出る場所）、WSL2 の Linux 版 `op` での `op account add` と `op signin` の流れ、サービスアカウントのトークンを launchd の定期実行に渡す方法（キーチェーンなど） |
| 秘書AIの定期実行（12/3 勉強会の後に追加） | アプリでつないだ Gmail のコネクタが、`codex exec`・`claude -p`（`dontAsk` の許可リスト）・`agy -p` から使えるか。使えない場合の CLI 側の Gmail 接続 |
| インストールと定期実行 | Macでの不足ツールのインストール、既存リンクとの共存、旧 `~/.codex/skills` の読み込み。launchdの実登録、CLIでのモデル実行と通知、起動環境からの1Password認証、Macを使わないクラウド実行の提供状況 |
