import Carbon
import Foundation

enum InputLanguage {
  static func current() -> String {
    let source = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
    if let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceLanguages) {
      let languages = Unmanaged<CFArray>.fromOpaque(raw).takeUnretainedValue() as? [String] ?? []
      if languages.contains(where: { $0.lowercased().hasPrefix("fa") }) {
        return "fa"
      }
    }
    if let raw = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) {
      let id = Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
      if id.localizedCaseInsensitiveContains("Persian") {
        return "fa"
      }
    }
    return "en"
  }

  static func title(for code: String) -> String {
    code == "fa" ? "Persian" : "English"
  }
}
