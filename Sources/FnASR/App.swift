import AppKit
import ApplicationServices
import AVFoundation
import Carbon
import Foundation

private let log = Log.app

enum AppState: Equatable {
  case starting
  case needsPermissions
  case downloading
  case loadingModels
  case ready
  case listening
  case finishing
  case error(String)
}

@main
enum FnASRMain {
  static func main() {
    if CommandLine.arguments.contains("--audio-test") {
      exit(Diagnostics.runAudioTest())
    }
    if CommandLine.arguments.contains("--diagnose") {
      exit(Diagnostics.run())
    }
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
  }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let menu = MenuBar()
  private let panel = LivePanel()
  private let engine = Engine()
  private let audio = AudioCapture()
  private let hotkey = Hotkey()
  private let outputMute = SystemAudioMute()
  private static let muteAudioKey = "fnasr.muteSystemAudio"
  private var state: AppState = .starting
  private var transcript = Transcript()
  private var typed = ""
  private var generation = 0
  private var holdLanguage = "en"
  private var targetPID: pid_t?
  private var booting = false
  private var permissionTimer: Timer?
  private var inactivityTimer: Timer?
  private let inactivityTimeout: TimeInterval = 25

  private var muteSystemAudio: Bool {
    UserDefaults.standard.bool(forKey: Self.muteAudioKey)
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    UserDefaults.standard.register(defaults: [Self.muteAudioKey: true])
    menu.onQuit = { NSApp.terminate(nil) }
    menu.onPermissions = { [weak self] in self?.askPermissions() }
    menu.onRetry = { [weak self] in self?.retryBoot() }
    menu.onRepair = { [weak self] in self?.repairModels() }
    menu.onToggleMute = { [weak self] in self?.toggleMuteSystemAudio() }
    menu.onMicrophoneModes = {
      AVCaptureDevice.showSystemUserInterface(.microphoneModes)
    }
    hotkey.onToggle = { [weak self] in self?.toggleDictation() }
    hotkey.onCancel = { [weak self] in self?.cancelHold(reason: "Cancelled") }
    hotkey.isActive = { [weak self] in
      guard let self else { return false }
      return self.state == .listening
    }
    refreshLanguage()
    menu.setMuteSystemAudio(muteSystemAudio)
    NotificationCenter.default.addObserver(
      forName: Notification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"),
      object: nil,
      queue: .main
    ) { [weak self] _ in
      Task { @MainActor in self?.refreshLanguage() }
    }
    Task { await boot() }
  }

  func applicationWillTerminate(_ notification: Notification) {
    permissionTimer?.invalidate()
    permissionTimer = nil
    inactivityTimer?.invalidate()
    inactivityTimer = nil
    outputMute.restore()
    hotkey.stop()
    audio.stop()
    panel.hide()
    Task { await engine.cancel() }
  }

  private func boot(repair: Bool = false) async {
    guard !booting else { return }
    booting = true
    defer { booting = false }

    permissionTimer?.invalidate()
    permissionTimer = nil
    hotkey.stop()
    state = .starting
    menu.setRetryVisible(false)

    if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
      menu.setStatus("Requesting microphone…")
      _ = await Permissions.requestMicrophone()
    }
    if !Permissions.accessibilityGranted() {
      Permissions.promptAccessibilityOnce()
    }

    do {
      if repair {
        ModelStore.removeAll()
      }
      state = .downloading
      menu.setStatus("Preparing models…")
      try await ModelStore.ensure { [weak self] text in
        Task { @MainActor in self?.updatePrepareStatus(text) }
      }
      state = .loadingModels
      menu.setStatus("Loading models…")
      try await engine.load()
    } catch {
      state = .error(error.localizedDescription)
      menu.setRetryVisible(true)
      menu.setStatus("Error: \(error.localizedDescription)")
      Log.app.error("Boot failed: \(error.localizedDescription, privacy: .public)")
      return
    }

