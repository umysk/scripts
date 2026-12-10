# スクリプトコレクション

fzf・fd・ripgrep などを活用したインタラクティブなシェルスクリプト群です。

**動作対象:** Ubuntu 22.04 以降 (`rbat` / `rcode` が ripgrep 13 以降の機能を使うため。Ubuntu 20.04 の apt の ripgrep は 11)・Amazon Linux 2023 (zsh_setup でセットアップした場合)

## 利用可能なスクリプト

| スクリプト | 説明 |
|---|---|
| `rmzone` | カレントディレクトリ以下の `:Zone.Identifier` ファイルを再帰削除 |
| `fenv`   | 環境変数をインタラクティブに選択して表示 |
| `fbat`   | fdfind でファイルを選択して bat で内容表示 |
| `fcode`  | fdfind でファイルを選択して VS Code で開く |
| `rbat`   | ripgrep でファイル内検索して bat で内容表示 |
| `rcode`  | ripgrep で検索して VS Code で開く |
| `fclone` | GitLab リポジトリ・ブランチをインタラクティブに選択してクローン |
| `fdexec` | 実行中の Docker コンテナを選択して接続 |
| `fssh`   | SSH config (`~/.ssh/config`) からホストを選択して接続（`Include` で読み込む別ファイルのホストは一覧に出ません） |
| `ggl`    | ターミナルから Google 検索 |
| `devcon_add`    | プロジェクトに devcontainer サブモジュールを追加 |
| `devcon_update` | プロジェクトの devcontainer サブモジュールを最新に更新 |

## 依存関係

| コマンド | パッケージ名 | 使用スクリプト | zsh_setup |
|---|---|---|---|
| `zsh`     | zsh          | setup.sh 以外のすべて | ✔ |
| `fzf`     | fzf (**0.46 以上**) | fbat, fclone, fcode, fdexec, fenv, fssh, rbat, rcode, devcon_add | ✔ |
| `fdfind`  | fd-find      | fbat, fcode, rmzone | ✔ |
| `batcat`  | bat          | fbat, fcode, rbat, rcode | ✔ |
| `less`    | less         | fbat, rbat | ✔ |
| `rg`      | ripgrep      | rbat, rcode | ✔ |
| `curl`    | curl         | fclone, devcon_add | ✔ |
| `jq`      | jq           | fclone, devcon_add | ✔ |
| `git`     | git          | fclone, devcon_add, devcon_update | ✔ |
| `ssh`     | openssh-client | fssh, fclone, devcon_add, devcon_update | ✔ |
| `docker`  | docker       | fdexec | ― |
| `code`    | VS Code      | fcode, rcode | ― |

