import SwiftUI
import Photos
import CoreLocation
import UIKit

// MARK: - 全局编辑状态（图库 / 精选集 / 搜索共用）

final class EditorState: ObservableObject {
    @Published var meta = PhotoMetadata()
    @Published var selectedTab = 0
}

// MARK: - 机型预设

struct DevicePreset: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let make: String
    let model: String
    let lensModel: String
}

let devicePresets: [DevicePreset] = [
    DevicePreset(name: "iPhone 13 Pro", make: "Apple", model: "iPhone 13 Pro",
                 lensModel: "iPhone 13 Pro back triple camera 5.7mm f/1.5"),
    DevicePreset(name: "iPhone 13 Pro Max", make: "Apple", model: "iPhone 13 Pro Max",
                 lensModel: "iPhone 13 Pro Max back triple camera 5.7mm f/1.5"),
    DevicePreset(name: "iPhone 15", make: "Apple", model: "iPhone 15",
                 lensModel: "iPhone 15 back dual camera 5.96mm f/1.6"),
    DevicePreset(name: "iPhone 15 Pro Max", make: "Apple", model: "iPhone 15 Pro Max",
                 lensModel: "iPhone 15 Pro Max back triple camera 6.86mm f/1.78"),
    DevicePreset(name: "iPhone 16 Pro Max", make: "Apple", model: "iPhone 16 Pro Max",
                 lensModel: "iPhone 16 Pro Max back triple camera 6.765mm f/1.78"),
    DevicePreset(name: "iPhone 12", make: "Apple", model: "iPhone 12",
                 lensModel: "iPhone 12 back dual camera 4.2mm f/1.6"),
    DevicePreset(name: "iPad Pro", make: "Apple", model: "iPad Pro", lensModel: ""),
    DevicePreset(name: "Canon EOS R5", make: "Canon", model: "Canon EOS R5", lensModel: ""),
    DevicePreset(name: "Canon EOS R6 Mark II", make: "Canon", model: "Canon EOS R6m2", lensModel: ""),
    DevicePreset(name: "Sony A7 IV", make: "SONY", model: "ILCE-7M4", lensModel: ""),
    DevicePreset(name: "Sony A7R V", make: "SONY", model: "ILCE-7RM5", lensModel: ""),
    DevicePreset(name: "Nikon Z6 II", make: "NIKON CORPORATION", model: "NIKON Z 6_2", lensModel: ""),
    DevicePreset(name: "Nikon Z8", make: "NIKON CORPORATION", model: "NIKON Z 8", lensModel: ""),
    DevicePreset(name: "Fujifilm X-T5", make: "FUJIFILM", model: "X-T5", lensModel: ""),
    DevicePreset(name: "DJI Mavic 3", make: "DJI", model: "FC3582", lensModel: ""),
    DevicePreset(name: "GoPro HERO12", make: "GoPro", model: "HERO12 Black", lensModel: "")
]

// MARK: - 地点预设

struct PlacePreset: Identifiable {
    let id = UUID()
    let name: String
    let latitude: Double
    let longitude: Double
}

let placePresets: [PlacePreset] = [
    PlacePreset(name: "北京 · 天安门", latitude: 39.9087, longitude: 116.3975),
    PlacePreset(name: "上海 · 外滩", latitude: 31.2400, longitude: 121.4900),
    PlacePreset(name: "广州 · 广州塔", latitude: 23.1065, longitude: 113.3245),
    PlacePreset(name: "深圳 · 深圳湾", latitude: 22.4886, longitude: 113.9428),
    PlacePreset(name: "杭州 · 西湖", latitude: 30.2431, longitude: 120.1505),
    PlacePreset(name: "南京 · 禄口机场", latitude: 31.7420, longitude: 118.8620),
    PlacePreset(name: "芜湖 · 湾沚区", latitude: 31.0833, longitude: 118.5833),
    PlacePreset(name: "成都 · 春熙路", latitude: 30.6570, longitude: 104.0810),
    PlacePreset(name: "西安 · 大雁塔", latitude: 34.2186, longitude: 108.9646),
    PlacePreset(name: "三亚 · 亚龙湾", latitude: 18.2148, longitude: 109.6450),
    PlacePreset(name: "东京 · 涩谷", latitude: 35.6595, longitude: 139.7005),
    PlacePreset(name: "纽约 · 时代广场", latitude: 40.7580, longitude: -73.9855)
]

