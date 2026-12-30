import AppKit
import Foundation

@main
enum FnASRMain {
  static func main() {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
  }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
  private let menu = MenuBar()
  private let panel = LivePanel()
  private let engine = Engine()
  private let audio = AudioCapture()
  private let hotkey = Hotkey()
  private var transcript = Transcript()
  private var typed = ""
  private var holding = false
  private var ready = false

  func applicationDidFinishLaunching(_ notification: Notification) {
    menu.onQuit = { NSApp.terminate(nil) }
    menu.onPermissions = { [weak self] in self?.askPermissions() }
    refreshLanguage()
    DistributedNotificationCenter.default.addObserver(
      forName: NSNotification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"),
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.refreshLanguage()
    }
    Task { await boot() }
  }

  func applicationWillTerminate(_ notification: Notification) {
    hotkey.stop()
    audio.stop()
    engine.cancel()
    panel.hide()
  }

  private func boot() async {
    do {
      if !Permissions.microphoneGranted() {
        menu.setStatus("Waiting for microphone…")
        _ = await Permissions.requestMicrophone()
      }
      if !Permissions.accessibilityGranted() {
        menu.setStatus("Waiting for Accessibility…")
        Permissions.promptAccessibility()
      }
      menu.setStatus("Preparing models…")
      try await ModelStore.ensure { [weak self] text in
        DispatchQueue.main.async {
          self?.menu.setStatus(text)
        }
      }
      menu.setStatus("Loading models…")
      try engine.load()
      hotkey.onDown = { [weak self] in self?.beginHold() }
      hotkey.onUp = { [weak self] in self?.endHold() }
      ready = true
      startHotkeyOrWait()
    } catch {
      menu.setStatus(error.localizedDescription)
    }
  }

  private func startHotkeyOrWait() {
    if hotkey.start() {
      menu.setStatus("Ready — hold Fn")
      return
    }
    menu.setStatus("Accessibility needed for Fn")
    Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
      guard let self else { timer.invalidate(); return }
      if self.hotkey.start() {
        timer.invalidate()
        self.menu.setStatus("Ready — hold Fn")
      }
    }
  }

  private func askPermissions() {
    Task {
      _ = await Permissions.requestMicrophone()
      Permissions.promptAccessibility()
    }
  }

  private func refreshLanguage() {
    menu.setLanguage(InputLanguage.current())
  }

  private func beginHold() {
    guard ready, !holding else { return }
    guard Permissions.microphoneGranted(), Permissions.accessibilityGranted() else {
      menu.setStatus("Grant microphone and Accessibility")
      askPermissions()
      return
    }
    holding = true
    transcript = Transcript()
    typed = ""
    let language = InputLanguage.current()
    refreshLanguage()
    do {
      try engine.start(language: language)
      try audio.start { [weak self] chunk in
        self?.handleAudio(chunk)
      }
      panel.show("")
      menu.setStatus("Listening…")
    } catch {
      holding = false
      menu.setStatus(error.localizedDescription)
    }
  }

  private func handleAudio(_ chunk: [Float]) {
    guard holding else { return }
    let json = engine.push(chunk)
    DispatchQueue.main.async { [weak self] in
      self?.apply(json, finished: false)
    }
  }

  private func endHold() {
    guard holding else { return }
    holding = false
    audio.stop()
    let json = engine.finish()
    apply(json, finished: true)
    panel.hide()
    menu.setStatus("Ready — hold Fn")
  }

  private func apply(_ json: String, finished: Bool) {
    transcript.apply(Transcript.parse(json))
    panel.show(transcript.liveText)
    let next = transcript.committedText
    let change = Typing.delta(from: typed, to: next)
    if change.delete > 0 || !change.insert.isEmpty {
      Typer.apply(delete: change.delete, insert: change.insert)
      typed = next
    }
    if finished { panel.hide() }
  }
}
