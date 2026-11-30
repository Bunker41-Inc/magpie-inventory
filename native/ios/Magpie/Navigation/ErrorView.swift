@preconcurrency import HotwireNative
import SwiftUI

/// Native error screen. Offline and connection failures get a clear message and Retry.
struct MagpieErrorView: @preconcurrency ErrorPresentableView {
    let error: HotwireNativeError
    let handler: ErrorPresenter.Handler?

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: content.symbol)
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(content.title).font(.title2.bold()).multilineTextAlignment(.center)
            Text(content.message).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
            if let handler {
                Button("Retry", action: handler)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemBackground))
    }

    private var content: (symbol: String, title: String, message: String) {
        switch error {
        case .web(let web) where web.isOffline:
            return ("wifi.slash", "You're offline", "Check your connection and try again. Changes you made offline are kept and will sync automatically.")
        case .web:
            return ("exclamationmark.icloud", "Can't reach the server", "The connection failed or timed out. Try again in a moment.")
        case .http(let http) where http.statusCode >= 500:
            return ("exclamationmark.triangle", "Server problem", "Something went wrong on our side (\(http.statusCode)). Try again shortly.")
        case .http(let http) where http.statusCode == 404:
            return ("questionmark.folder", "Not found", "That page doesn't exist or you don't have access to it.")
        default:
            return ("exclamationmark.triangle", "Couldn't load this page", error.localizedDescription)
        }
    }
}
