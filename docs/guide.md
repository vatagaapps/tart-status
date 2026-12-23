# TartStatus user guide

[На русском](guide.ru.md) · [README](../README.md)

## Usage

Open Settings from the menu bar and select General or VM Settings. The round + button at the right of the toolbar opens the VM creation dialog. Clone a stopped local VM, use an OCI image, or create a macOS VM from an IPSW. Names are never overwritten; a new VM does not start automatically.

Choose host folders using Finder. The default is read-only; write access must be explicitly enabled. Both launch modes use the saved profile. Shared folders appear under `/Volumes/My Shared Files` in macOS guests. CPU, RAM and disk growth are editable only while the VM is stopped. The reported allocated disk size is not necessarily reclaimable space because APFS clones can share blocks.

Enable sleep mode explicitly, then start the VM headless. If the manager is restarted while a VM is running, sleep is unavailable for that running session; a previously verified saved state can still be resumed. Screen Sharing requires authorized access already configured inside the guest; TartStatus does not enable it or open ports. Backup archives exclude shared host folder contents and launch profiles.

Local keyboard shortcuts: Command-, (Settings), Command-N (New VM), Command-R (Refresh). Escape retains its standard behavior. No global hotkeys or forced-shutdown shortcuts. The optional launch-at-login setting starts only the manager, not any VM, and defaults to off.

## Widgets and resource usage

The small widget shows one VM, its status and IP when available. Medium shows up to two; large up to four with configured CPU, RAM and disk capacity. The selected VM is first; VMs are otherwise sorted by name. Those configuration values are not live resource usage.

The manager polls Tart approximately every five seconds after the previous check, caches IP lookups up to 30 seconds and writes state snapshots on changes or once per minute. The widget displays the last snapshot and macOS schedules its own refreshes. If the manager is closed, the last snapshot remains; the refresh button opens the manager and requests a check. Stale snapshots are flagged after an hour. Widget commands are validated, time-limited and acknowledged by the manager.

Read-only CLI helpers have timeouts and bounded output; the long-running Tart process is not killed by the manager exiting. Use Terminal to diagnose unexpected Tart process failures.

## Test on a disposable VM

1. Compare menu and widget state with `tart list --source local --format json`, including after external status changes.
2. Test headless and graphical starts with the same saved folder profile; confirm the chosen launch mode and running status.
3. Cancel a shutdown confirmation and verify the VM is still running.
4. Save guest work, request graceful shutdown and check menu, widget and CLI status. Test force stop only on a disposable guest.
5. Quit the manager and use the widget refresh button to check relaunch and state updates.

## Safety and limitations

- Use a disposable VM to test changes before managing valuable workloads. VM startup is never automatic.
- The manager runs outside App Sandbox to invoke the Tart CLI; the widget remains sandboxed. No analytics or external tracking are implemented.
- Graceful shutdown requires the Tart Guest Agent and a configured non-interactive guest shutdown command. No automatic forced fallback.
- A bridged network may expose a guest to the LAN or bypass host VPN routing. Network changes apply at the next launch.
- Sleep mode is limited to verified headless macOS guests, NAT and no shared folders. Unverified saved state is not cold-booted automatically.
- Backups require a stopped VM and a trusted destination. Do not run or edit the VM concurrently from the CLI while exporting. VM migration between volumes is not implemented.
- macOS controls WidgetKit refresh scheduling; snapshots can lag behind the menu bar. The menu bar polls the local Tart CLI.

## Automated checks

The macOS CI workflow checks both targets and runs eight synthetic test suites on an Apple Silicon runner. It builds the Release app and widget without signing, secrets, or real VM operations. Run the same checks locally:

```sh
bash scripts/test-ci.sh
bash scripts/test-ci.sh --build
```

The second command also requires XcodeGen. Host-specific behavior (such as actual Tart commands and WidgetKit refreshes) still needs testing on a disposable VM.
