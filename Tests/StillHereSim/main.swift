// Plays the whole game automatically, much faster than real time, with a silent stand-in
// for the sound system that knows how long every real sound file is.
// Run: swift run StillHereSim [chapter names...]
@testable import StillHereCore
import Foundation

final class MockAudio: AudioBackend {
    var durations: [String: Double] = [:]
    var loaded: [String: Double] = [:]
    var stored: [String: PCM] = [:]
    var played: [String] = []
    init() {
        let url = Bundle.module.url(forResource: "durations", withExtension: "json")!
        durations = try! JSONDecoder().decode([String: Double].self, from: Data(contentsOf: url))
    }
    func load(_ names: [String]) async -> Bool {
        for n in names {
            guard let d = durations[n] else { print("  !! no sound file for \(n)"); return false }
            loaded[n] = d
        }
        return true
    }
    func unload(_ names: [String]) { for n in names { loaded[n] = nil } }
    func duration(_ name: String) -> Double? { loaded[name] }
    func pcm(_ name: String) -> PCM? {
        if let p = stored[name] { return p }
        guard let d = loaded[name] else { return nil }
        return PCM([Float](repeating: 0, count: Int(d * 1000)), rate: 1000)
    }
    func store(_ name: String, _ pcm: PCM?) { stored[name] = pcm; loaded[name] = pcm?.duration }
    func play(_ src: Source, _ p: PlayParams) -> Int {
        if case .named(let n) = src { played.append(n) }
        return 0
    }
    func stopAll(includeKeep: Bool) {}
    func setBed(_ key: String, _ src: Source, _ p: PlayParams, gain: Double, fade: Double) {}
    func setBedLowpass(_ key: String, _ freq: Double, fade: Double) {}
    func music(_ name: String, vol: Double, fade: Double) {}
    func musicCut() {}
    func setMaster(_ v: Double) {}
    func setMusicVolume(_ v: Double) {}
    func suspend() {}
    func resume() {}
    func haptic(_ kind: String) {}
    func record(seconds: Double) async throws -> PCM { PCM([Float](repeating: 0, count: Int(seconds * 1000)), rate: 1000) }
}

final class MockView: GameView {
    var log: [String] = []
    var notes = 0
    /// everything the game would read aloud, for recording with Kokoro (STILLHERE_TEXTLOG)
    var spoken: Set<String> = []
    func render(_ s: Screen) {
        let n = narrationOf(s)
        if !n.isEmpty { spoken.insert(n) }
        for c in s.choices { spoken.insert(c.label) }
    }
    func announce(_ msg: String) { spoken.insert(msg) }
    func flash() {}
    func contentNote(_ msg: String, then: @escaping () -> Void) { notes += 1; then() }
    func pauseChanged(_ paused: Bool) {}
}

struct Failure: Error { let msg: String }

let SPEED = 40.0
let mockAudio = MockAudio()
let mockView = MockView()
var missing: [String: Set<String>] = [:]
var currentRun = ""

/// Waits (in game time) until `cond` is true.
@MainActor func waitFor(_ what: String, _ timeoutMs: Double = 400_000, _ cond: () -> Bool) async throws {
    let deadline = nowMs() + timeoutMs / SPEED
    while !cond() {
        if nowMs() > deadline { throw Failure(msg: "timed out waiting for \(what); screen is “\(screen.title)”: \(screen.text.prefix(60))") }
        try await Task.sleep(nanoseconds: 1_000_000)
    }
}
@MainActor func waitTitle(_ p: String) async throws { try await waitFor("title “\(p)”") { screen.title.hasPrefix(p) } }
@MainActor func waitChoice(_ p: String) async throws { try await waitFor("choice “\(p)”") { screen.choices.contains { $0.label.hasPrefix(p) } } }
@MainActor func click(_ p: String) async throws {
    try await waitChoice(p)
    let i = screen.choices.firstIndex { $0.label.hasPrefix(p) }!
    choose(i, screenID: screen.id)
    try await Task.sleep(nanoseconds: 3_000_000)
}
@MainActor func note() -> String { "\(screen.title) | " + screen.text.prefix(50).replacingOccurrences(of: "\n", with: " ") }

/* ---------- chapter scripts ---------- */

