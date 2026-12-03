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

## サービスアカウントとは

人がその場にいない定期実行のために作る、専用の鍵です。人のアカウントでログインしたままにする代わりに、この鍵で必要な保管庫だけを開けます。

- どこにあるか: 1Password の「開発者」（Developer）の画面で作り、出てきたトークン（`OP_SERVICE_ACCOUNT_TOKEN`）は 1Password の中に保管します。PC のファイルやチャットには書きません。
- 何を許すか: 作るときに、開けてよい保管庫を選びます。練習用・定期実行用の保管庫だけにし、ふだんの保管庫は選びません。読むだけにします。
- 怖いときの止め方: 漏れたかもしれないときは、1Password の画面でその鍵を無効にします。人のアカウントには影響しません。
- 個人向けプランで使えるかは、1Password の画面で確かめます。使えないときは、定期実行に秘密が要らない形（案づくりまで）にします。

**無人実行**  
サービスアカウントのトークンは人が管理する秘密の保管先からジョブに渡します。plist（Macの定期実行設定）、履歴、コード、`.env.op` に実値を書きません。端末で認証できても定期ジョブに環境変数が引き継がれるとは限らないため、実際の起動環境で要確認です。[CLI公式ガイド](https://developer.1password.com/docs/cli/) · [サービスアカウントの公式手順](https://developer.1password.com/docs/service-accounts/use-with-1password-cli/)
