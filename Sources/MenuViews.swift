import Cocoa

final class MenuPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .popUpMenu
        hidesOnDeactivate = false
        allowsToolTipsWhenApplicationIsInactive = true
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovable = false
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
    }
}

final class MenuSurface: NSVisualEffectView {
    override var isFlipped: Bool { true }
    private(set) var buttons: [MenuButton] = []
    private var offset: CGFloat = 6
    private static let cornerRadius: CGFloat = 19
    private static let roundedMask: NSImage = {
        let r = cornerRadius
        let edge = r * 2 + 2
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        image.resizingMode = .stretch
        return image
    }()

    init(width: CGFloat, rows: [MenuRow], presenter: MenuPresenter, main: Bool) {
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 0))
        material = .menu
        blendingMode = .behindWindow
        state = .active
        maskImage = Self.roundedMask
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        layer?.cornerCurve = .circular
        layer?.cornerRadius = Self.cornerRadius
        layer?.masksToBounds = true
        layer?.borderWidth = 0.5
        layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
        setAccessibilityLabel(main ? "HushGlow" : L10n.tr("menu.settings"))
        for row in rows {
            if row.title.isEmpty {
                let divider = NSBox(frame: NSRect(x: 14, y: offset + 4, width: width - 28, height: 1))
                divider.boxType = .separator
                addSubview(divider)
                offset += 9
            } else if row.isLabel {
                let label = NSTextField(labelWithString: row.title)
                label.font = .systemFont(ofSize: 12, weight: .medium)
                label.textColor = .secondaryLabelColor
                label.lineBreakMode = .byTruncatingTail
                label.toolTip = row.title
                label.frame = NSRect(x: 14, y: offset + 5, width: width - 28, height: 18)
                addSubview(label)
                offset += 26
            } else {
                let height: CGFloat = row.glow == nil ? (main ? 32 : 30) : 43
                let box = NSRect(x: 6, y: offset, width: width - 12, height: height)
                let button = MenuButton(frame: box, row: row, presenter: presenter, main: main)
                buttons.append(button)
                addSubview(button)
                offset += height
            }
        }
        setFrameSize(NSSize(width: width, height: offset + 6))
    }

    func append(_ editor: ScheduleEditor) {
        editor.setFrameOrigin(NSPoint(x: 6, y: offset))
        addSubview(editor)
        setFrameSize(NSSize(width: frame.width, height: offset + editor.frame.height + 6))
    }

    static func preferredWidth(for rows: [MenuRow], main: Bool, minimum: CGFloat, maximum: CGFloat = 330) -> CGFloat {
        var needed = minimum
        for row in rows where !row.title.isEmpty {
            let font: NSFont
            let chrome: CGFloat
            if row.isLabel {
                font = .systemFont(ofSize: 12, weight: .medium)
                chrome = 34
            } else {
                font = row.glow != nil ? .systemFont(ofSize: 15, weight: .semibold) :
                    .systemFont(ofSize: main ? 14 : 13.5, weight: row.symbol == "chevron.left" ? .semibold : .regular)
                let left: CGFloat = row.glow != nil ? 8 : (main ? 34 : 25)
                let right: CGFloat = row.glow != nil ? 78 : (row.child != nil ? 28 : (row.shortcut == nil ? 7 : 46))
                chrome = 12 + left + right + 8
            }
            let textWidth = ceil((row.title as NSString).size(withAttributes: [.font: font]).width)
            needed = max(needed, textWidth + chrome)
        }
        return min(maximum, ceil(needed))
    }

    required init?(coder: NSCoder) { fatalError() }
}

/// The native button handles pressing, keyboard and accessibility. The track is
/// custom because NSSwitch follows the user's accent and has no unknown state.
final class MenuButton: NSButton {
    let row: MenuRow
    private weak var presenter: MenuPresenter?
    private let label: NSTextField
    private let icon = NSImageView()
    private let accessory = NSImageView()
    private let key = NSTextField(labelWithString: "")
    var hot = false { didSet { if hot != oldValue { updateHighlight() } } }

