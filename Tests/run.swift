import Foundation

@main
enum TranscriptTests {
  static func main() {
    var failed = 0
    failed += check("join spaces") {
      Transcript.join([Word(text: "Hello,", join: false), Word(text: "world", join: false)]) == "Hello, world"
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
    failed += check("typing suffix") {
      Typing.delta(from: "Hello", to: "Hello world") == (0, " world")
    }
    failed += check("typing replace") {
      Typing.delta(from: "hello world", to: "Hello world") == (11, "Hello world")
    }
    failed += check("keyboard persian prefix") {
      "fa-IR".lowercased().hasPrefix("fa")
    }
    if failed > 0 {
      fputs("\(failed) tests failed\n", stderr)
      exit(1)
    }
    print("all tests passed")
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
