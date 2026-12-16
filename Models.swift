import Foundation

/// 登录后保存的会话。整体存 Keychain，不写 UserDefaults。
/// 字段对应原项目 functions/user.ts 的 UserCookieType / cookieSerialize。
struct ChaoxingSession: Codable, Equatable {
    var username: String
    /// 仅用于 cookie 过期后自动重新登录，与 cookie 一起存 Keychain。
    var password: String
    var fid: String
    var uf: String
    var d: String        // cookie _d
    var uid: String      // cookie _uid / UID
    var vc3: String
    var lv: String
    var name: String

    /// 对应原项目 utils/request.ts 的 cookieSerialize。
    var cookieHeader: String {
        "fid=\(fid); uf=\(uf); _d=\(d); UID=\(uid); vc3=\(vc3);"
    }
}

struct Course: Identifiable, Codable, Equatable, Hashable {
    var courseId: String
    var classId: String
    var id: String { "\(courseId)_\(classId)" }
}

/// 签到类型，对应原项目 functions/activity.ts 的 getSignType（otherId）。
enum CheckinType: String, Codable, CaseIterable {
    case normal     // otherId 0 且 ifphoto != 1
    case photo      // otherId 0 且 ifphoto == 1
    case qr         // otherId 2
    case gesture    // otherId 3
    case location   // otherId 4
    case code       // otherId 5 签到码
    case unknown

    var displayName: String {
        switch self {
        case .normal: return "普通签到"
        case .photo: return "拍照签到"
        case .qr: return "二维码签到"
        case .gesture: return "手势签到"
        case .location: return "位置签到"
        case .code: return "签到码签到"
        case .unknown: return "未知类型"
        }
    }

    /// 打开 App / 后台自动检测时可直接自动签的类型。
    /// 二维码、拍照需要用户提供 enc / 照片，不自动签，只通知。
    var canAutoSign: Bool {
        switch self {
        case .normal, .gesture, .code, .location: return true
        case .photo, .qr, .unknown: return false
        }
    }
}

/// 一条进行中的签到活动（由课程活动列表接口自动发现）。
struct SignActivity: Identifiable, Codable, Equatable {
    var activeId: String
    var courseId: String
    var classId: String
    var otherId: Int
    var type: CheckinType
    var name: String
    var startTime: Date?
    var isSigned: Bool = false

    var id: String { activeId }
}

struct CheckinRecord: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var activeId: String
    var activityName: String
    var type: CheckinType
    var success: Bool
    var message: String
    var date: Date = Date()
}

enum ChaoxingError: LocalizedError {
    case server(String)
    case invalidResponse
    case notLoggedIn
    case locationUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .server(let message): return message
        case .invalidResponse: return "服务器返回了无法解析的数据"
        case .notLoggedIn: return "尚未登录学习通账号"
        case .locationUnavailable(let message): return message
        }
    }
}
