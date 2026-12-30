import ApplicationServices
import AVFoundation
import Foundation

enum Permissions {
  static func microphoneGranted() -> Bool {
    AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
  }

  static func requestMicrophone() async -> Bool {
    await AVCaptureDevice.requestAccess(for: .audio)
  }

  static func accessibilityGranted() -> Bool {
    AXIsProcessTrusted()
  }

  static func promptAccessibility() {
    let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
    AXIsProcessTrustedWithOptions(options)
  }
}
