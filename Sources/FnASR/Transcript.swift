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
  var liveText: String {
    let parts = [Self.join(committed), Self.join(open), Self.join(tail)].filter { !$0.isEmpty }
    return parts.joined(separator: " ")
  }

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
          let value = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
    else { return [] }
    return value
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
    guard let rows = value as? [[String: Any]] else { return [] }
    return rows.compactMap { row in
      guard let text = row["text"] as? String else { return nil }
      return Word(text: text, join: row["join"] as? Bool ?? false)
    }
  }
}

enum Typing {
  static func delta(from typed: String, to next: String) -> (delete: Int, insert: String) {
    if next.hasPrefix(typed) {
      return (0, String(next.dropFirst(typed.count)))
    }
    let shared = zip(typed, next).prefix { $0 == $1 }.count
    return (typed.count - shared, String(next.dropFirst(shared)))
  }
}