    activateOrWaitForPermissions()
  }

  private func updatePrepareStatus(_ text: String) {
    guard state == .downloading || state == .loadingModels || state == .starting else { return }
    menu.setStatus(text)
  }

  private func activateOrWaitForPermissions() {
    guard Permissions.microphoneGranted(), Permissions.accessibilityGranted() else {
      state = .needsPermissions
      menu.setStatus(permissionStatusText())
      startPermissionTimer()
      return
    }
    if tryStartTap() {
      state = .ready
      menu.setStatus("Ready — hold Fn")
    } else {
      state = .needsPermissions
      menu.setStatus("Accessibility needed for Fn")
      startPermissionTimer()
    }
  }

  private func permissionStatusText() -> String {
    let mic = Permissions.microphoneGranted()
    let ax = Permissions.accessibilityGranted()
    switch (mic, ax) {
    case (false, false): return "Grant Microphone and Accessibility"
    case (false, true): return "Microphone permission required"
    case (true, false): return "Accessibility needed for Fn"
    case (true, true): return "Ready — hold Fn"
    }
  }

  private func startPermissionTimer() {
    permissionTimer?.invalidate()
    permissionTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] timer in
      Task { @MainActor in self?.pollPermissions(timer) }
    }
  }

  private func pollPermissions(_ timer: Timer) {
    guard state == .needsPermissions else {
      timer.invalidate()
      permissionTimer = nil
      return
    }
    refreshLanguage()
    guard Permissions.microphoneGranted(), Permissions.accessibilityGranted() else {
      menu.setStatus(permissionStatusText())
      return
    }
    if tryStartTap() {
      timer.invalidate()
      permissionTimer = nil
      state = .ready
      menu.setStatus("Ready — hold Fn")
    } else {
      menu.setStatus("Accessibility needed for Fn")
    }
  }

  @discardableResult
  private func tryStartTap() -> Bool {
    guard Permissions.accessibilityGranted() else { return false }
    if hotkey.start() {
      Log.app.info("Hotkey tap started")
      return true
    }
    return false
  }

  private func askPermissions() {
    Task {
      var needMicrophone = !Permissions.microphoneGranted()
      if needMicrophone {
        _ = await Permissions.requestMicrophone()
        needMicrophone = !Permissions.microphoneGranted()
      }
      if !Permissions.accessibilityGranted() {
        Permissions.openAccessibilitySettings()
      } else if needMicrophone {
        Permissions.openMicrophoneSettings()
      }
      if state == .needsPermissions {
        menu.setStatus(permissionStatusText())
        startPermissionTimer()
      }
    }
  }

  private func retryBoot() {
    guard !booting else { return }
    Task { await boot() }
  }

  private func repairModels() {
    guard !booting else { return }
    guard state != .listening, state != .finishing else {
      menu.setStatus("Cannot repair while listening")
      return
    }
    Task { await boot(repair: true) }
  }

  private func inputSourceLabel() -> String {
    let mode = audio.isVoiceProcessingActive ? "Voice Processing" : "Standard"
    return "\(AudioInputSource.currentName()) · \(mode)"
  }

  private func refreshLanguage() {
    menu.setLanguage(InputLanguage.current())
  }

  private func toggleMuteSystemAudio() {
    let enabled = !muteSystemAudio
    UserDefaults.standard.set(enabled, forKey: Self.muteAudioKey)
    menu.setMuteSystemAudio(enabled)
    if state == .listening {
      if enabled {
        outputMute.mute()
      } else {
        outputMute.restore()
      }
    }
  }

  private func toggleDictation() {
    switch state {
    case .ready:
      beginHold()
    case .listening:
      endHold()
    default:
      break
    }
  }

  private func restartInactivityTimer() {
    inactivityTimer?.invalidate()
    inactivityTimer = nil
    guard state == .listening else { return }
    inactivityTimer = Timer.scheduledTimer(withTimeInterval: inactivityTimeout, repeats: false) { [weak self] _ in
      Task { @MainActor in self?.autoFinish() }
    }
  }

  private func stopInactivityTimer() {
    inactivityTimer?.invalidate()
    inactivityTimer = nil
  }

  private func autoFinish() {
    guard state == .listening else { return }
    Log.app.info("Auto-finishing after \(self.inactivityTimeout, privacy: .public)s without a new word")
    endHold()
  }

  private func beginHold() {
    guard state == .ready else { return }
    guard Permissions.microphoneGranted(), Permissions.accessibilityGranted() else {
      state = .needsPermissions
      menu.setStatus(permissionStatusText())
      startPermissionTimer()
      return
    }
    guard !IsSecureEventInputEnabled() else {
      menu.setStatus("Secure input is active — dictation unavailable")
      return
    }

    generation &+= 1
    let gen = generation
    holdLanguage = InputLanguage.current()
    refreshLanguage()
    transcript = Transcript()
    typed = ""
    targetPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
    state = .listening
    menu.setStatus("Listening…")
    restartInactivityTimer()
    if muteSystemAudio {
      outputMute.mute()
    }
    Log.app.info("Session started for \(self.holdLanguage, privacy: .public)")

    let language = holdLanguage
    let engine = self.engine
    Task { [weak self] in
      guard let self else { return }
      do {
        try await engine.start(language: language)
        guard gen == self.generation else {
          await engine.cancel()
          return
        }
        guard self.state == .listening else { return }
        try self.audio.start(
          onChunk: { chunk in
            engine.push(chunk) { json in
              Task { @MainActor in
                guard gen == self.generation else { return }
                self.apply(json, finished: false)
              }
            }
          },
          onInterruption: {
            Task { @MainActor in
              self.cancelHold(reason: "Audio device changed — cancelled")
            }
          }
        )
        guard gen == self.generation else {
          self.audio.stop()
          await engine.cancel()
          return
        }
        guard self.state == .listening else {
          self.audio.stop()
          return
        }
        self.panel.show("", source: self.inputSourceLabel())
      } catch {
        await engine.cancel()
        self.outputMute.restore()
        self.audio.stop()
        self.panel.hide()
        self.stopInactivityTimer()
        guard gen == self.generation else { return }
        if self.state == .listening { self.state = .ready }
        self.menu.setStatus("Could not start: \(error.localizedDescription)")
        Log.app.error("Start failed: \(error.localizedDescription, privacy: .public)")
      }
    }
  }

  private func endHold() {
    guard state == .listening else { return }
    state = .finishing
    stopInactivityTimer()
    outputMute.restore()
    audio.stop()
    panel.show("Finishing…", source: inputSourceLabel())
    menu.setStatus("Finishing…")
    let gen = generation
    let engine = self.engine
    Task {
      let json = await engine.finish()
      guard gen == self.generation else { return }
      apply(json, finished: true)
      panel.hide()
      if state == .finishing {
        state = .ready
        menu.setStatus("Ready — hold Fn")
      }
      Log.app.info("Hold finished")
    }
  }

  private func cancelHold(reason: String) {
    guard state == .listening || state == .finishing else { return }
    generation &+= 1
    stopInactivityTimer()
    outputMute.restore()
    audio.stop()
    panel.hide()
    let engine = self.engine
    Task { await engine.cancel() }
    state = .ready
    menu.setStatus("\(reason) — hold Fn")
    Log.app.info("Hold cancelled: \(reason, privacy: .public)")
  }

  private func apply(_ json: String, finished: Bool) {
    guard state == .listening || state == .finishing else { return }
    if let targetPID, NSWorkspace.shared.frontmostApplication?.processIdentifier != targetPID {
      if !finished {
        cancelHold(reason: "Focus changed — cancelled")
      }
      return
    }
    let before = transcript
    transcript.apply(Transcript.parse(json))
    if transcript != before {
      restartInactivityTimer()
    }
    let next = transcript.committedText
    let plan = Typing.plan(from: typed, to: next)
    if !finished {
      panel.show(transcript.liveText, source: inputSourceLabel())
    }
    guard !plan.isEmpty else { return }
    guard Permissions.accessibilityGranted(), !IsSecureEventInputEnabled() else {
      if !finished {
        cancelHold(reason: "Typing unavailable — cancelled")
      }
      return
    }
    Typer.apply(plan)
    typed = next
  }
}
