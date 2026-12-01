# CodexでMFを使う

## OAuthで接続する

MFの公式手順はCodex CLI 0.146以降が対象です。人が `~/.codex/config.toml` に `[mcp_servers.mfc_ca]` を用意し、`url` と `oauth_resource` に `https://beta.mcp.developers.biz.moneyforward.com/mcp/ca/v3` を設定します。`scopes` に設定する会計用14スコープは公式ページを参照してください。公式例には仕訳を書き込む権限も含まれます。案だけを作る定期実行では書き込み用を外し、読み取りを試します。[MFのCodex向け公式ガイド](https://developers.biz.moneyforward.com/docs/mcp-tutorials/using-mcp-with-codex/)

端末で `codex mcp login mfc_ca` を実行して認可し、`codex mcp list` で設定を確認します。人が起動した新規会話で、事業者と明細一覧を参照できることを試します。定期実行で参照用ツールだけを使えるように、実機で確認した名前を `enabled_tools` に登録します。[CodexのMCP設定](https://learn.chatgpt.com/docs/extend/mcp)

## APIキーで接続する

公式例は `[mcp_servers.mfc_ca.http_headers]` に `Mf-Api-Key` を設定します。公式はキーを含む設定をバージョン管理に入れないよう注意しています。このキットでは [1Passwordの手順](../../himitsu-1password/SKILL.md) で起動時だけキーを渡します。[MFのCodex向け公式ガイド](https://developers.biz.moneyforward.com/docs/mcp-tutorials/using-mcp-with-codex/)

APIキー方式の例です。既存の同名のOAuth設定と重複しないようにしてください。この方法での接続は要確認です。

```toml
[mcp_servers.mfc_ca]
url = "https://beta.mcp.developers.biz.moneyforward.com/mcp/ca/v3"
env_http_headers = { "Mf-Api-Key" = "MF_API_KEY" }
```

```bash
op run --env-file=.env.op -- bash harness/run-fresh.sh mf-shiwake
```

注意: この起動方法ではキーが環境変数として Codex とその子プロセスにも継承されます。参照だけできる権限のキーを使い、AIに環境変数を表示させないでください。キーをAIの実行環境に入れない構成は要確認です。

案の作成には参照だけできる権限を使い、書き込みツールを無効にします。承認後の登録は人が別に起動します。[CodexのMCP設定](https://learn.chatgpt.com/docs/extend/mcp)

## モデルと承認の点検

講師の目安は「LunaよりAstraのほうが賢い」です。2026-12-02 にこのMacのCodex CLI 0.169.0 で、`codex exec -m gpt-6-luna` と `-m gpt-6.2-astra` がどちらも通ることを確かめました（指定名は `~/.codex/models_cache.json` の一覧にも載っています）。ほかに `gpt-6.2-sol`、`gpt-6-astra`、`gpt-6.1-terra` などがあります。利用できる名前はアカウントとCLIの版で変わるため、講師の環境では `codex exec -m <名前> "OKとだけ答えて"` を1回流して確かめます。同じ架空明細（`--sample`）で、取り切った件数と判断の根拠を比べます。指定は `codex exec -m <モデル名>`、キットからは `run-fresh.sh mf-shiwake --model <モデル名>` です。

定期実行の既定は `workspace-write`（作業場所に書ける範囲）と `-c 'approval_policy="never"'`（実行中に追加の許可を求めない設定）です。対話で原因を調べる際は通常の承認付きで実行します。`--approve-for-me` は自動レビューの設定です。MFへの登録は人が承認します。`-c 'approval_policy="never"'` は効きます（起動時の表示が `approval: never` になり、不正な値は `unknown variant` で止まります）。この版の `codex exec` に `-a` はなく、`--full-auto` も使いません。
