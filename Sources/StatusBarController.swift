import AppKit
import SwiftUI
import Combine

/// Application-local commands only. No global event taps or registered hotkeys.
enum TartShortcut: CaseIterable {
    case settings, create, refresh

    var key: String {
        switch self {
        case .settings: return ","
        case .create: return "n"
        case .refresh: return "r"
        }
    }

    static func match(characters: String?, modifiers: NSEvent.ModifierFlags) -> Self? {
        let relevant: NSEvent.ModifierFlags = [.command, .option, .control, .shift, .function]
        guard modifiers.intersection(relevant) == .command,
              let key = characters?.lowercased() else { return nil }
        return allCases.first { $0.key == key }
    }
}

@MainActor
final class StatusBarController: NSObject, NSApplicationDelegate, NSMenuDelegate, NSToolbarDelegate {
    private let monitor = Monitor.shared
    private var statusItem: NSStatusItem?
    private var menu: NSMenu?
    private var settingsWindow: NSWindow?
    private let settingsSelection = SettingsSelection()
    private var subscriptions = Set<AnyCancellable>()
    private static let tabsItem = NSToolbarItem.Identifier("settings.tabs")
    private weak var tabControl: NSSegmentedControl?
    private static let createItem = NSToolbarItem.Identifier("settings.create")
    private weak var createButton: NSButton?
    private var localShortcutMonitor: Any?


