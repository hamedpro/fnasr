import AppKit
import ApplicationServices
import AVFoundation
import Foundation

enum Permissions {
  private static let promptedKey = "fnasr.accessibilityPrompted"

  static func microphoneGranted() -> Bool {
    AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
  }

  static func requestMicrophone() async -> Bool {
    await AVCaptureDevice.requestAccess(for: .audio)
  }

  /// Live TCC check. `AXIsProcessTrusted()` can stay cached after the Settings toggle changes.
  static func accessibilityGranted() -> Bool {
    AXIsProcessTrustedWithOptions(nil)
  }

  /// System dialog at most once. Later launches only poll and point at Settings.
  static func promptAccessibilityOnce() {
    guard !accessibilityGranted() else { return }
    guard !UserDefaults.standard.bool(forKey: promptedKey) else { return }
    UserDefaults.standard.set(true, forKey: promptedKey)
    let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
    AXIsProcessTrustedWithOptions(options)
  }

  static func openAccessibilitySettings() {
    let urls = [
      "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility",
      "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility",
    ]
    for raw in urls {
      if let url = URL(string: raw), NSWorkspace.shared.open(url) { return }
    }
  }

  static func openMicrophoneSettings() {
    let urls = [
      "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone",
      "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Microphone",
    ]
    for raw in urls {
      if let url = URL(string: raw), NSWorkspace.shared.open(url) { return }
    }
  }
}
