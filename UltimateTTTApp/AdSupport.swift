import SwiftUI
import UIKit
import GoogleMobileAds
import UserMessagingPlatform
import OSLog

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

    /// Check UMP independently of the shop; an owner can still manage a
    /// previous advertising consent, but never starts the ad SDK for a banner.
    func prepare(allowAds: Bool = true) async {
        adsAllowed = allowAds
        if !adsAllowed { canShowAds = false }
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
            canShowAds = false
            return
        }
        if !didPrepareAdConsent {
            await prepare(allowAds: true)
        } else {
            await refreshAdAvailability()
        }
    }

    private func refreshAdAvailability() async {
        guard adsAllowed, didPrepareAdConsent, ConsentInformation.shared.canRequestAds else {
            canShowAds = false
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

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: AdSizeBanner)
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
