import AppKit
import Carbon.HIToolbox
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {

    private let hotKey = GlobalHotKey()
    private let recordingHotKey = GlobalHotKey(id: 2)
    private let overlay = CaptureOverlayController()
    private let recording = ScreenRecordingController()
    private let onboarding = OnboardingWindowController()
    private let exporter = ShotExporter()
    private let permission = ScreenPermissionService()
    private var statusItem: NSStatusItem!
    private var statusMenu: NSMenu!
    private var hotKeyMenu: NSMenu!
    private var permissionItem: NSMenuItem!
    private var launchItem: NSMenuItem!
    private var recordingItem: NSMenuItem!
    private var audioItem: NSMenuItem!
    private var presetIndex = 0
    private var recordingHotKeyAvailable = false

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
        recording.onPermissionRequired = { [weak self] in self?.showOnboarding() }
        recording.onRecordingStateChanged = { [weak self] _ in self?.updateRecordingState() }
        recording.onError = { [weak self] title, message in
            self?.showAlert(title: title, message: message)
        }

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
        recordingHotKey.unregister()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard recording.isRecording else { return .terminateNow }
        showAlert(
            title: recording.isAudioRecording ? "正在录音" : "正在录制屏幕",
            message: "请先停止录制或录音，再退出 Swallow。文件需要完成写入后才能安全打开。"
        )
        return .terminateCancel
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
            button.setAccessibilityLabel("Swallow 截图、录屏与录音")
            button.toolTip = "Swallow 截图、录屏与录音 (\(presets[presetIndex].title))"
        }

        let menu = NSMenu()
        menu.delegate = self

        let captureItem = NSMenuItem(title: "截图", action: #selector(captureAction), keyEquivalent: "")
        captureItem.target = self
        menu.addItem(captureItem)

        recordingItem = NSMenuItem(title: "录制屏幕", action: #selector(recordingAction), keyEquivalent: "")
        recordingItem.target = self
        menu.addItem(recordingItem)

        audioItem = NSMenuItem(title: "仅录音", action: #selector(audioRecordingAction), keyEquivalent: "")
        audioItem.target = self
        menu.addItem(audioItem)

        menu.addItem(.separator())

        let folderItem = NSMenuItem(title: "打开截图文件夹", action: #selector(openFolderAction), keyEquivalent: "")
        folderItem.target = self
        menu.addItem(folderItem)

        let recordingFolderItem = NSMenuItem(title: "打开录制文件夹", action: #selector(openRecordingFolderAction), keyEquivalent: "")
        recordingFolderItem.target = self
        menu.addItem(recordingFolderItem)

        permissionItem = NSMenuItem(title: "屏幕与系统音频权限…", action: #selector(permissionAction), keyEquivalent: "")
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
        permissionItem.title = permission.isGranted ? "屏幕与系统音频权限：已授权" : "屏幕与系统音频权限：未授权"
        launchItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        for (index, item) in hotKeyMenu.items.enumerated() {
            item.state = index == presetIndex ? .on : .off
        }
        if let captureItem = statusMenu.items.first {
            captureItem.title = "截图 (\(presets[presetIndex].title))"
        }
        updateRecordingState()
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

        recordingHotKey.setHandler { [weak self] in
            self?.recording.toggle()
        }
        if recording.isSupported {
            recordingHotKeyAvailable = recordingHotKey.register(
                keyCode: UInt32(kVK_ANSI_R),
                modifiers: UInt32(cmdKey | optionKey)
            )
        } else {
            recordingHotKeyAvailable = false
        }
        updateStatusToolTip()
        if recordingItem != nil {
            updateRecordingState()
        }
    }

    @discardableResult
    private func registerHotKey() -> Bool {
        let preset = presets[presetIndex]
        let registered = hotKey.register(keyCode: preset.keyCode, modifiers: preset.carbonModifiers)
        updateStatusToolTip(registered: registered)
        return registered
    }

    private func updateStatusToolTip(registered: Bool? = nil) {
        guard let button = statusItem?.button else { return }
        if recording.isRecording {
            button.toolTip = "Swallow 正在录制（⌥⌘R 停止）"
            return
        }
        let registered = registered ?? true
        button.toolTip = registered
            ? "Swallow 截图、录屏与录音 (\(presets[presetIndex].title))"
            : "Swallow 截图、录屏与录音（截图快捷键注册失败）"
    }

    private func updateRecordingState() {
        guard recordingItem != nil else { return }
        let suffix = recordingHotKeyAvailable ? " (⌥⌘R)" : ""
        if recording.isFinalizing {
            recordingItem.title = "正在保存录制…"
            recordingItem.isEnabled = false
            audioItem.isEnabled = false
        } else if recording.isRecording {
            recordingItem.title = "停止录制/录音\(suffix)"
            recordingItem.isEnabled = true
            audioItem.isEnabled = false
        } else if recording.isSupported {
            recordingItem.title = "录制屏幕\(suffix)"
            recordingItem.isEnabled = true
            audioItem.isEnabled = recording.isAudioSupported
        } else {
            recordingItem.title = "录制屏幕（需要 macOS 15+）"
            recordingItem.isEnabled = false
            audioItem.isEnabled = recording.isAudioSupported
        }
        updateStatusToolTip()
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

    @objc private func recordingAction() {
        recording.toggle()
    }

    @objc private func audioRecordingAction() {
        recording.startAudioRecording()
    }

    private func capture() {
        overlay.beginCapture()
    }

    @objc private func openFolderAction() {
        exporter.openFolder()
    }

    @objc private func openRecordingFolderAction() {
        recording.openFolder()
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
        AppAlertController.shared.show(title: title, message: message)
    }
}
