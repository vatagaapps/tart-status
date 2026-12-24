# Build TartStatus from source

[Русский](build.ru.md) · [README](../README.md) · [User guide](guide.md)

Requirements: Apple Silicon Mac, macOS 14 or later, a compatible full Xcode (16+), XcodeGen, and Tart installed separately. Recent Tart features depend on the installed Tart and macOS versions.

Build and sign with your own Apple Developer Team that supports App Groups.

1. Open Xcode → Settings → Accounts and add your own Apple account. Select your development team and install/create an appropriate Apple Development certificate if needed.
2. Clone the repository, then prepare a local signing configuration:

```sh
git clone https://github.com/vatagaapps/tart-status.git
cd tart-status
brew install xcodegen
cp Developer.xcconfig.template Developer.xcconfig
```

3. Edit `Developer.xcconfig`: replace `YOUR_TEAM_ID` with your own Team ID and change `TART_PREFIX` to a unique reverse-DNS identifier. This file is ignored by Git. Do not commit credentials or signing material.
4. Generate and open the project:

```sh
xcodegen generate
open TartStatus.xcodeproj
```

5. In Xcode, confirm automatic signing with your team for **both TartStatus and TartStatusWidget**. Both targets must use the same App Group (`TEAMID.<your-prefix>.shared`). Register/authorize this group for your team if required. Select the TartStatus scheme and use Product → Run. A free Personal Team may not support all required capabilities; use the appropriate Apple Developer membership for the signed widget.
6. Alternatively, from Terminal run `./build.sh` with your local config and open the result:

```sh
./build.sh
open build/Build/Products/Release/TartStatus.app
```

Source distribution only. Signing, provisioning, and notarization of binaries are managed by the developer distributing them.

For an ad hoc local development build (not a distributed release):

```sh
./build-local.sh "$HOME/Desktop/TartStatus-local-1.2.0-alpha.5"
```

Open the application and look for its status item in the menu bar. Add the widget using macOS Edit Widgets. The production widget uses App Groups and requires appropriate signing for both targets. The local build uses a restricted file-based mailbox instead; WidgetKit behavior must be verified on the target Mac.
