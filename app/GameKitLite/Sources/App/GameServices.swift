import Combine
import QuartzCore
import SwiftUI

/// Builds every service once and wires them together. Create one in the App struct and pass it to AppShell.
@MainActor
final class GameServices: ObservableObject {
    enum Mode {
        case live
        /// Mock ads, no consent windows, a throw-away save file. For previews, UI tests and store screenshots.
        case preview
    }

    let appConfig: AppConfig
    let config: RemoteConfig
    let save: SaveStore
    let analytics: AnalyticsLogging
    let economy: Economy
    let store: Store
    let director: AdDirector
    let consent: ConsentManager
    let audio: AudioManager
    let haptics: Haptics
    let notifications: Notifications
    let theme: Theme

    private let gameSounds: [SoundName]
    private var isStarted = false
    private var watchers: Set<AnyCancellable> = []

    init(mode: Mode = .live, gameSounds: [SoundName] = []) {
        self.gameSounds = gameSounds
        let appConfig = AppConfig.load()
        let analytics: AnalyticsLogging = ConsoleAnalytics()
        let isLive = mode == .live

        let folder: URL? = isLive ? nil : FileManager.default.temporaryDirectory
            .appendingPathComponent("preview-\(UUID().uuidString)")
        let save = SaveStore(folder: folder, usesCloud: isLive && appConfig.usesCloudSave)
        let config = RemoteConfig(hostedURL: isLive ? appConfig.remoteConfigURL : nil)
        let economy = Economy(save: save, config: config, analytics: analytics)
        let store = Store(productPrefix: appConfig.productPrefix, analytics: analytics)
        let ads: AdsManaging
        if isLive {
            ads = AdMobAdsManager(config: appConfig, analytics: analytics)
        } else {
            ads = MockAdsManager()
        }
        let director = AdDirector(ads: ads, store: store, config: config, save: save, analytics: analytics)
        let audio = AudioManager()
        let haptics = Haptics()

        self.appConfig = appConfig
        self.config = config
        self.save = save
        self.analytics = analytics
        self.economy = economy
        self.store = store
        self.director = director
        self.audio = audio
        self.haptics = haptics
        self.consent = ConsentManager(analytics: analytics, isEnabled: isLive, startAds: { ads.start() })
        self.notifications = Notifications(save: save, config: config, analytics: analytics)
        self.theme = Theme.load()

        ads.onFullScreenChange = { [weak director] isShowing in
            director?.setShowingAd(isShowing)
            if isShowing {
                audio.suspend()
            } else {
                audio.resume()
            }
        }

        store.onCoinPurchase = { kind, transactionID in
            let rules = config.values.economy
            let amount: Int
            switch kind {
            case .coinsSmall: amount = rules.coinPackSmall
            case .coinsMedium: amount = rules.coinPackMedium
            case .coinsLarge: amount = rules.coinPackLarge
            case .passMonthly, .passYearly, .removeAds: return true
            }
            return economy.grantPurchasedCoins(amount, transactionID: transactionID)
        }

        // M5: no banner, interstitial or app-open ad is loaded while the pass or Remove Ads is active, nor before
        // StoreKit has been asked once (the cached answer covers returning buyers). Loading starts again if a pass ends.
        Publishers.CombineLatest3(store.$isPass, store.$hasRemoveAds, store.$hasCheckedEntitlements)
            .map { isPass, hasRemoveAds, isChecked in isChecked && !isPass && !hasRemoveAds }
            .removeDuplicates()
            .sink { allowed in ads.setForcedAdsAllowed(allowed) }
            .store(in: &watchers)

        save.$data
            .map { $0.settings }
            .removeDuplicates()
            .sink { settings in
                audio.apply(musicOn: settings.musicOn, soundOn: settings.soundOn)
                haptics.isOn = settings.hapticsOn
            }
            .store(in: &watchers)
    }

