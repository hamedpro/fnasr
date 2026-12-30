import AppKit

private final class DragView: NSVisualEffectView {
  override func mouseDown(with event: NSEvent) {
    window?.performDrag(with: event)
  }

  override func hitTest(_ point: NSPoint) -> NSView? {
    self
  }
}

/// Small floating indicator that shows the active dictation language for a
/// couple of seconds. It can be dragged and remembers its position.
final class LivePanel: NSObject {
  private let panel: NSPanel
  private let languageLabel = NSTextField(labelWithString: "")
  private var hideWorkItem: DispatchWorkItem?
  private var hovered = false
  private let positionKey = "fnasr.indicatorOrigin"
  private let panelSize = NSSize(width: 82, height: 34)
  private let hideDelay: TimeInterval = 2.0

  override init() {
    panel = NSPanel(
      contentRect: NSRect(origin: .zero, size: panelSize),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    super.init()

    panel.isFloatingPanel = true
    panel.level = .statusBar
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.appearance = NSAppearance(named: .darkAqua)
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.hidesOnDeactivate = false
    panel.becomesKeyOnlyIfNeeded = true

    let box = DragView(frame: NSRect(origin: .zero, size: panelSize))
    box.autoresizingMask = [.width, .height]
    box.material = .hudWindow
    box.blendingMode = .behindWindow
    box.state = .active
    box.wantsLayer = true
    box.layer?.cornerRadius = panelSize.height / 2

    let icon = NSImageView(frame: NSRect(x: 13, y: 9, width: 16, height: 16))
    icon.image = NSImage(systemSymbolName: "mic.fill", accessibilityDescription: "Dictation")
    icon.contentTintColor = .white
    icon.imageScaling = .scaleProportionallyUpOrDown
    box.addSubview(icon)

    languageLabel.frame = NSRect(x: 35, y: 8, width: 36, height: 18)
    languageLabel.font = .systemFont(ofSize: 12, weight: .semibold)
    languageLabel.textColor = .white
    languageLabel.alignment = .left
    languageLabel.maximumNumberOfLines = 1
    box.addSubview(languageLabel)

    panel.contentView = box

    let tracking = NSTrackingArea(
      rect: box.bounds,
      options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
      owner: self,
      userInfo: nil
    )
    box.addTrackingArea(tracking)

    NotificationCenter.default.addObserver(
      self,
      selector: #selector(windowMoved(_:)),
      name: NSWindow.didMoveNotification,
      object: panel
    )
  }

  deinit {
    NotificationCenter.default.removeObserver(self)
  }

  func show(language: String) {
    hideWorkItem?.cancel()
    hideWorkItem = nil
    hovered = false
    languageLabel.stringValue = language == "fa" ? "FA" : "EN"
    if !restoreSavedPosition() {
      positionAtDefaultLocation()
    }
    panel.orderFrontRegardless()
    scheduleHide()
  }

  func hide() {
    hideWorkItem?.cancel()
    hideWorkItem = nil
    panel.orderOut(nil)
  }

  @objc func mouseEntered(with event: NSEvent) {
    hovered = true
    hideWorkItem?.cancel()
    hideWorkItem = nil
  }

  @objc func mouseExited(with event: NSEvent) {
    hovered = false
    scheduleHide()
  }

  private func scheduleHide() {
    hideWorkItem?.cancel()
    guard !hovered else { return }
    let item = DispatchWorkItem { [weak self] in
      self?.panel.orderOut(nil)
    }
    hideWorkItem = item
    DispatchQueue.main.asyncAfter(deadline: .now() + hideDelay, execute: item)
  }

  private func positionAtDefaultLocation() {
    let mouse = NSEvent.mouseLocation
    let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
    guard let frame = screen?.visibleFrame else { return }
    let x = min(max(frame.midX - panelSize.width / 2, frame.minX + 8), frame.maxX - panelSize.width - 8)
    panel.setFrameOrigin(NSPoint(x: x, y: frame.minY + 48))
  }

  private func restoreSavedPosition() -> Bool {
    guard let saved = UserDefaults.standard.string(forKey: positionKey) else { return false }
    let point = NSPointFromString(saved)
    let frame = NSRect(origin: point, size: panelSize)
    let visible = NSScreen.screens.contains { $0.visibleFrame.intersects(frame) }
    guard visible else { return false }
    panel.setFrameOrigin(point)
    return true
  }

  @objc private func windowMoved(_ notification: Notification) {
    guard panel.isVisible else { return }
    UserDefaults.standard.set(NSStringFromPoint(panel.frame.origin), forKey: positionKey)
  }
}