    func applicationDidFinishLaunching(_ notification: Notification) {
        guard statusItem == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: 44)
        item.behavior = []
        item.isVisible = true
        item.button?.imagePosition = .imageLeft
        let nativeMenu = NSMenu()
        nativeMenu.delegate = self
        nativeMenu.autoenablesItems = false
        item.menu = nativeMenu
        statusItem = item
        menu = nativeMenu
        updateLabel()
        installLocalShortcuts()
        monitor.$machines.combineLatest(monitor.$listError).sink { [weak self] _, _ in
            Task { @MainActor in self?.updateLabel() }
        }.store(in: &subscriptions)
        monitor.$maintenance.sink { [weak self] value in
            Task { @MainActor in self?.createButton?.isEnabled = value == nil }
        }.store(in: &subscriptions)
        monitor.$language.sink { [weak self] _ in
            Task { @MainActor in self?.updateLabel() }
        }.store(in: &subscriptions)
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let token = localShortcutMonitor {
            NSEvent.removeMonitor(token)
            localShortcutMonitor = nil
        }
    }

    private func installLocalShortcuts() {
        guard localShortcutMonitor == nil else { return }
        localShortcutMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // AppKit calls local event monitors on the main thread. Only pass
            // Sendable key data through the actor boundary (not NSEvent itself).
            let characters = event.charactersIgnoringModifiers
            let modifiers = event.modifierFlags
            let repeated = event.isARepeat
            let handled = MainActor.assumeIsolated {
                guard let self, NSApp.isActive,
                      NSApp.modalWindow == nil, self.settingsWindow?.attachedSheet == nil,
                      !self.settingsSelection.showingCreator,
                      let shortcut = TartShortcut.match(characters: characters, modifiers: modifiers)
                else { return false }
                if !repeated { self.performShortcut(shortcut) }
                return true
            }
            return handled ? nil : event
        }
    }

    private func performShortcut(_ shortcut: TartShortcut) {
        switch shortcut {
        case .settings:
            showSettings(tab: "general")
        case .create:
            guard monitor.maintenance == nil, !settingsSelection.showingCreator else { return }
            // Preserve the current tab on an already visible settings window.
            if settingsWindow?.isVisible != true { showSettings(tab: "general") }
            settingsSelection.showingCreator = true
        case .refresh:
            Task { @MainActor in
                await monitor.refresh(forceIP: true)
                monitor.updateWidget()
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    private func updateLabel() {
        guard let button = statusItem?.button else { return }
        let count = monitor.machines.filter(\.running).count
        let symbol = monitor.listError == nil ? "desktopcomputer" : "exclamationmark.triangle"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Tart Status")
        image?.isTemplate = true
        button.image = image
        button.title = monitor.listError == nil && count > 0 ? String(count) : ""
        button.toolTip = L10n.format("Tart Status · %@ запущено", String(count))
        settingsWindow?.title = L10n.text("Настройки Tart Status")
        updateToolbarLabels()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let version = Bundle.main.object(forInfoDictionaryKey: "TartReleaseVersion") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        menu.addItem(informational("Tart Status v\(version)"))
        menu.addItem(.separator())
        if let error = monitor.listError { menu.addItem(informational(error)) }
        else if monitor.loading { menu.addItem(informational(L10n.text("Загрузка…"))) }
        else if monitor.machines.isEmpty { menu.addItem(informational(L10n.text("Локальных ВМ нет"))) }
        else {
            for vm in monitor.machines {
                let parent = NSMenuItem(title: "\(vm.name) · \(vm.status)", action: nil, keyEquivalent: "")
                let items = NSMenu()
                items.autoenablesItems = false
                if monitor.maintenance != nil || monitor.pending[vm.name] != nil {
                    items.addItem(informational(L10n.text("Выполняется…")))
                } else if vm.running {
                    items.addItem(action(L10n.text("Подключиться к экрану"), tag: 11, name: vm.name))
                    if monitor.canSuspend(vm) {
                        items.addItem(action(L10n.text("Приостановить"), tag: 9, name: vm.name))
                    }
                    items.addItem(action(L10n.text("Стоп"), tag: 3, name: vm.name))
                    items.addItem(action(L10n.text("Аварийный стоп…"), tag: 4, name: vm.name))
                } else if vm.state.lowercased() == "suspended" {
                    if monitor.canResume(vm) {
                        items.addItem(action(L10n.text("Возобновить"), tag: 10, name: vm.name))
                    } else {
                        items.addItem(informational(L10n.text("Возобновление недоступно: параметры запуска неизвестны.")))
                    }
                } else if vm.state.lowercased() == "stopped" {
                    items.addItem(action(L10n.text("Старт"), tag: 1, name: vm.name))
                    if !monitor.profile(for: vm.name).suspendable {
                        items.addItem(action(L10n.text("Старт с GUI"), tag: 2, name: vm.name))
                    } else {
                        items.addItem(informational(L10n.text("Запуск без окна для режима сна")))
                    }
                } else {
                    items.addItem(informational(L10n.text("Статус неизвестен")))
                }
                if let ip = vm.ip { items.addItem(informational(ip)) }
                parent.submenu = items
                menu.addItem(parent)
            }
        }
        if let error = monitor.actionError { menu.addItem(informational(error)) }
        if monitor.storageError { menu.addItem(informational(L10n.text("Ошибка записи состояния виджета"))) }
        menu.addItem(.separator())
        menu.addItem(action(L10n.text("Настройки"), tag: 8, shortcut: .settings))
        menu.addItem(action(L10n.text("Обновить"), tag: 6, shortcut: .refresh))
        let quit = action(L10n.text("Выйти"), tag: 7)
        quit.isEnabled = monitor.maintenance == nil
        if !quit.isEnabled { quit.toolTip = L10n.text("Дождитесь завершения операции с ВМ.") }
        menu.addItem(quit)
    }

    private func informational(_ title: String) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        return item
    }

    private func action(_ title: String, tag: Int, name: String? = nil, shortcut: TartShortcut? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: #selector(handleMenu(_:)), keyEquivalent: shortcut?.key ?? "")
        item.target = self
        item.tag = tag
        item.representedObject = name
        return item
    }

    @objc private func handleMenu(_ sender: NSMenuItem) {
        let tag = sender.tag
        let name = sender.representedObject as? String
        // Leave the menu tracking loop before showing an alert/window.
        Task { @MainActor in
            switch tag {
            case 8: performShortcut(.settings)
            case 6: performShortcut(.refresh)
            case 7: NSApplication.shared.terminate(nil)
            case 9:
                if let name { await monitor.suspendVM(name) }
            case 10:
                guard let name else { return }
                await monitor.refresh()
                guard let vm = monitor.machines.first(where: { $0.name == name }), monitor.canResume(vm) else { return }
                monitor.toggle(vm)
            case 11:
                if let name { await monitor.openScreen(name) }
            case 1, 2, 3, 4:
                guard let name else { return }
                await monitor.refresh()
                guard let vm = monitor.machines.first(where: { $0.name == name }) else { return }
                if tag == 1 || tag == 2 {
                    guard !vm.running else { return }
                    monitor.toggle(vm, graphics: tag == 2)
                } else {
                    guard vm.running else { return }
                    _ = await monitor.confirmStop(name: name, force: tag == 4)
                }
            default: break
            }
        }
    }

    // AppKit owns the native toolbar, not the SwiftUI content area.
    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [Self.tabsItem, .flexibleSpace, Self.createItem]
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.flexibleSpace, Self.tabsItem, .flexibleSpace, Self.createItem]
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        let item = NSToolbarItem(itemIdentifier: identifier)
        if identifier == Self.createItem {
            let title = L10n.text("Добавить виртуальную машину")
            let button = NSButton(image: NSImage(systemSymbolName: "plus", accessibilityDescription: title) ?? NSImage(),
                                  target: self, action: #selector(openCreator(_:)))
            button.bezelStyle = .circular
            button.imagePosition = .imageOnly
            button.setAccessibilityLabel(title)
            button.toolTip = "\(title) (⌘N)"
            button.isEnabled = monitor.maintenance == nil
            button.sizeToFit()
            item.view = button
            item.paletteLabel = title
            item.toolTip = title
            createButton = button
        } else if identifier == Self.tabsItem {
            // A native segmented control renders with the current OS appearance,
            // rather than the old icon-and-caption toolbar item layout.
            let tabs = NSSegmentedControl(labels: [L10n.text("Общие"), L10n.text("Настройки ВМ")],
                                          trackingMode: .selectOne, target: self,
                                          action: #selector(selectSettingsTab(_:)))
            tabs.segmentStyle = .automatic
            tabs.controlSize = .large
            tabs.setWidth(125, forSegment: 0)
            tabs.setWidth(155, forSegment: 1)
            tabs.selectedSegment = settingsSelection.tab == "resources" ? 1 : 0
            tabs.sizeToFit()
            item.view = tabs
            item.paletteLabel = L10n.text("Настройки")
            tabControl = tabs
        } else {
            return nil
        }
        return item
    }

    private func updateToolbarLabels() {
        for item in settingsWindow?.toolbar?.items ?? [] {
            switch item.itemIdentifier {
            case Self.tabsItem:
                tabControl?.setLabel(L10n.text("Общие"), forSegment: 0)
                tabControl?.setLabel(L10n.text("Настройки ВМ"), forSegment: 1)
                item.paletteLabel = L10n.text("Настройки")
            case Self.createItem:
                let title = L10n.text("Добавить виртуальную машину")
                item.paletteLabel = title
                item.toolTip = title
                createButton?.toolTip = "\(title) (⌘N)"
                createButton?.setAccessibilityLabel(title)
            default: break
            }
        }
    }

    @objc private func selectSettingsTab(_ sender: NSSegmentedControl) {
        settingsSelection.tab = sender.selectedSegment == 1 ? "resources" : "general"
    }

    @objc private func openCreator(_ sender: NSButton) {
        performShortcut(.create)
    }

    private func showSettings(tab: String) {
        settingsSelection.tab = tab
        if settingsWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 540),
                                  styleMask: [.titled, .closable, .miniaturizable],
                                  backing: .buffered, defer: false)
            window.title = L10n.text("Настройки Tart Status")
            window.isReleasedWhenClosed = false
            window.contentViewController = NSHostingController(rootView: ManagementTabs(monitor: monitor, selection: settingsSelection))
            let toolbar = NSToolbar(identifier: "TartStatus.SettingsToolbar")
            toolbar.delegate = self
            toolbar.allowsUserCustomization = false
            toolbar.autosavesConfiguration = false
            toolbar.displayMode = .iconOnly
            toolbar.centeredItemIdentifiers = [Self.tabsItem]
            window.toolbarStyle = .unified
            window.titleVisibility = .hidden
            window.toolbar = toolbar
            window.contentMinSize = NSSize(width: 720, height: 540)
            window.contentMaxSize = NSSize(width: 720, height: 540)
            window.setContentSize(NSSize(width: 720, height: 540))
            window.center()
            settingsWindow = window
        }
        tabControl?.selectedSegment = tab == "resources" ? 1 : 0
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
}
