import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        NavigationStack {
            Form {
                if let session = appState.session {
                    Section("当前账号") {
                        LabeledContent("姓名", value: session.name)
                        LabeledContent("账号", value: session.username)
                    }
                }

                Section {
                    Toggle(
                        "打开 App 时自动检测并签到",
                        isOn: $appState.autoCheckinEnabled
                    )
                    Button("立即检测一次") {
                        Task { await appState.autoCheckNow() }
                    }
                    .disabled(appState.isLoading)
                } header: {
                    Text("自动签到")
                } footer: {
                    Text("后台通过 BGAppRefreshTask 尽力轮询，实际频率由 iOS 系统决定，不能保证实时。打开 App 时会遍历全部课程自动发现进行中的签到活动。")
                }

                Section {
                    Button("退出登录", role: .destructive) {
                        appState.logout()
                    }
                } footer: {
                    Text("退出后将删除 Keychain 中保存的账号、密码与 cookie。")
                }
            }
            .navigationTitle("设置")
        }
    }
}
