import AppKit
import os

private let log = Logger(subsystem: "com.hamedpro.fnasr", category: "menu")

final class MenuBar: NSObject {
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  private let statusItem = NSMenuItem(title: "Starting…", action: nil, keyEquivalent: "")
  private let languageItem = NSMenuItem(title: "Language: —", action: nil, keyEquivalent: "")
  private let muteItem = NSMenuItem(title: "Mute System Audio While Dictating", action: #selector(toggleMute), keyEquivalent: "")
  private let retryItem = NSMenuItem(title: "Retry…", action: #selector(retry), keyEquivalent: "")
  var onQuit: (() -> Void)?
  var onPermissions: (() -> Void)?
  var onRetry: (() -> Void)?
  var onRepair: (() -> Void)?
  var onToggleMute: (() -> Void)?
  var onMicrophoneModes: (() -> Void)?

  override init() {
    super.init()
    item.button?.title = "Fn"
    let menu = NSMenu()
    statusItem.isEnabled = false
    languageItem.isEnabled = false
    menu.addItem(statusItem)
    menu.addItem(languageItem)
    menu.addItem(.separator())
    let hint = NSMenuItem(title: "Press Fn to start / stop", action: nil, keyEquivalent: "")
    hint.isEnabled = false
    menu.addItem(hint)
    menu.addItem(NSMenuItem(title: "Grant Permissions…", action: #selector(grant), keyEquivalent: ""))
    menu.addItem(NSMenuItem(title: "Microphone Modes…", action: #selector(microphoneModes), keyEquivalent: ""))
    menu.addItem(muteItem)
    retryItem.isHidden = true
    menu.addItem(retryItem)
    menu.addItem(NSMenuItem(title: "Repair Models…", action: #selector(repair), keyEquivalent: ""))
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

  func setRetryVisible(_ visible: Bool) {
    retryItem.isHidden = !visible
  }

  func setMuteSystemAudio(_ enabled: Bool) {
    muteItem.state = enabled ? .on : .off
  }

  @objc private func grant() { onPermissions?() }
  @objc private func microphoneModes() { onMicrophoneModes?() }
  @objc private func toggleMute() { onToggleMute?() }
  @objc private func retry() { onRetry?() }
  @objc private func repair() { onRepair?() }
  @objc private func quit() { onQuit?() }
}
