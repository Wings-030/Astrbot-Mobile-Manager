# AstrBot Mobile Manager

[Simplified Chinese](README_zh.md) · [0.4.0 Beta release notes](docs/RELEASE_NOTES_0.4.0-beta.md#english) · [Downloads](https://github.com/Wings-030/Astrbot-Mobile-Manager/releases)

AstrBot Mobile Manager is an independent, unofficial iOS and Android client for managing an existing AstrBot deployment. It uses the official AstrBot API and connects over SSH, HTTPS, or HTTP on a private network.

## Screenshots

The four tabs on an iPhone in dark mode. The server address and account name have been replaced with sample values.

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/app-ios-overview.jpg" width="190" alt="Overview with server status, model shortcuts, and activity"><br><sub>Overview</sub></td>
    <td align="center"><img src="docs/screenshots/app-ios-configuration.jpg" width="190" alt="Configuration with profiles, providers, and system settings"><br><sub>Configuration</sub></td>
    <td align="center"><img src="docs/screenshots/app-ios-extensions.jpg" width="190" alt="Extensions with plugins, AI tools, and automation"><br><sub>Extensions</sub></td>
    <td align="center"><img src="docs/screenshots/app-ios-more.jpg" width="190" alt="More with servers, conversations, and maintenance"><br><sub>More</sub></td>
  </tr>
</table>

## What you can do

| Tab | Features |
| --- | --- |
| **Overview** | Check service status, CPU, memory, disk, and activity trends. Select a configuration profile and set its chat model or ordered fallback models. Customize the overview, open favorite plugin pages, and jump to the live log console. |
| **Configuration** | Manage profiles, model providers, messaging platforms, personas, sub-agents, conversation routes, and system settings. The dynamic editor groups fields and lets you search by label or key. |
| **Extensions** | Manage installed plugins and browse the marketplace. Search, favorite, pin, and reorder plugin pages. Manage MCP, Skills, commands, tools, knowledge bases, and scheduled jobs. |
| **More** | Switch servers, manage your account, and open chats, history, groups, projects, and workspace files. Manage backups, storage, updates, and dependencies. Choose a theme or enable reduced transparency. |

The log console supports live following, history, search, level filters, expandable stack traces, copying selected entries, and redacted ZIP export. Native chat supports streamed replies, stopping a run, attachments, and live voice. When the connection drops, Overview keeps the last readings and shows their timestamp.

## Install

| Platform | Package |
| --- | --- |
| **Android 7.0+ (API 24)** | Install the universal, debug-signed `app-debug.apk`. In-place upgrades require the same signing key and a compatible version code. |
| **iOS 15+** | Sign `astrbot-mobile-unsigned.ipa` with SideStore or Sideloadly, or configure signing in Xcode and build for your device. Changing the signing team or bundle ID can affect access to existing Keychain data. |

The `v0.4.0-beta` tag corresponds to project version `0.4.0-beta+4`. The tag workflow publishes both packages and the third-party notices after analysis, tests, and builds pass on both platforms. [GitHub Releases](https://github.com/Wings-030/Astrbot-Mobile-Manager/releases)

## Connect to AstrBot

1. Choose a connection method and make sure your phone can reach the endpoint.

   | Method | What to enter |
   | --- | --- |
   | **SSH** | The SSH host, port, username, and password or private key. The dashboard destination defaults to `127.0.0.1:6185` as seen from the SSH server. The account needs local TCP forwarding permission. OpenSSH controls this with `AllowTcpForwarding` and `PermitOpen`. |
   | **HTTPS** | The dashboard or reverse-proxy origin, such as `https://bot.example.com`. For a private certificate, enter its SHA-256 fingerprint after verifying it independently. |
   | **Private-network HTTP** | A literal private IP address, such as `http://192.168.1.10:6185`. Confirm that you control the network. |

2. Save and connect. For SSH, check the displayed SHA-256 host-key fingerprint against a trusted copy. For example, the server command `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub -E sha256` prints the Ed25519 fingerprint.
3. Open **Overview** and sign in with your AstrBot dashboard credentials. Enter the six-digit TOTP code if your account requires it.
4. Manage saved profiles from **More → Server**. If the SSH host key changes, verify the new fingerprint before resetting it in the server details. If a pinned HTTPS certificate changes, verify the new fingerprint and update the saved configuration.

SSH forwards dashboard requests through an IPv4 loopback listener on the phone, so the dashboard port can stay private. SSH encrypts traffic between the phone and the SSH server. If AstrBot runs on a separate host, the last leg uses that network's HTTP connection.

The app stores the native dashboard token in encrypted storage for each instance. It checks the connection and dashboard session on return to the foreground and reconnects when needed. OS suspension can interrupt an in-flight stream. Use **More → Account → Sign out** to clear the saved sign-in for the active instance. [Privacy notice](PRIVACY.md)

### Official WebUI and plugin pages

Open the official dashboard from **More** or find plugin-defined pages under **Extensions → Plugin Pages**. SSH opens WebUI in an embedded browser over the existing tunnel, with a separate WebUI sign-in. HTTPS profiles using a system-trusted certificate open it in your system browser. Fingerprint-pinned HTTPS and private-network HTTP support the native dashboard.

Embedded WebUI navigation stays on the tunnel origin. Some plugin pages depend on browser capabilities beyond the embedded WebView. On Android, embedded WebUI exports one file at a time, up to 256 MiB.

## Build and test

Use Flutter **3.50.1** with Dart **3.14**. Android builds need JDK 21, Android SDK platforms 35 and 36, Build Tools 36.0.0, NDK 28.2.13676358, and CMake 3.22.1. Build iOS on macOS with Xcode.

```sh
flutter pub get --enforce-lockfile
flutter analyze --no-pub --no-fatal-infos
flutter test --no-pub
flutter build apk --debug --no-pub -t lib/main.dart
```

The APK is at `build/app/outputs/flutter-apk/app-debug.apk`. To include the loopback SSH integration test, install Paramiko 5.1.0 and set `ASTRBOT_SSH_TEST=1` before running the tests.

```sh
flutter precache --ios
flutter build ios --release --no-codesign --no-pub -t lib/main.dart
python3 tool/package_ipa.py build/ios/iphoneos/Runner.app build/astrbot-mobile-unsigned.ipa
```

To build both packages in GitHub Actions, run **Mobile build and release** on your branch and download the workflow artifacts. Platform Test Preview builds also use the live entry point, `lib/main.dart`. **UI Preview Build** uses offline sample data from `lib/main_preview.dart`.

## Compatibility

- The SDK targets AstrBot v4.30.3. Available management actions depend on server version, permissions, and installed plugins. [Pinned AstrBot source](https://github.com/AstrBotDevs/AstrBot/tree/4942cf36c7f00f369486e58caff35780250d9b9f)
- The native interface is in Simplified Chinese. AstrBot controls the language and appearance of its WebUI.
- Multiple server profiles can be saved, with one active connection at a time.
- The UI/UX V2 records cover code-level checks, controlled Android scenarios, and remaining device and server checks. [Development and verification records](docs/archive/ui-ux-v2/README.md)

## License and upstream

Distributed under [AGPL-3.0-or-later](LICENSE). Binary distributions must include the complete corresponding source, build instructions, license, and [third-party notices](THIRD_PARTY_NOTICES.md).

The project uses the official AstrBot API and launcher artwork from AstrBot Desktop. [AstrBot](https://github.com/AstrBotDevs/AstrBot) · [Official site](https://astrbot.app/) · [Upstream EULA](https://github.com/AstrBotDevs/AstrBot/blob/master/EULA.md) · [Upstream project notice](https://github.com/AstrBotDevs/AstrBot/blob/master/FIRST_NOTICE.md) · [Artwork source](https://github.com/AstrBotDevs/AstrBot-desktop/tree/32b0e693ca865276f8162bab9fdf7ecb08d11fa9)
