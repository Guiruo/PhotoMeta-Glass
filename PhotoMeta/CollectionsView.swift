import SwiftUI

// MARK: - 精选集：预设、地点、历史

struct CollectionsView: View {
    @EnvironmentObject private var state: EditorState
    @EnvironmentObject private var presetStore: PresetStore
    @State private var showSavePreset = false
    @State private var presetName = ""
    @State private var alertMessage: String?

    var body: some View {
        NavigationStack {
            ZStack {
                GlassBackground()
                ScrollView {
                    VStack(spacing: 14) {
                        WinUITitleBar()
                        myPresetsSection
                        deviceSection
                        placeSection
                        historySection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 110)
                }
            }
            .navigationTitle("精选集")
            .alert("保存为预设", isPresented: $showSavePreset) {
                TextField("预设名称", text: $presetName)
                Button("保存") { savePreset() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("把图库里当前填的机型、时间、地点存成一套预设，以后一键套用。")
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

    private var myPresetsSection: some View {
        SectionCard(title: "我的预设", icon: "star") {
            if presetStore.presets.isEmpty {
                Text("还没有自定义预设。在图库里填好机型、时间、地点，回来点下面保存。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(presetStore.presets) { preset in
                    HStack(spacing: 12) {
                        Button {
                            apply(preset.meta)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(presetSummary(preset.meta))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button(role: .destructive) {
                            presetStore.presets.removeAll { $0.id == preset.id }
                        } label: {
                            FluentIcon(name: "trash")
                        }
                        .buttonStyle(.glass)
                    }
                }
            }
            Button {
                presetName = state.meta.model.isEmpty ? "我的预设" : state.meta.model
                showSavePreset = true
            } label: {
                Label { Text("把当前编辑存为预设") } icon: { FluentIcon(name: "plus.circle.fill") }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
            .buttonStyle(.glassProminent)
        }
    }

    private var deviceSection: some View {
        SectionCard(title: "机型精选", icon: "camera") {
            ForEach(devicePresets) { preset in
                Button {
                    state.meta.make = preset.make
                    state.meta.model = preset.model
                    state.meta.lensModel = preset.lensModel
                    state.selectedTab = 0
                } label: {
                    HStack(spacing: 14) {
                        FluentIcon(name: "camera.fill")
                            .frame(width: 44, height: 44)
                            .glassEffect(.regular, in: .circle)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(preset.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("\(preset.make) · \(preset.model)")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        FluentIcon(name: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    private var placeSection: some View {
        SectionCard(title: "地点精选", icon: "mappin.and.ellipse") {
            ForEach(placePresets) { place in
                Button {
                    state.meta.hasGPS = true
                    state.meta.latitude = String(format: "%.6f", place.latitude)
                    state.meta.longitude = String(format: "%.6f", place.longitude)
                    state.selectedTab = 0
                } label: {
                    HStack(spacing: 14) {
                        FluentIcon(name: "mappin")
                            .frame(width: 44, height: 44)
                            .glassEffect(.regular, in: .circle)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(place.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(String(format: "%.4f, %.4f", place.latitude, place.longitude))
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        FluentIcon(name: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        }
    }

    private var historySection: some View {
        SectionCard(title: "编辑历史", icon: "clock.arrow.circlepath") {
            if presetStore.history.isEmpty {
                Text("保存过照片后，这里会留下记录。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(presetStore.history.prefix(20)) { entry in
                    HStack(alignment: .top, spacing: 10) {
                        FluentIcon(name: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.summary)
                                .font(.subheadline)
                            Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                }
                Button(role: .destructive) {
                    presetStore.history = []
                } label: {
                    Label { Text("清空历史") } icon: { FluentIcon(name: "trash") }
                }
                .buttonStyle(.glass)
                .font(.subheadline)
            }
        }
    }

    private func presetSummary(_ meta: PhotoMetadata) -> String {
        var parts: [String] = []
        if !meta.model.isEmpty { parts.append(meta.model) }
        if meta.hasGPS { parts.append("带地点") }
        if meta.hasDate { parts.append(meta.date.formatted(date: .abbreviated, time: .omitted)) }
        return parts.isEmpty ? "空预设" : parts.joined(separator: " · ")
    }

    private func savePreset() {
        let name = presetName.trimmingCharacters(in: .whitespaces)
        presetStore.presets.insert(
            CustomPreset(name: name.isEmpty ? "我的预设" : name, meta: state.meta),
            at: 0
        )
        alertMessage = "预设已保存，点它就能一键套用到图库。"
    }

    private func apply(_ meta: PhotoMetadata) {
        state.meta = meta
        state.selectedTab = 0
    }
}

// MARK: - 搜索：机型、地点、功能、预设

struct SearchView: View {
    @EnvironmentObject private var state: EditorState
    @EnvironmentObject private var presetStore: PresetStore
    @State private var query = ""

    private let functions: [(name: String, icon: String, tab: Int)] = [
        ("修改机型", "camera", 0),
        ("修改拍摄时间", "clock", 0),
        ("修改拍摄地点", "mappin.and.ellipse", 0),
        ("批量处理", "photo.stack", 0),
        ("全部元信息查看", "list.bullet.rectangle", 0),
        ("我的预设", "star", 1),
        ("编辑历史", "clock.arrow.circlepath", 1),
        ("调色盘解锁", "paintpalette.fill", 2),
        ("隐私清理", "eye.slash", 2),
        ("转格式 / 压缩", "arrow.triangle.2.circlepath", 2),
        ("旋转 / 翻转", "rotate.right", 2),
        ("加水印", "text.badge.plus", 2),
        ("拼图", "rectangle.grid.3x3", 2),
        ("取色板", "paintpalette", 2),
        ("二维码生成", "qrcode", 2),
        ("二维码识别", "viewfinder", 2),
        ("文件哈希", "number", 2),
        ("坐标换算", "location.circle", 2),
        ("文本工具", "textformat", 2)
    ]

    private func matches(_ text: String) -> Bool {
        query.isEmpty || text.localizedCaseInsensitiveContains(query)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                GlassBackground()
                ScrollView {
                    VStack(spacing: 14) {
                        WinUITitleBar()
                        let matchedFunctions = functions.filter { matches($0.name) }
                        if !matchedFunctions.isEmpty {
                            SectionCard(title: "功能", icon: "square.grid.2x2") {
                                ForEach(matchedFunctions, id: \.name) { function in
                                    Button {
                                        state.selectedTab = function.tab
                                    } label: {
                                        HStack(spacing: 14) {
                                            FluentIcon(name: function.icon)
                                                .frame(width: 44, height: 44)
                                                .glassEffect(.regular, in: .circle)
                                            Text(function.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                            Spacer()
                                            FluentIcon(name: "chevron.right")
                                                .font(.footnote.weight(.semibold))
                                                .foregroundStyle(.tertiary)
                                        }
                                    }
                                }
                            }
                        }

                        let matchedDevices = devicePresets.filter {
                            matches($0.name) || matches($0.make) || matches($0.model)
                        }
                        if !matchedDevices.isEmpty {
                            SectionCard(title: "机型", icon: "camera") {
                                ForEach(matchedDevices) { preset in
                                    Button {
                                        state.meta.make = preset.make
                                        state.meta.model = preset.model
                                        state.meta.lensModel = preset.lensModel
                                        state.selectedTab = 0
                                    } label: {
                                        HStack(spacing: 14) {
                                            FluentIcon(name: "camera.fill")
                                                .frame(width: 44, height: 44)
                                                .glassEffect(.regular, in: .circle)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(preset.name)
                                                    .font(.subheadline.weight(.semibold))
                                                    .foregroundStyle(.primary)
                                                Text("\(preset.make) · \(preset.model)")
                                                    .font(.footnote)
                                                    .foregroundStyle(.secondary)
                                            }
                                            Spacer()
                                        }
                                    }
                                }
                            }
                        }

                        let matchedPlaces = placePresets.filter { matches($0.name) }
                        if !matchedPlaces.isEmpty {
                            SectionCard(title: "地点", icon: "mappin.and.ellipse") {
                                ForEach(matchedPlaces) { place in
                                    Button {
                                        state.meta.hasGPS = true
                                        state.meta.latitude = String(format: "%.6f", place.latitude)
                                        state.meta.longitude = String(format: "%.6f", place.longitude)
                                        state.selectedTab = 0
                                    } label: {
                                        HStack(spacing: 14) {
                                            FluentIcon(name: "mappin")
                                                .frame(width: 44, height: 44)
                                                .glassEffect(.regular, in: .circle)
                                            Text(place.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                            Spacer()
                                        }
                                    }
                                }
                            }
                        }

                        let matchedPresets = presetStore.presets.filter { matches($0.name) }
                        if !matchedPresets.isEmpty {
                            SectionCard(title: "我的预设", icon: "star") {
                                ForEach(matchedPresets) { preset in
                                    Button {
                                        state.meta = preset.meta
                                        state.selectedTab = 0
                                    } label: {
                                        HStack(spacing: 14) {
                                            FluentIcon(name: "star.fill")
                                                .frame(width: 44, height: 44)
                                                .glassEffect(.regular, in: .circle)
                                            Text(preset.name)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                            Spacer()
                                        }
                                    }
                                }
                            }
                        }

                        if matchedFunctions.isEmpty && matchedDevices.isEmpty
                            && matchedPlaces.isEmpty && matchedPresets.isEmpty {
                            Text("没有找到「\(query)」相关的内容")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .padding(.top, 40)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 110)
                }
            }
            .navigationTitle("搜索")
            .searchable(text: $query, prompt: "搜机型、地点、功能")
        }
    }
}
