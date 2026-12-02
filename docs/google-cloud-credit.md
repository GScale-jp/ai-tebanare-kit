# Google Cloud クレジットを使う（当日配布）

勉強会の当日に配る Google Cloud のクレジット（1人 $5）を受け取り、自分の Google Cloud プロジェクトから Vertex AI の Gemini を呼ぶ手順です。

## クレジットで何ができるか

このキットでは、Vertex AI の Gemini を、自分の Google Cloud プロジェクトから呼べるようになります。使えるのは $5 の範囲です。使い切るとそれ以上は課金の対象になるため、手順の中で予算アラート（$5 の 50%・90%・100% でメールが届く設定）を付けます。終わったら片付けのスクリプトでプロジェクトを止めます。

## 手順

### ① 会場で配るリンクを開いて受け取る

受け取りリンクは会場で配ります。このリポジトリには載せていません。リンクを自分の Google アカウントで開いて受け取ります。受け取れる時間は **12/3 18:00 から 12/4 6:00（日本時間）の12時間だけ**です。当日のうちに受け取ってください。

受け取ったあとの画面の流れ（Google Developer Program への登録が要るか、請求先アカウントにいつ反映されるか、カードの登録が要るか）は、当日、会場で講師と一緒に確かめます。ここでは推測で書きません。

### ② 請求先アカウントに反映されたか確かめる

ブラウザで [console.cloud.google.com/billing](https://console.cloud.google.com/billing) を開きます。受け取ったクレジットを使う請求先アカウントが一覧に出ていれば OK です。出ていないときは、下の「詰まったとき」を見てください。

### ③ スクリプトで準備する

キットのフォルダで、次を実行します。

```bash
bash scripts/gcp-credit-setup.sh
```

先に何が起きるかだけ見たいときは `--dry-run` を付けます（コマンドを表示するだけで、何も実行しません）。

```bash
bash scripts/gcp-credit-setup.sh --dry-run
```

スクリプトは次の順に進みます。課金に関わる操作の前には、必ず確認の質問が出ます。

1. gcloud とログインを確認する（未ログインなら、先に `gcloud auth login` と `gcloud auth application-default login` を実行します）
2. プロジェクトを新しく作る（名前は `tebanare-` と6桁の数字）。既存のプロジェクトを使うなら `--project <ID>` を付けます
3. 請求先アカウントを選んでプロジェクトにつなぐ（1つなら確認だけ、複数なら番号で選びます。`--billing <ID>` でも指定できます）
4. Vertex AI の API を有効にする
5. $5 の予算アラートを付ける（失敗しても続けます。その場合は警告が出るので、請求先の画面で使用額をときどき確認してください）
6. Gemini を1回呼んで「接続できました」と返ってくるか確かめる

最後に、作ったプロジェクトの ID を `work/gcp-project.txt` に記録します（`work/` は Git に入りません）。呼ぶモデルを変えたいときは `--model <名前>` を付けます。既定は `gemini-3.8-flash` です。

### ④ 終わったら片付ける

```bash
bash scripts/gcp-credit-cleanup.sh
```

`work/gcp-project.txt` のプロジェクトの請求先を外し、確認のうえでプロジェクトを削除します。確認を省くなら `--yes`、動かさずに流れだけ見るなら `--dry-run` です。スクリプトが新しく作ったプロジェクトだけを削除します。`--project` で選んだ既存のプロジェクトは削除しません。

## スキルから Vertex AI を使うとき

Vertex AI を使うコードやスキルには、次の環境変数を付けます。プロジェクト ID は、スクリプトの最後に表示されます。

```bash
export GOOGLE_CLOUD_PROJECT=<プロジェクトID>
export GOOGLE_CLOUD_LOCATION=global
```

`global` は、Gemini を呼ぶときの場所の指定です。

## Windows の人

Ubuntu（WSL2）を開いて、同じコマンドを実行します。Windows のコマンドプロンプトや PowerShell では動きません。

## gcloud を入れる

`gcloud`（Google Cloud CLI）が無いときは、スクリプトが案内を出して止まります。`bash install/install.sh --check` の表では「任意」と出ます。

- Mac: `brew install --cask gcloud-cli`
- Ubuntu（WSL2）: Google 公式の手順（[cloud.google.com/sdk/docs/install](https://cloud.google.com/sdk/docs/install)）の「Debian/Ubuntu」の apt の手順に従います

入れたあと、ターミナルを開き直して `gcloud --version` で確かめます。

## 詰まったとき

| 症状 | 確かめること |
| --- | --- |
| 請求先アカウントが出ない | ① 受け取ったときと同じ Google アカウントで開いているか ② 受け取りの時間内（12/3 18:00〜12/4 6:00）に受け取れたか ③ 反映に時間がかかることがあるので、少し待って再読み込みする。それでも出なければ、当日、講師に画面を見せてください |
| 請求先をつなぐときに権限エラーになる | その請求先アカウントの管理者（請求先アカウント管理者）が自分になっているか、ログイン中のアカウントが合っているか（`gcloud auth list`）を確かめます |
| API を有効にできない | プロジェクトに請求先がつながっているか確かめます（`gcloud billing projects describe <プロジェクトID>`）。つながっていなければ、先に請求先をつなぎます |
| Gemini の呼び出しが 403 になる | Vertex AI の API が有効になるまで数分かかることがあります。少し待って、もう一度 `bash scripts/gcp-credit-setup.sh --project <プロジェクトID> --skip-billing --skip-budget --skip-enable` を実行します |
| Gemini の呼び出しが 404 になる | モデル名が違う可能性があります。`--model` で別のモデル名を指定します |
| 予算アラートを作れない | 警告が出ても、ほかの手順は進みます。請求先の画面で、使用額とクレジットの残りをときどき確認してください |
| クレジットが切れた | 使い切ると課金の対象になります。すぐに `bash scripts/gcp-credit-cleanup.sh` でプロジェクトを止めてください |
| `gcloud auth login` ができない（Windows） | WSL2 のブラウザが開かないときは `gcloud auth login --no-launch-browser` を使い、表示された URL を Windows のブラウザで開きます |