「zsh_setup」列が ✔ のコマンドは [zsh_setup](https://gitlab.example.com/mygroup/zsh_setup) でインストールされます。
パッケージ名は Ubuntu (apt) のものです。Amazon Linux 2023 では、`ssh` は openssh-clients パッケージに入っています。
また、bat・fd は dnf のリポジトリにないため、zsh_setup が GitHub から `~/.local/bin` に入れ、`batcat`・`fdfind` の名前でも使えるようにします。

`fcode` / `rcode` も、プレビューの表示に `batcat` を使います。
`less` がないと、`fbat` / `rbat` でページ送りや該当行へのジャンプができず、ファイル全体がそのまま表示されます。

`fbat` / `fcode` / `rbat` / `rcode` の Ctrl-H (隠しファイル表示の切り替え) は fzf 0.46 以上の機能を使います。
apt の fzf (Ubuntu 24.04 では 0.44) では動作しないため、zsh_setup (`~/.fzf` に最新版をインストール) の利用を推奨します。

不足しているコマンド・古い fzf・`~/.bashrc` と `~/.zshrc` が両方ない場合などは、`setup.sh install` 実行時に警告として表示されます (インストールは中断しません)。

## セットアップ

> **推奨:** 初めてセットアップする場合は、[zsh_setup](https://gitlab.example.com/mygroup/zsh_setup) の `install.sh` を使用してください。zsh・fzf などの依存関係も含めて一括でセットアップできます。
>
> `.install/setup.sh` はスクリプト本体のインストールのみを行うため、依存関係が未インストールの環境では各スクリプトが正常に動作しません。

`~/.local/scripts` にクローンして `setup.sh` を実行します。

```bash
# HTTPS (ユーザー名とパスワードを聞かれます)
# GitLab で2段階認証を有効にしている場合は、パスワードの代わりに個人アクセストークン (read_repository) を入力します
git clone https://gitlab.example.com/mygroup/scripts.git ~/.local/scripts
# SSH (SSH キーを GitLab に登録済みの場合)
git clone ssh://git@gitlab.example.com:2222/mygroup/scripts.git ~/.local/scripts

~/.local/scripts/.install/setup.sh install
```

HTTPS で clone した場合も、`fclone`・`devcon_add`・`devcon_update` を使うには GitLab への SSH 接続が必要です (下記「GitLab 設定」参照)。

`~/.bashrc` と `~/.zshrc` に PATH が追加されます。反映するには：

```bash
source ~/.bashrc   # bash の場合
source ~/.zshrc    # zsh の場合
```

### 別の場所にクローンした場合

`~/.local/scripts` 以外にクローンしても `setup.sh install` を実行すれば、
自動的にファイルを `~/.local/scripts` へ移動して元のディレクトリを削除します。

```bash
git clone https://gitlab.example.com/mygroup/scripts.git ~/tmp-scripts      # HTTPS
# git clone ssh://git@gitlab.example.com:2222/mygroup/scripts.git ~/tmp-scripts   # SSH
~/tmp-scripts/.install/setup.sh install
# → ~/.local/scripts へ移動して ~/tmp-scripts は削除される
```

### 手動設定

```bash
export PATH="$HOME/.local/scripts:$PATH"
```

を `~/.bashrc` / `~/.zshrc` に追記してください。

開発用のリポジトリ (例: `~/work/scripts`) を `~/.local/scripts` にシンボリックリンクして使う場合も、この手動設定にしてください。
`setup.sh install` は、リンク先の `.git` やリポジトリそのものを消さないよう、何も変更せずにエラーで止まります。

## GitLab 設定 (fclone / devcon_add / devcon_update)

セットアップ方法（自動・手動）にかかわらず、以下の設定が必要です。

| 設定 | 必要なスクリプト |
|---|---|
| SSH 接続 | `fclone`・`devcon_add`・`devcon_update` |
| アクセストークン | `fclone`・`devcon_add` |

### SSH 接続

`fclone` は選んだリポジトリを SSH の URL で clone します。`devcon_add`・`devcon_update` は devcontainer のリポジトリを SSH の URL のサブモジュールとして追加・更新します。

```bash
# 1. SSH キーを作成 (既にあれば不要)
ssh-keygen -t ed25519
# 2. 公開鍵を表示し、GitLab の User Settings > SSH Keys に登録
cat ~/.ssh/id_ed25519.pub
# 3. 接続を確認 (コミット ID とブランチ名が表示されれば OK。初回はホスト鍵の確認に yes と答える)
git ls-remote ssh://git@gitlab.example.com:2222/mygroup/scripts.git
```

### GitLab Personal Access Token の取得

1. GitLab にログイン
2. **User Settings > Access Tokens** を開く
3. `read_api` と `read_repository` スコープにチェックして、新しいトークンを作成
4. 表示されたトークンをコピーして、下記 `gitlab_access_token` ファイルに記述

### gitlab_access_token ファイルの作成
`~/.ssh/gitlab_access_token` を作成し、以下の内容を記述します：

```
GITLAB_URL="https://gitlab.example.com"
GITLAB_TOKEN="your-personal-access-token"
```

作成後、パーミッションを制限します：

```bash
chmod 600 ~/.ssh/gitlab_access_token
```

## アンインストール

```bash
~/.local/scripts/.install/setup.sh uninstall
```

- `~/.bashrc` / `~/.zshrc` から PATH 設定を削除（バックアップを自動作成）
- `~/.local/scripts` ディレクトリの削除も確認して実行

`--yes` を付けると、`~/.local/scripts` の削除を確認せずに実行します (zsh_setup の `uninstall.sh` はこの形で呼び出します)：

```bash
~/.local/scripts/.install/setup.sh uninstall --yes
```

`~/.ssh/gitlab_access_token` は削除されません。不要であれば手動で削除してください：

```bash
rm ~/.ssh/gitlab_access_token
```
