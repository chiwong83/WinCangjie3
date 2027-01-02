import Cocoa

/// Clickable candidate item view supporting hover highlight and click selection.
private final class CandidateItemView: NSView {
    let indexInPage: Int
    var onSelect: ((Int) -> Void)?

    init(
        indexInPage: Int,
        numberLabel: String,
        character: String,
        codeHint: String?,
        isSelected: Bool,
        isVertical: Bool,
        onSelect: @escaping (Int) -> Void
    ) {
        self.indexInPage = indexInPage
        self.onSelect = onSelect
        super.init(frame: .zero)

        wantsLayer = true
        layer?.cornerRadius = 6
        if isSelected {
            layer?.backgroundColor = NSColor.controlAccentColor.cgColor
        } else {
            layer?.backgroundColor = NSColor.clear.cgColor
        }

        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.alignment = .firstBaseline
        stack.spacing = 4
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.edgeInsets = NSEdgeInsets(top: 4, left: 7, bottom: 4, right: 7)

        let numField = NSTextField(labelWithString: numberLabel)
        numField.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        numField.textColor = isSelected ? NSColor.white.withAlphaComponent(0.85) : NSColor.secondaryLabelColor

        let charField = NSTextField(labelWithString: character)
        charField.font = NSFont(name: "PingFangHK-Regular", size: 17)
            ?? NSFont(name: "PingFangTC-Regular", size: 17)
            ?? NSFont.systemFont(ofSize: 17, weight: .regular)
        charField.textColor = isSelected ? NSColor.white : NSColor.labelColor

        stack.addArrangedSubview(numField)
        stack.addArrangedSubview(charField)

        if let hint = codeHint, !hint.isEmpty {
            let hintField = NSTextField(labelWithString: hint)
            hintField.font = NSFont(name: "PingFangHK-Regular", size: 11)
                ?? NSFont.systemFont(ofSize: 11)
            hintField.textColor = isSelected ? NSColor.white.withAlphaComponent(0.8) : NSColor.tertiaryLabelColor
            stack.addArrangedSubview(hintField)
        }

        if isVertical {
            let spacer = NSView()
            spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
            stack.addArrangedSubview(spacer)
        }

        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func mouseDown(with event: NSEvent) {
        onSelect?(indexInPage)
    }
}

/// Modern native macOS floating candidate panel styled for Light & Dark Mode.
final class CandidateWindowController {
    static let shared = CandidateWindowController()

    private let panel: NSPanel
    private let effectView: NSVisualEffectView
    private let rootStack: NSStackView
    private let headerStack: NSStackView
    private let badgeLabel: NSTextField
    private let radicalLabel: NSTextField
    private let pageLabel: NSTextField
    private let divider: NSBox
    private let candidatesStack: NSStackView

    var onCandidateClicked: ((Int) -> Void)?

    private init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 64),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .popUpMenu
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.ignoresMouseEvents = false

        effectView = NSVisualEffectView()
        effectView.material = .popover
        effectView.blendingMode = .behindWindow
        effectView.state = .active
        effectView.wantsLayer = true
        effectView.layer?.cornerRadius = 10
        effectView.layer?.masksToBounds = true
        effectView.layer?.borderWidth = 0.5
        effectView.layer?.borderColor = NSColor.separatorColor.cgColor

        badgeLabel = NSTextField(labelWithString: "倉3")
        badgeLabel.font = NSFont.systemFont(ofSize: 10, weight: .semibold)
        badgeLabel.textColor = .secondaryLabelColor

        radicalLabel = NSTextField(labelWithString: "")
        radicalLabel.font = NSFont(name: "PingFangHK-Medium", size: 13)
            ?? NSFont(name: "PingFangTC-Medium", size: 13)
            ?? NSFont.systemFont(ofSize: 13, weight: .medium)
        radicalLabel.textColor = .labelColor

