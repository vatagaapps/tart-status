# TartStatus roadmap

[На русском](roadmap.ru.md)

## Implemented in 1.2.0-alpha.5

- Menu bar and desktop widget: local VM status, start with or without a window, graceful shutdown and separately confirmed force stop.
- VM creation and cloning, CPU/RAM/disk growth, and per-VM shared folders.
- Per-VM NAT and bridged network profiles with explicit host interface selection. Settings apply at the next launch.
- Screen Sharing for running headless VMs when authorized sharing is already configured in the guest; no VM restart or public ports required.
- VM location, Reveal in Finder, allocated disk size and host volume free space.
- Opt-in suspend/resume for verified headless macOS VMs with NAT and no shared folders.
- Stopped-VM backup/export and safe import under a new name, where supported by Tart.
- Local shortcuts: Command-, for settings, Command-N for creation, Command-R for refresh.
- English and Russian interfaces, optional manager login item, and source-build signing template.

These features are implemented, not all fully validated on physical hosts. The project remains alpha-quality.

## Validation and hardening

- Exercise suspension/resume, backup restoration and bridged networking on disposable VMs; check VPN routing and potential shared-folder support before relaxing restrictions.
- Verify widgets and signing with a developer-owned App Group on supported macOS versions.
- Test force stop only on a disposable VM and improve diagnostics for failures. Confirm accessible keyboard navigation.

## Future features

- Migrate stopped VMs with their disks and configuration to another volume, preserving the source until a verified copy boots successfully. Validate destination space, filesystem and Tart compatibility.
- Optional Softnet and additional network interfaces, where supported, after privilege and security review.
- Display resolution, audio, clipboard, ISO and additional disk settings with explicit access permissions.
- OCI/IPSW image library: discover and cache trusted images, display sizes and clean up only after confirmation.
- Safe rename and deletion with explicit confirmation and stopped-state checks.
- Real CPU, memory and I/O metrics (distinct from configured resource allocations), Tart compatibility information, and bounded diagnostics.
- Optional provisioning and Packer/Orchard or registry integration when use cases justify them.

No destructive or automatic migration is planned without safeguards. Feature availability depends on installed Tart and macOS versions.