// MARK: - 自定义预设与历史

struct CustomPreset: Identifiable, Codable {
    var id = UUID()
    var name: String
    var meta: PhotoMetadata
    var createdAt = Date()
}

struct HistoryEntry: Identifiable, Codable {
    var id = UUID()
    var date = Date()
    var summary: String
}

final class PresetStore: ObservableObject {
    @Published var presets: [CustomPreset] = [] {
        didSet { save(presets, key: "customPresets") }
    }
    @Published var history: [HistoryEntry] = [] {
        didSet { save(history, key: "editHistory") }
    }

    init() {
        presets = load(key: "customPresets") ?? []
        history = load(key: "editHistory") ?? []
    }

    func addHistory(_ summary: String) {
        history.insert(HistoryEntry(summary: summary), at: 0)
        if history.count > 100 { history = Array(history.prefix(100)) }
    }

    private func save<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    private func load<T: Decodable>(key: String) -> T? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}

// MARK: - 保存到相册

enum PhotoSaver {
    static func save(_ data: Data, meta: PhotoMetadata? = nil) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw NSError(domain: "PhotoMeta", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "没有相册写入权限，请在系统设置里允许本应用添加照片。"])
        }
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, data: data, options: nil)
            if let meta {
                if meta.hasDate { request.creationDate = meta.date }
                if meta.hasGPS,
                   let lat = Double(meta.latitude),
                   let lon = Double(meta.longitude) {
                    request.location = CLLocation(latitude: lat, longitude: lon)
                }
            }
        }
    }
}

// MARK: - 分享面板

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

/// 保存 + 分享按钮组，工具页共用。
struct SaveShareButtons: View {
    var data: Data?
    var fileExtension: String = "jpg"
    var onSaved: (() -> Void)? = nil

    @State private var showShare = false
    @State private var shareURL: URL?
    @State private var isSaving = false
    @State private var alertMessage: String?

    var body: some View {
        GlassEffectContainer(spacing: 14) {
            HStack(spacing: 14) {
                Button {
                    exportToShare()
                } label: {
                    Label("分享文件", systemImage: "square.and.arrow.up")
                        .font(.headline)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                }
                .glassEffect(.regular.interactive(), in: .capsule)
                .disabled(data == nil)

                Button {
                    Task { await save() }
                } label: {
                    if isSaving {
                        ProgressView()
                            .padding(.horizontal, 26)
                            .padding(.vertical, 14)
                    } else {
                        Label("保存到相册", systemImage: "square.and.arrow.down")
                            .font(.headline)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                    }
                }
                .glassEffect(.regular.tint(.blue).interactive(), in: .capsule)
                .disabled(data == nil || isSaving)
            }
        }
        .sheet(isPresented: $showShare) {
            if let shareURL { ShareSheet(items: [shareURL]) }
        }
        .alert("提示", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private func exportToShare() {
        guard let data else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("PhotoMeta-\(Int(Date().timeIntervalSince1970)).\(fileExtension)")
        do {
            try data.write(to: url, options: .atomic)
            shareURL = url
            showShare = true
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func save() async {
        guard let data else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await PhotoSaver.save(data)
            alertMessage = "已保存到相册。"
            onSaved?()
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}

/// 渐变背景，三个页面共用。
struct GlassBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Color.blue.opacity(0.18), Color.pink.opacity(0.14), Color.teal.opacity(0.16)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}

/// 卡片容器，工具页共用。
struct SectionCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: icon)
                .font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
