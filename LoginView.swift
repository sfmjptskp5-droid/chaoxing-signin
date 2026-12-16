import SwiftUI

struct LoginView: View {
    @EnvironmentObject private var appState: AppState
    @State private var username = ""
    @State private var password = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("学习通账号（手机号/学号）", text: $username)
                        .keyboardType(.asciiCapable)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    SecureField("密码", text: $password)
                } header: {
                    Text("超星学习通账号")
                } footer: {
                    Text("账号、密码与登录 cookie 仅保存在本机 Keychain 中，用于 cookie 过期后自动重新登录，不会上传到任何第三方服务器。")
                }

                Section {
                    Button {
                        Task {
                            await appState.login(
                                username: username, password: password
                            )
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if appState.isLoading {
                                ProgressView()
                            } else {
                                Text("登录")
                            }
                            Spacer()
                        }
                    }
                    .disabled(
                        username.isEmpty || password.isEmpty || appState.isLoading
                    )
                }
            }
            .navigationTitle("学习通自动签到")
        }
    }
}
