import SwiftUI
import PhotosUI
import Photos
import CoreLocation
import MapKit
import UIKit

// MARK: - 根界面：液态玻璃底栏（图库 / 精选集 / 工具箱 + 独立搜索圆钮）

struct ContentView: View {
    @StateObject private var editorState = EditorState()
    @StateObject private var presetStore = PresetStore()

    var body: some View {
        TabView(selection: $editorState.selectedTab) {
            Tab(value: 0) {
                EditorView()
            } label: {
                Label { Text("图库") } icon: { FluentIcon(name: "photo.on.rectangle.angled", size: 24) }
            }
            Tab(value: 1) {
                CollectionsView()
            } label: {
                Label { Text("精选集") } icon: { FluentIcon(name: "rectangle.stack.fill", size: 24) }
            }
            Tab(value: 2) {
                ToolsView()
            } label: {
                Label { Text("工具箱") } icon: { FluentIcon(name: "wrench.and.screwdriver.fill", size: 24) }
            }
            Tab(value: 3, role: .search) {
                SearchView()
            } label: {
                Label { Text("搜索") } icon: { FluentIcon(name: "magnifyingglass") }
            }
        }
        .tabViewSearchActivation(.searchTabSelection)
        .tabBarMinimizeBehavior(.onScrollDown)
        .tint(winUIAccent)
        .environmentObject(editorState)
        .environmentObject(presetStore)
    }
}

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
                Text(selected.map { String(format: "%.6f, %.6f", $0.latitude, $0.longitude) } ?? "点按地图选择拍摄地点")
                    .font(.footnote.monospacedDigit())
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.bottom, 24)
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

// MARK: - 图库：元信息编辑（支持批量）

struct EditorView: View {
    @EnvironmentObject private var state: EditorState
    @EnvironmentObject private var presetStore: PresetStore

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var imageDatas: [Data] = []
    @State private var selectedPreset: DevicePreset?
    @State private var showMap = false
    @State private var showShare = false
    @State private var shareURLs: [URL] = []
    @State private var isSaving = false
    @State private var alertMessage: String?
    @State private var exifFilter = ""
    @StateObject private var locationManager = LocationManager()

