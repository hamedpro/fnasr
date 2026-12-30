import CTinyASR
import Foundation

final class Engine: @unchecked Sendable {
  private var fa: OpaquePointer?
  private var en: OpaquePointer?
  private var session: OpaquePointer?
  private let queue = DispatchQueue(label: "fnasr.engine", qos: .userInteractive)

  func load() throws {
    try queue.sync {
      fa = try loadModel(ModelStore.url("fa.tzf").path)
      en = try loadModel(ModelStore.url("en-ru-uk.tzf").path)
    }
  }

  func start(language: String) throws {
    try queue.sync {
      stopLocked()
      guard let model = language == "fa" ? fa : en else {
        throw EngineError.message("Models are not loaded")
      }
      var err = [CChar](repeating: 0, count: 512)
      session = tinyasr_session_new(model, language, nil, 1, 0, &err, 512)
      if session == nil {
        throw EngineError.message(String(cString: err))
      }
    }
  }

  func push(_ pcm: [Float]) -> String {
    queue.sync {
      guard let session else { return "[]" }
      return pcm.withUnsafeBufferPointer { buffer in
        guard let base = buffer.baseAddress else { return "[]" }
        guard let json = tinyasr_session_push(session, base, buffer.count) else { return "[]" }
        return String(cString: json)
      }
    }
  }

  func finish() -> String {
    queue.sync {
      guard let session else { return "[]" }
      let json = tinyasr_session_finish(session).map { String(cString: $0) } ?? "[]"
      tinyasr_session_free(session)
      self.session = nil
      return json
    }
  }

  func cancel() {
    queue.sync { stopLocked() }
  }

  private func stopLocked() {
    if let session {
      tinyasr_session_free(session)
      self.session = nil
    }
  }

  private func loadModel(_ path: String) throws -> OpaquePointer {
    var err = [CChar](repeating: 0, count: 512)
    let vad = ModelStore.url("silero_vad.onnx").path
    guard let model = tinyasr_load_file(path, vad, &err, 512) else {
      throw EngineError.message(String(cString: err))
    }
    let para = ModelStore.url("tinypar.tpar").path
    if tinyasr_set_para_file(model, para, &err, 512) == 0 {
      tinyasr_free(model)
      throw EngineError.message(String(cString: err))
    }
    var cores: Int32 = 4
    var size = MemoryLayout<Int32>.size
    sysctlbyname("hw.perflevel0.physicalcpu", &cores, &size, nil, 0)
    tinyasr_set_threads(model, UInt32(max(1, cores)))
    return model
  }

  enum EngineError: LocalizedError {
    case message(String)
    var errorDescription: String? {
      switch self {
      case .message(let text): return text
      }
    }
  }
}
