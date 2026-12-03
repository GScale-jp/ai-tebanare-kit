# サンプルデータ（すべて架空）

「やんばる珈琲合同会社」は、勉強会の練習用に作った**架空の会社**です。人名・取引先・金額・予約番号・メールアドレス（`example.com`）はすべて架空で、実在のものとは関係ありません。実アカウント・実カレンダー・実LINE・実の1Passwordには一切つながりません。

| スキル | 置いたもの | 動かし方 |
| --- | --- | --- |
| mf-shiwake | 未仕訳30件（`unposted.csv`）、1ページ10件で返す疑似の一覧（`list_unposted.sh`）、ルール表 | `bash harness/run-fresh.sh mf-shiwake --sample` |
| hisho-calendar | 航空券の予約確認メール、日程打診メール、既存予定 | `bash harness/run-fresh.sh hisho-calendar --sample` |
| henshin-shitagaki | LINEの書き出し、相手のメモ | `bash harness/run-fresh.sh henshin-shitagaki --sample` |
| himitsu-1password | `.env.op` の例（`op://勉強会サンプル/...`） | `bash harness/run-fresh.sh himitsu-1password --sample` |
| kioku-seiri | 重複・矛盾・古い日付を仕込んだ `memory/` と `skills/` | `bash harness/run-fresh.sh kioku-seiri --sample` |

`--sample` は、スキルごとの `samples/<スキル>/files/` を `work/sample/<スキル>/` に複製し、そこを作業場所にして最後まで動かします。作業場所は毎回作り直します（`logs/` だけ残します）。成果物は `work/sample/<スキル>/work/` に出ます。`work/` は Git に入りません。

`expected.md` は答え合わせ用で、複製しません（AIには見せません）。複製するのは各スキルの `files/` の中身だけで、`_work/` は `work/` の名前にして置きます（`work/` は Git に入らないため）。

`rules.csv` を育てるときは `samples/mf-shiwake/files/input/rules.csv` を直します（作業場所 `work/sample/` は毎回作り直されるため、そこを直しても消えます）。

実行ごとの結果は [docs/sample-runs.md](../docs/sample-runs.md) に記録しています。
