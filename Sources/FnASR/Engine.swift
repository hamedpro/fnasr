import CTinyASR
import Darwin
import Foundation

final class Engine: @unchecked Sendable {
  private var fa: OpaquePointer?
  private var en: OpaquePointer?
  private var session: OpaquePointer?
  private var accepting = false
  private let queue = DispatchQueue(label: "fnasr.engine", qos: .userInteractive)
  private let beam: UInt32 = 4

  func load() async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      queue.async {
        do {
          self.stopLocked()
          self.freeModelsLocked()
          let fa = try self.loadModelLocked(ModelStore.url("fa.tzf").path)
          do {
            let en = try self.loadModelLocked(ModelStore.url("en-ru-uk.tzf").path)
            self.fa = fa
            self.en = en
          } catch {
            tinyasr_free(fa)
            throw error
          }
          Log.engine.info("Models loaded")
          continuation.resume()
        } catch {
          Log.engine.error("Model load failed: \(error.localizedDescription, privacy: .public)")
          continuation.resume(throwing: error)
        }
      }
    }
  }

  func start(language: String) async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      queue.async {
        self.stopLocked()
        guard let model = language == "fa" ? self.fa : self.en else {
          continuation.resume(throwing: EngineError.message("Models are not loaded"))
          return
        }
        var err = [CChar](repeating: 0, count: 512)
        guard let session = tinyasr_session_new(model, language, nil, self.beam, 0, &err, 512) else {
          let message = String(cString: err)
          Log.engine.error("Session start failed: \(message, privacy: .public)")
          continuation.resume(throwing: EngineError.message(message))
          return
        }
        self.session = session
        self.accepting = true
        Log.engine.debug("Session started for \(language, privacy: .public)")
        continuation.resume()
      }
    }
  }

  /// Enqueues audio on the engine queue. Calls after `finish()`/`cancel()` are dropped.
  func push(_ pcm: [Float], completion: @escaping @Sendable (String) -> Void) {
    queue.async {
      guard self.accepting, let session = self.session, !pcm.isEmpty else { return }
      let json = pcm.withUnsafeBufferPointer { buffer -> String in
        guard let base = buffer.baseAddress,
              let raw = tinyasr_session_push(session, base, buffer.count)
        else { return "[]" }
        return String(cString: raw)
      }
      completion(json)
    }
  }

  func finish() async -> String {
    await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
      queue.async {
        self.accepting = false
        guard let session = self.session else {
          continuation.resume(returning: "[]")
          return
        }
        let json = tinyasr_session_finish(session).map { String(cString: $0) } ?? "[]"
        tinyasr_session_free(session)
        self.session = nil
        Log.engine.debug("Session finished")
        continuation.resume(returning: json)
      }
    }
  }

  func cancel() async {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
      queue.async {
        self.stopLocked()
        continuation.resume()
      }
    }
  }

  private func stopLocked() {
    accepting = false
    if let session {
      tinyasr_session_free(session)
      self.session = nil
      Log.engine.debug("Session cancelled")
    }
  }

  private func freeModelsLocked() {
    if let fa { tinyasr_free(fa); self.fa = nil }
    if let en { tinyasr_free(en); self.en = nil }
  }

  private func loadModelLocked(_ path: String) throws -> OpaquePointer {
    var err = [CChar](repeating: 0, count: 512)
    let vad = ModelStore.url("silero_vad.onnx").path
    guard let model = tinyasr_load_file(path, vad, &err, 512) else {
      throw EngineError.message(String(cString: err))
    }
    let para = ModelStore.url("tinypar.tpar").path
    if tinyasr_set_para_file(model, para, &err, 512) == 0 {
      let message = String(cString: err)
      tinyasr_free(model)
      throw EngineError.message(message)
    }
    tinyasr_set_threads(model, performanceCores())
    return model
  }

  private func performanceCores() -> UInt32 {
    for key in ["hw.perflevel0.physicalcpu", "hw.physicalcpu", "hw.logicalcpu"] {
      var value: Int32 = 0
      var size = MemoryLayout<Int32>.size
      if sysctlbyname(key, &value, &size, nil, 0) == 0, value > 0 {
        return UInt32(value)
      }
    }
    return 1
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
