import CommonCrypto
import Foundation

/// 学习通接口层，地址、参数、加密方式逐一对应原项目
/// apps/server/src/configs/api.ts 与 functions/*.ts。
/// 原项目未设置自定义 User-Agent（Node 默认），iOS 版同样不伪造 UA。
final class ChaoxingAPI {
    static let shared = ChaoxingAPI()

    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.ephemeral
        // cookie 手动管理并存 Keychain；禁用系统自动 cookie，避免串号。
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        session = URLSession(configuration: config)
    }

    // MARK: - 登录（functions/user.ts userLogin）

    /// 密码 DES/ECB/PKCS7 加密，key 为原代码中的 'u2oh6Vu^HWe40fj'
    /// （CryptoJS DES 取前 8 字节），密文输出小写 hex，
    /// 对应 encryptedPassword.ciphertext.toString()。
    static func encryptPassword(_ password: String) -> String? {
        let key = Array("u2oh6Vu^".utf8)
        let plain = Array(password.utf8)
        let capacity = plain.count + kCCBlockSizeDES
        var output = [UInt8](repeating: 0, count: capacity)
        var moved = 0
        let status = CCCrypt(
            CCOperation(kCCEncrypt),
            CCAlgorithm(kCCAlgorithmDES),
            CCOptions(kCCOptionECBMode | kCCOptionPKCS7Padding),
            key, key.count,
            nil,
            plain, plain.count,
            &output, capacity,
            &moved
        )
        guard status == kCCSuccess else { return nil }
        return output.prefix(moved).map { String(format: "%02x", $0) }.joined()
    }

    func login(username: String, password: String) async throws -> ChaoxingSession {
        guard let encrypted = Self.encryptPassword(password) else {
            throw ChaoxingError.server("密码加密失败")
        }
        // 与原代码 formdata 逐字一致（refer 为双重编码）。
        let form = "uname=\(Self.formEncode(username))&password=\(encrypted)"
            + "&fid=-1&t=true&refer=https%253A%252F%252Fi.chaoxing.com"
            + "&forbidotherlogin=0&validate="
        var request = URLRequest(
            url: URL(string: "https://passport2.chaoxing.com/fanyalogin")!
        )
        request.httpMethod = "POST"
        request.setValue(
            "application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type"
        )
        request.setValue("XMLHttpRequest", forHTTPHeaderField: "X-Requested-With")
        request.httpBody = form.data(using: .utf8)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ChaoxingError.invalidResponse
        }
        let json = try Self.jsonObject(data)
        guard (json["status"] as? Bool) == true else {
            throw ChaoxingError.server(
                (json["mes"] as? String) ?? (json["msg"] as? String) ?? "登录失败"
            )
        }
        var cookies: [String: String] = [:]
        if let fields = http.allHeaderFields as? [String: String],
           let url = http.url {
            for cookie in HTTPCookie.cookies(
                withResponseHeaderFields: fields, for: url
            ) {
                cookies[cookie.name] = cookie.value
            }
        }
        let uid = cookies["_uid"] ?? cookies["UID"] ?? ""
        guard !uid.isEmpty else {
            throw ChaoxingError.server("登录成功但未获取到 UID cookie")
        }
        var result = ChaoxingSession(
            username: username,
            password: password,
            fid: cookies["fid"] ?? "-1",
            uf: cookies["uf"] ?? "",
            d: cookies["_d"] ?? "",
            uid: uid,
            vc3: cookies["vc3"] ?? "",
            lv: cookies["lv"] ?? "",
            name: ""
        )
        result.name = (try? await getAccountName(session: result)) ?? ""
        return result
    }

    /// functions/user.ts getAccountInfo：解析 accountManage 页面 messageName。
    func getAccountName(session: ChaoxingSession) async throws -> String {
        let data = try await get(
            "https://passport2.chaoxing.com/mooc/accountManage",
            session: session
        )
        let text = String(data: data, encoding: .utf8) ?? ""
        guard let range = text.range(of: "messageName") else { return "" }
        let start = text.index(range.upperBound, offsetBy: 8, limitedBy: text.endIndex)
            ?? text.endIndex
        // 原代码：indexOf('messageName') + 20 起，到下一个双引号止。
        let tail = text[start...]
        if let quote = tail.firstIndex(of: "\"") {
            return String(tail[..<quote])
                .trimmingCharacters(in: CharacterSet(charactersIn: " :\"="))
        }
        return ""
    }

    // MARK: - 课程列表（functions/user.ts getCourses）

    func getCourses(session: ChaoxingSession) async throws -> [Course] {
        var request = URLRequest(
            url: URL(string: "https://mooc1-1.chaoxing.com/visit/courselistdata")!
        )
        request.httpMethod = "POST"
        request.setValue("text/html, */*; q=0.01", forHTTPHeaderField: "Accept")
        request.setValue(
            "zh-CN,zh;q=0.9,en;q=0.8,en-GB;q=0.7,en-US;q=0.6",
            forHTTPHeaderField: "Accept-Language"
        )
        request.setValue(
            "application/x-www-form-urlencoded; charset=UTF-8;",
            forHTTPHeaderField: "Content-Type"
        )
        request.setValue(session.cookieHeader, forHTTPHeaderField: "Cookie")
        request.httpBody = "courseType=1&courseFolderId=0&courseFolderSize=0"
            .data(using: .utf8)
        let (data, response) = try await session.data(for: request)
        if (response as? HTTPURLResponse)?.statusCode == 302 {
            throw ChaoxingError.server("登录已过期，请重新登录")
        }
        let html = String(data: data, encoding: .utf8) ?? ""
        // 与原代码相同：解析 course_<courseId>_<classId>" 片段并去重。
        var seen = Set<String>()
        var courses: [Course] = []
        var searchStart = html.startIndex
        while let hit = html.range(of: "course_", range: searchStart..<html.endIndex) {
            let idStart = hit.upperBound
            guard let underscore = html[idStart...].firstIndex(of: "_") else { break }
            let courseId = String(html[idStart..<underscore])
            let classStart = html.index(after: underscore)
            guard let quote = html[classStart...].firstIndex(of: "\"") else { break }
            let classId = String(html[classStart..<quote])
            let course = Course(courseId: courseId, classId: classId)
            if !courseId.isEmpty, seen.insert(course.id).inserted {
                courses.append(course)
            }
            searchStart = quote
        }
        return courses
    }

    // MARK: - 活动发现（functions/activity.ts getActivity / traverseCourseActivity）

    /// 查询单门课程进行中的签到活动；无有效活动返回空数组。
    /// 判定与原代码一致：otherId 0~5、status==1、开始不超过 7200 秒。
    /// 原代码只取 activeList[0]；iOS 版列出全部符合条件的活动。
    func getActivities(
        session: ChaoxingSession, course: Course
    ) async throws -> [SignActivity] {
        let timestamp = Int(Date().timeIntervalSince1970 * 1000)
        let data = try await get(
            "https://mobilelearn.chaoxing.com/v2/apis/active/student/activelist",
            session: session,
            query: [
                URLQueryItem(name: "fid", value: "0"),
                URLQueryItem(name: "courseId", value: course.courseId),
                URLQueryItem(name: "classId", value: course.classId),
                URLQueryItem(name: "_", value: String(timestamp)),
            ]
        )
        let json = try Self.jsonObject(data)
        guard let payload = json["data"] as? [String: Any],
              let list = payload["activeList"] as? [[String: Any]] else {
            return []
        }
        var result: [SignActivity] = []
        for item in list {
            let otherId = Self.intValue(item["otherId"]) ?? -1
            let status = Self.intValue(item["status"]) ?? 0
            guard (0...5).contains(otherId), status == 1 else { continue }
            var start: Date?
            if let ms = Self.doubleValue(item["startTime"]) {
                start = Date(timeIntervalSince1970: ms / 1000)
                if Date().timeIntervalSince(start!) >= 7200 { continue }
            }
            var type = Self.type(forOtherId: otherId, ifphoto: 0)
            let activeId = Self.stringValue(item["id"]) ?? ""
            if otherId == 0, !activeId.isEmpty,
               let info = try? await getPPTActiveInfo(
                   session: session, activeId: activeId
               ) {
                type = Self.type(
                    forOtherId: 0,
                    ifphoto: Self.intValue(info["ifphoto"]) ?? 0
                )
            }
            result.append(SignActivity(
                activeId: activeId,
                courseId: course.courseId,
                classId: course.classId,
                otherId: otherId,
                type: type,
                name: (item["nameOne"] as? String) ?? "签到活动",
                startTime: start
            ))
        }
        return result
    }

    /// 遍历全部课程（每轮并发 5 门，与原代码 traverseCourseActivity 一致），
    /// 汇总所有进行中的签到活动。
    func discoverActivities(session: ChaoxingSession) async throws -> [SignActivity] {
        let courses = try await getCourses(session: session)
        var all: [SignActivity] = []
        var index = 0
        while index < courses.count {
            let batch = Array(courses[index..<min(index + 5, courses.count)])
            index += batch.count
            let found = await withTaskGroup(of: [SignActivity].self) { group in
                for course in batch {
                    group.addTask {
                        (try? await self.getActivities(
                            session: session, course: course
                        )) ?? []
                    }
                }
                var collected: [SignActivity] = []
                for await items in group { collected += items }
                return collected
            }
            all += found
        }
        var seen = Set<String>()
        return all.filter { seen.insert($0.activeId).inserted }
    }

    func getPPTActiveInfo(
        session: ChaoxingSession, activeId: String
    ) async throws -> [String: Any] {
        let data = try await get(
            "https://mobilelearn.chaoxing.com/v2/apis/active/getPPTActiveInfo",
            session: session,
            query: [URLQueryItem(name: "activeId", value: activeId)]
        )
        let json = try Self.jsonObject(data)
        return (json["data"] as? [String: Any]) ?? [:]
    }

    static func type(forOtherId otherId: Int, ifphoto: Int) -> CheckinType {
        switch otherId {
        case 0: return ifphoto == 1 ? .photo : .normal
        case 2: return .qr
        case 3: return .gesture
        case 4: return .location
        case 5: return .code
        default: return .unknown
        }
    }

    // MARK: - 预签到（functions/activity.ts preSign）

    func preSign(session: ChaoxingSession, activity: SignActivity) async {
        _ = try? await get(
            "https://mobilelearn.chaoxing.com/newsign/preSign",
            session: session,
            query: [
                URLQueryItem(name: "courseId", value: activity.courseId),
                URLQueryItem(name: "classId", value: activity.classId),
                URLQueryItem(name: "activePrimaryId", value: activity.activeId),
                URLQueryItem(name: "general", value: "1"),
                URLQueryItem(name: "sys", value: "1"),
                URLQueryItem(name: "ls", value: "1"),
                URLQueryItem(name: "appType", value: "15"),
                URLQueryItem(name: "tid", value: ""),
                URLQueryItem(name: "uid", value: session.uid),
                URLQueryItem(name: "ut", value: "s"),
            ]
        )
        // analysis -> 解析 code -> analysis2，与原代码一致。
        if let data = try? await get(
            "https://mobilelearn.chaoxing.com/pptSign/analysis",
            session: session,
            query: [
                URLQueryItem(name: "vs", value: "1"),
                URLQueryItem(name: "DB_STRATEGY", value: "RANDOM"),
                URLQueryItem(name: "aid", value: activity.activeId),
            ]
        ) {
            let text = String(data: data, encoding: .utf8) ?? ""
            if let hit = text.range(of: "code='+'") {
                let tail = text[hit.upperBound...]
                if let end = tail.firstIndex(of: "'") {
                    let code = String(tail[..<end])
                    _ = try? await get(
                        "https://mobilelearn.chaoxing.com/pptSign/analysis2",
                        session: session,
                        query: [
                            URLQueryItem(name: "DB_STRATEGY", value: "RANDOM"),
                            URLQueryItem(name: "code", value: code),
                        ]
                    )
                }
            }
        }
        try? await Task.sleep(nanoseconds: 500_000_000)
    }

    // MARK: - 各类签到（functions/general|location|qrcode|photo.ts）

    private func stuSign(
        session: ChaoxingSession, params: [(String, String)]
    ) async throws -> String {
        let data = try await get(
            "https://mobilelearn.chaoxing.com/pptSign/stuSignajax",
            session: session,
            query: params.map { URLQueryItem(name: $0.0, value: $0.1) }
        )
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// 普通 / 手势 / 签到码：原项目三者都走 GeneralSign 同一请求，
    /// 不额外传手势序列或签到码参数（index.ts case 3 / case 5）。
    func generalSign(
        session: ChaoxingSession, activity: SignActivity
    ) async throws -> String {
        try await stuSign(session: session, params: [
            ("activeId", activity.activeId),
            ("uid", session.uid),
            ("clientip", ""),
            ("latitude", "-1"),
            ("longitude", "-1"),
            ("appType", "15"),
            ("fid", session.fid),
            ("name", session.name),
        ])
    }

    func locationSign(
        session: ChaoxingSession, activity: SignActivity,
        latitude: Double, longitude: Double, address: String
    ) async throws -> String {
        try await stuSign(session: session, params: [
            ("name", session.name),
            ("address", address),
            ("activeId", activity.activeId),
            ("uid", session.uid),
            ("clientip", ""),
            ("latitude", String(latitude)),
            ("longitude", String(longitude)),
            ("fid", session.fid),
            ("appType", "15"),
            ("ifTiJiao", "1"),
        ])
    }

    func qrSign(
        session: ChaoxingSession, activity: SignActivity, enc: String,
        latitude: Double, longitude: Double, address: String, altitude: Double
    ) async throws -> String {
        let location = "{\"result\":\"1\",\"address\":\"\(address)\""
            + ",\"latitude\":\(latitude),\"longitude\":\(longitude)"
            + ",\"altitude\":\(altitude)}"
        return try await stuSign(session: session, params: [
            ("enc", enc),
            ("name", session.name),
            ("activeId", activity.activeId),
            ("uid", session.uid),
            ("clientip", ""),
            ("location", location),
            ("latitude", "-1"),
            ("longitude", "-1"),
            ("fid", session.fid),
            ("appType", "15"),
        ])
    }

    func photoSign(
        session: ChaoxingSession, activity: SignActivity, objectId: String
    ) async throws -> String {
        try await stuSign(session: session, params: [
            ("activeId", activity.activeId),
            ("uid", session.uid),
            ("clientip", ""),
            ("useragent", ""),
            ("latitude", "-1"),
            ("longitude", "-1"),
            ("appType", "15"),
            ("fid", session.fid),
            ("objectId", objectId),
            ("name", session.name),
        ])
    }

    // MARK: - 拍照上传（functions/user.ts getPanToken + functions/photo.ts uploadPhoto）

    func getPanToken(session: ChaoxingSession) async throws -> String {
        let data = try await get(
            "https://pan-yz.chaoxing.com/api/token/uservalid", session: session
        )
        let json = try Self.jsonObject(data)
        if let token = json["_token"] as? String { return token }
        if let token = json["token"] as? String { return token }
        return String(data: data, encoding: .utf8) ?? ""
    }

    /// multipart 上传照片到学习通云盘，返回 objectId。
    func uploadPhoto(
        session: ChaoxingSession, imageData: Data
    ) async throws -> String {
        let token = try await getPanToken(session: session)
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        func append(_ text: String) { body.append(Data(text.utf8)) }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"1.png\"\r\n")
        append("Content-Type: image/png\r\n\r\n")
        body.append(imageData)
        append("\r\n--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"puid\"\r\n\r\n")
        append("\(session.uid)\r\n")
        append("--\(boundary)--\r\n")

        var components = URLComponents(string: "https://pan-yz.chaoxing.com/upload")!
        components.queryItems = [
            URLQueryItem(name: "_from", value: "mobilelearn"),
            URLQueryItem(name: "_token", value: token),
        ]
        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.setValue(session.cookieHeader, forHTTPHeaderField: "Cookie")
        request.setValue(
            "multipart/form-data;boundary=\(boundary)",
            forHTTPHeaderField: "Content-Type"
        )
        request.httpBody = body
        let (data, _) = try await session.data(for: request)
        let json = try Self.jsonObject(data)
        if let objectId = json["objectId"] as? String { return objectId }
        if let objectId = Self.stringValue(json["objectId"]) { return objectId }
        throw ChaoxingError.server(
            "照片上传失败：\(String(data: data, encoding: .utf8) ?? "")"
        )
    }

    // MARK: - 二维码解析（monitor.ts 的 enc 正则 + URL query 兜底）

    static func parseEnc(_ text: String) -> String? {
        if let regex = try? NSRegularExpression(pattern: #"&enc=([\dA-Z]+)"#),
           let match = regex.firstMatch(
               in: text, range: NSRange(text.startIndex..., in: text)
           ),
           match.numberOfRanges > 1,
           let range = Range(match.range(at: 1), in: text) {
            return String(text[range])
        }
        if let items = URLComponents(string: text)?.queryItems {
            return items.first { $0.name == "enc" }?.value
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - 工具

    private func get(
        _ urlString: String,
        session: ChaoxingSession,
        query: [URLQueryItem] = []
    ) async throws -> Data {
        var components = URLComponents(string: urlString)!
        if !query.isEmpty { components.queryItems = query }
        var request = URLRequest(url: components.url!)
        request.setValue(session.cookieHeader, forHTTPHeaderField: "Cookie")
        let (data, _) = try await self.session.data(for: request)
        return data
    }

    private static func jsonObject(_ data: Data) throws -> [String: Any] {
        guard let object = try? JSONSerialization.jsonObject(with: data),
              let dict = object as? [String: Any] else {
            throw ChaoxingError.invalidResponse
        }
        return dict
    }

    private static func formEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return number.intValue }
        if let text = value as? String { return Int(text) }
        return nil
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let text = value as? String { return Double(text) }
        return nil
    }

    private static func stringValue(_ value: Any?) -> String? {
        if let text = value as? String { return text }
        if let number = value as? NSNumber { return number.stringValue }
        return nil
    }
}
