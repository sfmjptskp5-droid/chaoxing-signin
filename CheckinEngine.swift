import Foundation

/// 签到编排：发现活动 -> 预签 -> 按类型签到 -> 记录/通知。
/// 供前台（AppState）与后台刷新（BackgroundRefresh）共用。
@MainActor
final class CheckinEngine {
    static let shared = CheckinEngine()
    private init() {}

    private(set) var activities: [SignActivity] = []
    private(set) var history: [CheckinRecord] = LocalStore.loadHistory()
    private var isChecking = false

    /// 刷新进行中的签到活动列表（自动发现）。
    @discardableResult
    func refreshActivities() async throws -> [SignActivity] {
        let session = try await validSession()
        var found = try await ChaoxingAPI.shared.discoverActivities(session: session)
        // 保留本地已签标记
        let signedIds = Set(
            history.filter { $0.success }.map { $0.activeId }
        )
        for index in found.indices where signedIds.contains(found[index].activeId) {
            found[index].isSigned = true
        }
        activities = found
        return found
    }

    /// 打开 App / 后台唤醒时自动检测：可自动签的类型直接签，
    /// 二维码/拍照只发通知提醒用户手动处理。
    func autoCheck() async {
        guard LocalStore.autoCheckinEnabled, !isChecking else { return }
        guard KeychainStore.loadSession() != nil else { return }
        isChecking = true
        defer { isChecking = false }
        guard let found = try? await refreshActivities() else { return }
        for activity in found where !activity.isSigned {
            if activity.type.canAutoSign {
                _ = await sign(activity: activity)
            } else {
                NotificationManager.notify(
                    title: "有新的签到活动",
                    body: "\(activity.name)（\(activity.type.displayName)）需要打开 App 手动完成"
                )
            }
        }
    }

    /// 对单个活动执行签到。enc / 照片数据由界面在需要时传入。
    @discardableResult
    func sign(
        activity: SignActivity,
        enc: String? = nil,
        photoData: Data? = nil
    ) async -> CheckinRecord {
        let record: CheckinRecord
        do {
            let session = try await validSession()
            await ChaoxingAPI.shared.preSign(session: session, activity: activity)
            let raw: String
            switch activity.type {
            case .location:
                let location = try await LocationManager.shared.currentLocation()
                let address = await LocationManager.shared.addressText(for: location)
                raw = try await ChaoxingAPI.shared.locationSign(
                    session: session, activity: activity,
                    latitude: location.coordinate.latitude,
                    longitude: location.coordinate.longitude,
                    address: address
                )
            case .qr:
                guard let enc, !enc.isEmpty else {
                    throw ChaoxingError.server("请先扫描或粘贴签到二维码")
                }
                var latitude = -1.0
                var longitude = -1.0
                var address = ""
                var altitude = 100.0
                if let location = try? await LocationManager.shared.currentLocation() {
                    latitude = location.coordinate.latitude
                    longitude = location.coordinate.longitude
                    altitude = location.altitude
                    address = await LocationManager.shared.addressText(for: location)
                }
                raw = try await ChaoxingAPI.shared.qrSign(
                    session: session, activity: activity, enc: enc,
                    latitude: latitude, longitude: longitude,
                    address: address, altitude: altitude
                )
            case .photo:
                guard let photoData else {
                    throw ChaoxingError.server("请先选择要提交的照片")
                }
                let objectId = try await ChaoxingAPI.shared.uploadPhoto(
                    session: session, imageData: photoData
                )
                raw = try await ChaoxingAPI.shared.photoSign(
                    session: session, activity: activity, objectId: objectId
                )
            case .normal, .gesture, .code, .unknown:
                raw = try await ChaoxingAPI.shared.generalSign(
                    session: session, activity: activity
                )
            }
            let success = raw == "success"
            record = CheckinRecord(
                activeId: activity.activeId,
                activityName: activity.name,
                type: activity.type,
                success: success,
                message: success ? "签到成功" : raw
            )
        } catch {
            record = CheckinRecord(
                activeId: activity.activeId,
                activityName: activity.name,
                type: activity.type,
                success: false,
                message: error.localizedDescription
            )
        }
        history.insert(record, at: 0)
        LocalStore.saveHistory(history)
        if record.success,
           let index = activities.firstIndex(where: { $0.activeId == activity.activeId }) {
            activities[index].isSigned = true
        }
        NotificationManager.notify(
            title: record.success ? "签到成功" : "签到未成功",
            body: "\(activity.name)（\(activity.type.displayName)）：\(record.message)"
        )
        return record
    }

    /// 取可用会话；课程接口报过期时用 Keychain 里的账号密码自动重登一次。
    func validSession() async throws -> ChaoxingSession {
        guard let session = KeychainStore.loadSession() else {
            throw ChaoxingError.notLoggedIn
        }
        do {
            _ = try await ChaoxingAPI.shared.getCourses(session: session)
            return session
        } catch {
            let renewed = try await ChaoxingAPI.shared.login(
                username: session.username, password: session.password
            )
            KeychainStore.saveSession(renewed)
            return renewed
        }
    }
}
