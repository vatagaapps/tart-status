<p align="center">
  <img src="Resources/AppIcon-preview.png" width="132" alt="TartStatus app icon">
</p>

<h1 align="center">TartStatus</h1>

<p align="center">
  Your Tart virtual machines, one click away.<br>
  A free, lightweight native macOS menu bar and desktop widget companion.
</p>

<p align="center">
  <a href="#installation">Installation</a> ·
  <a href="#features">Features</a> ·
  <a href="docs/guide.md">Guide</a> ·
  <a href="docs/roadmap.md">Roadmap</a> ·
  <a href="https://github.com/vatagaapps/tart-status/releases">Releases</a> ·
  <a href="README.ru.md">Русский</a>
</p>

<p align="center">
  <a href="https://github.com/vatagaapps/tart-status/releases"><img src="https://img.shields.io/github/v/release/vatagaapps/tart-status?include_prereleases&amp;label=source%20release&amp;color=16836b" alt="Latest source release"></a>
  <a href="https://github.com/vatagaapps/tart-status/actions/workflows/ci.yml"><img src="https://github.com/vatagaapps/tart-status/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI status"></a>
  <a href="#installation"><img src="https://img.shields.io/badge/macOS-14%2B%20%7C%20Apple%20Silicon-30363d" alt="macOS 14 and newer, Apple Silicon"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license"></a>
</p>

<p align="center">
  <a href="docs/media/vm-settings.png"><img src="docs/media/vm-settings.png" width="48%" alt="Virtual machine settings"></a>
  <a href="docs/media/create-vm.png"><img src="docs/media/create-vm.png" width="48%" alt="Create a virtual machine"></a>
</p>
<p align="center">
  <a href="docs/media/widget-preview.png"><img src="docs/media/widget-preview.png" width="360" alt="TartStatus desktop widget"></a>
</p>
<p align="center"><sub>TartStatus interface rendered with sample VM data.</sub></p>

Manage [Tart](https://tart.run/) virtual machines without switching to Terminal for routine tasks. Check a VM's status, start or stop it, configure resources, or connect to its screen. TartStatus uses Tart's existing virtual machines and CLI; it does not bundle another hypervisor.

<details>
<summary>Watch the interface demonstration</summary>

![TartStatus interface demonstration](docs/media/demo.gif)

</details>

## Features

### Control from the menu bar or desktop

- Monitor local VMs, including status and IP address when available.
- Start headless or with a graphical window, request graceful shutdown, or confirm a separate force stop.
- Use interactive widgets in small, medium and large sizes.
- Open Screen Sharing for a running VM with authorized guest-side access.

### Create and configure virtual machines

- Create or clone VMs from local machines, OCI images or an IPSW, as supported by Tart.
- Adjust CPU, memory and disk capacity; configure shared folders with read-only or explicit write access.
- Choose NAT or bridged networking per VM. View the VM's storage location and allocated disk size.

### Manage the VM lifecycle

- Opt in to VM suspension and resume on compatible configurations.
- Export stopped VMs to a local archive and import under a new name when supported by Tart.
- Launch TartStatus at login if enabled, without automatically starting virtual machines.
- Open settings, create a VM and refresh status with local keyboard shortcuts.

## Installation

TartStatus is currently available as a **source-only prerelease**. A signed and notarized binary is not available.

**Requirements:** Apple Silicon Mac, macOS 14 or later, Tart installed separately, a compatible full Xcode (16+), and XcodeGen. Some features depend on your Tart and macOS versions.

Build using your own Apple Developer Team with the appropriate App Groups capability:

```sh
git clone https://github.com/vatagaapps/tart-status.git
cd tart-status
brew install xcodegen
cp Developer.xcconfig.template Developer.xcconfig
```

Configure your Team ID and unique bundle identifier prefix in `Developer.xcconfig`, then generate and open the Xcode project:

```sh
xcodegen generate
open TartStatus.xcodeproj
```

[Full build and signing instructions](docs/build.md), including the ad hoc local development build, explain both the app and widget targets.

## Local by design

TartStatus manages local virtual machines through the Tart CLI. It includes no analytics or external tracking. Shared folders are read-only by default; force stop requires confirmation. VM startup is never automatic. macOS schedules WidgetKit refreshes.

Test newer workflows on a disposable VM before use with valuable data. The [user guide](docs/guide.md) covers networking, sleep compatibility, storage, backup and widget behavior.

## Documentation

- [Build and signing](docs/build.md)
- [User guide](docs/guide.md)
- [Roadmap](docs/roadmap.md)
- [Versioning](docs/versioning.md)
- [CI and automated checks](https://github.com/vatagaapps/tart-status/actions)

## Contributing

Bug reports and focused contributions are welcome. Include macOS and Tart versions, reproducible steps and synthetic VM names. Do not share VM disks, credentials, personal IP addresses or private shared-folder contents in public issues.

[Open an issue](https://github.com/vatagaapps/tart-status/issues) · [License](LICENSE)

TartStatus is MIT-licensed and independent of the Tart project. Tart is a separate dependency with its own [license](https://github.com/openai/tart/blob/main/LICENSE).
