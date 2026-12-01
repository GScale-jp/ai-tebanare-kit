---
name: henshin-shitagaki
description: LINEとMessengerの指定された会話を読み、相手に合う口調で返信の下書きを作る。
tutor_lessons: ["02"]
---

# 返信を下書きする

1. 人が指定した相手と範囲だけを読む。LINEのMacアプリは [画面操作の手順](references/codex.md)（Mac専用。Windows の人は会話を自分で貼る）、Messengerは [ブラウザで読む手順](references/messenger.md) を使う。
2. `memory/people/<相手>.md` があれば、呼び方、敬語、文の長さ、絵文字の有無を確認する。[雛形](references/person.md) を使い、人に確認した要点だけを残す。会話全文や秘密値は保存しない。
3. 約束や日時が曖昧なら「要確認」と添える。返信案は画面に出すか、人が指定した場合だけ `pbcopy < 下書き.txt` でMacのクリップボードに載せる（Windows の WSL では `clip.exe < 下書き.txt`）。
4. 人に宛先と下書きを見せて止める。送る場合は本人が行う。

送信・登録・支払・削除には人の承認が要る。この手順ではAIは入力欄に貼り付けず、送信ボタンも押さない。

## サンプルモード（`--sample`）

LINEやMessengerを開かず、作業場所の `input/` にある書き出し（txt）を読む。相手のメモは `memory/people/` にある。返信の下書きは `work/henshin-shitagaki.md` に保存する。`pbcopy`・貼り付け・送信はしない。
