import Foundation

enum ModelStore {
  static let files = [
    "fa.tzf.gz",
    "en-ru-uk.tzf.gz",
    "silero_vad.onnx.gz",
    "tinypar.tpar.gz",
  ]

  static var directory: URL {
    let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    return root.appendingPathComponent("FnASR/models", isDirectory: true)
  }

  static func url(_ name: String) -> URL {
    directory.appendingPathComponent(name)
  }

  static func ensure(progress: @escaping (String) -> Void) async throws {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    for packed in files {
      let unpacked = String(packed.dropLast(3))
      let dest = url(unpacked)
      if FileManager.default.fileExists(atPath: dest.path),
         ((try? dest.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) > 1000 {
        continue
      }
      progress("Downloading \(unpacked)…")
      let remote = URL(string: "https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models/\(packed)")!
      let (tmp, response) = try await URLSession.shared.download(from: remote)
      guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
        throw StoreError.download(packed)
      }
      let gz = url(packed)
      try? FileManager.default.removeItem(at: gz)
      try FileManager.default.moveItem(at: tmp, to: gz)
      progress("Unpacking \(unpacked)…")
      try gunzip(gz, to: dest)
    }
  }

  private static func gunzip(_ source: URL, to dest: URL) throws {
    FileManager.default.createFile(atPath: dest.path, contents: nil)
    let handle = try FileHandle(forWritingTo: dest)
    defer { try? handle.close() }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
    process.arguments = ["-dc", source.path]
    process.standardOutput = handle
    try process.run()
    process.waitUntilExit()
    let size = (try? dest.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
    guard process.terminationStatus == 0, size > 1000 else {
      throw StoreError.unpack(dest.lastPathComponent)
    }
  }

  enum StoreError: LocalizedError {
    case download(String)
    case unpack(String)
    var errorDescription: String? {
      switch self {
      case .download(let name): return "Could not download \(name)"
      case .unpack(let name): return "Could not unpack \(name)"
      }
    }
  }
}
