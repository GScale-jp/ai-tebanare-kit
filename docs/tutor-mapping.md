# 家庭教師の教材に取り込む案

各スキルの `tutor_lessons` は、家庭教師で対応する課の番号です。先生向け実習を、該当課の既存教材に追記する案です。

| スキル | 課 | 先生向け実習 |
| --- | --- | --- |
| hisho-calendar | 02 文章を任せる、10 AIの担当をつくる | [予定案と承認](../skills/hisho-calendar/references/lesson.md) |
| henshin-shitagaki | 02 文章を任せる | [返信の下書き](../skills/henshin-shitagaki/references/lesson.md) |
| mf-shiwake | 05 お金を見張らせる | [明細の全件確認と仕訳案](../skills/mf-shiwake/references/lesson.md) |
| himitsu-1password | 11 線を引く | [秘密の渡し方](../skills/himitsu-1password/references/lesson.md) |
| kioku-seiri | 09 手順書にする（スキル）、10 AIの担当をつくる | [記憶と手順の点検](../skills/kioku-seiri/references/lesson.md) |

家庭教師側の `~/repos/president-ai-tutor/tutor/workspace/.claude/skills/` 配下にある、次のファイルが変更候補です。

| ファイル | 取り込む内容 |
| --- | --- |
| `sensei/lessons/NN.md` | 02・05・09・10・11の各課に、対応する `references/lesson.md` の考え方、実習、成果物、合格条件、宿題、人が持つ判断を取り込む |
| `junbi/references/学ぶべき100のこと.md` | 課と分野の対応に、秘書・会計・秘密管理・記憶の点検をひも付ける |
| `junbi/references/事前準備チェックリスト.md` | Mac、CLI、練習データ、使うアカウントの権限を確認する欄を加える |
| `sensei/SKILL.md` | 課に対応する実習の選び方と、人の承認までで止める進め方を加える |
