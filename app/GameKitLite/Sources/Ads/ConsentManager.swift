import AppTrackingTransparency
import Combine
import UIKit
import UserMessagingPlatform

/// Order: Google's consent form (UMP), then Apple's tracking question (ATT), then the ad SDK starts.
///
/// Nothing is asked on the first launch. The questions come after level 3 (`consentAfterLevel`), just before ads can
/// start at level 4, or earlier if the player taps a rewarded offer. From then on every launch starts the ads silently.
@MainActor
final class ConsentManager: ObservableObject {
    /// When true, Settings must show a "Privacy choices" row that calls showPrivacyOptions().
    @Published private(set) var needsPrivacyRow = false

    /// R01 B-006: true while the consent questions still wait. A rewarded button may be shown then: the tap asks
    /// the questions first, then the ad loads. False again once they were asked in this session.
    @Published private(set) var canAskFirst: Bool

    private var lastInfoFailure: Date?
    private let analytics: AnalyticsLogging
    private let startAds: () -> Void
    private var isRunning = false
    private var isFinished = false
    private var didUpdateInfo = false
    private let finishedKey = "consent_flow_finished"

    /// - Parameter isEnabled: false in previews and UI tests, where no window may appear.
    init(analytics: AnalyticsLogging, isEnabled: Bool, startAds: @escaping () -> Void) {
        self.analytics = analytics
        isFinished = !isEnabled
        canAskFirst = isEnabled
        self.startAds = startAds
    }

    /// Call on every launch. Google asks for the consent status to be refreshed each time. Shows no window.
    func refreshOnLaunch() async {
        if isFinished {
            startAds()
            return
        }
        await updateInfo()
        let formIsWaiting = ConsentInformation.shared.consentStatus == .required
        let askedBefore = UserDefaults.standard.bool(forKey: finishedKey)
        if ConsentInformation.shared.canRequestAds, !formIsWaiting, askedBefore {
            // Apple's question was missed (the app was not in front): the ads start, the question comes later.
            isFinished = isTrackingSettled
            canAskFirst = false
            startAds()
        }
    }

    /// Shows what still has to be asked, then starts the ads. Safe to call many times; does nothing once finished.
    /// The flow would run (not finished and not running now).
    var needsFlow: Bool { return !isRunning && !isFinished }

    func runFlowIfNeeded() async {
        guard !isRunning, !isFinished else { return }
        isRunning = true
        defer {
            isRunning = false
            canAskFirst = false
        }

        // Offline: do not let the player wait again at every level. Two minutes later it is tried again.
        let failedJustNow = lastInfoFailure.map { Date().timeIntervalSince($0) < 120 } ?? false
        if !didUpdateInfo, !failedJustNow {
            await updateInfo()
        }
        if didUpdateInfo, !failedJustNow, ConsentInformation.shared.consentStatus == .required {
            // Loading and showing are two steps, so a slow connection cannot hold the player on "Next", and a form
            // that comes too late never opens in the middle of the next level. No form: asked again later;
            // canRequestAds below still gives the right answer.
            if let form = await loadForm(seconds: 5) {
                if let presenter = TopViewController.find() {
                    try? await form.present(from: presenter)
                }
            } else {
                lastInfoFailure = Date()
            }
        }
        refreshPrivacyRow()

        if ConsentInformation.shared.canRequestAds {
            await askTrackingIfUseful()
            isFinished = isTrackingSettled
            UserDefaults.standard.set(true, forKey: finishedKey)
            startAds()
        }
        analytics.log(.consentFinished(
            canRequestAds: ConsentInformation.shared.canRequestAds,
            tracking: trackingText
        ))
    }

    /// Opens Google's form again so the player can change their mind.
    func showPrivacyOptions() async {
        guard let presenter = TopViewController.find() else { return }
        do {
            try await ConsentForm.presentPrivacyOptionsForm(from: presenter)
        } catch {
            return
        }
        refreshPrivacyRow()
    }

    // MARK: Steps

    private func updateInfo() async {
        let parameters = RequestParameters()
        #if DEBUG
        // To see the EU form while testing outside the EU, uncomment these lines and add your device ID,
        // which UMP prints in the Xcode console.
        // let debug = DebugSettings()
        // debug.geography = .EEA
        // debug.testDeviceIdentifiers = ["YOUR-DEVICE-ID"]
        // parameters.debugSettings = debug
        #endif
        // R01-09: only a real answer counts. Offline at launch: ask again when the flow runs.
        // Never more than 5 seconds: the player may be waiting on "Next".
        didUpdateInfo = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let answer = OneAnswer<Bool>(continuation)
            ConsentInformation.shared.requestConsentInfoUpdate(with: parameters) { error in
                let isGood = error == nil
                Task { @MainActor in answer.give(isGood) }
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                answer.give(false)
            }
        }
        lastInfoFailure = didUpdateInfo ? nil : Date()
        refreshPrivacyRow()
    }

    /// Nil when Google's form did not load in time.
    private func loadForm(seconds: Double) async -> ConsentForm? {
        return await withCheckedContinuation { (continuation: CheckedContinuation<ConsentForm?, Never>) in
            let answer = OneAnswer<ConsentForm?>(continuation)
            Task { @MainActor in
                answer.give(try? await ConsentForm.load())
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                answer.give(nil)
            }
        }
    }

    private func refreshPrivacyRow() {
        needsPrivacyRow = ConsentInformation.shared.privacyOptionsRequirementStatus == .required
    }

    /// Apple's question was answered or must not be asked.
    private var isTrackingSettled: Bool {
        return ATTrackingManager.trackingAuthorizationStatus != .notDetermined || storageConsentWasRefused
    }

    private func askTrackingIfUseful() async {
        guard !isTrackingSettled else { return }
        // iOS ignores the request while another window is closing or the app is not active. If the app is not in
        // front for 3 seconds the question stays open (isTrackingSettled) and comes at a later result screen.
        for _ in 0..<5 {
            try? await Task.sleep(nanoseconds: 600_000_000)
            if UIApplication.shared.applicationState == .active {
                _ = await ATTrackingManager.requestTrackingAuthorization()
                return
            }
        }
    }

    /// Someone who just said no to storage in the EU form should not be asked about tracking right after it.
    /// The keys are part of the IAB TCF standard that UMP writes to UserDefaults.
    private var storageConsentWasRefused: Bool {
        let defaults = UserDefaults.standard
        guard defaults.integer(forKey: "IABTCF_gdprApplies") == 1,
              let purposes = defaults.string(forKey: "IABTCF_PurposeConsents") else { return false }
        return !purposes.hasPrefix("1")
    }

    private var trackingText: String {
        switch ATTrackingManager.trackingAuthorizationStatus {
        case .authorized: return "authorized"
        case .denied: return "denied"
        case .restricted: return "restricted"
        case .notDetermined: return "not_determined"
        @unknown default: return "unknown"
        }
    }
}

/// Hands a continuation its answer once; a second answer is dropped.
@MainActor
private final class OneAnswer<Value> {
    private var continuation: CheckedContinuation<Value, Never>?

    init(_ continuation: CheckedContinuation<Value, Never>) {
        self.continuation = continuation
    }

    func give(_ value: Value) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}
