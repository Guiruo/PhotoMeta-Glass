import SwiftUI
import PhotosUI
import Photos
import CoreLocation
import MapKit
import UIKit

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
    DevicePreset(name: "iPhone 16 Pro Max", make: "Apple", model: "iPhone 16 Pro Max",
                 lensModel: "iPhone 16 Pro Max back triple camera 6.765mm f/1.78"),
    DevicePreset(name: "iPhone 15", make: "Apple", model: "iPhone 15",
                 lensModel: "iPhone 15 back dual camera 5.96mm f/1.6"),
    DevicePreset(name: "Canon EOS R5", make: "Canon", model: "Canon EOS R5", lensModel: ""),
    DevicePreset(name: "Sony A7 IV", make: "SONY", model: "ILCE-7M4", lensModel: ""),
    DevicePreset(name: "Nikon Z6 II", make: "NIKON CORPORATION", model: "NIKON Z 6_2", lensModel: "")
]

// MARK: - 当前位置

final class LocationManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var coordinate: CLLocationCoordinate2D?
    @Published var altitude: Double?
    @Published var errorMessage: String?

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func requestCurrentLocation() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        default:
            errorMessage = "定位权限未开启，请在系统设置里允许本应用使用位置。"
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse
            || manager.authorizationStatus == .authorizedAlways {
            manager.requestLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        coordinate = location.coordinate
        altitude = location.altitude
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        errorMessage = "获取当前位置失败：\(error.localizedDescription)"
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

// MARK: - 地图选点

struct LocationPickerView: View {
    @Binding var latitude: String
    @Binding var longitude: String
    @Environment(\.dismiss) private var dismiss
    @State private var selected: CLLocationCoordinate2D?
    @State private var position: MapCameraPosition

    init(latitude: Binding<String>, longitude: Binding<String>) {
        _latitude = latitude
        _longitude = longitude
        let lat = Double(latitude.wrappedValue) ?? 39.9042
        let lon = Double(longitude.wrappedValue) ?? 116.3974
        let center = CLLocationCoordinate2D(latitude: lat, longitude: lon)
        _selected = State(initialValue: Double(latitude.wrappedValue) == nil ? nil : center)
        _position = State(initialValue: .region(
            MKCoordinateRegion(center: center,
                               span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05))
        ))
    }

    var body: some View {
        NavigationStack {
            MapReader { proxy in
                Map(position: $position) {
                    if let selected {
                        Marker("拍摄地点", coordinate: selected)
                    }
                }
                .onTapGesture { point in
                    if let coordinate = proxy.convert(point, from: .local) {
                        selected = coordinate
                    }
                }
            }
            .overlay(alignment: .bottom) {
                if let selected {
                    Text(String(format: "%.6f, %.6f", selected.latitude, selected.longitude))
                        .font(.footnote.monospacedDigit())
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.bottom, 24)
                } else {
                    Text("点按地图选择拍摄地点")
                        .font(.footnote)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.bottom, 24)
                }
            }
            .navigationTitle("选择地点")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确定") {
                        if let selected {
                            latitude = String(format: "%.6f", selected.latitude)
                            longitude = String(format: "%.6f", selected.longitude)
                        }
                        dismiss()
                    }
                    .disabled(selected == nil)
                }
            }
        }
    }
}

// MARK: - 主界面

struct ContentView: View {
    @State private var pickerItem: PhotosPickerItem?
    @State private var imageData: Data?
    @State private var uiImage: UIImage?
    @State private var meta = PhotoMetadata()
    @State private var selectedPreset: DevicePreset?
    @State private var showMap = false
    @State private var showShare = false
    @State private var shareURL: URL?
    @State private var isSaving = false
    @State private var alertMessage: String?
    @StateObject private var locationManager = LocationManager()