    /// Call once when the first screen appears.
    /// R01-07: the work below (all sounds decoded, StoreKit, remote config, consent refresh and with it the ad SDK
    /// start) waits until the first screen has really been drawn. Same steps, same order, only after the first frame.
    func start() async {
        guard !isStarted else { return }
        isStarted = true
        await FirstFrames.wait()
        analytics.log(.appOpened(day: DayClock.dayNumber(of: Date(), installedAt: save.data.installedAt)))
        audio.prepare(sounds: gameSounds)
        notifications.reschedule()
        store.start()
        await config.refresh()
        await consent.refreshOnLaunch()
    }

    func scenePhaseChanged(to phase: ScenePhase) {
        switch phase {
        case .active:
            if !director.isShowingAd {
                audio.resume()
            }
            Task {
                await director.appDidBecomeActive()
                director.ads.refreshExpired()
                await store.refreshEntitlements()
                await notifications.checkPermission()
            }
        case .background:
            director.appDidEnterBackground()
            notifications.reschedule()
            audio.suspend()
            save.flush()
        case .inactive:
            break
        @unknown default:
            break
        }
    }

    /// The consent questions come once the player has finished `consentAfterLevel`, before the first ad is possible.
    /// True when askConsentIfDue would really ask (or try to). Lets a result screen leave at once otherwise.
    func isConsentDue(currentLevel: Int?) -> Bool {
        return enoughGamesForConsent(currentLevel: currentLevel) && consent.needsFlow
    }

    func askConsentIfDue(currentLevel: Int?) async {
        guard enoughGamesForConsent(currentLevel: currentLevel) else { return }
        await consent.runFlowIfNeeded()
    }

    /// Daily Blocks and Classic runs count too, or those players are never asked and see no ads (R01 B-006).
    /// The rule itself is RemoteConfigValues.isConsentDue (unit-tested in RowhouseR03MoreTests).
    private func enoughGamesForConsent(currentLevel: Int?) -> Bool {
        return config.values.isConsentDue(
            progressLevel: director.progressLevel(currentLevel: currentLevel),
            // Won and lost Dailies both count: a player who only loses Dailies is asked too (1.0.1).
            dailyBlocksDone: save.data.dailyDoneKeys.count + save.data.dailyGamesLost,
            classicRunsDone: save.data.endlessRunsFinished
        )
    }

    /// Use this for every rewarded button. It asks for consent first if that has not happened yet.
    func watchRewarded(_ placement: RewardedPlacement) async -> RewardedOutcome {
        await consent.runFlowIfNeeded()
        return await director.watchRewarded(placement)
    }
}

/// R01-07: waits until the screen has shown a few new frames, so start-up work never delays the first picture.
/// A CADisplayLink counts the frames; after `timeout` seconds it gives up and goes on (no frames come while the
/// app was launched in the background).
@MainActor
final class FirstFrames: NSObject {
    private var link: CADisplayLink?
    private var framesLeft: Int = 0
    private var continuation: CheckedContinuation<Void, Never>?

    static func wait(frames: Int = 2, timeout: Double = 0.5) async {
        let waiter = FirstFrames()
        await waiter.run(frames: frames, timeout: timeout)
    }

    private func run(frames: Int, timeout: Double) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            self.continuation = done
            self.framesLeft = max(1, frames)
            let link = CADisplayLink(target: self, selector: #selector(FirstFrames.tick(_:)))
            link.add(to: .main, forMode: .common)
            self.link = link
            let nanoseconds: UInt64 = UInt64(max(0.05, timeout) * 1_000_000_000)
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: nanoseconds)
                self?.finish()
            }
        }
    }

    @objc private func tick(_ sender: CADisplayLink) {
        framesLeft -= 1
        if framesLeft <= 0 {
            finish()
        }
    }

    /// Runs once: the second call (frames and timeout both arrive) finds no continuation.
    private func finish() {
        link?.invalidate()
        link = nil
        if let done = continuation {
            continuation = nil
            done.resume()
        }
    }
}
