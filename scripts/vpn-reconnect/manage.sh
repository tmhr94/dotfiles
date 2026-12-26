#!/bin/bash
set -euo pipefail
umask 077

source_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
support_dir="$HOME/Library/Application Support/VPNReconnect"
agent_dir="$HOME/Library/LaunchAgents"
label="local.vpn-reconnect"
domain="gui/$(id -u)"
target="$domain/$label"
plist="$agent_dir/$label.plist"
binary="$support_dir/vpn-reconnect"
slack_settings="$support_dir/slack.conf"

vpn_status() {
    /usr/sbin/scutil --nc status "$1" | /usr/bin/sed -n '1p'
}

unload_agent() {
    if /bin/launchctl print "$target" >/dev/null 2>&1; then
        /bin/launchctl bootout "$target"
    fi
}

case "${1:-}" in
    install)
        service="${2:-LightsailVPN}"
        shortcut="${3:-Connect $service}"
        case "$(vpn_status "$service")" in
            Connected|Connecting|Disconnected|Disconnecting) ;;
            *)
                printf 'VPN「%s」を確認できません。scutil --nc list で接続名を確認してください。\n' "$service" >&2
                exit 1
                ;;
        esac
        if ! /bin/launchctl print "$domain" >/dev/null 2>&1; then
            echo '自宅Macにログインしてからインストールしてください。' >&2
            exit 1
        fi
        if ! /usr/bin/shortcuts list | /usr/bin/grep -Fx -- "$shortcut" >/dev/null; then
            printf 'ショートカット「%s」を確認できません。ショートカットアプリで作成してください。\n' "$shortcut" >&2
            exit 1
        fi
        staging="$(mktemp -d)"
        trap 'rm -rf -- "$staging"' EXIT
        /usr/bin/swiftc -swift-version 6 -O -parse-as-library \
            -module-cache-path "$staging/module-cache" \
            "$source_dir/VPNReconnect.swift" -o "$staging/vpn-reconnect"
        /usr/bin/plutil -create xml1 "$staging/agent.plist"
        /usr/bin/plutil -insert Label -string "$label" "$staging/agent.plist"
        /usr/bin/plutil -insert ProgramArguments -array "$staging/agent.plist"
        /usr/bin/plutil -insert ProgramArguments.0 -string "$binary" "$staging/agent.plist"
        /usr/bin/plutil -insert ProgramArguments.1 -string "$service" "$staging/agent.plist"
        /usr/bin/plutil -insert ProgramArguments.2 -string "$slack_settings" "$staging/agent.plist"
        /usr/bin/plutil -insert ProgramArguments.3 -string "$shortcut" "$staging/agent.plist"
        /usr/bin/plutil -insert RunAtLoad -bool true "$staging/agent.plist"
        /usr/bin/plutil -insert KeepAlive -dictionary "$staging/agent.plist"
        /usr/bin/plutil -insert KeepAlive.SuccessfulExit -bool false "$staging/agent.plist"
        /usr/bin/plutil -lint -s "$staging/agent.plist"

        mkdir -p -- "$support_dir" "$agent_dir"
        /usr/bin/install -m 700 "$staging/vpn-reconnect" "$binary"
        unload_agent
        /usr/bin/install -m 644 "$staging/agent.plist" "$plist"
        /bin/launchctl enable "$target"
        /bin/launchctl bootstrap "$domain" "$plist"
        printf 'VPN「%s」のSlack操作用アプリを登録しました。\n' "$service"
        ;;
    status)
        if [[ ! -f "$plist" ]]; then
            echo 'VPNのSlack操作用アプリはインストールされていません。'
            exit 0
        fi
        if [[ ! -f "$slack_settings" ]]; then
            echo 'Slack連携は未設定です。'
        elif /bin/launchctl print "$target" 2>/dev/null | /usr/bin/grep -E '^[[:space:]]*state = running$' >/dev/null; then
            echo 'Slackコマンドの待受プロセスは起動中です。'
        else
            echo 'Slackコマンドの待受プロセスは停止中です。'
        fi
        service="$(/usr/bin/plutil -extract ProgramArguments.1 raw "$plist")"
        printf '%s  %s\n' "$service" "$(vpn_status "$service")"
        ;;
    configure-slack)
        IFS= read -r -p 'SlackワークスペースID（Tで始まるID）: ' team
        IFS= read -r -p '操作を許可するSlackメンバーID: ' user
        IFS= read -r -s -p 'Slack App-Level Token: ' token
        printf '\n'
        if [[ ! "$team" =~ ^T[A-Z0-9]+$ || ! "$user" =~ ^[UW][A-Z0-9]+$ ||
              ! "$token" =~ ^xapp-[[:alnum:]_-]+$ ]]; then
            echo 'SlackのIDとトークンの形式を確認してください。' >&2
            exit 1
        fi
        mkdir -p -- "$support_dir"
        settings_tmp="$(mktemp "$support_dir/.slack.XXXXXXXX")"
        trap 'rm -f -- "$settings_tmp"' EXIT
        printf '%s\n' "$token" "$team" "$user" > "$settings_tmp"
        mv -f -- "$settings_tmp" "$slack_settings"
        if /bin/launchctl print "$target" >/dev/null 2>&1; then
            /bin/launchctl kickstart -k "$target"
        fi
        echo 'Slack設定を保存しました。'
        ;;
    uninstall)
        unload_agent
        rm -f -- "$plist" "$binary"
        echo 'Slackコマンドの待受を停止し、LaunchAgentを削除しました。'
        ;;
    *)
        echo '使用方法  bash scripts/vpn-reconnect/manage.sh install [VPN名 [ショートカット名]]'
        echo '          bash scripts/vpn-reconnect/manage.sh status|configure-slack|uninstall'
        exit 2
        ;;
esac
