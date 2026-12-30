import Foundation

struct Word: Equatable {
  var text: String
  var join: Bool
}

struct Transcript: Equatable {
  var committed: [Word] = []
  var open: [Word] = []
  var tail: [Word] = []

  var committedText: String { Self.join(committed) }
  var liveText: String { Self.join(committed + open + tail) }

  mutating func apply(_ events: [[String: Any]]) {
    for event in events {
      switch event["type"] as? String {
      case "commit":
        committed.append(contentsOf: Self.words(event["words"]))
        open = []
        tail = []
      case "replace":
        committed = Self.words(event["words"])
        open = []
        tail = []
      case "partial":
        open = Self.words(event["open"])
        tail = Self.words(event["tail"])
      default:
        break
      }
    }
  }

  static func parse(_ json: String) -> [[String: Any]] {
    guard let data = json.data(using: .utf8),
          let value = try? JSONSerialization.jsonObject(with: data)
    else { return [] }
    if let rows = value as? [[String: Any]] { return rows }
    guard let rows = value as? [Any] else { return [] }
    return rows.compactMap { row in
      if let dict = row as? [String: Any] { return dict }
      if let dict = row as? NSDictionary { return dict as? [String: Any] }
      return nil
    }
  }

  static func join(_ words: [Word]) -> String {
    var out = ""
    for (index, word) in words.enumerated() {
      if word.text == "\n" || word.text == "\n\n" {
        out += word.text
        continue
      }
      if index > 0 && !word.join && !out.hasSuffix("\n") { out += " " }
      out += word.text
    }
    return out.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func words(_ value: Any?) -> [Word] {
    let rows: [[String: Any]]
    if let typed = value as? [[String: Any]] {
      rows = typed
    } else if let any = value as? [Any] {
      rows = any.compactMap { row in
        if let dict = row as? [String: Any] { return dict }
        if let dict = row as? NSDictionary { return dict as? [String: Any] }
        return nil
      }
    } else {
      return []
    }
    return rows.compactMap { row in
      guard let text = row["text"] as? String else { return nil }
      let join = (row["join"] as? Bool) ?? (row["join"] as? NSNumber)?.boolValue ?? false
      return Word(text: text, join: join)
    }
  }
}

enum TypeAction: Equatable {
  case backspace(Int)
  case text(String)
  case newline
}

struct TypingPlan: Equatable {
  var actions: [TypeAction] = []
  var isEmpty: Bool { actions.isEmpty }
}

enum Typing {
  /// Keeps each synthetic Unicode key event small; some apps drop or truncate
  /// long strings passed to `CGEventKeyboardSetUnicodeString`.
  static let maxChunkUTF16 = 16

  static func plan(from typed: String, to next: String) -> TypingPlan {
    guard typed != next else { return TypingPlan() }
    let shared = zip(typed, next).prefix { $0 == $1 }.count
    let deleteCount = typed.count - shared
    let suffix = String(next.dropFirst(shared))

    var actions: [TypeAction] = []
    if deleteCount > 0 {
      actions.append(.backspace(deleteCount))
    }

    var buffer = ""
    var bufferUnits = 0

    func flush() {
      guard !buffer.isEmpty else { return }
      actions.append(.text(buffer))
      buffer = ""
      bufferUnits = 0
    }

    for character in suffix {
      if character == "\n" {
        flush()
        actions.append(.newline)
        continue
      }
      let units = character.utf16.count
      if bufferUnits > 0 && bufferUnits + units > maxChunkUTF16 {
        flush()
      }
      buffer.append(character)
      bufferUnits += units
    }
    flush()

    return TypingPlan(actions: actions)
  }
}
