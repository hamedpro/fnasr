import ApplicationServices
import Foundation

enum Typer {
  static func apply(_ plan: TypingPlan) {
    guard !plan.actions.isEmpty else { return }
    let source = CGEventSource(stateID: .hidSystemState)
    for action in plan.actions {
      switch action {
      case .backspace(let count):
        for _ in 0..<count {
          tap(key: 51, source: source)
          usleep(1_000)
        }
      case .text(let text):
        postUnicode(text, source: source)
        usleep(1_000)
      case .newline:
        tap(key: 36, source: source)
        usleep(1_000)
      }
    }
  }

  private static func postUnicode(_ text: String, source: CGEventSource?) {
    let utf16 = Array(text.utf16)
    guard !utf16.isEmpty else { return }
    let down = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true)
    down?.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
    down?.post(tap: .cghidEventTap)
    let up = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
    up?.keyboardSetUnicodeString(stringLength: utf16.count, unicodeString: utf16)
    up?.post(tap: .cghidEventTap)
  }

  private static func tap(key: CGKeyCode, source: CGEventSource?) {
    CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true)?.post(tap: .cghidEventTap)
    CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false)?.post(tap: .cghidEventTap)
  }
}
