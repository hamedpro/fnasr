import CryptoKit
import Darwin
import Foundation

enum ModelStore {
  struct Spec {
    let unpacked: String
    let packed: String
    let packedSHA256: String
    let unpackedSHA256: String
  }

  /// Pinned Hugging Face revision of TelegramMessenger/TinyASR.
  static let revision = "0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239"

  static let specs: [Spec] = [
    Spec(
      unpacked: "fa.tzf",
      packed: "fa.tzf.gz",
      packedSHA256: "88dce8f9af55e337f325834222808017fe5764a35e5a8ac52375b4779808e71f",
      unpackedSHA256: "a80a02ad9ebf8d07b44ab748f7117a76406dab060b4db24d919095e4aab18d8e"
    ),
    Spec(
      unpacked: "en-ru-uk.tzf",
      packed: "en-ru-uk.tzf.gz",
      packedSHA256: "5215d4e6c90b9c119f1267862d83833ba5b6ea9c28c5df4ebefe4265e26f2f53",
      unpackedSHA256: "78ab8bfdf294829dcc804ec9403283bb9ce4e69483ea59812c49ea5934b7ee69"
    ),
    Spec(
      unpacked: "silero_vad.onnx",
      packed: "silero_vad.onnx.gz",
      packedSHA256: "4f4fd094f7d05a852d037c5c190c91fd2c0b87047f4f788da63ad7322e7fbc13",
      unpackedSHA256: "f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31"
    ),
    Spec(
      unpacked: "tinypar.tpar",
      packed: "tinypar.tpar.gz",
      packedSHA256: "cc84c450dd4e4fd84932e09f1e4154cced22ce2026a2e949d26ceeca072a4d50",
      unpackedSHA256: "0a1d94dd4580a67ba3a38946ff66681e2640bf02e411604410a12b6103896ac9"
    ),
  ]

  static var directory: URL {
    let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    return root.appendingPathComponent("FnASR/models", isDirectory: true)
  }

  static func url(_ name: String) -> URL {
    directory.appendingPathComponent(name)
  }