    private var meta: Binding<PhotoMetadata> { $state.meta }
    private var firstImage: UIImage? {
        imageDatas.first.flatMap { UIImage(data: $0) }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                GlassBackground()
                ScrollView {
                    VStack(spacing: 14) {
                        WinUITitleBar()
                        previewCard
                        if !imageDatas.isEmpty {
                            deviceSection
                            timeSection
                            locationSection
                            extraSection
                            exifSection
                            dangerSection
                        } else {
                            hintCard
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 110)
                }
            }
            .navigationTitle("图库")
            .safeAreaInset(edge: .bottom) {
                if !imageDatas.isEmpty { bottomBar }
            }
            .onChange(of: pickerItems) { _, newItems in
                guard !newItems.isEmpty else { return }
                Task { await load(items: newItems) }
            }
            .onReceive(locationManager.$coordinate) { coordinate in
                guard let coordinate else { return }
                state.meta.hasGPS = true
                state.meta.latitude = String(format: "%.6f", coordinate.latitude)
                state.meta.longitude = String(format: "%.6f", coordinate.longitude)
                if let altitude = locationManager.altitude {
                    state.meta.altitude = String(format: "%.1f", altitude)
                }
            }
            .onReceive(locationManager.$errorMessage) { message in
                if let message { alertMessage = message }
            }
            .sheet(isPresented: $showMap) {
                LocationPickerView(latitude: meta.latitude, longitude: meta.longitude)
            }
            .sheet(isPresented: $showShare) {
                if !shareURLs.isEmpty { ShareSheet(items: shareURLs) }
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
            if let firstImage {
                Image(uiImage: firstImage)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 280)
                    .frame(maxWidth: .infinity)
                    .clipped()
                if imageDatas.count > 1 {
                    Text("已选 \(imageDatas.count) 张，将批量应用")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .glassEffect(.regular, in: .capsule)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(14)
                }
            } else {
                VStack(spacing: 14) {
                    FluentIcon(name: "photo.badge.gearshape")
                        .font(.system(size: 52, weight: .light))
                        .foregroundStyle(.secondary)
                    Text("选择照片，修改机型、时间和地点\n可以一次选多张批量处理")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(height: 280)
                .frame(maxWidth: .infinity)
                .background(.ultraThinMaterial)
            }

            PhotosPicker(selection: $pickerItems, maxSelectionCount: 50, matching: .images) {
                Label { Text(firstImage == nil ? "选择照片" : "换一批") } icon: { FluentIcon(name: "photo.on.rectangle") }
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
        SectionCard(title: "说明", icon: "info.circle") {
            Text("原照片不会被改动。修改后生成带新元信息的新照片，保存到相册或分享为文件。JPEG、HEIC 效果最好；PNG 对机型和地点信息支持有限。更多玩法在底部「工具箱」和「精选集」里。")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: 机型

    private var deviceSection: some View {
        SectionCard(title: "拍摄设备", icon: "camera") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(devicePresets) { preset in
                        Button(preset.name) {
                            selectedPreset = preset
                            state.meta.make = preset.make
                            state.meta.model = preset.model
                            state.meta.lensModel = preset.lensModel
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
            fieldRow("厂商", text: meta.make, placeholder: "如 Apple")
            fieldRow("机型", text: meta.model, placeholder: "如 iPhone 13 Pro")
            fieldRow("镜头", text: meta.lensModel, placeholder: "可留空")
            fieldRow("软件", text: meta.software, placeholder: "如 27.2.1，可留空")
        }
    }

    // MARK: 时间

    private var timeSection: some View {
        SectionCard(title: "拍摄时间", icon: "clock") {
            Toggle("写入拍摄时间", isOn: meta.hasDate)
            DatePicker("时间", selection: meta.date, displayedComponents: [.date, .hourAndMinute])
                .disabled(!state.meta.hasDate)
                .opacity(state.meta.hasDate ? 1 : 0.45)
            HStack(spacing: 10) {
                Button("现在") {
                    state.meta.date = Date()
                    state.meta.hasDate = true
                }
                Button("昨天此时") {
                    state.meta.date = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
                    state.meta.hasDate = true
                }
                Button("一年前") {
                    state.meta.date = Calendar.current.date(byAdding: .year, value: -1, to: Date()) ?? Date()
                    state.meta.hasDate = true
                }
            }
            .buttonStyle(.glass)
            .font(.subheadline)
        }
    }

    // MARK: 地点

    private var locationSection: some View {
        SectionCard(title: "拍摄地点", icon: "mappin.and.ellipse") {
            Toggle("写入 GPS 地点", isOn: meta.hasGPS)
            if state.meta.hasGPS {
                fieldRow("纬度", text: meta.latitude, placeholder: "如 31.050000", keyboard: .numbersAndPunctuation)
                fieldRow("经度", text: meta.longitude, placeholder: "如 118.570000", keyboard: .numbersAndPunctuation)
                fieldRow("海拔（米）", text: meta.altitude, placeholder: "可留空", keyboard: .numbersAndPunctuation)
                HStack(spacing: 10) {
                    Button {
                        locationManager.requestCurrentLocation()
                    } label: {
                        Label { Text("当前位置") } icon: { FluentIcon(name: "location.fill") }
                    }
                    Button {
                        showMap = true
                    } label: {
                        Label { Text("地图选点") } icon: { FluentIcon(name: "map") }
                    }
                }
                .buttonStyle(.glass)
                .font(.subheadline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(placePresets) { place in
                            Button(place.name) {
                                state.meta.hasGPS = true
                                state.meta.latitude = String(format: "%.6f", place.latitude)
                                state.meta.longitude = String(format: "%.6f", place.longitude)
                            }
                            .font(.footnote.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .glassEffect(.regular.interactive(), in: .capsule)
                        }
                    }
                    .padding(.vertical, 2)
                }
                Text("南纬、西经填负数。关闭上面的开关，导出时将移除照片里的 GPS 信息。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: 其他与 EXIF

    private var extraSection: some View {
        SectionCard(title: "其他信息", icon: "text.alignleft") {
            fieldRow("图片说明", text: meta.imageDescription, placeholder: "可留空")
            fieldRow("作者", text: meta.artist, placeholder: "可留空")
        }
    }

    private var exifSection: some View {
        SectionCard(title: "全部元信息（第一张）", icon: "list.bullet.rectangle") {
            TextField("搜索字段，如 GPS、Model", text: $exifFilter)
                .font(.subheadline)
                .padding(10)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            let rows = exifRows
            if rows.isEmpty {
                Text("这张照片没有可读的元信息。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(rows, id: \.key) { row in
                    HStack(alignment: .top, spacing: 10) {
                        Text(row.key)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .frame(width: 150, alignment: .leading)
                        Text(row.value)
                            .font(.caption.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                }
            }
        }
    }

    private var exifRows: [(key: String, value: String)] {
        guard let first = imageDatas.first else { return [] }
        let all = MetadataService.allProperties(from: first)
        guard !exifFilter.isEmpty else { return all }
        return all.filter {
            $0.key.localizedCaseInsensitiveContains(exifFilter)
                || $0.value.localizedCaseInsensitiveContains(exifFilter)
        }
    }

    private var dangerSection: some View {
        HStack(spacing: 10) {
            Button {
                if let first = imageDatas.first {
                    state.meta = MetadataService.read(from: first)
                    selectedPreset = nil
                }
            } label: {
                Label { Text("恢复原信息") } icon: { FluentIcon(name: "arrow.uturn.backward") }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.glass)

            Button(role: .destructive) {
                state.meta = PhotoMetadata()
                selectedPreset = nil
            } label: {
                Label { Text("清空全部信息") } icon: { FluentIcon(name: "trash") }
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
                    Label { Text("分享文件") } icon: { FluentIcon(name: "square.and.arrow.up") }
                        .font(.headline)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                }
                .glassEffect(.regular.interactive(), in: .capsule)

                Button {
                    Task { await saveAll() }
                } label: {
                    if isSaving {
                        ProgressView()
                            .padding(.horizontal, 26)
                            .padding(.vertical, 14)
                    } else {
                        Label { Text(imageDatas.count > 1 ? "保存 \(imageDatas.count) 张" : "保存到相册") } icon: { FluentIcon(name: "square.and.arrow.down") }
                            .font(.headline)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                    }
                }
                .glassEffect(.regular.tint(.blue).interactive(), in: .capsule)
                .disabled(isSaving)
            }
            .padding(.bottom, 6)
        }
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

    private func load(items: [PhotosPickerItem]) async {
        var datas: [Data] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self) {
                datas.append(data)
            }
        }
        guard !datas.isEmpty else {
            alertMessage = "读取照片失败，请换一批试试。"
            return
        }
        imageDatas = datas
        state.meta = MetadataService.read(from: datas[0])
        selectedPreset = nil
    }

    private func makeOutputs() throws -> [Data] {
        try imageDatas.map { try MetadataService.write(state.meta, into: $0) }
    }

    private func exportToShare() {
        do {
            let outputs = try makeOutputs()
            var urls: [URL] = []
            for (index, data) in outputs.enumerated() {
                let ext = MetadataService.fileExtension(for: imageDatas[index])
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("PhotoMeta-\(Int(Date().timeIntervalSince1970))-\(index).\(ext)")
                try data.write(to: url, options: .atomic)
                urls.append(url)
            }
            shareURLs = urls
            showShare = true
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    private func saveAll() async {
        isSaving = true
        defer { isSaving = false }
        do {
            let outputs = try makeOutputs()
            for data in outputs {
                try await PhotoSaver.save(data, meta: state.meta)
            }
            presetStore.addHistory("保存 \(outputs.count) 张 · \(state.meta.model.isEmpty ? "未设机型" : state.meta.model)\(state.meta.hasGPS ? " · 带地点" : "")")
            alertMessage = outputs.count > 1
                ? "已保存 \(outputs.count) 张到相册，机型、时间和地点已按你的修改写入。"
                : "已保存到相册，新照片的机型、时间和地点已按你的修改写入。"
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}