@MainActor func ch1() async throws {
    try await waitTitle("3:12"); try await click("Listen")
    try await waitTitle("Knocking"); try await click("Stay silent")
    try await waitTitle("The closet"); try await click("Continue")
    try await waitTitle("Unknown caller"); try await click("Answer")
    try await waitTitle("The call"); try await click("Continue")
    try await waitTitle("Don't move")
    try await waitTitle("It left"); try await click("Step into")
    try await waitTitle("The hallway"); try await click("I'm ready")
    for r in 1...3 {
        try await waitFor("round \(r)") { roundLive && chaseRoundN == Double(r) }
        try await click(roundSide > 0 ? "Dodge left" : "Dodge right")
        if r < 3 { try await waitFor("round \(r + 1) starts") { chaseRoundN == Double(r + 1) } }
    }
    try await click("Keep going")
    try await waitTitle("The front door"); try await click("Keep going to the bathroom")
    try await waitTitle("The bathroom"); try await click("Wait")
    try await waitTitle("Wait for the sun")
    try await waitTitle("Dawn"); try await click("Open the bathroom")
    try await waitTitle("You survived"); try await click("Main menu")
    try await waitTitle("Still here")
}

@MainActor func ch2() async throws {
    try await waitTitle("Chapter Two"); try await click("Lie down")
    try await waitTitle("Unknown caller"); try await click("Decline")
    try await waitTitle("The call"); try await click("Continue")
    try await waitTitle("Waiting"); try await click("Wait")
    while true {
        try await waitFor("door or car") { screen.title == "Someone's at the door" || screen.title.hasPrefix("The car") || screen.title == "Silence" }
        if screen.title.hasPrefix("The car") { break }
        if screen.title == "Silence" { try await click("Keep waiting"); try await waitFor("next knock") { screen.title != "Silence" }; continue }
        let v = visits[visitN]
        try await click(v == "real" ? "Open the door" : "Stay quiet")
        try await waitFor("door answered") { screen.title != "Someone's at the door" }
    }
    try await click("Close your eyes")
    try await waitTitle("End of Chapter Two")
}

@MainActor func ch3() async throws {
    try await waitTitle("Chapter Three"); try await click("Listen")
    try await waitTitle("The radio"); try await click("Turn the radio off")
    try await waitTitle("The back seat"); try await click("Continue")
    try await waitTitle("The trunk"); try await click("Agree")
    try await waitTitle("Gas-N-Go"); try await click("Lock the doors")
    for r in 1...4 {
        try await waitFor("tap \(r)") { lockLive && lockRound == Double(r) }
        try await click(lockSide < 0 ? "Lock the left" : "Lock the right")
        if r < 4 { try await waitFor("round \(r + 1)") { lockRound == Double(r + 1) } }
    }
    try await click("Keep waiting")
    try await waitTitle("Two voices"); try await click(realSide < 0 ? "Unlock the left" : "Unlock the right")
    try await waitTitle("Go"); try await click("Keep driving")
    try await waitTitle("Sunrise"); try await click("Rest your head")
    try await waitTitle("End of Chapter Three")
}

@MainActor func ch4() async throws {
    try await waitTitle("Chapter Four"); try await click("Listen")
    try await waitTitle("The plan"); try await click("I'm ready")
    while currentScene == "c4sneak" {
        try await waitFor("breath") { breathLive || currentScene != "c4sneak" }
        if currentScene != "c4sneak" { break }
        try await click(SNEAK[sneakStep])
        try await waitFor("breath ends") { !breathLive || currentScene != "c4sneak" }
    }
    try await waitTitle("Locked in"); try await click("Walk away")
    for _ in 0..<3 { try await waitTitle("Don't stop"); try await click("Keep walking") }
    try await waitTitle("Hold on")
    try await waitTitle("Ending: Escape"); try await click("Listen to the morning news")
    try await waitTitle("Morning news")
}

@MainActor func interlude() async throws {
    try await waitTitle("Interlude: The Station"); try await click("Tell the truth")
    try await waitTitle("The cruiser"); try await click("Continue")
    for t in ["Interview Room B", "Mrs. Alvarez", "The doors"] { try await waitTitle(t); try await click("“") }
    try await waitTitle("The tape"); try await click("Wait")
    try await waitTitle("Blackout"); try await click("Wait for him")
    while true {
        try await waitFor("door or hallway") { screen.title == "Someone at the door" || screen.title == "The hallway" }
        if screen.title == "The hallway" { break }
        try await click(doorSeq[doorIdx] == "real" ? "Open the door" : "Stay in your seat")
        try await waitFor("door handled") { screen.title != "Someone at the door" }
    }
    try await click("Follow Ruiz")
    for c in 1...3 {
        try await waitFor("corner \(c)") { ventLive && junction == Double(c) }
        try await click(ventSide > 0 ? "Go left" : "Go right")
        if c == 1 { try await waitTitle("The cells"); try await click("Keep moving") }
        if c == 2 { try await waitTitle("A voice in the dark"); try await click("Keep following") }
    }
    try await waitTitle("The radio"); try await click("Run")
    try await waitTitle("The lobby"); try await click("Hold her")
    try await waitTitle("Elk Ridge"); try await click("Go")
    try await waitTitle("End of the Interlude")
}

