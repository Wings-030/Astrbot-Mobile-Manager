# AstrBot Mobile Manager

[简体中文](README_zh.md) · v0.2.0-alpha.1 · AGPL-3.0-or-later

AstrBot Mobile Manager is an independent, unofficial iOS and Android client that manages an existing AstrBot deployment over an SSH tunnel using the official AstrBot API. The interface is built with Flutter's Cupertino widgets rather than opening the WebUI in a browser.

The app reuses the SSH service your server already runs, opens a local port forward, and calls the AstrBot HTTP API through that tunnel. No server-side change, no publicly exposed WebUI port, and no domain, HTTPS reverse proxy, VPN, or extra process is required.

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

Appearance follows the system or switches between light and dark, with reduced transparency and a material comparison view. The page shows the SSH state and the dashboard account and can sign out. System and maintenance covers runtime information, a server backup, and restarting the instance. **Open WebUI** switches back to the original dashboard entry.

### WebUI compatibility entry

The original WebUI stays available inside the same shell for attachments, live voice, dynamic plugin pages, and advanced configuration the native tabs do not cover yet. Both share the one SSH tunnel and are cleared together on disconnect.

## Server requirements

- The phone must reach the server's SSH port. The SSH account must be allowed to open local TCP forwards to the destination. For OpenSSH, check `AllowTcpForwarding` and any `PermitOpen` restrictions that apply to the account.
- The SSH server must reach AstrBot's HTTP service. The default destination is `127.0.0.1:6185` **as seen from the SSH server**. A Docker host mapping such as `127.0.0.1:6185:6185` keeps the port on the host loopback.
- Set a strong dashboard password through AstrBot's normal setup and enable TOTP as needed. The dashboard account, password and six-digit code are entered on the app's sign-in page.

## Connect

1. Enter the SSH host, port and username. Choose password authentication or import an OpenSSH or supported PEM private key and enter its passphrase when prompted.
2. Enter AstrBot's destination host and port. Tap **保存并连接** (Save and connect).
3. Compare the shown SHA256 host-key fingerprint with the fingerprint from a trusted server console or administrator. On the SSH server, `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub -E sha256` shows the Ed25519 fingerprint. Use the corresponding public-key file for the algorithm displayed by the app.
4. Once connected you land in **概览** (Overview). Sign in with your dashboard account and enter the six-digit authenticator code when prompted. The app supports one saved connection.
5. If a host key changes, verify the replacement independently. In **设置** (Settings), choose **重置主机指纹** (Reset host fingerprint), reconnect, and confirm the verified fingerprint.

The dashboard token stays in memory for the current connection and is cleared when you disconnect, sign out, or close the app.

## Tunnel and session

```text
App → 127.0.0.1:<device port> → SSH local forwarding → AstrBot HTTP API / WebUI
```

An OS-assigned device port is used on the first connection. The listener is IPv4 loopback only. Each accepted connection gets a separate SSH direct-tcpip channel. HTTP, SSE and WebView traffic share the one SSH connection.

Automatic reconnection keeps the local port. A manual disconnect or restart also tries to rebind the previous port. A different port or a changed destination can require signing in again. When foregrounded, the app checks the SSH session and reconnects as needed. OS suspension can interrupt an in-flight streaming reply.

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

### Verification

On Windows, `flutter analyze` and `flutter test` pass, including the SSH fixture plus API request and SSE stream parsing cases. The four screenshots come from an iOS device and cover the four main pages. Attachments, live voice and dynamic plugin pages still depend on the WebUI. The alpha does not cover every AstrBot API endpoint; unsupported actions go through the WebUI.

`flutter test` skips the SSH fixture by default. To include it, install Paramiko 5.1.0 and set `ASTRBOT_SSH_TEST=1` before running the tests.

## Known limitations

- This is a `0.2.0-alpha.1` preview. Endpoint coverage follows the AstrBot version, so some resource pages can return nothing or report unsupported operations.
- The interface is Simplified Chinese only; WebUI language and appearance stay under AstrBot's control.
- The app implements a subset of the official HTTP API and only offers management actions for verified endpoints.
- One saved connection and one AstrBot instance at a time.

## Scope and upstream

The client targets a single AstrBot instance. Embedded WebUI top-level navigation stays on the tunnel origin, and Android exports one file at a time up to 256 MiB. Some plugin pages can require browser capabilities beyond the embedded WebView.

The upstream projects and relevant documents are [AstrBot](https://github.com/AstrBotDevs/AstrBot), [AstrBot Desktop](https://github.com/AstrBotDevs/AstrBot-desktop), the [official site](https://astrbot.app/), the upstream [EULA](https://github.com/AstrBotDevs/AstrBot/blob/master/EULA.md) and [project notice](https://github.com/AstrBotDevs/AstrBot/blob/master/FIRST_NOTICE.md). This client is independent of AstrBotDevs. The upstream implementation was reviewed at [AstrBot f37e158](https://github.com/AstrBotDevs/AstrBot/tree/f37e158dc1a5b5f2d90515a937e1c1aabde6b4ce) and [AstrBot Desktop 32b0e69](https://github.com/AstrBotDevs/AstrBot-desktop/tree/32b0e693ca865276f8162bab9fdf7ecb08d11fa9).

## License

This project is free and open-source under [AGPL-3.0-or-later](LICENSE). When distributing binaries, include the complete corresponding source, build instructions, [license](LICENSE), and [third-party notices](THIRD_PARTY_NOTICES.md). See the [privacy notice](PRIVACY.md).