  static func ensure(progress: @escaping @Sendable (String) -> Void) async throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    for spec in specs {
      if await isInstalled(spec) {
        try? FileManager.default.removeItem(at: url(spec.packed))
        continue
      }
      try await install(spec, progress: progress)
    }
  }

  static func validateOnDisk() async -> [(spec: Spec, ok: Bool)] {
    var results: [(Spec, Bool)] = []
    for spec in specs {
      results.append((spec, await isInstalled(spec)))
    }
    return results.map { (spec: $0.0, ok: $0.1) }
  }

  static func removeAll() {
    let fm = FileManager.default
    for spec in specs {
      for name in [spec.unpacked, spec.packed, spec.packed + ".part", spec.unpacked + ".tmp"] {
        try? fm.removeItem(at: url(name))
      }
    }
  }

  private static func isInstalled(_ spec: Spec) async -> Bool {
    let dest = url(spec.unpacked)
    guard let size = (try? dest.resourceValues(forKeys: [.fileSizeKey]))?.fileSize, size > 1000 else {
      return false
    }
    let actual: String? = try? await offload { try hash(dest) }
    return actual == spec.unpackedSHA256
  }

  private static func install(
    _ spec: Spec,
    progress: @escaping @Sendable (String) -> Void
  ) async throws {
    let part = url(spec.packed + ".part")
    let tmp = url(spec.unpacked + ".tmp")
    let dest = url(spec.unpacked)
    let remote = URL(
      string: "https://huggingface.co/TelegramMessenger/TinyASR/resolve/\(revision)/models/\(spec.packed)"
    )!
    var lastError: Error?

    for attempt in 1...3 {
      do {
        try? FileManager.default.removeItem(at: part)
        try? FileManager.default.removeItem(at: tmp)
        progress("Downloading \(spec.unpacked)…")
        let request = URLRequest(
          url: remote,
          cachePolicy: .reloadIgnoringLocalAndRemoteCacheData,
          timeoutInterval: 60
        )
        try await ModelDownloader().download(request, to: part) { fraction in
          let percent = Int((fraction * 100).rounded())
          progress("Downloading \(spec.unpacked)… \(percent)%")
        }
        let packedHash: String? = try? await offload { try hash(part) }
        guard packedHash == spec.packedSHA256 else {
          throw StoreError.corrupt(spec.packed)
        }
        progress("Unpacking \(spec.unpacked)…")
        try await gunzip(part, to: tmp)
        let unpackedHash: String? = try? await offload { try hash(tmp) }
        guard unpackedHash == spec.unpackedSHA256 else {
          throw StoreError.corrupt(spec.unpacked)
        }
        if rename(tmp.path, dest.path) != 0 {
          throw StoreError.unpack(tmp.lastPathComponent)
        }
        try? FileManager.default.removeItem(at: part)
        try? FileManager.default.removeItem(at: url(spec.packed))
        Log.models.info("Installed \(spec.unpacked, privacy: .public)")
        lastError = nil
        return
      } catch {
        lastError = error
        Log.models.error("Install failed for \(spec.unpacked, privacy: .public): \(error.localizedDescription, privacy: .public)")
        try? FileManager.default.removeItem(at: part)
        try? FileManager.default.removeItem(at: tmp)
        if attempt < 3 {
          try? await Task.sleep(nanoseconds: UInt64(attempt) * 1_000_000_000)
        }
      }
    }
    throw lastError ?? StoreError.download(spec.packed)
  }

  private static func gunzip(_ source: URL, to dest: URL) async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      DispatchQueue.global(qos: .utility).async {
        do {
          FileManager.default.createFile(atPath: dest.path, contents: nil)
          let handle = try FileHandle(forWritingTo: dest)
          defer { try? handle.close() }
          let process = Process()
          process.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
          process.arguments = ["-dc", source.path]
          process.standardOutput = handle
          process.standardError = FileHandle.nullDevice
          try process.run()
          process.waitUntilExit()
          guard process.terminationStatus == 0 else {
            continuation.resume(throwing: StoreError.unpack(dest.lastPathComponent))
            return
          }
          let size = (try? dest.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
          guard size > 1000 else {
            continuation.resume(throwing: StoreError.unpack(dest.lastPathComponent))
            return
          }
          continuation.resume()
        } catch {
          continuation.resume(throwing: error)
        }
      }
    }
  }

  private static func offload<T: Sendable>(_ body: @escaping @Sendable () throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<T, Error>) in
      DispatchQueue.global(qos: .utility).async {
        do {
          continuation.resume(returning: try body())
        } catch {
          continuation.resume(throwing: error)
        }
      }
    }
  }

  private static func hash(_ file: URL) throws -> String {
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    var hasher = SHA256()
    while true {
      let data = try handle.read(upToCount: 1 << 20) ?? Data()
      if data.isEmpty { break }
      hasher.update(data: data)
    }
    return hasher.finalize().map { String(format: "%02x", $0) }.joined()
  }

  enum StoreError: LocalizedError {
    case download(String)
    case unpack(String)
    case corrupt(String)

    var errorDescription: String? {
      switch self {
      case .download(let name): return "Could not download \(name)"
      case .unpack(let name): return "Could not unpack \(name)"
      case .corrupt(let name): return "Downloaded \(name) failed verification"
      }
    }
  }
}

private final class ModelDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
  private var continuation: CheckedContinuation<Void, Error>?
  private var session: URLSession?
  private var destination: URL?
  private var progress: (@Sendable (Double) -> Void)?
  private var moved = false
  private var failure: Error?

  func download(
    _ request: URLRequest,
    to destination: URL,
    progress: @escaping @Sendable (Double) -> Void
  ) async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      self.continuation = continuation
      self.destination = destination
      self.progress = progress
      self.moved = false
      self.failure = nil
      let config = URLSessionConfiguration.ephemeral
      config.timeoutIntervalForRequest = 60
      config.timeoutIntervalForResource = 900
      config.waitsForConnectivity = false
      let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
      self.session = session
      session.downloadTask(with: request).resume()
    }
  }

  func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64,
    totalBytesExpectedToWrite: Int64
  ) {
    guard totalBytesExpectedToWrite > 0 else { return }
    progress?(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
  }

  func urlSession(
    _ session: URLSession,
    downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    let name = downloadTask.originalRequest?.url?.lastPathComponent ?? "model"
    guard let http = downloadTask.response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      failure = ModelStore.StoreError.download(name)
      return
    }
    guard let destination else {
      failure = ModelStore.StoreError.download(name)
      return
    }
    do {
      try? FileManager.default.removeItem(at: destination)
      try FileManager.default.moveItem(at: location, to: destination)
      moved = true
    } catch {
      failure = error
    }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    let continuation = self.continuation
    self.continuation = nil
    session.finishTasksAndInvalidate()
    if let error {
      continuation?.resume(throwing: error)
      return
    }
    if let failure {
      continuation?.resume(throwing: failure)
      return
    }
    if moved {
      continuation?.resume()
    } else {
      let name = task.originalRequest?.url?.lastPathComponent ?? "model"
      continuation?.resume(throwing: ModelStore.StoreError.download(name))
    }
  }
}
