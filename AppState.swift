import Foundation

@MainActor
final class AppState: ObservableObject {
    @Published var session: ChaoxingSession?
    @Published var activities: [SignActivity] = []
    @Published var history: [CheckinRecord] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var autoCheckinEnabled: Bool = LocalStore.autoCheckinEnabled {
        didSet { LocalStore.autoCheckinEnabled = autoCheckinEnabled }
    }

    init() {
        session = KeychainStore.loadSession()
        history = CheckinEngine.shared.history
    }

    var isLoggedIn: Bool { session != nil }

    func login(username: String, password: String) async {
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await ChaoxingAPI.shared.login(
                username: username, password: password
            )
            KeychainStore.saveSession(result)
            session = result
            await refresh()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func logout() {
        KeychainStore.deleteSession()
        session = nil
        activities = []
    }

    func refresh() async {
        guard isLoggedIn else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            activities = try await CheckinEngine.shared.refreshActivities()
            session = KeychainStore.loadSession()
        } catch {
            errorMessage = error.localizedDescription
        }
        history = CheckinEngine.shared.history
    }

    /// 打开 App 时自动检测并签到（受开关控制）。
    func autoCheckNow() async {
        guard isLoggedIn else { return }
        await CheckinEngine.shared.autoCheck()
        activities = CheckinEngine.shared.activities
        history = CheckinEngine.shared.history
    }

    @discardableResult
    func sign(
        activity: SignActivity,
        enc: String? = nil,
        photoData: Data? = nil
    ) async -> CheckinRecord {
        isLoading = true
        defer { isLoading = false }
        let record = await CheckinEngine.shared.sign(
            activity: activity, enc: enc, photoData: photoData
        )
        activities = CheckinEngine.shared.activities
        history = CheckinEngine.shared.history
        if !record.success {
            errorMessage = record.message
        }
        return record
    }
}
