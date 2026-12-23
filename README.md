# TartStatus

A free, lightweight, native macOS companion for [Tart](https://tart.run/). Manage virtual machines from the menu bar, desktop widgets and a single settings window.

[Документация на русском](README.ru.md) · [Roadmap](docs/roadmap.md) · [Versioning](docs/versioning.md) · [License](LICENSE)

**[Latest source release: 1.2.0-alpha.5](https://github.com/vatagaapps/tart-status/releases/tag/v1.2.0-alpha.5)** · Apple Silicon · macOS 14+ · Prerelease

## Interface preview

TartStatus interface rendered with sample VM data.

![TartStatus interface demonstration](docs/media/demo.gif)

[VM settings](docs/media/vm-settings.png) · [Create a VM](docs/media/create-vm.png) · [Widget preview](docs/media/widget-preview.png)

## Features

- Monitor local Tart VMs from the menu bar and small, medium or large desktop widgets.
- Start headless or with a window; request graceful shutdown. Force stop is a separate confirmed action.
- Configure CPU, RAM, disk growth, and shared folders per VM; folders are read-only by default.
- Create or clone VMs with explicit settings and no automatic startup.
- Configure NAT or bridged networking. View storage location and allocated disk size.
- Open Screen Sharing for a running VM that already has authorized sharing enabled.
- Opt in to VM suspension and resume under conservative compatibility checks; no automatic sleep.
- Export stopped VMs to a local archive and import under a new name when supported by Tart.
- Optional manager login item and local keyboard shortcuts.

## Build from source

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

## Documentation and checks

[User guide](docs/guide.md) · [Roadmap](docs/roadmap.md) · [Versioning](docs/versioning.md) · [CI](https://github.com/vatagaapps/tart-status/actions)

VMs are never started automatically. Test new workflows on a disposable guest before using valuable data. See the user guide for compatibility, networking, suspension, backup and widget behavior.

## Contributing

Bug reports and focused contributions are welcome. Please include macOS and Tart versions and reproduction steps, using synthetic VM names and removing private data. Do not include VM disks, passwords, credentials, personal IP addresses or shared folder contents in issues.

## License

MIT. Tart is a separate dependency with its own [license](https://github.com/openai/tart/blob/main/LICENSE). This project is not affiliated with Tart's maintainers.
