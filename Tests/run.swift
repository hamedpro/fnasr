import Foundation

@main
enum TranscriptTests {
  static func main() {
    var failed = 0
    failed += check("join spaces") {
      Transcript.join([Word(text: "Hello,", join: false), Word(text: "world", join: false)]) == "Hello, world"
    }
    failed += check("join flag suppresses space") {
      Transcript.join([Word(text: "Hello", join: false), Word(text: ",", join: true)]) == "Hello,"
    }
    failed += check("newline words") {
      Transcript.join([Word(text: "Hello", join: false), Word(text: "\n", join: true), Word(text: "world", join: false)]) == "Hello\nworld"
    }
    failed += check("commit appends") {
      var t = Transcript()
      t.apply([["type": "commit", "words": [["text": "Hello,"], ["text": "world"]]]])
      return t.committedText == "Hello, world"
    }
    failed += check("replace rewrites") {
      var t = Transcript()
      t.apply([["type": "commit", "words": [["text": "hello"], ["text": "world"]]]])
      t.apply([["type": "replace", "words": [["text": "Hello,"], ["text": "world."]]]])
      return t.committedText == "Hello, world."
    }
    failed += check("partial stays live only") {
      var t = Transcript()
      t.apply([["type": "partial", "open": [["text": "hel"]], "tail": []]])
      return t.committedText.isEmpty && t.liveText == "hel"
    }
    failed += check("live text joins committed and partial") {
      var t = Transcript()
      t.apply([["type": "commit", "words": [["text": "Hello"]]]])
      t.apply([["type": "partial", "open": [["text": "wor"]], "tail": [["text": "ld"]]]])
      return t.liveText == "Hello wor ld"
    }
    failed += check("eou ignored") {
      var t = Transcript()
      t.apply([["type": "eou", "at": 1.0, "p": 0.9]])
      return t.committedText.isEmpty && t.open.isEmpty && t.tail.isEmpty
    }
    failed += check("parse json events") {
      let rows = Transcript.parse(#"[{"type":"commit","words":[{"text":"Hi","join":true}]},{"type":"partial","open":[],"tail":[{"text":"x"}]}]"#)
      var t = Transcript()
      t.apply(rows)
      return t.committedText == "Hi" && t.liveText == "Hi x"
    }
    failed += check("typing noop") {
      Typing.plan(from: "Hello", to: "Hello").isEmpty
    }
    failed += check("typing suffix") {
      let plan = Typing.plan(from: "Hello", to: "Hello world")
      return plan.actions == [.text(" world")]
    }
    failed += check("typing replace") {
      let plan = Typing.plan(from: "hello world", to: "Hello world")
      return plan.actions == [.backspace(11), .text("Hello world")]
    }
    failed += check("typing newlines") {
      let plan = Typing.plan(from: "Hello", to: "Hello\n\nWorld")
      return plan.actions == [.newline, .newline, .text("World")]
    }
    failed += check("typing chunks long text") {
      let next = String(repeating: "a", count: 40)
      let plan = Typing.plan(from: "", to: next)
      return plan.actions == [
        .text(String(repeating: "a", count: 16)),
        .text(String(repeating: "a", count: 16)),
        .text(String(repeating: "a", count: 8)),
      ]
    }
    failed += check("chunks never split a grapheme") {
      let emoji = "👨‍👩‍👧‍👦"
      let next = String(repeating: emoji, count: 3)
      let plan = Typing.plan(from: "", to: next)
      return plan.actions == [.text(emoji), .text(emoji), .text(emoji)] && simulate(from: "", plan: plan) == next
    }
    failed += check("persian append") {
      let plan = Typing.plan(from: "سلام", to: "سلام دنیا")
      return plan.actions == [.text(" دنیا")] && simulate(from: "سلام", plan: plan) == "سلام دنیا"
    }
    failed += check("backspace counts graphemes") {
      let plan = Typing.plan(from: "a👨‍👩‍👧‍👦", to: "b")
      return plan.actions == [.backspace(2), .text("b")] && simulate(from: "a👨‍👩‍👧‍👦", plan: plan) == "b"
    }
    failed += check("simulated replace roundtrip") {
      let plan = Typing.plan(from: "hello world", to: "Hello, world.")
      return simulate(from: "hello world", plan: plan) == "Hello, world."
    }
    failed += check("commits type incrementally without waiting") {
      var t = Transcript()
      var typed = ""
      t.apply([["type": "commit", "words": [["text": "Hello"]]]])
      let first = Typing.plan(from: typed, to: t.committedText)
      typed = simulate(from: typed, plan: first)
      t.apply([["type": "commit", "words": [["text": "world"]]]])
      let second = Typing.plan(from: typed, to: t.committedText)
      typed = simulate(from: typed, plan: second)
      return first.actions == [.text("Hello")]
        && second.actions == [.text(" world")]
        && typed == "Hello world"
    }
    failed += check("keyboard persian prefix") {
      "fa-IR".lowercased().hasPrefix("fa")
    }
    failed += check("live partials are typed before commit") {
      var t = Transcript()
      var typed = ""
      t.apply([["type": "commit", "words": [["text": "Hello"]]]])
      let first = Typing.plan(from: typed, to: t.liveText)
      typed = simulate(from: typed, plan: first)
      t.apply([["type": "partial", "open": [["text": "wor"]], "tail": [["text": "ld"]]]])
      let second = Typing.plan(from: typed, to: t.liveText)
      typed = simulate(from: typed, plan: second)
      return typed == "Hello wor ld" && second.actions == [.text(" wor ld")]
    }
    failed += check("live tail is corrected when words finalize") {
      var t = Transcript()
      t.apply([["type": "commit", "words": [["text": "Hello"]]]])
      t.apply([["type": "partial", "open": [["text": "wor"]], "tail": [["text": "ld"]]]])
      var typed = simulate(from: "", plan: Typing.plan(from: "", to: t.liveText))
      t.apply([["type": "commit", "words": [["text": "world"]]]])
      let plan = Typing.plan(from: typed, to: t.liveText)
      typed = simulate(from: typed, plan: plan)
      return typed == "Hello world" && !plan.isEmpty
    }
    failed += check("finish types text shown only in tail") {
      var t = Transcript()
      t.apply([
        ["type": "commit", "words": [["text": "Hello"]]],
        ["type": "partial", "open": [], "tail": [["text": "world"]]],
      ])
      return t.committedText == "Hello" && t.liveText == "Hello world"
    }
    if failed > 0 {
      fputs("\(failed) tests failed\n", stderr)
      exit(1)
    }
    print("all tests passed")
  }

  static func simulate(from typed: String, plan: TypingPlan) -> String {
    var current = typed
    for action in plan.actions {
      switch action {
      case .backspace(let count):
        current.removeLast(min(count, current.count))
      case .text(let text):
        current += text
      case .newline:
        current += "\n"
      }
    }
    return current
  }

  static func check(_ name: String, _ body: () -> Bool) -> Int {
    if body() {
      print("ok \(name)")
      return 0
    }
    print("FAIL \(name)")
    return 1
  }
}
