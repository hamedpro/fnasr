import AVFoundation
import Foundation

final class AudioCapture {
  private let engine = AVAudioEngine()
  private var converter: AVAudioConverter?
  private let outFormat = AVAudioFormat(
    commonFormat: .pcmFormatFloat32,
    sampleRate: 16_000,
    channels: 1,
    interleaved: false
  )!

  func start(onChunk: @escaping ([Float]) -> Void) throws {
    stop()
    let input = engine.inputNode
    let inFormat = input.outputFormat(forBus: 0)
    converter = AVAudioConverter(from: inFormat, to: outFormat)
    input.installTap(onBus: 0, bufferSize: 1024, format: inFormat) { [weak self] buffer, _ in
      guard let self, let converted = self.convert(buffer) else { return }
      onChunk(converted)
    }
    try engine.start()
  }

  func stop() {
    engine.inputNode.removeTap(onBus: 0)
    if engine.isRunning { engine.stop() }
    converter = nil
  }

  private func convert(_ buffer: AVAudioPCMBuffer) -> [Float]? {
    guard let converter else { return nil }
    let ratio = outFormat.sampleRate / buffer.format.sampleRate
    let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
    guard let out = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: capacity) else { return nil }
    var consumed = false
    var error: NSError?
    converter.convert(to: out, error: &error) { _, status in
      if consumed {
        status.pointee = .noDataNow
        return nil
      }
      consumed = true
      status.pointee = .haveData
      return buffer
    }
    guard error == nil, let channel = out.floatChannelData?[0] else { return nil }
    return Array(UnsafeBufferPointer(start: channel, count: Int(out.frameLength)))
  }
}
