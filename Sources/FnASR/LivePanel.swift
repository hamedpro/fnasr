import AppKit

final class LivePanel {
  private let panel: NSPanel
  private let label = NSTextField(labelWithString: "")

  init() {
    panel = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 420, height: 72),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.isFloatingPanel = true
    panel.level = .statusBar
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.hidesOnDeactivate = false

    let box = NSVisualEffectView(frame: panel.contentView!.bounds)
    box.autoresizingMask = [.width, .height]
    box.material = .hudWindow
    box.state = .active
    box.wantsLayer = true
    box.layer?.cornerRadius = 12

    label.frame = NSRect(x: 16, y: 14, width: 388, height: 44)
    label.autoresizingMask = [.width, .height]
    label.font = .systemFont(ofSize: 16)
    label.textColor = .labelColor
    label.maximumNumberOfLines = 2
    label.lineBreakMode = .byTruncatingHead
    box.addSubview(label)
    panel.contentView = box
  }

  func show(_ text: String) {
    label.stringValue = text.isEmpty ? "Listening…" : text
    if let screen = NSScreen.main {
      let frame = screen.visibleFrame
      panel.setFrameOrigin(NSPoint(x: frame.midX - 210, y: frame.minY + 48))
    }
    panel.orderFrontRegardless()
  }

  func hide() {
    panel.orderOut(nil)
  }
}