        pageLabel = NSTextField(labelWithString: "")
        pageLabel.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        pageLabel.textColor = .secondaryLabelColor
        pageLabel.alignment = .right

        let headerSpacer = NSView()
        headerSpacer.setContentHuggingPriority(.defaultLow, for: .horizontal)

        headerStack = NSStackView(views: [badgeLabel, radicalLabel, headerSpacer, pageLabel])
        headerStack.orientation = .horizontal
        headerStack.alignment = .centerY
        headerStack.spacing = 6

        divider = NSBox()
        divider.boxType = .separator

        candidatesStack = NSStackView()
        candidatesStack.orientation = .horizontal
        candidatesStack.alignment = .centerY
        candidatesStack.spacing = 3

        rootStack = NSStackView(views: [headerStack, divider, candidatesStack])
        rootStack.orientation = .vertical
        rootStack.alignment = .leading
        rootStack.spacing = 5
        rootStack.edgeInsets = NSEdgeInsets(top: 7, left: 10, bottom: 7, right: 10)
        rootStack.translatesAutoresizingMaskIntoConstraints = false

        effectView.addSubview(rootStack)
        panel.contentView = effectView

        NSLayoutConstraint.activate([
            rootStack.leadingAnchor.constraint(equalTo: effectView.leadingAnchor),
            rootStack.trailingAnchor.constraint(equalTo: effectView.trailingAnchor),
            rootStack.topAnchor.constraint(equalTo: effectView.topAnchor),
            rootStack.bottomAnchor.constraint(equalTo: effectView.bottomAnchor),
            headerStack.widthAnchor.constraint(equalTo: rootStack.widthAnchor, constant: -20),
            divider.widthAnchor.constraint(equalTo: rootStack.widthAnchor, constant: -20)
        ])
    }

    func show(
        presentation: CandidatePresentation,
        orientation: CandidateOrientation,
        cursorRect: NSRect
    ) {
        badgeLabel.stringValue = presentation.badgeText
        badgeLabel.textColor = presentation.isAssociatedPhrase ? .controlAccentColor : .secondaryLabelColor
        radicalLabel.stringValue = presentation.radicals
        if presentation.isAssociatedPhrase {
            if presentation.totalPages > 1 {
                pageLabel.stringValue = "\(presentation.currentPage + 1)/\(presentation.totalPages)（共\(presentation.totalCandidates)詞）"
            } else {
                pageLabel.stringValue = "按 1-\(presentation.pageCandidates.count) 選詞"
            }
        } else if presentation.totalPages > 1 {
            pageLabel.stringValue = "\(presentation.currentPage + 1)/\(presentation.totalPages)（共\(presentation.totalCandidates)字）"
        } else {
            pageLabel.stringValue = "共\(presentation.totalCandidates)字"
        }

        for view in candidatesStack.arrangedSubviews {
            candidatesStack.removeArrangedSubview(view)
            view.removeFromSuperview()
        }

        let isVertical = (orientation == .vertical)
        candidatesStack.orientation = isVertical ? .vertical : .horizontal
        candidatesStack.alignment = isVertical ? .leading : .centerY
        candidatesStack.spacing = isVertical ? 2 : 3

        for (idx, candidate) in presentation.pageCandidates.enumerated() {
            let item = CandidateItemView(
                indexInPage: idx,
                numberLabel: "\(idx + 1)",
                character: candidate.character,
                codeHint: presentation.showCodeHints ? candidate.displayCode : nil,
                isSelected: idx == presentation.selectedIndexInPage,
                isVertical: isVertical,
                onSelect: { [weak self] clickedIdx in
                    self?.onCandidateClicked?(clickedIdx)
                }
            )
            candidatesStack.addArrangedSubview(item)
            if isVertical {
                item.widthAnchor.constraint(greaterThanOrEqualToConstant: 140).isActive = true
            }
        }

        rootStack.layoutSubtreeIfNeeded()
        let fittingSize = rootStack.fittingSize
        let width = max(fittingSize.width, 160)
        let height = fittingSize.height

        let origin = calculateWindowOrigin(windowSize: NSSize(width: width, height: height), cursorRect: cursorRect)
        panel.setFrame(NSRect(origin: origin, size: NSSize(width: width, height: height)), display: true)
        panel.orderFrontRegardless()
    }

    func hide() {
        panel.orderOut(nil)
    }

    private func calculateWindowOrigin(windowSize: NSSize, cursorRect: NSRect) -> NSPoint {
        let margin: CGFloat = 6
        let targetScreen = NSScreen.screens.first { $0.frame.contains(cursorRect.origin) }
            ?? NSScreen.main
            ?? NSScreen.screens.first

        let visibleFrame = targetScreen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var x = cursorRect.origin.x
        var y = cursorRect.origin.y - windowSize.height - margin

        // If clipping below bottom of screen, place above the caret line
        if y < visibleFrame.minY {
            y = cursorRect.maxY + margin
        }
        // Clamp horizontally within screen bounds
        if x + windowSize.width > visibleFrame.maxX - 8 {
            x = visibleFrame.maxX - windowSize.width - 8
        }
        if x < visibleFrame.minX + 8 {
            x = visibleFrame.minX + 8
        }
        // Clamp top if needed
        if y + windowSize.height > visibleFrame.maxY - 8 {
            y = visibleFrame.maxY - windowSize.height - 8
        }

        return NSPoint(x: round(x), y: round(y))
    }
}

