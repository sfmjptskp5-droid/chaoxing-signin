import Foundation

/// 非敏感数据本地持久化：签到历史、开关设置。凭据见 KeychainStore。
enum LocalStore {
    private static var directory: URL {
        let base = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        )[0]
        try? FileManager.default.createDirectory(
            at: base, withIntermediateDirectories: true
        )
        return base
    }

    static func loadHistory() -> [CheckinRecord] {
        let url = directory.appendingPathComponent("history.json")
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([CheckinRecord].self, from: data)) ?? []
    }

    static func saveHistory(_ history: [CheckinRecord]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(Array(history.prefix(200))) else {
            return
        }
        try? data.write(
            to: directory.appendingPathComponent("history.json"),
            options: [.atomic]
        )
    }

    static var autoCheckinEnabled: Bool {
        get {
            if UserDefaults.standard.object(forKey: "autoCheckinEnabled") == nil {
                return true
            }
            return UserDefaults.standard.bool(forKey: "autoCheckinEnabled")
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "autoCheckinEnabled")
        }
    }
}
