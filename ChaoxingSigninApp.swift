import SwiftUI

@main
struct ChaoxingSigninApp: App {
    @StateObject private var appState = AppState()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // BGTaskScheduler 要求在 App 启动完成前注册 handler。
        BackgroundRefresh.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .task {
                    NotificationManager.requestAuthorization()
                    BackgroundRefresh.schedule()
                    await appState.autoCheckNow()
                }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .background {
                BackgroundRefresh.schedule()
            }
        }
    }
}
