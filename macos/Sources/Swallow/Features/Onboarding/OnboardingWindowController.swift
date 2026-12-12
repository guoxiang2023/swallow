import AppKit

@MainActor
final class OnboardingWindowController {
    private let permission: ScreenPermissionProviding
    private var window: NSWindow?
    private var statusLabel: NSTextField?

    init(permission: ScreenPermissionProviding = ScreenPermissionService()) {
        self.permission = permission
    }

    func show() {
        if let window {
            window.makeKeyAndOrderFront(nil)
            activateApp()
            return
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 500),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "Swallow 需要屏幕与系统音频权限"
        window.isReleasedWhenClosed = false
        window.center()

        let container = NSView(frame: NSRect(x: 0, y: 0, width: 520, height: 500))
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false

        let title = NSTextField(labelWithString: "允许 Swallow 截取屏幕和系统声音")
        title.font = .systemFont(ofSize: 20, weight: .semibold)

        let body = NSTextField(wrappingLabelWithString: """
        macOS 需要你允许 Swallow 读取屏幕画面，才能截图和录制屏幕；录制系统声音也使用这一项权限。

        1. 点击“授权并打开设置”，在「系统设置 › 隐私与安全性 › 屏幕与系统音频录制」中打开 Swallow。
        2. 授权后重启 Swallow，权限才会生效。
        3. 如果列表里已有 Swallow 却一直未授权，先选中它点“−”移除，再重新添加当前应用。

        录制麦克风时会另外请求麦克风权限，可在「隐私与安全性 › 麦克风」中调整。

        截图快捷键：⌥⌘A，录制快捷键：⌥⌘R
        """)
        body.font = .systemFont(ofSize: 13)
        body.textColor = .secondaryLabelColor
        body.preferredMaxLayoutWidth = 470

        let status = NSTextField(wrappingLabelWithString: "当前状态：未授权")
        status.font = .systemFont(ofSize: 12)
        status.textColor = .systemOrange
        status.preferredMaxLayoutWidth = 470
        statusLabel = status

        let primary = NSButton(title: "授权并打开设置", target: self, action: #selector(requestAndOpen))
        primary.bezelStyle = .rounded
        let recheck = NSButton(title: "重新检测", target: self, action: #selector(recheck))
        recheck.bezelStyle = .rounded
        let restart = NSButton(title: "重启 Swallow", target: self, action: #selector(relaunch))
        restart.bezelStyle = .rounded
        let later = NSButton(title: "稍后", target: self, action: #selector(closeWindow))
        later.bezelStyle = .rounded

        let buttons = NSStackView(views: [primary, recheck, restart, later])
        buttons.orientation = .horizontal
        buttons.spacing = 8

        stack.addArrangedSubview(title)
        stack.addArrangedSubview(body)
        stack.setCustomSpacing(18, after: body)
        stack.addArrangedSubview(status)
        stack.setCustomSpacing(14, after: status)
        stack.addArrangedSubview(buttons)

        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -24),
            stack.topAnchor.constraint(equalTo: container.topAnchor, constant: 24)
        ])
        window.contentView = container
        window.setContentSize(NSSize(width: 520, height: 500))
        self.window = window

        window.makeKeyAndOrderFront(nil)
        activateApp()
    }

    @objc private func requestAndOpen() {
        permission.request()
        permission.openSettings()
        statusLabel?.stringValue = "当前状态：已发送授权请求。请勾选 Swallow，然后点击“重启 Swallow”。"
        statusLabel?.textColor = .systemBlue
    }

    @objc private func recheck() {
        if permission.isGranted {
            statusLabel?.stringValue = "当前状态：已授权。点击“重启 Swallow”让权限生效。"
            statusLabel?.textColor = .systemGreen
        } else {
            statusLabel?.stringValue = "当前状态：尚未授权。请在系统设置的“屏幕与系统音频录制”中勾选 Swallow。"
            statusLabel?.textColor = .systemOrange
        }
    }

    @objc private func relaunch() {
        AppRelauncher.relaunch()
    }

    @objc private func closeWindow() {
        window?.close()
    }

    private func activateApp() {
        NSApp.activate()
    }
}
