import AppKit
import Carbon.HIToolbox
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {

    private let hotKey = GlobalHotKey()
    private let overlay = CaptureOverlayController()
    private let onboarding = OnboardingWindowController()
    private let exporter = ShotExporter()
    private let permission = ScreenPermissionService()
    private var statusItem: NSStatusItem!
    private var statusMenu: NSMenu!
    private var hotKeyMenu: NSMenu!
    private var permissionItem: NSMenuItem!
    private var launchItem: NSMenuItem!
    private var presetIndex = 0

    private struct HotKeyPreset {
        let title: String
        let keyCode: UInt32
        let carbonModifiers: UInt32
        let displayModifiers: NSEvent.ModifierFlags
    }

    private let presets: [HotKeyPreset] = [
        HotKeyPreset(
            title: "⌥⌘A",
            keyCode: UInt32(kVK_ANSI_A),
            carbonModifiers: UInt32(cmdKey | optionKey),
            displayModifiers: [.command, .option]
        ),
        HotKeyPreset(
            title: "⌃⌘A",
            keyCode: UInt32(kVK_ANSI_A),
            carbonModifiers: UInt32(cmdKey | controlKey),
            displayModifiers: [.command, .control]
        ),
        HotKeyPreset(
            title: "⌥⇧A",
            keyCode: UInt32(kVK_ANSI_A),
            carbonModifiers: UInt32(optionKey | shiftKey),
            displayModifiers: [.option, .shift]
        )
    ]

    func applicationDidFinishLaunching(_ notification: Notification) {
        overlay.onPermissionRequired = { [weak self] in self?.showOnboarding() }

        let saved = UserDefaults.standard.integer(forKey: "hotkeyPreset")
        presetIndex = (0..<presets.count).contains(saved) ? saved : 0

        setupStatusItem()
        setupHotKey()

        if !permission.isGranted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                Task { @MainActor in self.showOnboarding() }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey.unregister()
    }

    // MARK: - Menu

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            // A small swallow: the forked tail doubles as a pair of scissors.
            let swallow = NSImage(named: "MenuBarSwallow")
            swallow?.isTemplate = true
            if let swallow {
                button.image = swallow
            } else {
                let fallback = NSImage(systemSymbolName: "viewfinder", accessibilityDescription: "Swallow")
                fallback?.isTemplate = true
                button.image = fallback
            }
            button.setAccessibilityLabel("Swallow 截图")
            button.toolTip = "Swallow 截图 (\(presets[presetIndex].title))"
        }

        let menu = NSMenu()
        menu.delegate = self

        let captureItem = NSMenuItem(title: "截图", action: #selector(captureAction), keyEquivalent: "")
        captureItem.target = self
        menu.addItem(captureItem)

        let folderItem = NSMenuItem(title: "打开截图文件夹", action: #selector(openFolderAction), keyEquivalent: "")
        folderItem.target = self
        menu.addItem(folderItem)

        permissionItem = NSMenuItem(title: "屏幕录制权限…", action: #selector(permissionAction), keyEquivalent: "")
        permissionItem.target = self
        menu.addItem(permissionItem)

        menu.addItem(.separator())

        let hotKeyRoot = NSMenuItem(title: "快捷键", action: nil, keyEquivalent: "")
        hotKeyMenu = NSMenu()
        for (index, preset) in presets.enumerated() {
            let item = NSMenuItem(title: preset.title, action: #selector(selectPreset(_:)), keyEquivalent: "")
            item.tag = index
            item.target = self
            hotKeyMenu.addItem(item)
        }
        hotKeyRoot.submenu = hotKeyMenu
        menu.addItem(hotKeyRoot)

        launchItem = NSMenuItem(title: "开机启动", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        launchItem.target = self
        menu.addItem(launchItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 Swallow", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.keyEquivalentModifierMask = [.command]
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        statusMenu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        permissionItem.title = permission.isGranted ? "屏幕录制权限：已授权" : "屏幕录制权限：未授权"
        launchItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        for (index, item) in hotKeyMenu.items.enumerated() {
            item.state = index == presetIndex ? .on : .off
        }
        if let captureItem = statusMenu.items.first {
            captureItem.title = "截图 (\(presets[presetIndex].title))"
        }
    }

    // MARK: - Hotkey

    private func setupHotKey() {
        hotKey.setHandler { [weak self] in
            self?.capture()
        }
        if !registerHotKey() {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                Task { @MainActor in
                    self.showAlert(
                        title: "快捷键不可用",
                        message: "快捷键 \(self.presets[self.presetIndex].title) 可能被其他应用占用。请在菜单栏图标中选择其他快捷键。"
                    )
                }
            }
        }
    }

    @discardableResult
    private func registerHotKey() -> Bool {
        let preset = presets[presetIndex]
        let registered = hotKey.register(keyCode: preset.keyCode, modifiers: preset.carbonModifiers)
        statusItem?.button?.toolTip = registered
            ? "Swallow 截图 (\(preset.title))"
            : "Swallow 截图（快捷键注册失败）"
        return registered
    }

    @objc private func selectPreset(_ sender: NSMenuItem) {
        guard presets.indices.contains(sender.tag) else { return }
        presetIndex = sender.tag
        UserDefaults.standard.set(presetIndex, forKey: "hotkeyPreset")
        if !registerHotKey() {
            showAlert(
                title: "快捷键不可用",
                message: "快捷键 \(presets[presetIndex].title) 可能被其他应用占用，请换一个。"
            )
        }
    }

    // MARK: - Actions

    @objc private func captureAction() {
        capture()
    }

    private func capture() {
        overlay.beginCapture()
    }

    @objc private func openFolderAction() {
        exporter.openFolder()
    }

    @objc private func permissionAction() {
        showOnboarding()
    }

    func showOnboarding() {
        onboarding.show()
    }

    @objc private func toggleLaunchAtLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled {
                try service.unregister()
            } else {
                try service.register()
            }
        } catch {
            showAlert(
                title: "无法设置开机启动",
                message: "\(error.localizedDescription)\n\n请先将 Swallow 安装到 /Applications 后再试。"
            )
        }
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    private func showAlert(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "好")
        NSApp.activate()
        alert.runModal()
    }
}
