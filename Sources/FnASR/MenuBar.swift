import AppKit
import os

private let log = Logger(subsystem: "click.aara.fnasr", category: "menu")

final class MenuBar: NSObject {
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let statusItem = NSMenuItem(title: "Starting…", action: nil, keyEquivalent: "")
  private let languageItem = NSMenuItem(title: "Language: —", action: nil, keyEquivalent: "")
  var onQuit: (() -> Void)?
  var onPermissions: (() -> Void)?

  override init() {
    super.init()
    item.button?.title = "Fn"
    let menu = NSMenu()
    statusItem.isEnabled = false
    languageItem.isEnabled = false
    menu.addItem(statusItem)
    menu.addItem(languageItem)
    menu.addItem(.separator())
    menu.addItem(NSMenuItem(title: "Hold Fn to dictate", action: nil, keyEquivalent: ""))
    menu.addItem(NSMenuItem(title: "Grant Permissions…", action: #selector(grant), keyEquivalent: ""))
    menu.addItem(.separator())
    menu.addItem(NSMenuItem(title: "Quit FnASR", action: #selector(quit), keyEquivalent: "q"))
    menu.items.forEach { $0.target = self }
    item.menu = menu
  }

  func setStatus(_ text: String) {
    statusItem.title = text
    item.button?.toolTip = text
    log.info("\(text, privacy: .public)")
  }

  func setLanguage(_ code: String) {
    languageItem.title = "Language: \(InputLanguage.title(for: code)) (keyboard)"
  }

  @objc private func grant() { onPermissions?() }
  @objc private func quit() { onQuit?() }
}
