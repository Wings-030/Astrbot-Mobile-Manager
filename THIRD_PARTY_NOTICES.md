# Third-party notices

AstrBot Mobile Manager is licensed under [AGPL-3.0-or-later](LICENSE). The app connects to a separate AstrBot deployment over SSH or a direct connection. Its WebUI entry opens the deployment's own dashboard. AstrBot, AstrBot Desktop and their source code, branding and web assets remain with their respective owners. See the [AstrBot license](https://github.com/AstrBotDevs/AstrBot/blob/master/LICENSE) and [AstrBot Desktop license](https://github.com/AstrBotDevs/AstrBot-desktop/blob/main/LICENSE).

## Flutter project template

Android and iOS project scaffolding originates from the Flutter 3.50.1 application template. Copyright 2014 The Flutter Authors. The Flutter SDK and template are provided under the [BSD 3-Clause license](https://github.com/flutter/flutter/blob/ae9b586f34a8443573f82ef57c3bf914a908cbf7/LICENSE).

## AstrBot API specification

The vendored OpenAPI specification comes from AstrBot v4.30.3 and is distributed under its upstream AGPL license. [Specification](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/openspec/openapi-v1.yaml) · [License](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/LICENSE)

The Simplified Chinese and English configuration metadata dictionaries are copied from the same upstream revision under the AGPL. [Chinese metadata](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/i18n/locales/zh-CN/features/config-metadata.json) · [English metadata](https://github.com/AstrBotDevs/AstrBot/blob/4942cf36c7f00f369486e58caff35780250d9b9f/dashboard/src/i18n/locales/en-US/features/config-metadata.json)

## Launcher artwork

The Android and iOS launcher assets are resized copies of AstrBotDevs' [AstrBot Desktop application icon](https://github.com/AstrBotDevs/AstrBot-desktop/blob/32b0e693ca865276f8162bab9fdf7ecb08d11fa9/src-tauri/icons/icon.png). These are the default resources for both local and CI builds. See the [upstream license](https://github.com/AstrBotDevs/AstrBot-desktop/blob/32b0e693ca865276f8162bab9fdf7ecb08d11fa9/LICENSE). AstrBot Mobile Manager identifies itself as an independent community client.

Before distributing a build publicly with this artwork, confirm the permitted use with AstrBotDevs, or replace it with independently created artwork. Include this notice with distributed builds.

## App dependencies

The exact versions and hashes of the Dart packages are recorded in [pubspec.lock](pubspec.lock). Each package retains its original license and attribution, which Flutter also includes in its generated in-app license notices.

| Direct runtime dependency | License | Primary source |
| --- | --- | --- |
| Flutter, Material UI | BSD-3-Clause | [Flutter](https://github.com/flutter/flutter/blob/ae9b586f34a8443573f82ef57c3bf914a908cbf7/LICENSE), [material_ui](https://pub.dev/packages/material_ui/versions/1.11.1/license) |
| Cupertino UI | BSD-3-Clause | [cupertino_ui](https://pub.dev/packages/cupertino_ui/versions/1.1.7/license) |
| Cupertino Icons | MIT | [cupertino_icons](https://pub.dev/packages/cupertino_icons/versions/1.0.9/license) |
| dartssh2 | MIT | [dartssh2](https://pub.dev/packages/dartssh2/versions/4.2.0/license) |
| Dio | MIT | [dio](https://pub.dev/packages/dio/versions/5.11.1/license) |
| crypto | BSD-3-Clause | [Dart crypto](https://pub.dev/packages/crypto/versions/3.0.8/license) |
| Pointy Castle | MIT | [pointycastle](https://pub.dev/packages/pointycastle/versions/4.0.0/license) |
| Record | BSD-3-Clause | [record](https://pub.dev/packages/record/versions/7.2.0/license) |
| Audioplayers | MIT | [audioplayers](https://pub.dev/packages/audioplayers/versions/6.8.1/license) |
| flutter_secure_storage | BSD-3-Clause | [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage/versions/11.2.0/license) |
| file_selector | BSD-3-Clause | [file_selector](https://pub.dev/packages/file_selector/versions/1.1.0/license) |
| Drift | MIT | [drift](https://pub.dev/packages/drift/versions/2.35.3/license) |
| Path provider | BSD-3-Clause | [path_provider](https://pub.dev/packages/path_provider/versions/2.1.6/license) |
| Dart QR | BSD-3-Clause | [qr](https://pub.dev/packages/qr/versions/4.0.1/license) |
| shared_preferences | BSD-3-Clause | [shared_preferences](https://pub.dev/packages/shared_preferences/versions/2.5.6/license) |
| url_launcher | BSD-3-Clause | [url_launcher](https://pub.dev/packages/url_launcher/versions/6.3.3/license) |
| webview_flutter and its Android and WKWebView implementations | BSD-3-Clause | [Flutter WebView packages](https://github.com/flutter/packages/tree/main/packages/webview_flutter) |

The locked Dart package licenses were reviewed. The additional license families found include BSD-2-Clause (e.g. asn1lib), MIT (e.g. pinenacl and Pointy Castle), and Apache-2.0 (e.g. material_color_utilities and portions of file_selector_android). These permissive terms are compatible with the project's AGPL v3 distribution when their notice conditions are preserved. Flutter engine and font components carry separate notices bundled by the Flutter tooling.

The local database uses [sqlite3 for Dart 3.9.2](https://pub.dev/packages/sqlite3/versions/3.9.2/license) under the MIT License. The [SQLite engine](https://www.sqlite.org/copyright.html) is in the public domain.

macOS/Xcode, WebKit, the Android SDK and system WebView come from their respective platform vendors. The build uses the Gradle toolchain and AndroidX libraries under their published terms. The SDK generation tool uses [OpenAPI Generator 7.17.0](https://github.com/OpenAPITools/openapi-generator/blob/v7.17.0/LICENSE) under Apache-2.0. Paramiko and its dependencies run in a test-only Python subprocess. See [Paramiko's license](https://github.com/paramiko/paramiko/blob/main/LICENSE).

## Flutter template license text

```text
Copyright 2014 The Flutter Authors. All rights reserved.

Redistribution and use in source and binary forms, with or without modification,
are permitted provided that the following conditions are met:

    * Redistributions of source code must retain the above copyright
      notice, this list of conditions and the following disclaimer.
    * Redistributions in binary form must reproduce the above
      copyright notice, this list of conditions and the following
      disclaimer in the documentation and/or other materials provided
      with the distribution.
    * Neither the name of Google Inc. nor the names of its
      contributors may be used to endorse or promote products derived
      from this software without specific prior written permission.

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND
ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE LIABLE FOR
ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
(INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON
ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
(INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
```
