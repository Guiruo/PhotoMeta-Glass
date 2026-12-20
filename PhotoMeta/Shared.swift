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
                    Label { Text("分享文件") } icon: { FluentIcon(name: "square.and.arrow.up") }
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
                        Label { Text("保存到相册") } icon: { FluentIcon(name: "square.and.arrow.down") }
                            .font(.headline)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                    }
                }
                .glassEffect(.regular.tint(winUIAccent).interactive(), in: .capsule)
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

/// WinUI 强调色（Fluent Accent）。
let winUIAccent = Color(red: 0.0, green: 0.404, blue: 0.753)

/// Mica 云母背景 + 液态玻璃彩色光晕，四个页面共用。
struct GlassBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.949, green: 0.961, blue: 0.976),
                    Color(red: 0.925, green: 0.941, blue: 0.961),
                    Color(red: 0.945, green: 0.949, blue: 0.965)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            // 液态玻璃光晕（给底栏和卡片透色用）
            Circle()
                .fill(Color.blue.opacity(0.20))
                .frame(width: 340, height: 340)
                .blur(radius: 70)
                .offset(x: -130, y: -260)
            Circle()
                .fill(Color.pink.opacity(0.16))
                .frame(width: 300, height: 300)
                .blur(radius: 70)
                .offset(x: 150, y: 60)
            Circle()
                .fill(Color.teal.opacity(0.16))
                .frame(width: 320, height: 320)
                .blur(radius: 80)
                .offset(x: -90, y: 320)
        }
        .ignoresSafeArea()
    }
}

/// WinUI 窗口标题栏：应用图标 + 名称 + 窗口控制按钮（装饰）。
struct WinUITitleBar: View {
    var subtitle: String = "PhotoMeta · WinUI × Liquid Glass"

    var body: some View {
        HStack(spacing: 10) {
            FluentIcon(name: "photo.on.rectangle.angled")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(winUIAccent, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text("照片元信息")
                    .font(.subheadline.weight(.semibold))
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 18) {
                FluentIcon(name: "minus")
                FluentIcon(name: "square")
                FluentIcon(name: "xmark")
            }
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
        )
    }
}

/// WinUI SettingsCard 风格卡片：亚克力材质、8pt 圆角、细描边，工具页共用。
struct SectionCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                FluentIcon(name: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(winUIAccent)
                    .frame(width: 30, height: 30)
                    .background(winUIAccent.opacity(0.10),
                                in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                Text(title)
                    .font(.headline)
                Spacer()
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.black.opacity(0.07), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.05), radius: 6, y: 2)
    }
}

// MARK: - WinUI / Fluent 风格图标（Segoe Fluent Icons 式线条图标，自绘矢量）

