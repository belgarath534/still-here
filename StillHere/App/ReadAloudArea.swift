import SwiftUI
import UIKit

/// Read aloud's controls, over the whole screen: swipe right / left to move between the screen's text
/// and its choices, double-tap to choose, swipe up to hear the screen again, two-finger tap to stop
/// the voice, two-finger double-tap to pause. With VoiceOver on it asks for direct touch.
struct ReadAloudArea: UIViewRepresentable {
    enum Gesture { case next, previous, activate, repeatScreen, stop, pause }
    let onGesture: (Gesture) -> Void

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        v.isAccessibilityElement = true
        v.accessibilityTraits = [.allowsDirectInteraction]
        v.accessibilityLabel = "Read aloud controls"
        let c = context.coordinator
        for (dir, g) in [(UISwipeGestureRecognizer.Direction.right, Gesture.next), (.left, .previous), (.up, .repeatScreen), (.down, .next)] {
            let s = UISwipeGestureRecognizer(target: c, action: #selector(Coordinator.swiped(_:)))
            s.direction = dir
            c.swipes[s] = g
            v.addGestureRecognizer(s)
        }
        let pause = UITapGestureRecognizer(target: c, action: #selector(Coordinator.pause))
        pause.numberOfTouchesRequired = 2; pause.numberOfTapsRequired = 2
        let stop = UITapGestureRecognizer(target: c, action: #selector(Coordinator.stop))
        stop.numberOfTouchesRequired = 2; stop.numberOfTapsRequired = 1
        stop.require(toFail: pause)
        let choose = UITapGestureRecognizer(target: c, action: #selector(Coordinator.activate))
        choose.numberOfTapsRequired = 2
        for g in [pause, stop, choose] { v.addGestureRecognizer(g) }
        return v
    }
    func updateUIView(_ v: UIView, context: Context) { context.coordinator.parent = self }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject {
        var parent: ReadAloudArea
        var swipes: [UISwipeGestureRecognizer: Gesture] = [:]
        init(_ p: ReadAloudArea) { parent = p }
        @objc func swiped(_ s: UISwipeGestureRecognizer) { if let g = swipes[s] { parent.onGesture(g) } }
        @objc func activate() { parent.onGesture(.activate) }
        @objc func stop() { parent.onGesture(.stop) }
        @objc func pause() { parent.onGesture(.pause) }
    }
}
