import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        NavigationStack {
            List {
                if appState.history.isEmpty {
                    Text("暂无签到记录")
                        .foregroundStyle(.secondary)
                }
                ForEach(appState.history) { record in
                    HStack(alignment: .top, spacing: 12) {
                        Image(
                            systemName: record.success
                                ? "checkmark.circle.fill"
                                : "xmark.circle.fill"
                        )
                        .foregroundStyle(record.success ? .green : .red)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(record.activityName)
                                .font(.headline)
                            Text("\(record.type.displayName) · \(record.message)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(
                                record.date.formatted(
                                    date: .abbreviated, time: .shortened
                                )
                            )
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .navigationTitle("签到历史")
        }
    }
}
