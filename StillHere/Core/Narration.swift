import Foundation

// "Game reads aloud": the game speaks its own screens, so it can be played without VoiceOver.
// Every screen, choice and announcement was recorded ahead of time with Kokoro (tools/make_narration.py),
// in two voices, Lewis and Emma. A recording is found by a hash of its exact words; anything without
// one (numbers that change, like "Water 70") is spoken by the iPhone's own voice instead.

/// What is read aloud when a screen appears.
func narrationOf(_ s: Screen) -> String {
    let text = s.text.trimmingCharacters(in: .whitespacesAndNewlines)
    let title = s.title.trimmingCharacters(in: .whitespacesAndNewlines)
    if title.isEmpty { return text }
    if text.isEmpty { return title }
    return title + "\n\n" + text
}

/// Read aloud plays a screen paragraph by paragraph (the title is one too), so a paragraph that
/// changes (a number) doesn't stop the rest from playing in the recorded voice.
func narrationParts(_ text: String) -> [String] {
    text.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
}

/// The name a recording of `text` is stored under: FNV-1a 64-bit of its UTF-8 bytes, in hex.
/// tools/make_narration.py uses the same function.
func narrationKey(_ text: String) -> String {
    var h: UInt64 = 0xcbf29ce484222325
    for b in text.trimmingCharacters(in: .whitespacesAndNewlines).utf8 {
        h ^= UInt64(b)
        h = h &* 0x100000001b3
    }
    return String(h, radix: 16)
}

/* ---------- the setting ---------- */

let READ_VOICES = ["off", "lewis", "emma", "iphone"]
let READ_NAMES = ["off": "off", "lewis": "Lewis", "emma": "Emma", "iphone": "the iPhone's own voice"]
/// off, or which voice reads the game
var readAloud: String {
    get { UserDefaults.standard.string(forKey: "stillhere-readaloud").flatMap { READ_VOICES.contains($0) ? $0 : nil } ?? "off" }
    set { UserDefaults.standard.set(newValue, forKey: "stillhere-readaloud") }
}
var reading: Bool { readAloud != "off" }
/// The app plugs in the narrator. `interrupt` stops whatever it was saying first.
var onNarrate: ((String, Bool) -> Void)? = nil
/// Tests read what was narrated here.
var narrated: [String] = []

func narrate(_ text: String, interrupt: Bool) {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard reading, !t.isEmpty else { return }
    narrated.append(t)
    onNarrate?(t, interrupt)
}

/// Switches to the next voice and lets the player hear it.
func nextReadVoice() {
    let v = READ_VOICES[(READ_VOICES.firstIndex(of: readAloud)! + 1) % READ_VOICES.count]
    readAloud = v
}
