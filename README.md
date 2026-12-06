# AstrBot Mobile Manager

[简体中文](README_zh.md) · v0.2.0-alpha.1 · AGPL-3.0-or-later

AstrBot Mobile Manager is an independent, unofficial iOS and Android client. It manages existing AstrBot deployments through a native Cupertino interface using the official AstrBot API over SSH, HTTPS, or private-network HTTP.

In SSH mode the app reuses the server's SSH service and calls the AstrBot HTTP API through a loopback port forward. The dashboard port can stay private.

## Screenshots

Four iOS device screenshots with the server IP and account name masked.

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/app-ios-overview.png" width="200" alt="Overview tab"><br><sub>Overview</sub></td>
    <td align="center"><img src="docs/screenshots/app-ios-conversations.png" width="200" alt="Conversations tab"><br><sub>Conversations</sub></td>
    <td align="center"><img src="docs/screenshots/app-ios-management.png" width="200" alt="Management tab"><br><sub>Management</sub></td>
    <td align="center"><img src="docs/screenshots/app-ios-settings.png" width="200" alt="Settings tab"><br><sub>Settings</sub></td>
  </tr>
</table>

A floating Liquid Glass navigation bar switches between the four modules without leaving the connection.

## Modules

### Overview

After sign-in the page shows server status and today's activity: message count and token usage, each with a 24-hour chart that opens into a daily or weekly trend. Below that are the running and enabled counts for messaging platforms, model providers and plugins, plus today's active sessions. If SSH drops, the last known values stay on screen with their timestamp.

### Conversations

Search sessions, start a new conversation, browse recent and historical sessions, projects and workspace text. Inside a conversation you can send text, receive SSE streaming replies, stop generation mid-stream, rename the session, and delete it.

### Management

Lists platforms, providers and plugins, and can toggle the ones the API supports. Resource pages cover configuration profiles, session routing, personas, sub-agents, knowledge bases, scheduled jobs, text-to-image templates, the plugin market, commands, tools, MCP servers, skills, logs, traces and backups. What is readable depends on the endpoints your AstrBot exposes.

### Settings

Appearance follows the system or switches between light and dark, with reduced transparency and a material comparison view. Settings also covers saved servers, connection status, and the dashboard account. System and maintenance covers runtime information, server backups, and restarting the instance.

### WebUI compatibility entry

SSH connections can open the embedded WebUI over the same tunnel with a separate WebView sign-in. HTTPS profiles that use a system-trusted certificate open WebUI in the external browser. Fingerprint-based HTTPS and private-network HTTP profiles use the native dashboard.

## Server requirements

- For SSH, the phone must reach the SSH port and the SSH account must be allowed to open local TCP forwards. In OpenSSH, check `AllowTcpForwarding` and `PermitOpen`. The default destination is `127.0.0.1:6185` as seen from the SSH server.
- For a direct connection, the phone must reach the dashboard or its reverse proxy at the configured origin.
- Set a strong dashboard password through AstrBot's normal setup and enable TOTP as needed. The dashboard account, password and six-digit code are entered on the app's sign-in page.

## Connect

1. Choose a connection method. SSH requires a host, port, username, and password or key. For HTTPS enter a dashboard origin such as `https://bot.example.com`. For private-network HTTP enter a literal private IP address such as `http://192.168.1.10:6185` and confirm that you control the network.
2. For SSH, enter AstrBot's destination host and port. Tap **保存并连接** (Save and connect).
3. For SSH, compare the displayed SHA-256 host-key fingerprint with a trusted server console or administrator. On the SSH server, `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub -E sha256` shows the Ed25519 fingerprint. For HTTPS with a private certificate, enter its independently verified SHA-256 fingerprint in the connection form.
4. Sign in with your dashboard account from **概览** (Overview). Add, edit, remove or switch servers from **设置 → 服务器** (Settings → Servers).
5. If an SSH host key changes, verify the new fingerprint before choosing **重置 SSH 主机指纹** (Reset SSH host fingerprint) in the server details. If a pinned HTTPS certificate changes, verify the new fingerprint and edit the saved configuration.

Builds that include Phase 1 store the native dashboard token in encrypted storage. The app resumes a valid sign-in for the same instance after reconnecting or restarting. Use **设置 → 账号 → 退出登录** (Settings → Account → Sign out) to remove that instance’s saved native sign-in. [Phase 1 implementation](docs/architecture/PHASE_1.md) · [Privacy notice](PRIVACY.md)

## Tunnel and session

