import SwiftUI
import UIKit

/// Connects the game to SwiftUI: holds what's on screen, and speaks to VoiceOver.
final class GameModel: ObservableObject, GameView {
    @Published var screen = Screen()
    @Published var paused = false
    @Published var flashOn = false
    @Published var note: String? = nil
    private var noteThen: (() -> Void)? = nil

    /// The last scene that had something to read, shown under "Listen." while you wait.
    @Published var lastScene: String? = nil

    func render(_ s: Screen) {
        let old = screen
        if old.mode == .game, !old.text.isEmpty, old.text != "Listen.", old.text != "Loading…" {
            lastScene = old.title.isEmpty ? old.text : old.title + ". " + old.text
        }
        if s.mode != .game { lastScene = nil }
        if s.id != screen.id { readFocus = 0 }
        screen = s
    }

    /* ---------- Read aloud ---------- */

    /// which item Read aloud is on: 0 is the screen's text, then each choice
    var readFocus = 0
    private let tick = UISelectionFeedbackGenerator()
    private let bump = UIImpactFeedbackGenerator(style: .rigid)

    private func readItems() -> [String] {
        if paused { return ["Paused. Swipe right for the options.", "Resume", "Restart from the last checkpoint", "Quit to the main menu"] }
        let text = narrationOf(screen)
        return [text.isEmpty ? "Listen." : text] + screen.choices.map(\.label)
    }

    func readGesture(_ g: ReadAloudArea.Gesture) {
        let items = readItems()
        readFocus = min(readFocus, items.count - 1)
        switch g {
        case .next, .previous:
            let to = readFocus + (g == .next ? 1 : -1)
            if to < 0 || to >= items.count { bump.impactOccurred(); narrate(items[readFocus], interrupt: true); return }
            readFocus = to
            tick.selectionChanged()
            narrate(items[readFocus], interrupt: true)
        case .repeatScreen:
            readFocus = 0
            narrate(items[0], interrupt: true)
        case .activate:
            if readFocus == 0 { narrate(items[0], interrupt: true); return }
            tick.selectionChanged()
            if paused {
                switch readFocus {
                case 1: closePause()
                case 2: closePause(checkpoint ?? "s1")
                default: closePause("title")
                }
            } else {
                choose(readFocus - 1, screenID: screen.id)
            }
        case .stop:
            Narrator.shared.stop()
        case .pause:
            togglePause()
        }
    }

    func announce(_ msg: String) {
        // queued, so it doesn't cut off whatever VoiceOver is already reading
        let text = NSAttributedString(string: msg, attributes: [.accessibilitySpeechQueueAnnouncement: true])
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    func flash() {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        flashOn = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            withAnimation(.easeOut(duration: 1.4)) { self.flashOn = false }
        }
    }

    func contentNote(_ msg: String, then: @escaping () -> Void) {
        noteThen = then
        note = msg
    }
    func noteDismissed() {
        note = nil
        let t = noteThen
        noteThen = nil
        t?()
    }

    func pauseChanged(_ p: Bool) {
        paused = p
        readFocus = 0
        if reading { narrate(p ? "Paused. Swipe right for the options." : narrationOf(screen), interrupt: true) }
    }

    func togglePause() {
        if paused { closePause() } else { openPause() }
    }
}
