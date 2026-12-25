import SwiftUI
import UIKit
import GoogleMobileAds
import UserMessagingPlatform
import OSLog
import UltimateTTTCore

@MainActor
final class AdManager: ObservableObject {
    @Published private(set) var canShowAds = false
    @Published private(set) var privacyOptionsRequired = false
    @Published private(set) var privacyOptionsErrorMessage: String?
    private let logger = Logger(subsystem: "com.killjoy00.ultttt", category: "AdvertisingConsent")

    private var isPreparing = false
    private var isStarting = false
    private var didStart = false
    private var adsAllowed = false
    private var didPrepareAdConsent = false
    private let interstitial = InterstitialLoader()

    #if DEBUG
    /// UI tests replace Google with visible stand-ins of the same size.
    let usesTestStandIns: Bool
    @Published private(set) var standInInterstitials = 0

    init(usesTestStandIns: Bool = false) {
        self.usesTestStandIns = usesTestStandIns
        if usesTestStandIns { canShowAds = true }
    }
    #endif

    /// Fetch an ad ahead of the next break. Same consent gate as the banner.
    func prepareInterstitial() {
        #if DEBUG
        if usesTestStandIns { return }
        #endif
        guard canShowAds else { return }
        Task { await interstitial.load() }
    }

    /// True only if an ad is actually going on screen.
    func presentInterstitial() -> Bool {
        guard canShowAds else { return false }
        #if DEBUG
        if usesTestStandIns {
            standInInterstitials += 1
            return true
        }
        #endif
        return interstitial.present()
    }

    /// Check UMP independently of the shop; an owner can still manage a
    /// previous advertising consent, but never starts the ad SDK for a banner.
    func prepare(allowAds: Bool = true) async {
        adsAllowed = allowAds
        if !adsAllowed { stopAds() }
        guard !isPreparing else { return }
        isPreparing = true
        defer { isPreparing = false }

        do {
            try await ConsentInformation.shared.requestConsentInfoUpdate(with: RequestParameters())
            if adsAllowed {
                try await ConsentForm.loadAndPresentIfRequired(from: nil)
                didPrepareAdConsent = true
            }
        } catch {
            logger.error("Consent update failed: \(error.localizedDescription, privacy: .private)")
        }
        privacyOptionsRequired =
            ConsentInformation.shared.privacyOptionsRequirementStatus == .required
        await refreshAdAvailability()
    }

    func setAdsAllowed(_ allowed: Bool) async {
        adsAllowed = allowed
        if !allowed {
            stopAds()
            return
        }
        if !didPrepareAdConsent {
            await prepare(allowAds: true)
        } else {
            await refreshAdAvailability()
        }
    }

    private func stopAds() {
        canShowAds = false
        interstitial.discard()
    }

    private func refreshAdAvailability() async {
        guard adsAllowed, didPrepareAdConsent, ConsentInformation.shared.canRequestAds else {
            stopAds()
            return
        }
        guard !isStarting else { return }
        if !didStart {
            isStarting = true
            await MobileAds.shared.start()
            isStarting = false
            didStart = true
        }
        // Recheck after the asynchronous SDK start in case a purchase arrived.
        canShowAds = adsAllowed && didPrepareAdConsent && ConsentInformation.shared.canRequestAds
        if !canShowAds { stopAds() }
    }

    func showPrivacyOptions() async {
        guard privacyOptionsRequired else { return }
        privacyOptionsErrorMessage = nil
        do {
            try await ConsentForm.presentPrivacyOptionsForm(from: nil)
            if adsAllowed { didPrepareAdConsent = true }
            await refreshAdAvailability()
        } catch {
            logger.error("Privacy options failed: \(error.localizedDescription, privacy: .private)")
            privacyOptionsErrorMessage = "Advertising privacy choices are temporarily unavailable. Please try again."
        }
    }
}

struct AdBanner: UIViewRepresentable {
    // Debug builds use Google sample inventory; signed Release builds use this app’s own iOS banner.
    #if DEBUG
    private let bannerUnitID = "ca-app-pub-3940256099942544/2435281174"
    #else
    private let bannerUnitID = "ca-app-pub-1217971050094766/6048216099"
    #endif

    let adSize: AdSize

    /// Google's anchored adaptive size for this width: the large one if the
    /// whole board stays visible above it, otherwise the smaller one that keeps
    /// the shape of the original banner.
    @MainActor
    static func size(width: CGFloat, contentHeight: CGFloat, boardBottom: CGFloat,
                     boardIsBesideControls: Bool) -> AdSize {
        let large = largeAnchoredAdaptiveBanner(width: width)
        // Beside the controls, the board's height is whatever the banner leaves.
        if !boardIsBesideControls, BannerPolicy.fits(bannerHeight: large.size.height, contentHeight: contentHeight,
                             boardBottom: boardBottom) {
            return large
        }
        return currentOrientationAnchoredAdaptiveBanner(width: width)
    }

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: adSize)
        banner.adUnitID = bannerUnitID
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        banner.rootViewController = window?.rootViewController
        banner.load(Request())
        return banner
    }

    func updateUIView(_ uiView: BannerView, context: Context) {}
}

/// One preloaded full-screen ad. Shown only between games, and a game never
/// waits for it: no ad ready means no ad.
@MainActor
final class InterstitialLoader: NSObject, FullScreenContentDelegate {
    #if DEBUG
    static let unitID: String? = "ca-app-pub-3940256099942544/4411468910" // Google's sample unit.
    #else
    /// Off in Release until the owner creates the production ad unit.
    static let unitID: String? = nil
    #endif

    /// Google expires a loaded ad after an hour.
    private static let shelfLife: TimeInterval = 55 * 60
    private let logger = Logger(subsystem: "com.killjoy00.ultttt", category: "Interstitial")
    private var ad: InterstitialAd?
    private var loadedAt: Date?
    private var isLoading = false
    private var generation = 0

    func load() async {
        guard let unitID = Self.unitID, !isLoading, !isReady else { return }
        isLoading = true
        defer { isLoading = false }
        let request = generation
        do {
            let loaded = try await InterstitialAd.load(with: unitID, request: Request())
            // Ads may have been removed or consent changed while loading.
            guard request == generation else { return }
            loaded.fullScreenContentDelegate = self
            ad = loaded
            loadedAt = Date()
        } catch {
            logger.error("Interstitial load failed: \(error.localizedDescription, privacy: .private)")
        }
    }

    func discard() {
        generation += 1
        ad = nil
        loadedAt = nil
    }

    private var isReady: Bool {
        guard ad != nil, let loadedAt else { return false }
        return Date().timeIntervalSince(loadedAt) < Self.shelfLife
    }

    /// True only if an ad is actually going on screen.
    func present() -> Bool {
        guard isReady, let ad else { return false }
        discard()
        do { try ad.canPresent(from: nil) } catch { return false }
        presenting = ad
        ad.present(from: nil)
        return true
    }

    private var presenting: InterstitialAd?

    func adDidDismissFullScreenContent(_ ad: any FullScreenPresentingAd) { presenting = nil }

    func ad(_ ad: any FullScreenPresentingAd, didFailToPresentFullScreenContentWithError error: any Error) {
        presenting = nil
        logger.error("Interstitial present failed: \(error.localizedDescription, privacy: .private)")
    }
}
