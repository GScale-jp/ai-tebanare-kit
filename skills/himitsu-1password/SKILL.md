---
name: himitsu-1password
description: 1PasswordからAPIキーなどの秘密を必要なプログラムだけに渡す。無人実行の認証も点検する。
---

# 秘密を必要なプログラムに渡す

0. 1Password のアカウントと `op` の連携が済んでいるかを確かめる。`op` が無い・アカウントが無い・連携していないときは、先に [1Password を初めて使う人の準備](../../docs/1password-setup.md) を案内して止まる。シークレットキーやマスターパスワードを聞き出さない・会話に書かせない。
1. 保存先を `op://保管庫/項目/フィールド` の参照で指定する。参照は秘密値の置き場所を示す文字列。架空の例は `op://Private/ExampleApi/credential`。
2. [設定例](references/op.md) を使い、`op run --env-file=.env.op -- <コマンド>` で起動する。環境変数は、実行中のプログラムに設定を渡す仕組み。必要なコマンドにだけ渡す。
3. 人の操作がない実行では、サービスアカウント（人の代わりに定期実行が使う専用の鍵。[説明](references/op.md#サービスアカウントとは)）と `OP_SERVICE_ACCOUNT_TOKEN` の渡し方を人が決める。トークン自体も秘密として扱い、必要な保管庫だけにアクセスできるようにする。
4. 参照の形式、アクセス範囲、接続できたかを報告する。`op` の `read` サブコマンドが返す実値を、プロンプト、出力、ログ、作業ファイルに載せない。

送信・登録・支払・削除には人の承認が要る。AIだけで保管庫やアクセス権を変更しない。

## サンプルモード（`--sample`）

実の保管庫・サインインには触れない。作業場所の `env.op.example`（架空の `op://勉強会サンプル/...`）を [op-dryrun.sh](scripts/op-dryrun.sh) で点検し（`bash <キットの場所>/skills/himitsu-1password/scripts/op-dryrun.sh env.op.example`）、`op` が無い・未サインインの場合も「どう渡すか」を `work/himitsu-1password.md` に報告する。`op` の `read`・`run`・`inject` は実行しない。実値の直書きが見つかったら、値を引用せず変数名だけを報告する。