@MainActor func ch5() async throws {
    try await waitTitle("Chapter Five"); try await click("Light the fire")
    try await waitTitle("The fire"); try await click("Take her hand")
    try await waitChoice("“I'm glad"); try await click("“I'm glad")
    try await waitTitle("Her hand"); try await click("Remember")
    try await waitTitle("The first night")
    try await waitTitle("Three weeks"); try await click("Say it back")
    try await waitChoice("Continue"); try await click("Continue")
    try await waitTitle("The storm"); try await click("Lock the door")
    var asked = false
    while true {
        try await waitFor("door or inside") { screen.title == "Someone at the door" || screen.title == "Inside" }
        if screen.title == "Inside" { break }
        let v = c5visits[c5idx]
        if !asked && screen.choices.contains(where: { $0.label.hasPrefix("Ask") }) {
            asked = true
            let id = screen.id
            try await click("Ask")
            try await waitFor("answer") { screen.id != id && screen.title == "Someone at the door" }
        }
        try await click(v == "real" ? "Open the door" : "Stay quiet")
        try await waitFor("door handled") { screen.title != "Someone at the door" }
        asked = false
    }
    try await click("Hold her")
    try await waitTitle("Morning"); try await click("Let it ring")
    try await waitTitle("End of Chapter Five")
}

@MainActor func ch6() async throws {
    try await waitTitle("Chapter Six"); try await click("Open the door")
    try await waitTitle("The tapes")
    for t in ["Tape one", "Tape two", "Tape three"] {
        try await waitChoice(t); try await click(t)
        try await waitTitle("The tapes")
    }
    try await click("Look at the bottom")
    try await waitChoice("Turn off"); try await click("Turn off")
    try await waitTitle("Forty years"); try await click("Try to sleep")
    try await waitTitle("The tape player"); try await click("Cover Ruiz")
    try await waitTitle("End of Chapter Six")
}

@MainActor func ch7() async throws {
    try await waitTitle("Chapter Seven"); try await click("Go inside")
    try await waitTitle("The radio")
    while foundStations.length < 3 && currentScene == "c7tune" {
        try await waitFor("dial buttons") { screen.choices.count == 3 || currentScene != "c7tune" }
        if currentScene != "c7tune" { break }
        let remain = targets.enumerated().filter { !foundStations.includes(Double($0.offset)) }.map { $0.element }
        guard let tgt = remain.min(by: { abs($0 - dial) < abs($1 - dial) }) else { break }
        try await click(tgt < dial ? "Turn the dial down" : "Turn the dial up")
    }
    try await waitTitle("The stairs")
    for l in CLIMB {
        try await waitFor("gust") { gustLive }
        try await click(l)
        try await waitFor("gust over") { !gustLive || currentScene != "c7stairs" }
    }
    try await waitTitle("The booth"); try await click("Search the DJ")
    try await waitChoice("Pull the breaker"); try await click("Pull the breaker")
    try await waitTitle("End of Chapter Seven")
}

@MainActor func ch8() async throws {
    try await waitTitle("Chapter Eight"); try await click("Go to room 312")
    try await waitTitle("Room 312"); try await click("Look through")
    try await waitChoice("Let Jess ask"); try await click("Let Jess ask")
    try await waitTitle("It's a trap"); try await click("Get her")
    try await waitTitle("The stairwell"); try await click("Start down")
    for l in 1...3 {
        try await waitFor("landing \(l)") { stairLive && landing == Double(l) }
        try await click(stairSide > 0 ? "Keep going down" : "Go through the door")
        if l == 2 { try await waitTitle("A voice in the vents"); try await click("Keep going") }
    }
    try await waitTitle("End of Chapter Eight")
}

@MainActor func chZ() async throws {
    try await waitTitle("Interlude Two"); try await click("Answer it")
    try await waitTitle("Danny"); try await click("Ask him")
    try await waitTitle("The file room")
    try await waitTitle("End of Interlude Two")
}

@MainActor func ch9() async throws {
    try await waitTitle("Chapter Nine"); try await click("Run")
    try await waitTitle("Separated"); try await click("Get up and listen")
    var wrongDone = false
    for w in 1...4 {
        try await waitFor("woods \(w)") { woodsLive && woodsStep == Double(w) }
        if !wrongDone {
            // one wrong turn is allowed on normal difficulty
            wrongDone = true
            let wrong = [-1.0, 0, 1].first { $0 != woodsDir }!
            try await click(wrong < 0 ? "Go left" : wrong == 0 ? "Go ahead" : "Go right")
            try await waitTitle("Wrong way"); try await click("Listen again")
            try await waitFor("woods \(w) again") { woodsLive && woodsStep == Double(w) }
        }
        try await click(woodsDir < 0 ? "Go left" : woodsDir == 0 ? "Go ahead" : "Go right")
    }
    try await waitTitle("Ruiz"); try await click("“We're not leaving")
    try await waitTitle("End of Chapter Nine")
}

