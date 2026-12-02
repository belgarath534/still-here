import AVFoundation
import UIKit

/// Read aloud: plays the Kokoro recording of a line (Lewis or Emma), or speaks it with the iPhone's own
/// voice when there is no recording (numbers that change) or that voice was chosen.
final class Narrator: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    static let shared = Narrator()
    private var player: AVAudioPlayer?
    private let synth = AVSpeechSynthesizer()
    private var queue: [String] = []
    private var speaking = false

    override init() {
        super.init()
        synth.delegate = self
    }

    func say(_ text: String, interrupt: Bool) {
        if interrupt { stop() }
        queue += narrationParts(text)
        if !speaking { next() }
    }

    func stop() {
        queue.removeAll()
        player?.stop(); player = nil
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        speaking = false
    }

    private func next() {
        guard !queue.isEmpty else { speaking = false; return }
        let text = queue.removeFirst()
        speaking = true
        let voice = readAloud
        if voice == "lewis" || voice == "emma",
           let url = Bundle.main.url(forResource: "kn_\(voice)_\(narrationKey(text))", withExtension: "mp3"),
           let p = try? AVAudioPlayer(contentsOf: url) {
            p.delegate = self
            p.volume = 1
            player = p
            if p.play() { return }
        }
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: voice == "emma" ? "en-GB" : voice == "lewis" ? "en-GB" : "en-US")
        u.rate = min(AVSpeechUtteranceDefaultSpeechRate * 1.1, AVSpeechUtteranceMaximumSpeechRate)
        synth.speak(u)
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { self.next() }
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.next() }
    }
}
