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
    print("  audio input: \(AudioInputSource.currentName())")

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

  static func runAudioTest() -> Int32 {
    var code: Int32 = 1
    var finished = false
    Task {
      code = await audioTest()
      await MainActor.run { finished = true }
    }
    while !finished {
      RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.05))
    }
    return code
  }

  private static func audioTest() async -> Int32 {
    let authStatus = AVCaptureDevice.authorizationStatus(for: .audio)
    let authText: String
    switch authStatus {
    case .authorized: authText = "authorized"
    case .denied: authText = "denied"
    case .restricted: authText = "restricted"
    case .notDetermined: authText = "notDetermined"
    @unknown default: authText = "unknown"
    }
    writeAudioTestLog("audio test: microphone=\(authText)")
    writeAudioTestLog("audio test: source=\(AudioInputSource.currentName())")

    let vp = await captureStats(forceNoVoiceProcessing: false)
    writeAudioTestLog("audio test voiceProcessing: \(vp.text)")
    let normal = await captureStats(forceNoVoiceProcessing: true)
    writeAudioTestLog("audio test normal: \(normal.text)")
    return (vp.hasData || normal.hasData) ? 0 : 1
  }

  private static func captureStats(forceNoVoiceProcessing: Bool) async -> (text: String, hasData: Bool) {
    let capture = AudioCapture()
    let stats = AudioStats()
    do {
      try capture.start(
        forceNoVoiceProcessing: forceNoVoiceProcessing,
        onChunk: { chunk in stats.add(chunk) },
        onInterruption: { stats.interrupt() }
      )
    } catch {
      return ("START FAILED — \(error.localizedDescription)", false)
    }
    try? await Task.sleep(nanoseconds: 2_000_000_000)
    capture.stop()
    let s = stats.snapshot()
    let hasData = s.chunks > 0 && s.samples > 0
    let text = "chunks=\(s.chunks) samples=\(s.samples) rms=\(String(format: "%.6f", s.rms)) peak=\(String(format: "%.6f", s.peak)) interrupted=\(s.interrupted)"
    return (text, hasData)
  }

  private static func writeAudioTestLog(_ line: String) {
    print(line)
    let dir = ModelStore.directory.deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let file = dir.appendingPathComponent("audio-test.log")
    if let handle = try? FileHandle(forWritingTo: file) {
      handle.seekToEndOfFile()
      handle.write(Data((line + "\n").utf8))
      try? handle.close()
    } else {
      try? (line + "\n").write(to: file, atomically: true, encoding: .utf8)
    }
  }

  private final class AudioStats: @unchecked Sendable {
    private let lock = NSLock()
    private var chunks = 0
    private var samples = 0
    private var sumSquares = 0.0
    private var peak: Float = 0
    private var interrupted = false

    func add(_ chunk: [Float]) {
      lock.lock()
      chunks += 1
      samples += chunk.count
      for sample in chunk {
        sumSquares += Double(sample) * Double(sample)
        peak = max(peak, abs(sample))
      }
      lock.unlock()
    }

    func interrupt() {
      lock.lock()
      interrupted = true
      lock.unlock()
    }

    func snapshot() -> (chunks: Int, samples: Int, rms: Double, peak: Float, interrupted: Bool) {
      lock.lock()
      defer { lock.unlock() }
      let rms = samples > 0 ? sqrt(sumSquares / Double(samples)) : 0
      return (chunks, samples, rms, peak, interrupted)
    }
  }
}
