import AVFoundation
import Foundation

/// The sound names shared by all games. A game adds its own in an extension:
///     extension SoundName { static let slurpShort = SoundName("slurp_short") }
/// The name is the event name of sounds.json ("place"), not a file: the variants (place_1 ... place_4) are picked here.
struct SoundName: Hashable {
    let file: String

    init(_ file: String) {
        self.file = file
    }

    static let button = SoundName("button")
    static let coin = SoundName("coin")
    static let win = SoundName("win")
    static let fail = SoundName("fail")
    static let star1 = SoundName("star1")
    static let star2 = SoundName("star2")
    static let star3 = SoundName("star3")
    static let unlock = SoundName("unlock")
    static let hint = SoundName("hint")
    static let popup = SoundName("popup")

    /// combo1 to combo5; higher combos keep the fifth sound.
    static func combo(_ step: Int) -> SoundName {
        return SoundName("combo\(min(5, max(1, step)))")
    }

    static let common: [SoundName] = [
        .button, .coin, .win, .fail, .star1, .star2, .star3, .unlock, .hint, .popup,
        .combo(1), .combo(2), .combo(3), .combo(4), .combo(5)
    ]
}

/// Sounds and music, driven by Resources/sounds.json (a copy of handoff/09_AUDIO/sounds.json).
/// - Effects: one event plays one file; events with variants pick one at random, never the same twice in a row.
///   The mix level of each event ("volume") is multiplied with the `volume` the caller passes.
/// - Music: the loop is decoded once and looped sample-exact with AVAudioPlayerNode, faded in over 600 ms,
///   and ducked by 8 dB while win, fail, street_party or night_falls plays.
/// The "ambient" session respects the silent switch and lets the player's own music go on.
@MainActor
final class AudioManager {
    /// Music goes this many dB down under the stings below.
    static let duckDecibels: Float = 8
    static let duckingEvents: Set<String> = ["win", "fail", "street_party", "night_falls"]

    private let extensions = ["m4a", "caf", "wav", "mp3"]
    /// Players per file. With variants the event has more files, so the per-event limit below decides.
    private let playersPerFile = 3
    /// At most this many of one event at once, at most `maxEffects` effects in all (stings and rewards always play).
    private let defaultVoicesPerEvent = 3
    private let voicesPerEvent: [String: Int] = ["cat_meow": 2]
    private let maxEffects = 8
    private let alwaysPlayGroups: Set<String> = ["sting", "reward"]
    private let musicFadeInSeconds: Double = 0.6

    private struct Event {
        let name: String
        /// File names without extension. One entry, or the variants.
        let files: [String]
        let volume: Float
        let seconds: Double
        let group: String
    }

    private var events: [String: Event] = [:]
    private var pools: [String: [AVAudioPlayer]] = [:]
    private var nextPlayer: [String: Int] = [:]
    private var lastVariant: [String: Int] = [:]

    private var isMusicOn = true
    private var isSoundOn = true
    private var isSuspended = false
    /// Set by the silence-secondary-audio notification (true: another app plays). Nil: ask the session.
    private var otherAppAudio: Bool?
    private var observers: [NSObjectProtocol] = []

    // Music
    private let engine = AVAudioEngine()
    private let musicNode = AVAudioPlayerNode()
    private var musicBuffer: AVAudioPCMBuffer?
    private var isMusicScheduled = false
    private var needsReschedule = false
    private var fadeGain: Float = 0
    private var duckGain: Float = 1
    private var duckUntil: Date?
    private var fadeTask: Task<Void, Never>?
    private var duckTask: Task<Void, Never>?

    /// Mix level of the music. sounds.json sets it in `prepare` (0.4 for Rowhouse).
    var musicVolume: Float = 0.45 {
        didSet { applyMusicVolume() }
    }

