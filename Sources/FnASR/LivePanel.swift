import AppKit

final class LivePanel {
  private let panel: NSPanel
  private let label = NSTextField(labelWithString: "")
  private let sourceLabel = NSTextField(labelWithString: "")

  init() {
    panel = NSPanel(
      contentRect: NSRect(x: 0, y: 0, width: 420, height: 96),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered,
      defer: false
    )
    panel.isFloatingPanel = true
    panel.level = .statusBar
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = true
    panel.appearance = NSAppearance(named: .darkAqua)
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.hidesOnDeactivate = false

    let box = NSVisualEffectView(frame: panel.contentView!.bounds)
    box.autoresizingMask = [.width, .height]
    box.material = .hudWindow
    box.blendingMode = .behindWindow
    box.state = .active
    box.wantsLayer = true
    box.layer?.cornerRadius = 12

    label.frame = NSRect(x: 16, y: 34, width: 388, height: 48)
    label.autoresizingMask = [.width, .height]
    label.font = .systemFont(ofSize: 16)
    label.textColor = .white
    label.maximumNumberOfLines = 2
    label.lineBreakMode = .byTruncatingHead
    box.addSubview(label)

    sourceLabel.frame = NSRect(x: 16, y: 12, width: 388, height: 18)
    sourceLabel.autoresizingMask = [.width, .minYMargin]
    sourceLabel.font = .systemFont(ofSize: 11, weight: .medium)
    sourceLabel.textColor = NSColor(white: 1, alpha: 0.72)
    sourceLabel.maximumNumberOfLines = 1
    sourceLabel.lineBreakMode = .byTruncatingMiddle
    box.addSubview(sourceLabel)

    panel.contentView = box
  }

  func show(_ text: String, source: String) {
    label.stringValue = text.isEmpty ? "Listening…" : text
    sourceLabel.stringValue = "Input: \(source)"
    let mouse = NSEvent.mouseLocation
    let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
    if let frame = screen?.visibleFrame {
      let x = min(max(frame.midX - 210, frame.minX + 8), frame.maxX - 428)
      panel.setFrameOrigin(NSPoint(x: x, y: frame.minY + 48))
    }
    panel.orderFrontRegardless()
  }

  func hide() {
    panel.orderOut(nil)
  }
}
