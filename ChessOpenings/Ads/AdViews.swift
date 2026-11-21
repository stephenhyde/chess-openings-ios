import GoogleMobileAds
import SwiftUI

/// Anchored adaptive banner pinned to the bottom of the Learn and Review tabs, just above the
/// tab bar. Attach with `.safeAreaInset(edge: .bottom)` so the screen's content ends above it.
/// Never used inside lessons, sheets or celebration screens. Takes no space until an ad loads.
struct AdBanner: View {
    @Environment(AdsManager.self) private var ads
    @State private var width: CGFloat = 0
    @State private var isLoaded = false

    var body: some View {
        ZStack {
            if ads.showsBanner && width > 0 {
                // Standard anchored adaptive (about 50–62pt on a phone), as in the approved mockup.
                // SDK 13 deprecates it in favour of `largeAnchoredAdaptiveBanner`, which is ~140pt
                // tall on an iPhone and squeezes the path; revisit if Google removes this one.
                let size = currentOrientationAnchoredAdaptiveBanner(width: width)
                BannerAdRepresentable(adSize: size, adUnitID: ads.bannerAdUnitID, onLoadChange: { isLoaded = $0 })
                    .frame(width: size.size.width, height: isLoaded ? size.size.height : 0)
                    .clipped()
                    .allowsHitTesting(isLoaded)
            }
        }
        .frame(maxWidth: .infinity)
        .background(Theme.background)
        .overlay(alignment: .top) {
            if isLoaded && ads.showsBanner { Rectangle().fill(Theme.line).frame(height: 1) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

private struct BannerAdRepresentable: UIViewRepresentable {
    let adSize: AdSize
    let adUnitID: String
    let onLoadChange: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onLoadChange: onLoadChange)
    }

    func makeUIView(context: Context) -> BannerView {
        let banner = BannerView(adSize: adSize)
        // Until an ad loads the view keeps its full size even with no height from SwiftUI, so it
        // would catch taps meant for the buttons above it. Only take touches once an ad shows.
        banner.isUserInteractionEnabled = false
        banner.adUnitID = adUnitID
        banner.delegate = context.coordinator
        banner.rootViewController = AdsManager.topViewController()
        banner.load(Request())
        return banner
    }

    func updateUIView(_ banner: BannerView, context: Context) {
        context.coordinator.onLoadChange = onLoadChange
        if banner.adSize.size != adSize.size {
            banner.adSize = adSize
            banner.load(Request())
        }
    }

    final class Coordinator: NSObject, BannerViewDelegate {
        var onLoadChange: (Bool) -> Void

        init(onLoadChange: @escaping (Bool) -> Void) {
            self.onLoadChange = onLoadChange
        }

        func bannerViewDidReceiveAd(_ bannerView: BannerView) {
            bannerView.isUserInteractionEnabled = true
            onLoadChange(true)
        }

        func bannerView(_ bannerView: BannerView, didFailToReceiveAdWithError error: Error) {
            bannerView.isUserInteractionEnabled = false
            onLoadChange(false)
        }
    }
}

/// Bottom sheet offering to restore a streak that ended yesterday by watching a rewarded ad.
struct StreakRestoreSheet: View {
    let streak: Int
    let onRestore: () -> Void
    let onDecline: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle().fill(Theme.gold.opacity(0.25)).frame(width: 150, height: 150)
                Text("🔥").font(.system(size: 76))
            }
            .padding(.top, 8)
            Text("Your \(streak)-day streak ended")
                .font(Theme.rounded(26, .black))
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center)
            Text("Watch a short ad to restore it")
                .font(Theme.rounded(17, .regular))
                .foregroundStyle(Theme.inkSoft)
            Button(action: onRestore) {
                Label("Restore my streak", systemImage: "play.circle.fill")
                    .font(Theme.rounded(19, .heavy))
            }
            .buttonStyle(ChunkyButtonStyle())
            .padding(.top, 8)
            Button("Not now", action: onDecline)
                .font(Theme.rounded(17, .semibold))
                .foregroundStyle(Theme.inkSoft)
                .padding(.vertical, 6)
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 8)
    }
}

/// Secondary button on the lesson-complete screen: watch a rewarded ad to double the lesson's XP.
struct DoubleXPButton: View {
    let bonus: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(.white, Theme.gold)
                Text("Watch an ad: double XP (+\(bonus))")
                    .font(Theme.rounded(18, .heavy))
                    .foregroundStyle(Theme.goldLip)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 14).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.gold, lineWidth: 2.5))
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.goldLip).offset(y: 4))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Watch an ad to double your XP, plus \(bonus)")
    }
}