/// Subtle auto-dismissing HUD pill shown when toggling 中 / 英 mode via Shift.
final class ModeIndicatorHUD {
    static let shared = ModeIndicatorHUD()

    private let panel: NSPanel
    private let label: NSTextField
    private var hideWorkItem: DispatchWorkItem?

    private init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 120, height: 32),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .statusBar
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]

        let effect = NSVisualEffectView()
        effect.material = .hudWindow
        effect.blendingMode = .behindWindow
        effect.state = .active
        effect.wantsLayer = true
        effect.layer?.cornerRadius = 8
        effect.layer?.masksToBounds = true

        label = NSTextField(labelWithString: "")
        label.font = NSFont(name: "PingFangHK-Medium", size: 13) ?? NSFont.systemFont(ofSize: 13, weight: .medium)
        label.textColor = .labelColor
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false

        effect.addSubview(label)
        panel.contentView = effect

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: effect.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: effect.trailingAnchor, constant: -12),
            label.topAnchor.constraint(equalTo: effect.topAnchor, constant: 6),
            label.bottomAnchor.constraint(equalTo: effect.bottomAnchor, constant: -6)
        ])
    }

    func show(message: String, near cursorRect: NSRect) {
        hideWorkItem?.cancel()
        label.stringValue = message

        let fitting = label.fittingSize
        let size = NSSize(width: fitting.width + 24, height: fitting.height + 12)

        let screen = NSScreen.screens.first { $0.frame.contains(cursorRect.origin) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var x = cursorRect.origin.x
        var y = cursorRect.maxY + 8
        if cursorRect.origin == .zero {
            x = visible.midX - size.width / 2
            y = visible.midY - size.height / 2
        } else {
            x = min(max(x, visible.minX + 8), visible.maxX - size.width - 8)
            if y + size.height > visible.maxY - 8 {
                y = cursorRect.minY - size.height - 8
            }
        }

        panel.alphaValue = 1.0
        panel.setFrame(NSRect(origin: NSPoint(x: round(x), y: round(y)), size: size), display: true)
        panel.orderFrontRegardless()

        let work = DispatchWorkItem { [weak self] in
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.22
                self?.panel.animator().alphaValue = 0.0
            }, completionHandler: {
                self?.panel.orderOut(nil)
            })
        }
        hideWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85, execute: work)
    }
}
