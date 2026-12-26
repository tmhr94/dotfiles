# Slackから自宅MacのVPNを操作する

許可されたSlackメンバーが `/home-vpn on` を実行したときだけ、macOSに登録済みのVPNに接続します。既定の接続名は `LightsailVPN` です。

## 自宅Macで有効化する

ショートカットアプリで **Connect LightsailVPN** を作成します。作成済みの場合は、内容を確認してください。

1. **Find VPNs**（VPNを検索）を追加し、**Name is LightsailVPN** で絞り込みます。
2. **Set VPN**（VPNを設定）を追加し、**Connect to VPNs** にします。接続先には前のアクションの出力を指定します。
3. 自宅Macのターミナルで `shortcuts run "Connect LightsailVPN"` を実行し、VPNが接続されることを確認します。

リポジトリのルートで以下を実行してください。インストール時にSwift 6を使用します。

```sh
bash scripts/vpn-reconnect/manage.sh install
bash scripts/vpn-reconnect/manage.sh status
```

接続名が違う場合は `scutil --nc list` で確認し、ショートカットの検索条件と `install "VPN名" "ショートカット名"` の引数に反映してください。VPNの認証にはmacOSの既存設定を使います。

Slackからの操作を止めるには `bash scripts/vpn-reconnect/manage.sh uninstall` を実行します。ログは次のコマンドで確認できます。

```sh
/usr/bin/log show --last 15m --info --predicate 'subsystem == "local.vpn-reconnect"'
```

## Slackから操作する

1. [Slackアプリの管理画面](https://api.slack.com/apps)で **Create New App → From a manifest** を選び、`slack-manifest.json` を貼り付けて、使うワークスペースにアプリをインストールします。
2. **Basic Information → App-Level Tokens** で `connections:write` スコープのトークンを作成します。
3. ワークスペースIDと自分のメンバーIDを控えます。ワークスペースIDは Slack Web のURLの `/client/` の直後にあります。メンバーIDは自分のプロフィールの **その他 → メンバーIDをコピー** から取得できます。
4. 自宅Macで `bash scripts/vpn-reconnect/manage.sh configure-slack` を実行し、IDとトークンを入力します。トークンは自宅Macのユーザー専用ファイル（権限 `600`）に保存されます。
5. Slackで `/home-vpn on` を実行して接続します。`/home-vpn status` または `/home-vpn` で現在の接続状態を確認できます。

Slackからの操作は設定したワークスペースとメンバーに限定され、返答は実行した本人にだけ表示されます。MacからSlackに発信する [Socket Mode](https://docs.slack.dev/apis/events-api/using-socket-mode/) を使うため、自宅ルーターのポート開放は不要です。

Slackから操作するには、自宅Macが起動していてログイン中であり、VPN切断中もインターネットにつながっている必要があります。
