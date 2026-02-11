# MicLock

macOS のマイク入力デバイスをロックするメニューバーアプリ。

AirPods などの Bluetooth デバイスを接続した際に、macOS が自動的にマイク入力を切り替えてしまう問題を防ぎます。

## 機能

- 指定した入力デバイスにロックし、他のデバイスが接続されても自動で元に戻す
- メニューバーから入力デバイスの一覧表示・切り替え
- デバイス復元時にサウンドで通知

## 動作環境

- macOS 13 (Ventura) 以降
- Swift 5.9 以降

## インストール

### 1. ビルド

```bash
git clone https://github.com/kkosuge/mic-lock.git
cd mic-lock
swift build -c release
```

### 2. バイナリを配置

```bash
mkdir -p ~/.local/bin
cp .build/release/MicLock ~/.local/bin/mic-lock
```

### 3. LaunchAgent を作成（ログイン時に自動起動）

```bash
cat > ~/Library/LaunchAgents/com.kkosuge.mic-lock.plist << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.kkosuge.mic-lock</string>
    <key>ProgramArguments</key>
    <array>
        <string>$HOME/.local/bin/mic-lock</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
</dict>
</plist>
EOF
```

### 4. 有効化

```bash
launchctl load ~/Library/LaunchAgents/com.kkosuge.mic-lock.plist
```

## 使い方

1. 起動するとメニューバーに鍵アイコンが表示される
2. アイコンをクリックして入力デバイス一覧から使いたいマイクを選択
3. 「このデバイスをロック」を押すとロック開始（アイコンが 🔒 に変化）
4. AirPods 等を接続してもロックしたマイクに自動で戻る

## アンインストール

```bash
launchctl unload ~/Library/LaunchAgents/com.kkosuge.mic-lock.plist
rm ~/Library/LaunchAgents/com.kkosuge.mic-lock.plist
rm ~/.local/bin/mic-lock
```
