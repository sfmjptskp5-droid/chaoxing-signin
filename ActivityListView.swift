import PhotosUI
import SwiftUI

/// 进行中的签到活动列表：遍历全部课程自动发现，下拉刷新。
struct ActivityListView: View {
    @EnvironmentObject private var appState: AppState
    @State private var selected: SignActivity?

    var body: some View {
        NavigationStack {
            List {
                if appState.activities.isEmpty {
                    Section {
                        Text(appState.isLoading
                             ? "正在遍历课程查找签到活动…"
                             : "暂无进行中的签到活动，下拉刷新试试")
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(appState.activities) { activity in
                    Button {
                        selected = activity
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: activity.isSigned
                                  ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(
                                    activity.isSigned ? .green : .secondary
                                )
                            VStack(alignment: .leading, spacing: 4) {
                                Text(activity.name)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                Text(activity.type.displayName
                                     + (activity.isSigned ? " · 已签到" : ""))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if let start = activity.startTime {
                                    Text("开始于 " + start.formatted(
                                        date: .omitted, time: .shortened
                                    ))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .navigationTitle("签到活动")
            .refreshable { await appState.refresh() }
            .task { await appState.refresh() }
            .sheet(item: $selected) { activity in
                SignDetailView(activity: activity)
                    .environmentObject(appState)
            }
        }
    }
}

/// 单个活动的签到操作页，按类型提供输入：
/// 普通/位置直接签；手势/签到码可输入（原项目走通用签到请求）；
/// 二维码扫码或粘贴解析 enc；拍照选照片上传。
struct SignDetailView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.dismiss) private var dismiss
    let activity: SignActivity

    @State private var codeInput = ""
    @State private var qrText = ""
    @State private var showScanner = false
    @State private var photoItem: PhotosPickerItem?
    @State private var photoData: Data?

    var body: some View {
        NavigationStack {
            Form {
                Section("活动") {
                    LabeledContent("名称", value: activity.name)
                    LabeledContent("类型", value: activity.type.displayName)
                    LabeledContent(
                        "状态", value: activity.isSigned ? "已签到" : "未签到"
                    )
                }

                switch activity.type {
                case .gesture:
                    Section {
                        TextField("手势序列（如 12369，可留空）", text: $codeInput)
                            .keyboardType(.numberPad)
                    } footer: {
                        Text("原项目手势签到走通用签到请求，不校验手势序列；此处输入仅作记录。")
                    }
                case .code:
                    Section {
                        TextField("签到码（可留空）", text: $codeInput)
                            .keyboardType(.numberPad)
                    } footer: {
                        Text("原项目签到码签到走通用签到请求；此处输入仅作记录。")
                    }
                case .qr:
                    Section {
                        Button("扫描签到二维码") { showScanner = true }
                        TextField("或粘贴二维码内容 / enc", text: $qrText)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    }
                case .photo:
                    Section {
                        PhotosPicker(
                            selection: $photoItem, matching: .images
                        ) {
                            Text(photoData == nil ? "选择要提交的照片" : "已选择照片，点此更换")
                        }
                    }
                case .location:
                    Section {
                        Text("将使用当前定位提交经纬度与地址。")
                            .foregroundStyle(.secondary)
                    }
                case .normal, .unknown:
                    EmptyView()
                }

                Section {
                    Button {
                        Task {
                            let enc = activity.type == .qr
                                ? ChaoxingAPI.parseEnc(qrText) : nil
                            let record = await appState.sign(
                                activity: activity,
                                enc: enc,
                                photoData: photoData
                            )
                            if record.success { dismiss() }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if appState.isLoading {
                                ProgressView()
                            } else {
                                Text("签到")
                            }
                            Spacer()
                        }
                    }
                    .disabled(appState.isLoading || !canSubmit)
                }
            }
            .navigationTitle("签到")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .sheet(isPresented: $showScanner) {
                QRScannerView { text in
                    qrText = text
                    showScanner = false
                }
                .ignoresSafeArea()
            }
            .onChange(of: photoItem) { item in
                Task {
                    photoData = try? await item?.loadTransferable(
                        type: Data.self
                    )
                }
            }
        }
    }

    private var canSubmit: Bool {
        switch activity.type {
        case .qr: return ChaoxingAPI.parseEnc(qrText) != nil
        case .photo: return photoData != nil
        default: return true
        }
    }
}
