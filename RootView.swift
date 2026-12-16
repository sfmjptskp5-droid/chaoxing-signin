import SwiftUI

struct RootView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Group {
            if appState.isLoggedIn {
                TabView {
                    ActivityListView()
                        .tabItem {
                            Label("签到", systemImage: "checkmark.circle")
                        }
                    HistoryView()
                        .tabItem {
                            Label("历史", systemImage: "clock.arrow.circlepath")
                        }
                    SettingsView()
                        .tabItem {
                            Label("设置", systemImage: "gearshape")
                        }
                }
            } else {
                LoginView()
            }
        }
        .alert(
            "提示",
            isPresented: Binding(
                get: { appState.errorMessage != nil },
                set: { if !$0 { appState.errorMessage = nil } }
            )
        ) {
            Button("好", role: .cancel) { appState.errorMessage = nil }
        } message: {
            Text(appState.errorMessage ?? "")
        }
    }
}