    var body: some View {
        NavigationStack {
            ZStack {
                LinearGradient(
                    colors: [Color.blue.opacity(0.18), Color.pink.opacity(0.14), Color.teal.opacity(0.16)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 18) {
                        previewCard
                        if imageData != nil {
                            deviceSection
                            timeSection
                            locationSection
                            extraSection
                            dangerSection
                        } else {
                            hintCard
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 96)
                }
            }
            .navigationTitle("照片元信息")
            .safeAreaInset(edge: .bottom) {
                if imageData != nil {
                    bottomBar
                }
            }
            .onChange(of: pickerItem) { _, newItem in
                guard let newItem else { return }
                Task { await load(item: newItem) }
            }
            .onReceive(locationManager.$coordinate) { coordinate in
                guard let coordinate else { return }
                meta.hasGPS = true
                meta.latitude = String(format: "%.6f", coordinate.latitude)
                meta.longitude = String(format: "%.6f", coordinate.longitude)
                if let altitude = locationManager.altitude {
                    meta.altitude = String(format: "%.1f", altitude)
                }
            }
            .onReceive(locationManager.$errorMessage) { message in
                if let message { alertMessage = message }
            }
            .sheet(isPresented: $showMap) {
                LocationPickerView(latitude: $meta.latitude, longitude: $meta.longitude)
            }
            .sheet(isPresented: $showShare) {
                if let shareURL {
                    ShareSheet(items: [shareURL])
                }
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
    }

    // MARK: 预览

    private var previewCard: some View {
        ZStack(alignment: .bottomTrailing) {
            if let uiImage {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 280)
                    .frame(maxWidth: .infinity)
                    .clipped()
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "photo.badge.gearshape")
                        .font(.system(size: 52, weight: .light))
                        .foregroundStyle(.secondary)
                    Text("选择一张照片，修改它的机型、时间和地点")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(height: 280)
                .frame(maxWidth: .infinity)
                .background(.ultraThinMaterial)
            }

            PhotosPicker(selection: $pickerItem, matching: .images) {
                Label(uiImage == nil ? "选择照片" : "换一张", systemImage: "photo.on.rectangle")
                    .font(.headline)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.glassProminent)
            .padding(16)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 18, y: 8)
    }

    private var hintCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("说明", systemImage: "info.circle")
                .font(.headline)
            Text("原照片不会被改动。修改后会生成一张带新元信息的新照片，保存到相册或分享为文件。JPEG、HEIC 效果最好；PNG 对机型和地点信息的支持有限。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    // MARK: 机型

    private var deviceSection: some View {
        sectionCard(title: "拍摄设备", icon: "camera") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(devicePresets) { preset in
                        Button(preset.name) {
                            selectedPreset = preset
                            meta.make = preset.make
                            meta.model = preset.model
                            meta.lensModel = preset.lensModel
                        }
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .glassEffect(
                            selectedPreset == preset
                                ? .regular.tint(.blue).interactive()
                                : .regular.interactive(),
                            in: .capsule
                        )
                    }
                }
                .padding(.vertical, 2)
            }
            fieldRow("厂商", text: $meta.make, placeholder: "如 Apple")
            fieldRow("机型", text: $meta.model, placeholder: "如 iPhone 13 Pro")
            fieldRow("镜头", text: $meta.lensModel, placeholder: "可留空")
            fieldRow("软件", text: $meta.software, placeholder: "如 27.2.1，可留空")
        }
    }

    // MARK: 时间

    private var timeSection: some View {
        sectionCard(title: "拍摄时间", icon: "clock") {
            Toggle("写入拍摄时间", isOn: $meta.hasDate)
            DatePicker("时间", selection: $meta.date, displayedComponents: [.date, .hourAndMinute])
                .disabled(!meta.hasDate)
                .opacity(meta.hasDate ? 1 : 0.45)
            HStack(spacing: 10) {
                Button("现在") {
                    meta.date = Date()
                    meta.hasDate = true
                }
                Button("昨天此时") {
                    meta.date = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
                    meta.hasDate = true
                }
            }
            .buttonStyle(.glass)
            .font(.subheadline)
        }
    }

    // MARK: 地点

    private var locationSection: some View {
        sectionCard(title: "拍摄地点", icon: "mappin.and.ellipse") {
            Toggle("写入 GPS 地点", isOn: $meta.hasGPS)
            if meta.hasGPS {
                fieldRow("纬度", text: $meta.latitude, placeholder: "如 31.050000", keyboard: .numbersAndPunctuation)
                fieldRow("经度", text: $meta.longitude, placeholder: "如 118.570000", keyboard: .numbersAndPunctuation)
                fieldRow("海拔（米）", text: $meta.altitude, placeholder: "可留空", keyboard: .numbersAndPunctuation)
                HStack(spacing: 10) {
                    Button {
                        locationManager.requestCurrentLocation()
                    } label: {
                        Label("当前位置", systemImage: "location.fill")
                    }
                    Button {
                        showMap = true
                    } label: {
                        Label("地图选点", systemImage: "map")
                    }
                }
                .buttonStyle(.glass)
                .font(.subheadline)
                Text("南纬、西经填负数。关闭上面的开关，导出时将移除照片里的 GPS 信息。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: 其他

    private var extraSection: some View {
        sectionCard(title: "其他信息", icon: "text.alignleft") {
            fieldRow("图片说明", text: $meta.imageDescription, placeholder: "可留空")
            fieldRow("作者", text: $meta.artist, placeholder: "可留空")
        }
    }

    private var dangerSection: some View {
        HStack(spacing: 10) {
            Button {
                if let imageData {
                    meta = MetadataService.read(from: imageData)
                    selectedPreset = nil
                }
            } label: {
                Label("恢复原信息", systemImage: "arrow.uturn.backward")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glass)

            Button(role: .destructive) {
                meta = PhotoMetadata()
                selectedPreset = nil
            } label: {
                Label("清空全部信息", systemImage: "trash")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glass)
        }
        .font(.subheadline.weight(.medium))
    }

    // MARK: 底部液态玻璃操作栏

    private var bottomBar: some View {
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

                Button {
                    Task { await saveToPhotos() }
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
                .disabled(isSaving)
            }
            .padding(.bottom, 10)
        }
    }

    // MARK: 通用组件

    private func sectionCard<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(title, systemImage: icon)
                .font(.headline)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func fieldRow(
        _ label: String,
        text: Binding<String>,
        placeholder: String,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        HStack(spacing: 12) {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(width: 86, alignment: .leading)
            TextField(placeholder, text: text)
                .font(.subheadline)
                .multilineTextAlignment(.trailing)
                .keyboardType(keyboard)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
        }
    }

    // MARK: 逻辑

    private func load(item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                alertMessage = "读取照片失败，请换一张试试。"
                return
            }
            imageData = data
            uiImage = UIImage(data: data)
            meta = MetadataService.read(from: data)
            selectedPreset = nil
        } catch {
            alertMessage = "读取照片失败：\(error.localizedDescription)"
        }
    }

    private func makeOutputData() throws -> Data {
        guard let imageData else { throw MetadataError.unreadableImage }
        return try MetadataService.write(meta, into: imageData)
    }

    private func exportToShare() {
        do {
            let data = try makeOutputData()
            let ext = imageData.map { MetadataService.fileExtension(for: $0) } ?? "jpg"
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("PhotoMeta-\(Int(Date().timeIntervalSince1970)).\(ext)")
            try data.write(to: url, options: .atomic)
            shareURL = url
            showShare = true
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func saveToPhotos() async {
        isSaving = true
        defer { isSaving = false }
        do {
            let data = try makeOutputData()
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                alertMessage = "没有相册写入权限，请在系统设置里允许本应用添加照片。"
                return
            }
            let currentMeta = meta
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                request.addResource(with: .photo, data: data, options: nil)
                if currentMeta.hasDate {
                    request.creationDate = currentMeta.date
                }
                if currentMeta.hasGPS,
                   let lat = Double(currentMeta.latitude),
                   let lon = Double(currentMeta.longitude) {
                    request.location = CLLocation(latitude: lat, longitude: lon)
                }
            }
            alertMessage = "已保存到相册，新照片的机型、时间和地点已按你的修改写入。"
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}
