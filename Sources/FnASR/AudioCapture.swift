import AVFoundation
import Foundation

final class AudioCapture {
  private let engine = AVAudioEngine()
  private var converter: AVAudioConverter?
  private var tapInstalled = false
  private var configObserver: NSObjectProtocol?
  private let outFormat = AVAudioFormat(
    commonFormat: .pcmFormatFloat32,
    sampleRate: 16_000,
    channels: 1,
    interleaved: false
  )!

  struct CaptureError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
  }

  func start(
    onChunk: @escaping ([Float]) -> Void,
    onInterruption: @escaping () -> Void
  ) throws {
    stop()
    do {
      try configureEngine(
        voiceProcessing: true,
        onChunk: onChunk,
        onInterruption: onInterruption
      )
    } catch {
      Log.audio.error("Voice processing start failed: \(error.localizedDescription, privacy: .public); retrying without it")
      stop()
      try configureEngine(
        voiceProcessing: false,
        onChunk: onChunk,
        onInterruption: onInterruption
      )
    }
  }

  func stop() {
    if let configObserver {
      NotificationCenter.default.removeObserver(configObserver)
      self.configObserver = nil
    }
    if tapInstalled {
      engine.inputNode.removeTap(onBus: 0)
      tapInstalled = false
    }
    if engine.isRunning { engine.stop() }
    converter = nil
  }

  private func configureEngine(
    voiceProcessing: Bool,
    onChunk: @escaping ([Float]) -> Void,
    onInterruption: @escaping () -> Void
  ) throws {
    let input = engine.inputNode
    if voiceProcessing {
      if !input.isVoiceProcessingEnabled {
        try input.setVoiceProcessingEnabled(true)
      }
      if #available(macOS 14.0, *) {
        var ducking = input.voiceProcessingOtherAudioDuckingConfiguration
        ducking.enableAdvancedDucking = false
        ducking.duckingLevel = .min
        input.voiceProcessingOtherAudioDuckingConfiguration = ducking
      }
      Log.audio.info("Voice processing enabled")
    } else if input.isVoiceProcessingEnabled {
      try? input.setVoiceProcessingEnabled(false)
    }

    let inFormat = input.outputFormat(forBus: 0)
    guard inFormat.channelCount > 0, inFormat.sampleRate > 0 else {
      throw CaptureError("No microphone input available")
    }
    guard let converter = AVAudioConverter(from: inFormat, to: outFormat) else {
      throw CaptureError("Could not set up audio converter")
    }
    self.converter = converter
    input.installTap(onBus: 0, bufferSize: 2048, format: inFormat) { [weak self] buffer, _ in
      guard let self, let converted = self.convert(buffer) else { return }
      onChunk(converted)
    }
    tapInstalled = true
    configObserver = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange,
      object: engine,
      queue: nil
    ) { _ in
      DispatchQueue.main.async { onInterruption() }
    }
    engine.prepare()
    do {
      try engine.start()
    } catch {
      stop()
      Log.audio.error("Audio engine failed to start: \(error.localizedDescription, privacy: .public)")
      throw CaptureError("Could not start microphone: \(error.localizedDescription)")
    }
    Log.audio.info("Audio capture started (voiceProcessing: \(voiceProcessing, privacy: .public))")
  }

  private func convert(_ buffer: AVAudioPCMBuffer) -> [Float]? {
    guard let converter, buffer.frameLength > 0 else { return nil }
    let ratio = outFormat.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 64
    guard let out = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: capacity) else { return nil }
    var consumed = false
    var error: NSError?
    let status = converter.convert(to: out, error: &error) { _, status in
      if consumed {
        status.pointee = .noDataNow
        return nil
      }
      consumed = true
      status.pointee = .haveData
      return buffer
    }
    guard error == nil, status != .error, out.frameLength > 0, let channel = out.floatChannelData?[0] else {
      if let error { Log.audio.error("Audio convert failed: \(error.localizedDescription, privacy: .public)") }
      return nil
    }
    return Array(UnsafeBufferPointer(start: channel, count: Int(out.frameLength)))
  }
}
