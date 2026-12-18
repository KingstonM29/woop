import AuthenticationServices
import SwiftUI

/// Starts WHOOP sign-in. It opens WHOOP's own page in the system sign-in
/// sheet, so the app never sees the password.
struct ConnectWhoopButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    let title: String

    init(_ title: String = "Connect WHOOP") {
        self.title = title
    }

    var body: some View {
        Button(title) {
            Task {
                await model.connectWhoop { page, callbackScheme in
                    try await webAuthenticationSession.authenticate(
                        using: page,
                        callbackURLScheme: callbackScheme
                    )
                }
            }
        }
        .disabled(model.isSigningIn)
    }
}