    init() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let isOver = raw == AVAudioSession.InterruptionType.ended.rawValue
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                // The system stopped the engine: start the loop again from a clean state.
                self.needsReschedule = true
                if isOver {
                    self.activateSession()
                    self.updateMusic()
                }
            }
        })
        // Another app (Music, a podcast) starts or stops playing: pause our music and bring it back after.
        // updateMusic still respects the music setting, ads and the background.
        observers.append(center.addObserver(
            forName: AVAudioSession.silenceSecondaryAudioHintNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionSilenceSecondaryAudioHintTypeKey] as? UInt
            let otherAppStarted: Bool? = raw.map { $0 == AVAudioSession.SilenceSecondaryAudioHintType.begin.rawValue }
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.otherAppAudio = otherAppStarted
                self.updateMusic()
            }
        })
        observers.append(center.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                self.needsReschedule = true
                self.updateMusic()
            }
        })
    }

    /// Call once at launch with the game's own sounds added to the common ones.
    /// Every event in sounds.json is loaded; names that are not in it are loaded as plain files.
    func prepare(sounds: [SoundName], musicFile: String? = "music_loop") {
        activateSession()
        let catalogue = loadCatalogue()
        for (name, event) in catalogue.events where event.group != "music" {
            events[name] = event
        }
        for sound in SoundName.common + sounds where events[sound.file] == nil {
            events[sound.file] = Event(name: sound.file, files: [sound.file], volume: 1, seconds: 0, group: "sfx")
        }
        for event in events.values {
            event.files.forEach { loadPool($0) }
        }
        if let musicFile = musicFile {
            if let level = catalogue.events[musicFile]?.volume {
                musicVolume = level
            }
            loadMusic(musicFile, loopFrames: catalogue.loopFrames[musicFile])
        }
        updateMusic()
    }

    func apply(musicOn: Bool, soundOn: Bool) {
        isMusicOn = musicOn
        isSoundOn = soundOn
        if !soundOn {
            stopAllEffects()
        }
        updateMusic()
    }

    /// Plays one file of the event. `volume` is on top of the event's mix level from sounds.json.
    func play(_ sound: SoundName, volume: Float = 1) {
        guard isSoundOn, !isSuspended else { return }
        guard let event = events[sound.file] ?? lazyEvent(sound.file), !event.files.isEmpty else { return }

        let mustPlay = alwaysPlayGroups.contains(event.group)
        if !mustPlay {
            let limit = voicesPerEvent[event.name] ?? defaultVoicesPerEvent
            if playingCount(of: event) >= limit || totalPlaying() >= maxEffects { return }
        }

        let file = event.files[pickVariant(for: event)]
        guard let pool = pools[file], !pool.isEmpty else { return }
        let index = (nextPlayer[file] ?? 0) % pool.count
        nextPlayer[file] = index + 1
        let player = pool[index]
        let level = max(0, min(1, event.volume * volume))
        // R02 B-037: AVAudioPlayer.play() talks to the audio session; on the main thread iOS flags each call
        // as "AVAudioSession Hang Risk". Every player call runs on the session queue, in order.
        AudioManager.sessionQueue.async {
            player.volume = level
            player.currentTime = 0
            player.play()
        }

        if AudioManager.duckingEvents.contains(event.name) {
            duckMusic(for: event.seconds > 0 ? event.seconds : player.duration)
        }
    }

    /// Lowers the music by `duckDecibels` for this long, then brings it back. Overlapping calls extend it.
    func duckMusic(for seconds: TimeInterval) {
        let until = Date().addingTimeInterval(max(0.2, seconds))
        if let current = duckUntil, current > until {
            // An earlier, longer sting is still playing.
        } else {
            duckUntil = until
        }
        let target = powf(10, -AudioManager.duckDecibels / 20)
        duckTask?.cancel()
        duckTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            guard await self.glide(from: self.duckGain, to: target, seconds: 0.08, update: { self.duckGain = $0 }) else { return }
            let wait = (self.duckUntil ?? Date()).timeIntervalSinceNow
            if wait > 0 {
                try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                if Task.isCancelled { return }
            }
            guard await self.glide(from: self.duckGain, to: 1, seconds: 0.5, update: { self.duckGain = $0 }) else { return }
            self.duckUntil = nil
        }
    }

    /// While an ad is on screen or the app is in the background.
    func suspend() {
        isSuspended = true
        stopAllEffects()
        updateMusic()
    }

    func resume() {
        isSuspended = false
        // Notifications are not delivered in the background: read the session afresh.
        otherAppAudio = nil
        activateSession()
        updateMusic()
    }

    // MARK: Catalogue (sounds.json)

    private struct SoundsFile: Decodable {
        let sounds: [Item]
    }

    private struct Item: Decodable {
        let name: String
        let file: String?
        let m4a: String?
        let seconds: Double?
        let group: String?
        let volume: Double?
        let variants: [Variant]?
        let loopFrames: Int?

        enum CodingKeys: String, CodingKey {
            case name, file, m4a, seconds, group, volume, variants
            case loopFrames = "loop_frames"
        }
    }

    private struct Variant: Decodable {
        let file: String?
        let m4a: String?
    }

    private func loadCatalogue() -> (events: [String: Event], loopFrames: [String: Int]) {
        guard let url = Bundle.main.url(forResource: "sounds", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(SoundsFile.self, from: data) else {
            return ([:], [:])
        }
        var result: [String: Event] = [:]
        var loops: [String: Int] = [:]
        for item in file.sounds {
            var files = (item.variants ?? []).compactMap { variant -> String? in
                guard let name = variant.m4a ?? variant.file else { return nil }
                return AudioManager.baseName(name)
            }
            if files.isEmpty {
                files = [AudioManager.baseName(item.m4a ?? item.file ?? item.name)]
            }
            result[item.name] = Event(
                name: item.name,
                files: files,
                volume: Float(item.volume ?? 1),
                seconds: item.seconds ?? 0,
                group: item.group ?? "sfx"
            )
            if let frames = item.loopFrames {
                loops[item.name] = frames
            }
        }
        return (result, loops)
    }

    private static func baseName(_ file: String) -> String {
        return (file as NSString).deletingPathExtension
    }

    /// A name the game asks for that was not prepared: load it as a plain file once.
    private func lazyEvent(_ name: String) -> Event? {
        guard fileURL(name) != nil else { return nil }
        let event = Event(name: name, files: [name], volume: 1, seconds: 0, group: "sfx")
        events[name] = event
        loadPool(name)
        return event
    }

    /// Random, never the same variant twice in a row.
    private func pickVariant(for event: Event) -> Int {
        let count = event.files.count
        guard count > 1 else { return 0 }
        let last = lastVariant[event.name]
        var pick = Int.random(in: 0..<count)
        if let last = last, pick == last {
            pick = (pick + Int.random(in: 1..<count)) % count
        }
        lastVariant[event.name] = pick
        return pick
    }

    // MARK: Effects

    private func loadPool(_ file: String) {
        guard pools[file] == nil, let url = fileURL(file) else { return }
        var pool: [AVAudioPlayer] = []
        for _ in 0..<playersPerFile {
            if let player = try? AVAudioPlayer(contentsOf: url) {
                pool.append(player)
            }
        }
        pools[file] = pool
        let ready = pool
        AudioManager.sessionQueue.async { ready.forEach { $0.prepareToPlay() } }
    }

    private func playingCount(of event: Event) -> Int {
        var count = 0
        for file in event.files {
            for player in pools[file] ?? [] where player.isPlaying {
                count += 1
            }
        }
        return count
    }

    private func totalPlaying() -> Int {
        var count = 0
        for pool in pools.values {
            for player in pool where player.isPlaying {
                count += 1
            }
        }
        return count
    }

    private func stopAllEffects() {
        let all = pools.values.flatMap { $0 }
        AudioManager.sessionQueue.async { all.forEach { $0.stop() } }
    }

    // MARK: Music

    private func loadMusic(_ name: String, loopFrames: Int?) {
        guard musicBuffer == nil, let url = fileURL(name) else { return }
        do {
            let file = try AVAudioFile(forReading: url)
            let frames = AVAudioFrameCount(file.length)
            guard frames > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: frames) else { return }
            try file.read(into: buffer)
            // sounds.json gives the exact loop length; a longer decode would leave a gap at the seam.
            if let loopFrames = loopFrames, loopFrames > 0, buffer.frameLength > AVAudioFrameCount(loopFrames) {
                buffer.frameLength = AVAudioFrameCount(loopFrames)
            }
            engine.attach(musicNode)
            engine.connect(musicNode, to: engine.mainMixerNode, format: buffer.format)
            musicBuffer = buffer
            fadeGain = 0
            applyMusicVolume()
        } catch {
            musicBuffer = nil
        }
    }

    private func activateSession() {
        // Apple warns that these calls can freeze the main thread (R01/R02 B-037): category and activation
        // both run on the session queue, and the "other app plays" hint is read there too.
        AudioManager.sessionQueue.async { [weak self] in
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, mode: .default, options: [])
            try? session.setActive(true, options: [])
            let hint = session.secondaryAudioShouldBeSilencedHint
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                if self.otherAppAudio == nil { self.sessionHint = hint }
                // The session is active only now. After a phone call the engine may have refused to start a moment
                // ago, so ask again; nothing happens when the music already plays.
                self.updateMusic()
            }
        }
    }

    /// Last "other app plays" hint read on the session queue (B-037: not read on the main thread).
    private var sessionHint = false

    private static let sessionQueue = DispatchQueue(label: "audio.session", qos: .userInitiated)

    private func updateMusic() {
        guard musicBuffer != nil else { return }
        let playerHasOwnMusic = otherAppAudio ?? sessionHint
        if isMusicOn, !isSuspended, !playerHasOwnMusic {
            startMusic()
        } else {
            stopMusic()
        }
    }

    private func startMusic() {
        guard let buffer = musicBuffer else { return }
        if needsReschedule {
            musicNode.stop()
            isMusicScheduled = false
            needsReschedule = false
        }
        if !engine.isRunning {
            do {
                engine.prepare()
                try engine.start()
            } catch {
                return
            }
        }
        if !isMusicScheduled {
            musicNode.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
            isMusicScheduled = true
        }
        guard !musicNode.isPlaying else { return }
        fadeTask?.cancel()
        fadeGain = 0
        applyMusicVolume()
        musicNode.play()
        fadeTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            _ = await self.glide(from: 0, to: 1, seconds: self.musicFadeInSeconds, update: { self.fadeGain = $0 })
        }
    }

    private func stopMusic() {
        fadeTask?.cancel()
        fadeTask = nil
        if musicNode.isPlaying {
            musicNode.pause()
        }
        if engine.isRunning {
            engine.pause()
        }
        fadeGain = 0
        applyMusicVolume()
    }

    private func applyMusicVolume() {
        musicNode.volume = max(0, min(1, musicVolume * fadeGain * duckGain))
    }

    /// Moves a gain in small steps. Returns false if the task was cancelled on the way.
    private func glide(from start: Float, to end: Float, seconds: Double, update: (Float) -> Void) async -> Bool {
        let steps = max(1, Int(seconds * 50))
        let stepNanos = UInt64(max(0, seconds) / Double(steps) * 1_000_000_000)
        for index in 1...steps {
            try? await Task.sleep(nanoseconds: stepNanos)
            if Task.isCancelled { return false }
            update(start + (end - start) * Float(index) / Float(steps))
            applyMusicVolume()
        }
        return true
    }

    private func fileURL(_ name: String) -> URL? {
        for ext in extensions {
            if let url = Bundle.main.url(forResource: name, withExtension: ext) { return url }
            if let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "audio") { return url }
        }
        return nil
    }
}