@MainActor func ch10() async throws {
    try await waitTitle("Chapter Ten"); try await click("Go in")
    try await waitTitle("The shaft"); try await click("Lower yourselves")
    try await waitTitle("The flooded tunnel"); try await click("Wade")
    try await waitTitle("The radios"); try await click("Pick up the cassette")
    try await waitTitle("The radios"); try await click("Squeeze")
    try await waitTitle("The voices"); try await click("Just listen")
    try await waitTitle("End of Chapter Ten")
}

@MainActor func ch11() async throws {
    try await waitTitle("Chapter Eleven"); try await click("Record my voice")
    try await waitTitle("Which one is you"); try await click("Crawl to her")
    try await waitTitle("End of Chapter Eleven")
}

@MainActor func ch12(_ ending: String) async throws {
    try await waitTitle("Chapter Twelve"); try await click("Hold her hand")
    try await waitTitle("Starve it"); try await click("Squeeze her hand")
    try await waitTitle("The end of it")
    switch ending {
    case "silence": try await click("Don't blow anything up"); try await waitTitle("Ending: Silence")
    case "promise": try await click("Light it, and stay behind"); try await waitTitle("Ending: The Promise")
    default: try await click("Light the detonator and run"); try await waitTitle("Ending: Together")
    }
}

@MainActor func ch13() async throws {
    try await waitTitle("Chapter Thirteen"); try await click("Set up the smart")
    try await waitTitle("Turn on the lights"); try await click("Make dinner")
    try await waitTitle("Ruiz"); try await click("Hug him")
    try await waitTitle("Date night"); try await click("Walk by the river")
    try await waitChoice("Continue"); try await click("Continue")
    try await waitTitle("The news"); try await click("Go to bed")
    try await waitTitle("Pocket dial"); try await click("Check your phone")
    try await waitTitle("End of Chapter Thirteen")
}

@MainActor func ch14() async throws {
    try await waitTitle("Chapter Fourteen"); try await click("Go to bed")
    try await waitTitle("Emergency alert"); try await click("Find them")
    let names = ["Kitchen", "Bedroom", "Living room", "Hallway"]
    for k in 1...4 {
        try await waitFor("speaker \(k)") { huntLive && hunt == Double(k) }
        if k == 1 { try await click(names[(Int(huntRoom) + 1) % 4]) }
        try await click(names[Int(huntRoom)])
    }
    try await waitTitle("The front door"); try await click("Run and throw")
    try await waitTitle("End of Chapter Fourteen")
}

@MainActor func ch15(_ keep: Bool) async throws {
    try await waitTitle("Chapter Fifteen"); try await click("Drive to")
    try await waitTitle("The barrel"); try await click("Throw the first")
    for _ in 0..<3 { try await waitChoice("Throw in the next"); try await click("Throw in the next") }
    try await waitTitle("The last tape"); try await click(keep ? "Tell him" : "Let Jess")
    try await waitTitle("End of Chapter Fifteen")
}

@MainActor func ch16(_ delete: Bool) async throws {
    try await waitTitle("Chapter Sixteen"); try await click("Start deleting")
    for _ in 0..<4 {
        try await waitChoice("Delete:"); try await click("Delete:")
        try await waitChoice("Keep going"); try await click("Keep going")
    }
    try await waitTitle("The last recording")
    if delete {
        try await click("Delete my voice"); try await waitTitle("Silence")
        guard !has("myvoice") else { throw Failure(msg: "recording was not deleted") }
        try await click("Say something"); try await waitTitle("Ending: Unrecorded")
    } else {
        try await click("Keep it"); try await waitTitle("Ending: Echo")
    }
}

/// Dies on purpose, then retries from the checkpoint.
@MainActor func deathAndRetry() async throws {
    try await waitTitle("3:12"); try await click("Listen")
    try await waitTitle("Knocking"); try await click("Call out")
    try await waitTitle("Your voice"); try await click("Continue")
    try await waitTitle("Unknown caller"); try await click("Decline")
    try await waitTitle("Voicemail"); try await click("Continue")
    try await waitTitle("Don't move"); try await click("Run for the door")
    try await waitTitle("It found you"); try await click("Try again")
    try await waitTitle("Don't move")
    // pause for a while in the middle of the hold-still: nothing may move on while paused
    openPause()
    let before = screen.id
    try await Task.sleep(nanoseconds: UInt64(60_000 / SPEED * 1_000_000))
    guard screen.id == before else { throw Failure(msg: "the game moved on while paused") }
    closePause()
    try await waitTitle("It left")
}


