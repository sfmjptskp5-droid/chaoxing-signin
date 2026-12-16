import BackgroundTasks
import Foundation

/// BGAppRefreshTask 后台轮询。
///
/// 诚实说明：iOS 不允许 App 在后台常驻网络连接，BGAppRefreshTask
/// 的实际执行时机和频率完全由系统决定（通常间隔数十分钟到数小时，
/// 低电量、未常用 App 时可能更久甚至不执行）。这只是“尽力而为”，
/// 不能替代原项目服务端常驻监听的实时性。
enum BackgroundRefresh {
    static let taskIdentifier = "com.chaoxingsignin.app.refresh"

    /// 必须在 App 启动完成前调用（App.init 中）。
    static func register() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: taskIdentifier, using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(refreshTask)
        }
    }

    static func schedule() {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        // 最早 15 分钟后；系统实际调度可能晚得多。
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handle(_ task: BGAppRefreshTask) {
        schedule() // 先排下一次，保证链条不断
        let work = Task { @MainActor in
            await CheckinEngine.shared.autoCheck()
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = {
            work.cancel()
            task.setTaskCompleted(success: false)
        }
    }
}
