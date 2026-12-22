import SwiftUI

@main struct AccountRewindApp: App {
    @AppStorage("appearance") var appearance = "system"
    var body: some Scene {
        WindowGroup {
            let args = ProcessInfo.processInfo.arguments
            RBRoot(movie:args.contains("-film"),initial:args.contains("-fresh") ? .fresh : .normal)
                .preferredColorScheme(appearance == "dark" ? .dark : appearance == "light" ? .light : nil)
        }
    }
}