/// Plays three nights of Endless Night.
@MainActor func endless() async throws {
    try await waitTitle("Endless Night"); try await click("Begin")
    var dawns = 0
    var handled = -1
    while true {
        try await waitFor("something to do") {
            screen.id != handled && (screen.title.hasPrefix("Night") || screen.title == "Dawn" || screen.title == "The night is over")
        }
        let s = screen
        handled = s.id
        if s.title == "The night is over" { throw Failure(msg: "died: " + s.text) }
        if s.title == "Dawn" {
            dawns += 1
            if dawns == 3 { return }
            try await click("Next night"); continue
        }
        if s.choices.first?.label == "Listen" { try await click("Listen"); continue }
        if s.choices.first?.label == "Keep listening" { continue }
        switch lastEncounter {
        case "dodge": try await waitFor("rush") { eLive }; try await click(eSide > 0 ? "Dodge left" : "Dodge right")
        case "window": try await waitFor("tap") { eLive }; try await click(eSide < 0 ? "Lock the left" : "Lock the right")
        case "door": try await click(eReal ? "Open the door" : "Stay quiet")
        case "vents": try await waitFor("crawl") { eLive }; try await click(eSide > 0 ? "Go left" : "Go right")
        case "breath":
            try await waitFor("breath") { eLive }
            try await click(s.choices[0].label)
            try await waitFor("breath over") { !eLive || screen.choices.first?.label == "Keep listening" }
        default: break // hold still: do nothing
        }
    }
}


/// Makes a wrong move on purpose and checks the end of the run and the best score.
@MainActor func endlessDeath() async throws {
    bestNight = 0
    try await waitTitle("Endless Night"); try await click("Begin")
    try await waitTitle("Night 1"); try await click("Listen")
    try await waitFor("an encounter with a choice") { screen.title.hasPrefix("Night 1,") && !screen.choices.isEmpty }
    let wrong = screen.choices.last!.label
    if lastEncounter == "hold" { try await click(wrong) }
    else if lastEncounter == "door" { try await click(eReal ? "Stay quiet" : "Open the door") }
    else { try await waitFor("live") { eLive }; try await click(lastEncounter == "breath" ? wrong : lastEncounter == "window" ? (eSide < 0 ? "Lock the right" : "Lock the left") : lastEncounter == "dodge" ? (eSide > 0 ? "Dodge right" : "Dodge left") : (eSide > 0 ? "Go right" : "Go left")) }
    if lastEncounter == "breath" && eLive { return } // pressed during a breath: that's allowed
    try await waitTitle("The night is over")
    guard screen.text.contains("You survived 0 nights") else { throw Failure(msg: "unexpected end text: " + screen.text) }
    try await click("Try again"); try await waitTitle("Endless Night")
}

/* ---------- Last Stand ---------- */

/// Turns toward the nearest zombie and shoots, like a player who can hear well.
@MainActor func fightStep() {
    if zAmmo == 0 { if !zReloading { zGesture(.reload) }; return }
    guard let z = zZombies.min(by: { $0.dist < $1.dist }) else { return }
    let r = zRel(z)
    if r == 0 { zGesture(.shoot) } else { zGesture(r > 0 ? .turnRight : .turnLeft) }
}

/// The training round, step by step.
@MainActor func zombieTraining() async throws {
    try await waitTitle("Last Stand"); try await click("Training")
    try await waitFor("training step 1") { screen.title == "Training" && zZombies.count == 1 }
    guard screen.landscape else { throw Failure(msg: "the fight didn't turn sideways") }
    zGesture(.shoot)
    try await waitFor("reload step") { zTrain == 1 && screen.title == "Training" }
    zGesture(.reload)
    try await waitFor("right step") { zTrain == 2 && zZombies.count == 1 }
    guard zRel(zZombies[0]) == 2 else { throw Failure(msg: "the right-hand zombie is at \(zRel(zZombies[0]))") }
    zGesture(.turnRight); zGesture(.shoot)
    guard zZombies.count == 1 else { throw Failure(msg: "a shot that wasn't aimed hit anyway") }
    zGesture(.turnRight); zGesture(.shoot)
    try await waitFor("behind-left step") { zTrain == 3 && zZombies.count == 1 }
    for _ in 0..<3 { zGesture(.turnLeft) }
    guard zRel(zZombies[0]) == 0 else { throw Failure(msg: "three swipes left didn't aim at it") }
    zGesture(.shoot)
    try await waitFor("status step") { zTrain == 4 }
    zGesture(.status)
    try await waitTitle("Training done")
    guard zTrained else { throw Failure(msg: "training not remembered") }
    if zResting { zGesture(.shoot) } else { try await click("Start the fight") }
    try await waitTitle("Wave 1")
}

