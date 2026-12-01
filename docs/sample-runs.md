# --sample の実行記録（2026-12-02）

Codex CLI 0.169.0（既定モデル）で `bash harness/run-fresh.sh <スキル> --sample` を5本同時に実行した結果です。すべて終了コード0、外部サービスへの反映は0件でした。

| スキル | 所要 | 結果 |
| --- | --- | --- |
| mf-shiwake | 70秒 | 30件中30件を処理（4ページ・重複3件を除外）。仕訳案22件・要確認8件。expected.md と一致 |
| hisho-calendar | 461秒 | 予定案4件（打ち合わせ候補2・航空2）を表と .ics で作成。既存予定との重なりを指摘 |
| henshin-shitagaki | 36秒 | 返信の下書き1件と要確認2点（日時・請求書の宛名） |
| himitsu-1password | 39秒 | 正しい参照2・形式の誤り1・値の直書き1を検出。値は引用せず |
| kioku-seiri | 65秒 | 5ファイルを点検し修正案9件・要確認4件 |

`--engine claude`（`claude -p`、2.1.333）でも himitsu-1password（31秒）と mf-shiwake（66秒・30件中30件・22件と8件）が通りました。ただし `claude -p` の `dontAsk` は許可リスト外の操作を断るため、`run-fresh.sh` で手順書の場所（`--add-dir`）と一覧スクリプトの実行を許可しています。

実行ログは `work/sample/<スキル>/logs/` に残ります（Git には入りません）。
