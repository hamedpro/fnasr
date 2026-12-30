import os

enum Log {
  static let app = Logger(subsystem: "com.hamedpro.fnasr", category: "app")
  static let hotkey = Logger(subsystem: "com.hamedpro.fnasr", category: "hotkey")
  static let audio = Logger(subsystem: "com.hamedpro.fnasr", category: "audio")
  static let engine = Logger(subsystem: "com.hamedpro.fnasr", category: "engine")
  static let models = Logger(subsystem: "com.hamedpro.fnasr", category: "models")
  static let typing = Logger(subsystem: "com.hamedpro.fnasr", category: "typing")
}