/// Three waves, played by a bot that aims by ear.
@MainActor func zombieFight() async throws {
    bestWave = 0
    try await waitTitle("Last Stand"); try await click("Start the fight")
    while true {
        if screen.title == "Overrun" { throw Failure(msg: "overrun: " + screen.text) }
        if screen.title.hasSuffix("cleared") {
            if zWave == 3 {
                guard bestWave == 3 else { throw Failure(msg: "best wave not saved") }
                guard mockAudio.played.contains(where: { $0.hasPrefix("z_step") }) else { throw Failure(msg: "no footsteps while walking") }
                if zvRecorded(zVoice) {
                    guard mockAudio.played.contains(where: { $0.hasPrefix("zv_\(zVoice)_new_") }),
                          mockAudio.played.contains("zv_\(zVoice)_tip_mute") else { throw Failure(msg: "the game voice \(zVoice) never spoke") }
                }
                return
            }
            if zResting { zGesture(.shoot); try await wait(300) } else { try await click("Next wave") }; continue
        }
        if zRunning { fightStep() }
        try await wait(300)
    }
}

/// With VoiceOver on and a game voice, the first fight starts with the mute tip; the second doesn't.
@MainActor func zombieTip() async throws {
    isVoiceOverRunning = { true }; defer { isVoiceOverRunning = { false } }
    zAlertShown = false
    let before = mockView.notes
    try await waitTitle("Last Stand"); try await click("Start the fight"); try await waitTitle("Wave 1")
    guard mockView.notes == before + 1 else { throw Failure(msg: "no VoiceOver tip before the fight") }
    zRunning = false; go("x_start")
    try await waitTitle("Last Stand"); try await click("Start the fight"); try await waitTitle("Wave 1")
    guard mockView.notes == before + 1 else { throw Failure(msg: "the tip showed twice") }
    zRunning = false
}

/// Doing nothing: they get you, and the end screen has a way out.
@MainActor func zombieDeath() async throws {
    try await waitTitle("Last Stand"); try await click("Start the fight")
    try await waitTitle("Overrun")
    guard screen.text.contains("wave 1"), screen.choices.map(\.label) == ["Try again", "Main menu"] else { throw Failure(msg: "end screen: " + screen.text) }
    try await click("Try again"); try await waitTitle("Wave 1")
    guard zHealth == MAXH, zAmmo == CLIP, zKills == 0 else { throw Failure(msg: "a new run didn't start fresh") }
    zRunning = false
    go("title"); try await waitTitle("Main menu")
    guard !screen.landscape else { throw Failure(msg: "the menu stayed sideways") }
}

/// A slow, clumsy player: one move every second and a half, and a third of swipes go the wrong way.
/// Has to get through two waves, so the start is fair for someone still learning (it clears wave 3 about 9 times in 10).
@MainActor func zombieSlow() async throws {
    try await waitTitle("Last Stand"); try await click("Start the fight")
    while true {
        if screen.title == "Overrun" { throw Failure(msg: "a slow player was overrun: " + screen.text) }
        if screen.title.hasSuffix("cleared") {
            if zWave == 2 { return }
            if zResting { zGesture(.shoot); try await wait(300) } else { try await click("Next wave") }; continue
        }
        if zRunning {
            if zAmmo == 0 { zGesture(.reload) }
            else if let z = zZombies.min(by: { $0.dist < $1.dist }) {
                let r = zRel(z)
                if r == 0 { zGesture(.shoot) }
                else {
                    let right = r > 0
                    zGesture((Math.random() < 0.33 ? !right : right) ? .turnRight : .turnLeft)
                }
            }
        }
        try await wait(1500)
    }
}

/* ---------- Stranded ---------- */

