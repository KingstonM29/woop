import SwiftUI

@main
struct WoopApp: App {
    // Sample data until the WHOOP API client and the store are merged in.
    @State private var model = AppModel.sample()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task { await model.loadSaved() }
        }
    }
}
