import AppKit

/// Non-modal error panel. Modal NSAlerts stop the app from responding to the
/// screenshot/recording hotkeys, so errors must never block the main event loop.
@MainActor
final class AppAlertController {
    static let shared = AppAlertController()

    private var panel: AlertPanel?
    private var titleLabel: NSTextField?
    private var messageLabel: NSTextField?

    private init() {}

    func show(title: String, message: String) {
        let panel = ensurePanel()
        titleLabel?.stringValue = title
        messageLabel?.stringValue = message

        let messageHeight = messageLabel?.sizeThatFits(
            NSSize(width: 380, height: 1000)
        ).height ?? 40
        let height = max(190, 18 + 26 + 12 + messageHeight + 12 + 32 + 18)
        panel.setContentSize(NSSize(width: 420, height: height))
        panel.center()

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func dismiss() {
        panel?.orderOut(nil)
    }

    private func ensurePanel() -> AlertPanel {
        if let panel { return panel }

        let panel = AlertPanel(
            contentRect: NSRect(x: 0, y: 0, width: 420, height: 190),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = "Swallow"
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true

        let content = NSView(frame: NSRect(x: 0, y: 0, width: 420, height: 190))

        let icon = NSImageView()
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.image = NSImage(
            systemSymbolName: "exclamationmark.triangle.fill",
            accessibilityDescription: "错误"
        )
        icon.contentTintColor = .systemOrange
        icon.widthAnchor.constraint(equalToConstant: 26).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 26).isActive = true

        let title = NSTextField(labelWithString: "提示")
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        title.lineBreakMode = .byTruncatingTail
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel = title

        let header = NSStackView(views: [icon, title])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 10

        let message = NSTextField(wrappingLabelWithString: "")
        message.font = .systemFont(ofSize: 12)
        message.textColor = .secondaryLabelColor
        message.preferredMaxLayoutWidth = 380
        message.translatesAutoresizingMaskIntoConstraints = false
        message.widthAnchor.constraint(equalToConstant: 380).isActive = true
        messageLabel = message

        let stack = NSStackView(views: [header, message])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(stack)

        let ok = NSButton(title: "好", target: self, action: #selector(closePanel))
        ok.bezelStyle = .rounded
        ok.keyEquivalent = "\r"
        ok.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(ok)

        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 18),
            ok.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -20),
            ok.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16)
        ])

        panel.contentView = content
        self.panel = panel
        return panel
    }

    @objc private func closePanel() {
        panel?.orderOut(nil)
    }
}

private final class AlertPanel: NSPanel {
    override func cancelOperation(_ sender: Any?) {
        orderOut(nil)
    }
}