/// Plays Stranded sensibly until rescued: keeps water and food up, builds shelter and the signal fire, never goes into the water.
@MainActor func strandedRescue() async throws {
    try await waitTitle("Stranded"); try await click("Begin")
    try await waitTitle("Washed up"); try await click("Get up")
    var handled = -1
    var memories = 0
    while true {
        try await waitFor("something to do") { screen.id != handled && !screen.choices.isEmpty }
        let s = screen
        handled = s.id
        let has = { (p: String) in s.choices.contains { $0.label.hasPrefix(p) } }
        if s.title == "Rescued" { print("  rescued on day \(stDay), after \(memories) memories"); guard memories >= 3 else { throw Failure(msg: "rescued before hearing Jess's story") }; return }
        if s.title == "The island keeps her" { throw Failure(msg: "died on day \(stDay): " + s.text) }
        if stDay > 25 { throw Failure(msg: "no rescue after 25 days") }
        if s.title.hasSuffix("Jess remembers") { memories += 1; try await click("Listen to the night"); continue }
        if has("Light the signal fire!") { try await click("Light the signal fire!"); continue }
        if has("Get up") { try await click("Get up"); continue }
        if has("Wait for morning") { try await click("Wait for morning"); continue }
        if has("Stay by the fire") { try await click("Stay by the fire"); continue }
        if has("Shield the fire") { try await click("Shield the fire"); continue }
        if has("Throw it to the left") { try await click(stSide < 0 ? "Throw it to the left" : "Throw it to the right"); continue }
        if has("Grab a burning stick") { continue }   // hold still: the footsteps leave on their own
        if s.title.hasPrefix("Evening") {
            // keep one piece back for the boat once the signal fire is ready
            if has("Light the fire") && (stSignal < 3 || stWood >= 2) { try await click("Light the fire") } else { try await click(stWood > 0 ? "Save the wood" : "Sit in the dark") }
            continue
        }
        if s.title.hasPrefix("Day") {
            if stWater < 45 { try await click("Look for fresh water") }
            else if stFood < 45 { try await click("Fish in the shallows") }
            else if has("Search the wreckage") { try await click("Search the wreckage") }
            else if stShelter < 2 && stWood >= 2 { try await click("Work on the shelter") }
            else if stSignal < 3 && stWood >= 3 { try await click("Stack the signal fire") }
            else { try await click("Gather driftwood") }
            continue
        }
        throw Failure(msg: "don't know what to do on “\(s.title)”: \(s.choices.map(\.label))")
    }
}

/// Answering the voice in the water ends the run, and the end screen has a way out.
@MainActor func strandedDrown() async throws {
    try await waitTitle("Stranded"); try await click("Begin")
    try await waitTitle("Washed up"); try await click("Get up")
    stLastNight = "steps"   // nights pick anything but the last one; make the voice likely
    var handled = -1
    while true {
        try await waitFor("something to do") { screen.id != handled && !screen.choices.isEmpty }
        let s = screen
        handled = s.id
        let has = { (p: String) in s.choices.contains { $0.label.hasPrefix(p) } }
        if s.title == "The island keeps her" {
            guard s.choices.map(\.label) == ["Try again", "Main menu"] else { throw Failure(msg: "end screen: \(s.choices.map(\.label))") }
            if stWater > 0 && stFood > 0 && stWarmth > 0 && !s.text.contains("voice said") { throw Failure(msg: "died without a reason: " + s.text) }
            return
        }
        if stDay > 15 { throw Failure(msg: "never met the voice in the water") }
        if has("Walk into the water") { try await click("Walk into the water"); continue }
        if s.title.hasSuffix("Jess remembers") { try await click("Listen to the night"); continue }
        for p in ["Get up", "Wait for morning", "Shield the fire", "Throw it to the left", "Light the fire", "Sit in the dark", "Save the wood"] where has(p) { try await click(p); break }
        if s.title.hasPrefix("Day") { try await click(stWater < 50 ? "Look for fresh water" : stFood < 50 ? "Fish in the shallows" : "Gather driftwood") }
    }
}

/* ---------- explorer ---------- */

/// Picks random choices for a while. Stops when nothing has choices for a long time.
@MainActor func explore(steps: Int) async {
    for _ in 0..<steps {
        do { try await waitFor("choices", 120_000) { !screen.choices.isEmpty && !paused } } catch { return }
        let id = screen.id
        guard let i = screen.choices.indices.randomElement() else { return }
        if ProcessInfo.processInfo.environment["STILLHERE_TRACE"] != nil { print("  \(currentScene): \(screen.title) -> \(screen.choices[i].label.prefix(40))") }
        choose(i, screenID: id)
        try? await Task.sleep(nanoseconds: 3_000_000)
        closePause()
        // a gesture fight: shoot about a bit so it ends
        if screen.panel == .arena { for _ in 0..<40 { fightStep(); try? await wait(300) } }
    }
}

/* ---------- runner ---------- */

