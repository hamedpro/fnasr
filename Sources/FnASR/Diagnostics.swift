import AppKit
import ApplicationServices
import AVFoundation
import Carbon
import Foundation

enum Diagnostics {
  static func run() -> Int32 {
    var code: Int32 = 1
    let semaphore = DispatchSemaphore(value: 0)
    Task {
      code = await collect()
      semaphore.signal()
    }
    semaphore.wait()
    return code
  }

  private static func collect() async -> Int32 {
    var failures = 0

    print("FnASR diagnostics")
    print("  macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)")
    print("  microphone: \(AVCaptureDevice.authorizationStatus(for: .audio) == .authorized ? "granted" : "not granted")")
    print("  accessibility: \(Permissions.accessibilityGranted() ? "granted" : "not granted")")
    print("  secure input: \(IsSecureEventInputEnabled() ? "active" : "off")")
    print("  microphone mode: active=\(AVCaptureDevice.activeMicrophoneMode.rawValue) preferred=\(AVCaptureDevice.preferredMicrophoneMode.rawValue)")

    let models = await ModelStore.validateOnDisk()
    for (spec, ok) in models {
      let path = ModelStore.url(spec.unpacked).path
      let size = (try? ModelStore.url(spec.unpacked).resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
      print("  model \(spec.unpacked): \(ok ? "ok" : "MISSING/CORRUPT") (\(size) bytes) \(path)")
      if !ok { failures += 1 }
    }

    if failures == 0 {
      let engine = Engine()
      do {
        try await engine.load()
        try await engine.start(language: "en")
        let json = await engine.finish()
        print("  engine en: ok (empty session returned \(json.count) bytes)")
        try await engine.start(language: "fa")
        await engine.cancel()
        print("  engine fa: ok")
      } catch {
        print("  engine: FAILED — \(error.localizedDescription)")
        failures += 1
      }
    } else {
      print("  engine: skipped (models not ready)")
    }

    print(failures == 0 ? "diagnostics: OK" : "diagnostics: \(failures) problem(s)")
    return failures == 0 ? 0 : 1
  }
}
