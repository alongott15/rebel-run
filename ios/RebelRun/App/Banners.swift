import SwiftUI

/// Shown while any request has been waiting a few seconds: free servers sleep when idle.
struct WakingBanner: View {
    var body: some View {
        if ServerWaking.shared.isWaking {
            HStack(spacing: 10) {
                Image(systemName: "moon.zzz.fill").font(.system(size: 18)).foregroundStyle(Theme.gold)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Waking the server…").font(AppFont.body(14, .semibold)).foregroundStyle(Theme.text)
                    Text("It naps when idle; this can take up to a minute.").font(AppFont.body(12)).foregroundStyle(Theme.textDim)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.space1.opacity(0.96)))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.lineStrong, lineWidth: 1))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("wakingBanner")
            .padding(.horizontal, Theme.gutter)
            .padding(.top, 6)
            .frame(maxHeight: .infinity, alignment: .top)
            .transition(.move(edge: .top).combined(with: .opacity))
            .allowsHitTesting(false)
        }
    }
}

/// Dashboard warning when the 7-day sideload signature is about to run out.
struct ExpiryBanner: View {
    var body: some View {
        let expiration = SignatureExpiry.expiration
        if SignatureExpiry.isShortLived(expiration), let expiration, let days = SignatureExpiry.daysLeft(expiration), days <= 2 {
            let urgent = days == 0
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: urgent ? "exclamationmark.triangle.fill" : "clock.badge.exclamationmark")
                    .font(.system(size: 20)).foregroundStyle(urgent ? Theme.danger : Theme.warn)
                VStack(alignment: .leading, spacing: 3) {
                    Text(SignatureExpiry.describe(expiration)).font(AppFont.body(15, .semibold)).foregroundStyle(Theme.text)
                    Text("Re-install the latest IPA with Sideloadly before then. Your data stays on the server.")
                        .font(AppFont.body(13)).foregroundStyle(Theme.textDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .holo(padding: 14, tint: urgent ? Theme.danger : Theme.warn)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("expiryBanner")
        }
    }
}