let RUNS: [(String, String, @MainActor () async throws -> Void)] = [
    ("ch1", "s1", ch1), ("death", "s1", deathAndRetry), ("ch2", "c2", ch2), ("ch3", "c3", ch3), ("ch4", "c4", ch4),
    ("interlude", "i1", interlude), ("ch5", "c5", ch5), ("ch6", "c6", ch6), ("ch7", "c7", ch7), ("ch8", "c8", ch8),
    ("z", "z1", chZ), ("ch9", "c9", ch9), ("ch10", "c10", ch10), ("ch11", "c11", ch11),
    ("ch12-together", "c12", { closeness = 3; toldTruth = 0; try await ch12("together") }),
    ("ch12-promise", "c12", { closeness = 0; toldTruth = 0; try await ch12("promise") }),
    ("ch12-silence", "c12", { closeness = 5; toldTruth = 3; try await ch12("silence") }),
    ("ch13", "c13", ch13), ("ch14", "c14", ch14), ("ch15-keep", "c15", { try await ch15(true) }), ("ch15-burn", "c15", { try await ch15(false) }),
    ("ch16-delete", "c16", { try await ch16(true) }), ("ch16-echo", "c16", { try await ch16(false) }),
    ("endless", "e_start", endless), ("endless-death", "e_start", endlessDeath),
    ("zombie-training", "x_start", zombieTraining), ("zombie-fight", "x_start", zombieFight), ("zombie-death", "x_start", zombieDeath), ("zombie-slow", "x_start", zombieSlow),
    ("zombie-tip", "x_start", zombieTip),
    ("stranded-rescue", "w_start", strandedRescue), ("stranded-drown", "w_start", strandedDrown),
    ("zombie-fight-voiceover", "x_start", { zVoice = "voiceover"; defer { zVoice = "joe" }; try await zombieFight() }),
    ("zombie-fight-kristin", "x_start", { zVoice = "kristin"; chLoaded.remove("x"); go("x_start"); try await Task.sleep(nanoseconds: 50_000_000); defer { zVoice = "joe" }; try await zombieFight() }),
]

@MainActor func runAll() async {
    setvbuf(stdout, nil, _IOLBF, 0)
    let only = Set(CommandLine.arguments.dropFirst())
    audio = mockAudio
    view = mockView
    timeScale = SPEED
    onMissingSound = { name in missing[currentRun, default: []].insert(name) }
    UserDefaults.standard.removeObject(forKey: "stillhere-opts")
    startGame()
    _ = await loadSounds()
    checked = true
    var failed = 0
    for (name, id, script) in RUNS where only.isEmpty || only.contains(name) {
        currentRun = name
        resetProgress()
        let t0 = nowMs()
        go("title")
        do {
            try await start(id)
            try await script()
            print("PASS \(name) (\(Int((nowMs() - t0) * SPEED / 1000)) game seconds) — \(note())")
        } catch {
            failed += 1
            print("FAIL \(name): \((error as? Failure)?.msg ?? "\(error)")")
        }
        if let m = missing[name], !m.isEmpty { print("  missing sounds in \(name): \(m.sorted().joined(separator: ", "))") }
    }
    if let path = ProcessInfo.processInfo.environment["STILLHERE_TEXTLOG"] {
        // wander every chapter and mode at random, to reach branches the scripted runs never take
        var starts = CHAPTERS.map(\.id) + ["e_start", "x_start", "w_start", "x_train"]
        if let only = ProcessInfo.processInfo.environment["STILLHERE_EXPLORE"] { starts = only.split(separator: ",").map(String.init) }
        // faster game clock while wandering; half the rounds with Read aloud on (its screens read differently)
        timeScale = Double(ProcessInfo.processInfo.environment["STILLHERE_SPEED"] ?? "") ?? SPEED
        let rounds = Int(ProcessInfo.processInfo.environment["STILLHERE_ROUNDS"] ?? "") ?? 4
        for round in 0..<rounds {
            readAloud = round % 2 == 1 ? "lewis" : "off"
            for id in starts {
                currentRun = "explore-\(id)-\(round)"; print("exploring \(currentRun)")
                go("title")
                try? await start(id)
                await explore(steps: 120)
                zRunning = false
            }
        }
        for v in ["off", "lewis"] {
            readAloud = v
            for m in ["splash", "title", "modes", "chapters", "settings", "howto", "credits", "endings", "tapes", "reset", "check", "x_start", "e_start", "w_start"] { go(m); try? await Task.sleep(nanoseconds: 20_000_000) }
        }
        readAloud = "off"
        let all = mockView.spoken.sorted()
        try? all.joined(separator: "\n\u{1e}\n").write(toFile: path, atomically: true, encoding: .utf8)
        print("collected \(all.count) texts, \(all.reduce(0) { $0 + $1.count }) characters")
    }
    print(failed == 0 ? "ALL PASSED" : "\(failed) FAILED")
    exit(failed == 0 ? 0 : 1)
}

Task { @MainActor in await runAll() }
dispatchMain()