struct FluentIcon: View {
    let name: String
    var size: CGFloat = 20

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width, geo.size.height) / 24
            ZStack {
                ForEach(Array(strokePaths.enumerated()), id: \.offset) { _, path in
                    path.applying(CGAffineTransform(scaleX: scale, y: scale))
                        .stroke(.foreground, style: StrokeStyle(
                            lineWidth: 1.6 * scale, lineCap: .round, lineJoin: .round))
                }
                ForEach(Array(fillPaths.enumerated()), id: \.offset) { _, path in
                    path.applying(CGAffineTransform(scaleX: scale, y: scale))
                        .fill(.foreground)
                }
            }
        }
        .frame(width: size, height: size)
    }

    // 24×24 坐标系下的路径构建工具
    private func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat,
                      _ r: CGFloat = 2) -> Path {
        Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
    }
    private func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
    }
    private func line(_ points: [(CGFloat, CGFloat)], close: Bool = false) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: CGPoint(x: first.0, y: first.1))
        for point in points.dropFirst() {
            path.addLine(to: CGPoint(x: point.0, y: point.1))
        }
        if close { path.closeSubpath() }
        return path
    }
    private func arc(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat,
                     _ start: CGFloat, _ end: CGFloat) -> Path {
        var path = Path()
        path.addArc(center: CGPoint(x: cx, y: cy), radius: r,
                    startAngle: .degrees(start), endAngle: .degrees(end),
                    clockwise: false)
        return path
    }
    private func starPath() -> Path {
        var points: [(CGFloat, CGFloat)] = []
        for i in 0..<10 {
            let radius: CGFloat = i % 2 == 0 ? 9 : 3.8
            let angle = -Double.pi / 2 + Double(i) * Double.pi / 5
            points.append((12 + radius * CGFloat(cos(angle)),
                           12 + radius * CGFloat(sin(angle))))
        }
        return line(points, close: true)
    }

    private var strokePaths: [Path] {
        switch name {
        case "camera", "camera.fill":
            return [rect(3, 7, 18, 13, 2), line([(8, 7), (9.5, 4.5), (14.5, 4.5), (16, 7)]),
                    circle(12, 13.5, 3.6)]
        case "clock", "clock.arrow.circlepath":
            return [circle(12, 12, 8.5), line([(12, 7.5), (12, 12), (15.5, 14)])]
        case "mappin", "mappin.and.ellipse", "location", "location.fill", "location.circle":
            return [line([(12, 21), (6.5, 14.5), (5, 10.5), (6.5, 5.5), (12, 3.5),
                          (17.5, 5.5), (19, 10.5), (17.5, 14.5), (12, 21)], close: true),
                    circle(12, 10, 2.6)]
        case "star", "star.fill":
            return [starPath()]
        case "trash":
            return [line([(4, 6.5), (20, 6.5)]), line([(9.5, 6.5), (9.5, 4), (14.5, 4), (14.5, 6.5)]),
                    line([(6, 6.5), (7, 20), (17, 20), (18, 6.5)]),
                    line([(10, 10), (10, 16.5)]), line([(14, 10), (14, 16.5)])]
        case "photo", "photo.on.rectangle", "photo.on.rectangle.angled", "photo.stack",
             "photo.badge.gearshape", "rectangle.stack.fill":
            return [rect(3.5, 5, 17, 14, 2), circle(8.5, 10, 1.8),
                    line([(3.5, 17), (9, 12), (13, 15.5), (16, 13), (20.5, 17)])]
        case "paintpalette", "paintpalette.fill":
            return [circle(12, 12, 8.5), circle(8, 9.5, 1.4), circle(12.5, 7.5, 1.4),
                    circle(16, 10.5, 1.4), circle(15.5, 15.5, 2.2)]
        case "qrcode", "viewfinder":
            return [rect(4, 4, 6.5, 6.5, 1), rect(13.5, 4, 6.5, 6.5, 1),
                    rect(4, 13.5, 6.5, 6.5, 1), line([(13.5, 13.5), (17, 13.5), (17, 17)]),
                    line([(20, 17), (20, 20), (13.5, 20)])]
        case "wrench.and.screwdriver", "wrench.and.screwdriver.fill":
            return [arc(8.5, 8.5, 4.5, 40, 320), line([(11.5, 11.5), (20, 20)]),
                    line([(16.5, 20), (20, 16.5)])]
        case "textformat", "text.cursor", "text.badge.plus", "text.alignleft",
             "text.magnifyingglass":
            return [line([(5, 5), (19, 5)]), line([(12, 5), (12, 19)]),
                    line([(8.5, 19), (15.5, 19)])]
        case "slider.horizontal.3":
            return [line([(4, 7), (20, 7)]), line([(4, 12), (20, 12)]),
                    line([(4, 17), (20, 17)]), circle(9, 7, 2.2),
                    circle(15, 12, 2.2), circle(8, 17, 2.2)]
        case "rotate.right", "arrow.triangle.2.circlepath", "arrow.uturn.backward":
            return [arc(12, 12, 7.5, -60, 240),
                    line([(17.5, 3.5), (18.2, 8), (13.8, 7.2)])]
        case "rectangle.grid.3x3", "square.grid.3x3.fill", "square.grid.2x2":
            return [rect(4, 4, 7, 7, 1.5), rect(13, 4, 7, 7, 1.5),
                    rect(4, 13, 7, 7, 1.5), rect(13, 13, 7, 7, 1.5)]
        case "eye.slash":
            return [line([(3, 12), (7, 6.5), (12, 5), (17, 6.5), (21, 12),
                          (17, 17.5), (12, 19), (7, 17.5), (3, 12)], close: true),
                    circle(12, 12, 3), line([(4, 20), (20, 4)])]
        case "list.bullet.rectangle":
            return [rect(3.5, 4.5, 17, 15, 2), line([(9, 9), (17, 9)]),
                    line([(9, 13), (17, 13)]), line([(9, 17), (14, 17)])]
        case "iphone":
            return [rect(7, 3, 10, 18, 2.5), line([(10.5, 18), (13.5, 18)])]
        case "info.circle":
            return [circle(12, 12, 8.5), line([(12, 11), (12, 16.5)])]
        case "doc.on.doc":
            return [rect(8, 8, 12, 12, 2), line([(16, 8), (16, 5.5), (14.5, 4),
                                                 (6, 4), (4.5, 5.5), (4.5, 15.5), (6, 17), (8, 17)])]
        case "chevron.right":
            return [line([(9, 5), (16, 12), (9, 19)])]
        case "xmark":
            return [line([(6, 6), (18, 18)]), line([(18, 6), (6, 18)])]
        case "minus":
            return [line([(5, 12), (19, 12)])]
        case "square":
            return [rect(5, 5, 14, 14, 1)]
        case "checkmark.circle.fill":
            return [circle(12, 12, 8.5), line([(8, 12.5), (11, 15.5), (16.5, 8.5)])]
        case "magnifyingglass":
            return [circle(10.5, 10.5, 6.5), line([(15.5, 15.5), (20.5, 20.5)])]
        case "map":
            return [line([(8, 4), (3.5, 6), (3.5, 20), (8, 18), (16, 20),
                          (20.5, 18), (20.5, 4), (16, 6), (8, 4)], close: true),
                    line([(8, 4), (8, 18)]), line([(16, 6), (16, 20)])]
        case "lock.open.fill":
            return [rect(5, 11, 14, 9.5, 2), arc(12, 11, 4.5, 180, 360),
                    line([(16.5, 6.5), (16.5, 11)])]
        case "square.and.arrow.down":
            return [line([(12, 4), (12, 14)]), line([(7.5, 10), (12, 14.5), (16.5, 10)]),
                    line([(4.5, 16), (4.5, 20), (19.5, 20), (19.5, 16)])]
        case "square.and.arrow.up":
            return [line([(12, 14), (12, 4)]), line([(7.5, 8), (12, 3.5), (16.5, 8)]),
                    line([(4.5, 16), (4.5, 20), (19.5, 20), (19.5, 16)])]
        case "plus.circle.fill":
            return [circle(12, 12, 8.5), line([(12, 8), (12, 16)]),
                    line([(8, 12), (16, 12)])]
        case "shield.lefthalf.filled":
            return [line([(12, 3.5), (19, 6), (19, 12), (16, 18), (12, 20.5),
                          (8, 18), (5, 12), (5, 6), (12, 3.5)], close: true),
                    line([(12, 3.5), (12, 20.5)])]
        case "wand.and.stars":
            return [line([(5, 19), (15, 9)]), line([(16, 3.5), (16, 7.5)]),
                    line([(14, 5.5), (18, 5.5)]), line([(20, 10), (20, 13)]),
                    line([(18.5, 11.5), (21.5, 11.5)])]
        case "number":
            return [line([(9.5, 4), (8, 20)]), line([(16, 4), (14.5, 20)]),
                    line([(4.5, 9), (20, 9)]), line([(4, 15), (19.5, 15)])]
        case "chevron.left.forwardslash.chevron.right":
            return [line([(8, 6), (3.5, 12), (8, 18)]),
                    line([(16, 6), (20.5, 12), (16, 18)]),
                    line([(13.5, 4.5), (10.5, 19.5)])]
        default:
            return [rect(4.5, 4.5, 15, 15, 3), circle(12, 12, 3)]
        }
    }

    private var fillPaths: [Path] {
        switch name {
        case "info.circle":
            return [circle(12, 8, 1.3)]
        case "lock.open.fill":
            return [circle(12, 15.5, 1.6)]
        case "qrcode", "viewfinder":
            return [rect(6.2, 6.2, 2.1, 2.1, 0.5), rect(15.7, 6.2, 2.1, 2.1, 0.5),
                    rect(6.2, 15.7, 2.1, 2.1, 0.5)]
        default:
            return []
        }
    }
}