    init(frame: NSRect, row: MenuRow, presenter: MenuPresenter, main: Bool) {
        self.row = row
        self.presenter = presenter
        label = NSTextField(labelWithString: row.title)
        super.init(frame: frame)
        isBordered = false
        title = ""
        focusRingType = .none
        target = self
        action = #selector(invoke)
        isEnabled = row.enabled
        alphaValue = row.enabled ? 1 : 0.48
        setAccessibilityLabel(row.title)
        toolTip = row.help
        let x: CGFloat = row.glow != nil ? 8 : (main ? 34 : 25)
        let right: CGFloat = row.glow != nil ? 78 : (row.child != nil ? 28 : (row.shortcut == nil ? 7 : 46))
        label.frame = NSRect(x: x, y: (bounds.height - 20) / 2, width: bounds.width - x - right, height: 20)
        label.font = row.glow != nil ? .systemFont(ofSize: 15, weight: .semibold) :
            .systemFont(ofSize: main ? 14 : 13.5, weight: row.symbol == "chevron.left" ? .semibold : .regular)
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        addSubview(label)
        if let name = row.symbol ?? (row.checked == true ? "checkmark" : nil) {
            icon.frame = NSRect(x: main ? 9 : 5, y: (bounds.height - 18) / 2, width: main ? 18 : 16, height: 18)
            icon.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
            icon.symbolConfiguration = .init(pointSize: main ? 14 : 12, weight: main ? .regular : .semibold)
            addSubview(icon)
        }
        if row.child != nil {
            accessory.frame = NSRect(x: bounds.width - 23, y: (bounds.height - 16) / 2, width: 15, height: 16)
            accessory.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: nil)
            accessory.symbolConfiguration = .init(pointSize: 12, weight: .semibold)
            addSubview(accessory)
        } else if let shortcut = row.shortcut {
            key.frame = NSRect(x: bounds.width - 47, y: (bounds.height - 18) / 2, width: 39, height: 18)
            key.alignment = .right
            key.font = .systemFont(ofSize: 13)
            key.stringValue = "⌘" + shortcut.uppercased()
            addSubview(key)
        }
        if let style = row.glow {
            setAccessibilityRole(.checkBox)
            setAccessibilityValue(style == .unknown ? 2 : (style == .off ? 0 : 1))
            setAccessibilityHelp(row.help)
            if presenter.owner.isWorking {
                let progress = NSProgressIndicator(frame: NSRect(x: bounds.width - 73, y: 13, width: 16, height: 16))
                progress.style = .spinning
                progress.controlSize = .small
                progress.startAnimation(nil)
                addSubview(progress)
            }
        } else if let checked = row.checked {
            setAccessibilityRole(.checkBox)
            setAccessibilityValue(checked ? 1 : 0)
        }
        updateHighlight()
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .mouseEnteredAndExited, .inVisibleRect],
                                      owner: self, userInfo: nil))
    }

    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { presenter?.hover(self) }
    override func mouseExited(with event: NSEvent) { presenter?.leave(self) }
    @objc func invoke() { if isEnabled { presenter?.select(row) } }

    private func updateHighlight() {
        let tint: NSColor = hot && row.glow == nil ? .white : .labelColor
        label.textColor = tint
        icon.contentTintColor = tint
        accessory.contentTintColor = tint
        key.textColor = hot ? .white.withAlphaComponent(0.75) : .secondaryLabelColor
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        if hot {
            (row.glow == nil ? NSColor.systemBlue : NSColor.labelColor.withAlphaComponent(0.06)).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 9, yRadius: 9).fill()
        }
        guard let style = row.glow else { return }
        let track = NSRect(x: bounds.width - 48, y: (bounds.height - 22) / 2, width: 38, height: 22)
        let color: NSColor
        switch style {
        case .manualOn: color = .systemGreen
        case .automaticOn: color = .systemBlue
        case .unknown, .off: color = .systemGray.withAlphaComponent(0.5)
        }
        color.setFill()
        let shape = NSBezierPath(roundedRect: track, xRadius: 11, yRadius: 11)
        shape.fill()
        NSColor.white.withAlphaComponent(hot ? 0.75 : 0.2).setStroke()
        shape.stroke()
        if style == .unknown {
            let attr: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .bold),
                .foregroundColor: NSColor.labelColor]
            let size = ("?" as NSString).size(withAttributes: attr)
            ("?" as NSString).draw(at: NSPoint(x: track.midX - size.width/2, y: track.midY - size.height/2), withAttributes: attr)
        } else {
            let knob = NSRect(x: style == .off ? track.minX + 2 : track.maxX - 20,
                              y: track.minY + 2, width: 18, height: 18)
            NSColor.white.setFill()
            NSBezierPath(ovalIn: knob).fill()
        }
    }
}