```text
App → 127.0.0.1:<device port> → SSH local forwarding → AstrBot HTTP API / WebUI
```

An OS-assigned device port is used on the first connection. The listener is IPv4 loopback only. Each accepted connection gets a separate SSH direct-tcpip channel. HTTP, SSE and WebView traffic share the one SSH connection.

The app reuses the local port when available. The native sign-in follows the AstrBot instance across local port changes. A different instance uses its own saved credentials. On return to the foreground, the app checks the SSH and dashboard sessions and reconnects as needed. OS suspension can interrupt an in-flight streaming reply.

The phone-to-SSH-server leg is encrypted. If AstrBot runs on another host, the connection from the SSH server to that destination follows that network's HTTP security.

## Install

- **Android 7.0+ (API 24)** — The release page ships the universal `app-debug.apk`. It uses debug signing keys, so updating an existing installation needs the same key and a compatible version code.
- **iOS 15+** — The release page ships `astrbot-mobile-unsigned.ipa`. Sign it with a tool such as SideStore or Sideloadly before installing, or configure signing in Xcode and build for your device. Changing the signing team or bundle identifier can affect access to existing Keychain data.

Pushing a tag such as `v0.2.0-alpha.1` runs analysis, tests and builds on both platforms, then creates the tag's GitHub Release with both packages. To dispatch for an existing tag, run `gh workflow run mobile-release.yml --ref v0.2.0-alpha.1`.

For a manual build, open **Actions → Mobile build and release → Run workflow**, pick a branch, and download both packages under **Artifacts**.

The offline demo is separate from the live client: **Actions → UI Preview Build**, or `flutter run -t lib/main_preview.dart` locally, runs on bundled sample data and never contacts a server.

## Build and test

Use Flutter **3.50.1** (Dart 3.14), JDK 21, Android SDK platforms 35 and 36, Build Tools 36.0.0, NDK 28.2.13676358 and CMake 3.22.1 for Android. Use macOS and Xcode for iOS. GitHub Actions pins Flutter and the same locked Dart dependencies.

```sh
flutter pub get --enforce-lockfile
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

The Android APKs land in `build/app/outputs/flutter-apk/`. Use `app-arm64-v8a-release.apk` for an ARM64 phone. On macOS, Swift Package Manager resolves the iOS plugin dependencies as part of the Flutter build.

```sh
flutter precache --ios
flutter build ios --release --no-codesign
python3 tool/package_ipa.py build/ios/iphoneos/Runner.app build/astrbot-mobile-unsigned.ipa
```

### SSH integration tests

`flutter test` skips the SSH fixture by default. To include it, install Paramiko 5.1.0 and set `ASTRBOT_SSH_TEST=1` before running the tests.

## Known limitations

- This is a `0.2.0-alpha.1` preview. Endpoint coverage follows the AstrBot version, so some resource pages can return nothing or report unsupported operations.
- The interface is Simplified Chinese only; WebUI language and appearance stay under AstrBot's control.
- The app implements a subset of the official HTTP API and only offers management actions for verified endpoints.
- One saved connection and one AstrBot instance at a time.

## Scope and upstream

The client connects to one AstrBot instance at a time. Embedded WebUI top-level navigation stays on the tunnel origin, and Android exports one file at a time up to 256 MiB. Some plugin pages can require browser capabilities beyond the embedded WebView.

The upstream projects and relevant documents are [AstrBot](https://github.com/AstrBotDevs/AstrBot), [AstrBot Desktop](https://github.com/AstrBotDevs/AstrBot-desktop), the [official site](https://astrbot.app/), the upstream [EULA](https://github.com/AstrBotDevs/AstrBot/blob/master/EULA.md) and [project notice](https://github.com/AstrBotDevs/AstrBot/blob/master/FIRST_NOTICE.md). This client is independent of AstrBotDevs. The upstream implementation was reviewed at [AstrBot f37e158](https://github.com/AstrBotDevs/AstrBot/tree/f37e158dc1a5b5f2d90515a937e1c1aabde6b4ce) and [AstrBot Desktop 32b0e69](https://github.com/AstrBotDevs/AstrBot-desktop/tree/32b0e693ca865276f8162bab9fdf7ecb08d11fa9).

## License

This project is free and open-source under [AGPL-3.0-or-later](LICENSE). When distributing binaries, include the complete corresponding source, build instructions, [license](LICENSE), and [third-party notices](THIRD_PARTY_NOTICES.md). See the [privacy notice](PRIVACY.md).
