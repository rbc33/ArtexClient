import SwiftUI

@main
struct ArtexApp: App {
    @StateObject private var settings = AppSettings()
    @StateObject private var lock = LockManager()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Sin "agitar para deshacer": la sacudida queda solo para abrir los ajustes
        UIApplication.shared.applicationSupportsShakeToEdit = false
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
                .environmentObject(lock)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                lock.lockIfNeeded(enabled: settings.biometricLock)
            }
        }
    }
}
