import AVFoundation
import Foundation

final class AudioCapture {
  private var engine: AVAudioEngine?
  private var converter: AVAudioConverter?
  private var tapInstalled = false
  private var configObserver: NSObjectProtocol?
  private(set) var isVoiceProcessingActive = false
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
    forceNoVoiceProcessing: Bool = false,
    onChunk: @escaping ([Float]) -> Void,
    onInterruption: @escaping () -> Void
  ) throws {
    stop()
    if forceNoVoiceProcessing {
      try configureEngine(
        voiceProcessing: false,
        onChunk: onChunk,
        onInterruption: onInterruption
      )
      return
    }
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
    if let engine {
      if tapInstalled {
        engine.inputNode.removeTap(onBus: 0)
        tapInstalled = false
      }
      if engine.isRunning { engine.stop() }
    }
    engine = nil
    converter = nil
  }

  private func configureEngine(
    voiceProcessing: Bool,
    onChunk: @escaping ([Float]) -> Void,
    onInterruption: @escaping () -> Void
  ) throws {
    let engine = AVAudioEngine()
    self.engine = engine
    let input = engine.inputNode
    let startTime = Date()

    let tapFormat: AVAudioFormat
    if voiceProcessing {
      try input.setVoiceProcessingEnabled(true)
      if #available(macOS 14.0, *) {
        var ducking = input.voiceProcessingOtherAudioDuckingConfiguration
        ducking.enableAdvancedDucking = false
        ducking.duckingLevel = .min
        input.voiceProcessingOtherAudioDuckingConfiguration = ducking
      }
      let nodeFormat = input.outputFormat(forBus: 0)
      let hardwareRate = input.inputFormat(forBus: 0).sampleRate
      let rate = nodeFormat.sampleRate > 0 ? nodeFormat.sampleRate : hardwareRate
      guard rate > 0, let mono = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1) else {
        stop()
        throw CaptureError("No microphone input available")
      }
      tapFormat = mono
      Log.audio.info("Voice processing enabled (node channels \(nodeFormat.channelCount), tap rate \(rate, privacy: .public))")
    } else {
      let nodeFormat = input.outputFormat(forBus: 0)
      guard nodeFormat.channelCount > 0, nodeFormat.sampleRate > 0 else {
        stop()
        throw CaptureError("No microphone input available")
      }
      tapFormat = nodeFormat
      Log.audio.info("Audio tap without voice processing (\(nodeFormat.channelCount, privacy: .public)ch, \(nodeFormat.sampleRate, privacy: .public)Hz)")
    }

    guard let converter = AVAudioConverter(from: tapFormat, to: outFormat) else {
      stop()
      throw CaptureError("Could not set up audio converter")
    }
    self.converter = converter

    input.installTap(onBus: 0, bufferSize: 2048, format: tapFormat) { [weak self] buffer, _ in
      guard let self, let converted = self.convert(buffer) else { return }
      onChunk(converted)
    }
    tapInstalled = true

    configObserver = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange,
      object: engine,
      queue: nil
    ) { [weak self] _ in
      DispatchQueue.main.async { [weak self] in
        guard let self, self.engine === engine else { return }
        if Date().timeIntervalSince(startTime) < 1.0 {
          if engine.isRunning {
            Log.audio.info("Ignoring startup configuration change")
            return
          }
          do {
            try engine.start()
            Log.audio.info("Restarted audio engine after startup configuration change")
            return
          } catch {
            Log.audio.error("Audio engine restart failed: \(error.localizedDescription, privacy: .public)")
            onInterruption()
            return
          }
        }
        if engine.isRunning {
          Log.audio.info("Ignoring configuration change while engine is running")
          return
        }
        onInterruption()
      }
    }

    engine.prepare()
    do {
      try engine.start()
    } catch {
      stop()
      Log.audio.error("Audio engine failed to start: \(error.localizedDescription, privacy: .public)")
      throw CaptureError("Could not start microphone: \(error.localizedDescription)")
    }
    isVoiceProcessingActive = voiceProcessing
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
