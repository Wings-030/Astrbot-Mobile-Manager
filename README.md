# AstrBot Mobile Manager

[简体中文](README_zh.md) · [v0.3.0-beta](https://github.com/Wings-030/Astrbot-Mobile-Manager/releases/tag/v0.3.0-beta) · AGPL-3.0-or-later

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

After sign-in, the overview shows CPU, memory and disk usage, activity trends and service status. Edit the overview to show, hide or reorder modules. Favorite plugin pages appear as shortcuts. If the connection drops, the last known readings stay visible with their timestamp. The logs page offers history, search, filters and a live stream.

### Conversations

Search recent and historical conversations, manage groups and projects, and work with files and attachments. Native chat supports SSE streaming replies, stopping a run and live voice.

### Management

Configure platforms, model providers and profiles, manage plugins and marketplace sources, and operate routes, commands, tools, personas, sub-agents, knowledge bases, scheduled jobs, MCP, Skills and text-to-image templates. Available actions depend on the server version.

Open **Extensions → Plugin Pages** to search, favorite, pin and reorder standalone plugin WebUI pages. The interface labels are **扩展 → 插件页面**.

### Settings

Switch between saved servers and manage the dashboard account and API keys. System and maintenance covers runtime information, backups and restores, storage, updates and dependency installation. Appearance includes system, light and dark themes, reduced transparency and a material comparison view.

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

The app stores the native dashboard token in encrypted storage and resumes a valid sign-in for the same instance after reconnecting or restarting. Use **设置 → 账号 → 退出登录** (Settings → Account → Sign out) to remove that instance’s saved native sign-in. [Privacy notice](PRIVACY.md)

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

The `v0.3.0-beta` tag corresponds to project version `0.3.0-beta+3`. The tag workflow runs analysis, tests and builds on both platforms, then publishes both packages and the third-party notices as the latest GitHub Release. [Release notes and known issues](docs/RELEASE_NOTES_0.3.0-beta.md)

For a manual build, open **Actions → Mobile build and release → Run workflow**, pick a branch, and download both packages under **Artifacts**.

The **UI Preview Build** workflow uses `lib/main_preview.dart` and in-memory sample data. The platform Test Preview Build workflows and the release workflow build the live client from `lib/main.dart`.

## Build and test

See the [UI/UX V2 development plans](docs/ui-ux-v2/README.md) for the proposed navigation, phased implementation and acceptance criteria.

Use Flutter **3.50.1** (Dart 3.14), JDK 21, Android SDK platforms 35 and 36, Build Tools 36.0.0, NDK 28.2.13676358 and CMake 3.22.1 for Android. Use macOS and Xcode for iOS. GitHub Actions pins Flutter and the same locked Dart dependencies.

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub --no-fatal-infos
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

- The SDK targets AstrBot v4.30.3. Older versions may lack some endpoints. Plugin-defined pages use the official WebUI. See the [compatibility and verification record](docs/archive/architecture-refactor/PHASE_7.md#api-与兼容性).
- The native interface is in Simplified Chinese. AstrBot controls the WebUI language and appearance.
- You can save multiple server profiles and use one active connection at a time.

## Scope and upstream

The client connects to one AstrBot instance at a time. Embedded WebUI top-level navigation stays on the tunnel origin, and Android exports one file at a time up to 256 MiB. Some plugin pages can require browser capabilities beyond the embedded WebView.

The upstream projects and relevant documents are [AstrBot](https://github.com/AstrBotDevs/AstrBot), [AstrBot Desktop](https://github.com/AstrBotDevs/AstrBot-desktop), the [official site](https://astrbot.app/), the upstream [EULA](https://github.com/AstrBotDevs/AstrBot/blob/master/EULA.md) and [project notice](https://github.com/AstrBotDevs/AstrBot/blob/master/FIRST_NOTICE.md). This client is independent of AstrBotDevs. The API is pinned to [AstrBot v4.30.3](https://github.com/AstrBotDevs/AstrBot/tree/4942cf36c7f00f369486e58caff35780250d9b9f). The launcher artwork comes from [AstrBot Desktop 32b0e69](https://github.com/AstrBotDevs/AstrBot-desktop/tree/32b0e693ca865276f8162bab9fdf7ecb08d11fa9).

## License

This project is free and open-source under [AGPL-3.0-or-later](LICENSE). When distributing binaries, include the complete corresponding source, build instructions, [license](LICENSE), and [third-party notices](THIRD_PARTY_NOTICES.md). See the [privacy notice](PRIVACY.md).
