# 1Password CLIの設定例

CLIはターミナルから使う道具です。1Password CLIは `op` コマンドで起動します。

**良い例**  
作業場所の `.env.op` に参照だけを書きます。以下は架空です。

```dotenv
MF_API_KEY=op://Private/ExampleApi/credential
```

```bash
op run --env-file=.env.op -- bash -c 'test -n "${MF_API_KEY:-}"'
```

環境変数の有無を終了コードで返します。実運用では `bash -c ...` の部分を、キーを必要とするコマンドに置き換えます。[op run公式リファレンス](https://developer.1password.com/docs/cli/reference/commands/run/)

**やってはいけない例**  
`op` の `read` サブコマンドで値を表示し、AIチャットに貼る。設定ファイルやコマンド履歴に実値を残す。`env` や `set -x` で変数や引数をログに出す。1Passwordの出力マスクは、プログラム内のファイルやモデルへの送信までは守れません。

**無人実行**  
サービスアカウントのトークンは人が管理する秘密の保管先からジョブに渡します。plist（Macの定期実行設定）、履歴、コード、`.env.op` に実値を書きません。端末で認証できても定期ジョブに環境変数が引き継がれるとは限らないため、実際の起動環境で要確認です。[CLI公式ガイド](https://developer.1password.com/docs/cli/) · [サービスアカウントの公式手順](https://developer.1password.com/docs/service-accounts/use-with-1password-cli/)
