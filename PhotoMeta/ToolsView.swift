import SwiftUI
import PhotosUI
import UIKit
import CryptoKit
import Vision
import CoreImage

// MARK: - 工具箱入口

struct ToolsView: View {
    var body: some View {
        NavigationStack {
            ZStack {
                GlassBackground()
                ScrollView {
                    VStack(spacing: 14) {
                        WinUITitleBar()
                        toolGroup(title: "照片处理", icon: "photo.stack", tools: [
                            ("调色盘", "paintpalette.fill", "底色/心情风格加二维调色盘，苹果摄影风格同款玩法", AnyView(StylePaletteView())),
                            ("调色盘解锁", "lock.open.fill", "改成 iPhone 16/17/18 机型并转 HEIC，尝试开启摄影风格调色盘", AnyView(PaletteUnlockView())),
                            ("隐私清理", "eye.slash", "批量移除 GPS 或全部元信息", AnyView(PrivacyCleanView())),
                            ("转格式 / 压缩", "arrow.triangle.2.circlepath", "JPEG、HEIC、PNG 互转与缩放", AnyView(ConvertView())),
                            ("旋转 / 翻转", "rotate.right", "旋转 90°、水平或垂直翻转", AnyView(TransformView())),
                            ("加水印", "text.badge.plus", "给照片加上文字水印", AnyView(WatermarkView())),
                            ("拼图", "rectangle.grid.3x3", "多张照片拼成网格图", AnyView(CollageView())),
                            ("取色板", "paintpalette", "提取照片主色并复制色值", AnyView(PaletteView()))
                        ])
                        toolGroup(title: "识别与生成", icon: "qrcode", tools: [
                            ("二维码生成", "qrcode", "文字或链接生成二维码", AnyView(QRGenerateView())),
                            ("二维码识别", "viewfinder", "识别照片里的二维码和条码", AnyView(QRRecognizeView())),
                            ("文件哈希", "number", "计算照片的 MD5 与 SHA-256", AnyView(HashView()))
                        ])
                        toolGroup(title: "小工具", icon: "wrench.and.screwdriver", tools: [
                            ("坐标换算", "location.circle", "十进制度与度分秒互转", AnyView(CoordinateView())),
                            ("文本工具", "textformat", "字数统计、Base64、URL 编码", AnyView(TextToolsView()))
                        ])
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 110)
                }
            }
            .navigationTitle("工具箱")
        }
    }

    private func toolGroup(title: String, icon: String,
                           tools: [(String, String, String, AnyView)]) -> some View {
        SectionCard(title: title, icon: icon) {
            ForEach(Array(tools.enumerated()), id: \.offset) { _, tool in
                NavigationLink {
                    tool.3
                } label: {
                    HStack(spacing: 14) {
                        FluentIcon(name: tool.1)
                            .font(.title3)
                            .frame(width: 44, height: 44)
                            .glassEffect(.regular, in: .circle)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(tool.0)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(tool.2)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        FluentIcon(name: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }
}

// MARK: - 通用选图

struct SingleImagePicker: View {
    @Binding var data: Data?
    var label: String = "选择照片"
    @State private var item: PhotosPickerItem?

    var body: some View {
        VStack(spacing: 14) {
            if let data, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                Text("\(Int(image.size.width)) × \(Int(image.size.height)) · \(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            PhotosPicker(selection: $item, matching: .images) {
                Label { Text(data == nil ? label : "换一张") } icon: { FluentIcon(name: "photo.on.rectangle") }
                    .font(.headline)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
            }
            .buttonStyle(.glassProminent)
        }
        .frame(maxWidth: .infinity)
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            Task {
                if let loaded = try? await newItem.loadTransferable(type: Data.self) {
                    data = loaded
                }
            }
        }
    }
}

private struct ToolPage<Content: View>: View {
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        ZStack {
            GlassBackground()
            ScrollView {
                VStack(spacing: 18) { content() }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 110)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 隐私清理

struct PrivacyCleanView: View {
    @EnvironmentObject private var presetStore: PresetStore
    @State private var items: [PhotosPickerItem] = []
    @State private var datas: [Data] = []
    @State private var stripAll = true
    @State private var isSaving = false
    @State private var alertMessage: String?

    var body: some View {
        ToolPage(title: "隐私清理") {
            SectionCard(title: "选择照片", icon: "photo.on.rectangle") {
                if !datas.isEmpty {
                    Text("已选 \(datas.count) 张")
                        .font(.subheadline.weight(.semibold))
                }
                PhotosPicker(selection: $items, maxSelectionCount: 50, matching: .images) {
                    Label { Text(datas.isEmpty ? "选择照片（可多选）" : "换一批") } icon: { FluentIcon(name: "photo.on.rectangle") }
                        .font(.headline)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.glassProminent)
                .frame(maxWidth: .infinity)
            }
            SectionCard(title: "清理方式", icon: "eye.slash") {
                Picker("方式", selection: $stripAll) {
                    Text("移除全部元信息").tag(true)
                    Text("只移除 GPS 地点").tag(false)
                }
                .pickerStyle(.segmented)
                Text(stripAll
                     ? "机型、时间、地点、说明等全部去掉，适合发到公开平台前处理。"
                     : "保留机型和时间，只去掉拍摄地点。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    Task { await cleanAndSave() }
                } label: {
                    Label { Text(isSaving ? "处理中…" : "清理并保存到相册") } icon: { FluentIcon(name: "shield.lefthalf.filled") }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                .disabled(datas.isEmpty || isSaving)
            }
        }
        .onChange(of: items) { _, newItems in
            guard !newItems.isEmpty else { return }
            Task {
                var loaded: [Data] = []
                for item in newItems {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        loaded.append(data)
                    }
                }
                datas = loaded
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

    private func cleanAndSave() async {
        isSaving = true
        defer { isSaving = false }
        do {
            for data in datas {
                let meta: PhotoMetadata
                if stripAll {
                    meta = PhotoMetadata()
                } else {
                    var original = MetadataService.read(from: data)
                    original.hasGPS = false
                    meta = original
                }
                let cleaned = try MetadataService.write(meta, into: data)
                try await PhotoSaver.save(cleaned)
            }
            presetStore.addHistory("隐私清理 \(datas.count) 张 · \(stripAll ? "全部元信息" : "只移除 GPS")")
            alertMessage = "已清理 \(datas.count) 张并保存到相册，原图不动。"
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}

// MARK: - 转格式 / 压缩

struct ConvertView: View {
    @State private var data: Data?
    @State private var format = "public.jpeg"
    @State private var quality = 0.85
    @State private var maxDimension = 0
    @State private var output: Data?
    @State private var alertMessage: String?

    private var outputExtension: String {
        switch format {
        case "public.heic": return "heic"
        case "public.png": return "png"
        default: return "jpg"
        }
    }

    var body: some View {
        ToolPage(title: "转格式 / 压缩") {
            SectionCard(title: "原图", icon: "photo") {
                SingleImagePicker(data: $data)
            }
            SectionCard(title: "输出设置", icon: "slider.horizontal.3") {
                Picker("格式", selection: $format) {
                    Text("JPEG").tag("public.jpeg")
                    Text("HEIC").tag("public.heic")
                    Text("PNG").tag("public.png")
                }
                .pickerStyle(.segmented)
                if format != "public.png" {
                    HStack {
                        Text("画质")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Slider(value: $quality, in: 0.1...1.0)
                        Text("\(Int(quality * 100))%")
                            .font(.subheadline.monospacedDigit())
                            .frame(width: 48, alignment: .trailing)
                    }
                }
                Picker("最长边", selection: $maxDimension) {
                    Text("不缩放").tag(0)
                    Text("4032").tag(4032)
                    Text("2048").tag(2048)
                    Text("1280").tag(1280)
                    Text("800").tag(800)
                }
                .pickerStyle(.segmented)
                Button {
                    convert()
                } label: {
                    Label { Text("开始转换") } icon: { FluentIcon(name: "arrow.triangle.2.circlepath") }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                .disabled(data == nil)
                if let output {
                    Text("输出大小：\(ByteCountFormatter.string(fromByteCount: Int64(output.count), countStyle: .file))")
                        .font(.subheadline.monospacedDigit())
                }
            }
            SaveShareButtons(data: output, fileExtension: outputExtension)
                .frame(maxWidth: .infinity)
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

    private func convert() {
        guard let data else { return }
        do {
            output = try MetadataService.convert(data, format: format,
                                                 quality: quality,
                                                 maxDimension: maxDimension)
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}

// MARK: - 旋转 / 翻转

struct TransformView: View {
    @State private var data: Data?
    @State private var output: Data?

    var body: some View {
        ToolPage(title: "旋转 / 翻转") {
            SectionCard(title: "照片", icon: "photo") {
                SingleImagePicker(data: $data)
                    .onChange(of: data) { _, _ in output = nil }
            }
            SectionCard(title: "变换", icon: "rotate.right") {
                HStack(spacing: 10) {
                    Button("左转 90°") { transform(rotation: -90, flipX: false, flipY: false) }
                    Button("右转 90°") { transform(rotation: 90, flipX: false, flipY: false) }
                    Button("水平翻转") { transform(rotation: 0, flipX: true, flipY: false) }
                    Button("垂直翻转") { transform(rotation: 0, flipX: false, flipY: true) }
                }
                .buttonStyle(.glass)
                .font(.subheadline)
                .disabled(data == nil && output == nil)
                if let output, let image = UIImage(data: output) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }
            SaveShareButtons(data: output, fileExtension: "jpg")
                .frame(maxWidth: .infinity)
        }
    }

    private func transform(rotation: Double, flipX: Bool, flipY: Bool) {
        guard let source = output ?? data, let image = UIImage(data: source) else { return }
        let radians = rotation * .pi / 180
        let swap = abs(Int(rotation)) % 180 == 90
        let size = swap ? CGSize(width: image.size.height, height: image.size.width) : image.size
        let renderer = UIGraphicsImageRenderer(size: size)
        let result = renderer.image { context in
            let cg = context.cgContext
            cg.translateBy(x: size.width / 2, y: size.height / 2)
            cg.rotate(by: CGFloat(radians))
            cg.scaleBy(x: flipX ? -1 : 1, y: flipY ? -1 : 1)
            image.draw(in: CGRect(x: -image.size.width / 2, y: -image.size.height / 2,
                                  width: image.size.width, height: image.size.height))
        }
        output = result.jpegData(compressionQuality: 0.95)
    }
}

// MARK: - 水印

struct WatermarkView: View {
    @State private var data: Data?
    @State private var text = "归若"
    @State private var position = 0
    @State private var fontScale = 0.045
    @State private var opacity = 0.85
    @State private var output: Data?

    var body: some View {
        ToolPage(title: "加水印") {
            SectionCard(title: "照片", icon: "photo") {
                SingleImagePicker(data: $data)
            }
            SectionCard(title: "水印设置", icon: "text.badge.plus") {
                TextField("水印文字", text: $text)
                    .font(.subheadline)
                    .padding(10)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Picker("位置", selection: $position) {
                    Text("右下").tag(0)
                    Text("左下").tag(1)
                    Text("右上").tag(2)
                    Text("左上").tag(3)
                    Text("居中").tag(4)
                }
                .pickerStyle(.segmented)
                HStack {
                    Text("字号")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Slider(value: $fontScale, in: 0.02...0.12)
                }
                HStack {
                    Text("不透明度")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Slider(value: $opacity, in: 0.2...1.0)
                    Text("\(Int(opacity * 100))%")
                        .font(.subheadline.monospacedDigit())
                        .frame(width: 48, alignment: .trailing)
                }
                Button {
                    render()
                } label: {
                    Label { Text("生成水印图") } icon: { FluentIcon(name: "wand.and.stars") }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                .disabled(data == nil || text.isEmpty)
                if let output, let image = UIImage(data: output) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 280)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }
            SaveShareButtons(data: output, fileExtension: "jpg")
                .frame(maxWidth: .infinity)
        }
    }

    private func render() {
        guard let data, let image = UIImage(data: data) else { return }
        let renderer = UIGraphicsImageRenderer(size: image.size)
        let result = renderer.image { _ in
            image.draw(at: .zero)
            let fontSize = image.size.width * fontScale
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: fontSize, weight: .semibold),
                .foregroundColor: UIColor.white.withAlphaComponent(opacity),
                .shadow: {
                    let shadow = NSShadow()
                    shadow.shadowColor = UIColor.black.withAlphaComponent(0.45)
                    shadow.shadowBlurRadius = fontSize * 0.12
                    shadow.shadowOffset = CGSize(width: 0, height: fontSize * 0.04)
                    return shadow
                }()
            ]
            let textSize = (text as NSString).size(withAttributes: attributes)
            let margin = image.size.width * 0.035
            let origin: CGPoint
            switch position {
            case 1: origin = CGPoint(x: margin, y: image.size.height - textSize.height - margin)
            case 2: origin = CGPoint(x: image.size.width - textSize.width - margin, y: margin)
            case 3: origin = CGPoint(x: margin, y: margin)
            case 4: origin = CGPoint(x: (image.size.width - textSize.width) / 2,
                                     y: (image.size.height - textSize.height) / 2)
            default: origin = CGPoint(x: image.size.width - textSize.width - margin,
                                      y: image.size.height - textSize.height - margin)
            }
            (text as NSString).draw(at: origin, withAttributes: attributes)
        }
        output = result.jpegData(compressionQuality: 0.95)
    }
}

// MARK: - 拼图

struct CollageView: View {
    @State private var items: [PhotosPickerItem] = []
    @State private var images: [UIImage] = []
    @State private var columns = 3
    @State private var spacing = 12.0
    @State private var output: Data?

    var body: some View {
        ToolPage(title: "拼图") {
            SectionCard(title: "选择照片", icon: "rectangle.grid.3x3") {
                PhotosPicker(selection: $items, maxSelectionCount: 9, matching: .images) {
                    Label { Text(images.isEmpty ? "选择照片（2–9 张）" : "换一批（已选 \(images.count) 张）") } icon: { FluentIcon(name: "photo.on.rectangle") }
                        .font(.headline)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.glassProminent)
                .frame(maxWidth: .infinity)
                Stepper("每行 \(columns) 张", value: $columns, in: 2...4)
                HStack {
                    Text("间距")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Slider(value: $spacing, in: 0...40)
                    Text("\(Int(spacing))")
                        .font(.subheadline.monospacedDigit())
                        .frame(width: 36, alignment: .trailing)
                }
                Button {
                    render()
                } label: {
                    Label { Text("生成拼图") } icon: { FluentIcon(name: "wand.and.stars") }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                .disabled(images.count < 2)
                if let output, let image = UIImage(data: output) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 340)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }
            SaveShareButtons(data: output, fileExtension: "jpg")
                .frame(maxWidth: .infinity)
        }
        .onChange(of: items) { _, newItems in
            guard !newItems.isEmpty else { return }
            Task {
                var loaded: [UIImage] = []
                for item in newItems {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        loaded.append(image)
                    }
                }
                images = loaded
                output = nil
            }
        }
    }

    private func render() {
        guard images.count >= 2 else { return }
        let cell: CGFloat = 600
        let rows = Int(ceil(Double(images.count) / Double(columns)))
        let width = CGFloat(columns) * cell + CGFloat(columns + 1) * spacing
        let height = CGFloat(rows) * cell + CGFloat(rows + 1) * spacing
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height))
        let result = renderer.image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            for (index, image) in images.enumerated() {
                let col = index % columns
                let row = index / columns
                let x = spacing + CGFloat(col) * (cell + spacing)
                let y = spacing + CGFloat(row) * (cell + spacing)
                let scale = max(cell / image.size.width, cell / image.size.height)
                let drawSize = CGSize(width: image.size.width * scale,
                                      height: image.size.height * scale)
                let drawRect = CGRect(x: x + (cell - drawSize.width) / 2,
                                      y: y + (cell - drawSize.height) / 2,
                                      width: drawSize.width, height: drawSize.height)
                context.cgContext.saveGState()
                context.cgContext.clip(to: CGRect(x: x, y: y, width: cell, height: cell))
                image.draw(in: drawRect)
                context.cgContext.restoreGState()
            }
        }
        output = result.jpegData(compressionQuality: 0.92)
    }
}

// MARK: - 取色板

struct PaletteView: View {
    @State private var data: Data?
    @State private var colors: [(hex: String, color: Color, ratio: Double)] = []
    @State private var copied: String?

    var body: some View {
        ToolPage(title: "取色板") {
            SectionCard(title: "照片", icon: "photo") {
                SingleImagePicker(data: $data)
                    .onChange(of: data) { _, newData in
                        if let newData { extract(from: newData) }
                    }
            }
            if !colors.isEmpty {
                SectionCard(title: "主色（点按复制色值）", icon: "paintpalette") {
                    ForEach(colors, id: \.hex) { entry in
                        Button {
                            UIPasteboard.general.string = entry.hex
                            copied = entry.hex
                        } label: {
                            HStack(spacing: 14) {
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(entry.color)
                                    .frame(width: 52, height: 52)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .strokeBorder(.primary.opacity(0.12))
                                    )
                                Text(entry.hex)
                                    .font(.subheadline.monospaced().weight(.semibold))
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text(String(format: "%.1f%%", entry.ratio * 100))
                                    .font(.footnote.monospacedDigit())
                                    .foregroundStyle(.secondary)
                                if copied == entry.hex {
                                    FluentIcon(name: "checkmark.circle.fill")
                                        .foregroundStyle(.green)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func extract(from data: Data) {
        guard let image = UIImage(data: data) else { return }
        let side = 48
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: side, height: side))
        let small = renderer.image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        guard let cgImage = small.cgImage else { return }
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        guard let context = CGContext(
            data: &pixels, width: side, height: side, bitsPerComponent: 8,
            bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))

        var buckets: [Int: (count: Int, r: Int, g: Int, b: Int)] = [:]
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Int(pixels[i]), g = Int(pixels[i + 1]), b = Int(pixels[i + 2])
            let key = ((r >> 5) << 6) | ((g >> 5) << 3) | (b >> 5)
            var bucket = buckets[key] ?? (0, 0, 0, 0)
            bucket.count += 1
            bucket.r += r
            bucket.g += g
            bucket.b += b
            buckets[key] = bucket
        }
        let total = Double(side * side)
        colors = buckets.values
            .sorted { $0.count > $1.count }
            .prefix(8)
            .map { bucket in
                let r = bucket.r / bucket.count
                let g = bucket.g / bucket.count
                let b = bucket.b / bucket.count
                let hex = String(format: "#%02X%02X%02X", r, g, b)
                return (hex, Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255),
                        Double(bucket.count) / total)
            }
        copied = nil
    }
}

// MARK: - 二维码

struct QRGenerateView: View {
    @State private var text = ""
    @State private var output: Data?

    var body: some View {
        ToolPage(title: "二维码生成") {
            SectionCard(title: "内容", icon: "text.cursor") {
                TextField("输入文字或链接", text: $text, axis: .vertical)
                    .font(.subheadline)
                    .padding(10)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button {
                    generate()
                } label: {
                    Label { Text("生成二维码") } icon: { FluentIcon(name: "qrcode") }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                .disabled(text.isEmpty)
                if let output, let image = UIImage(data: output) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 240, height: 240)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }
            SaveShareButtons(data: output, fileExtension: "png")
                .frame(maxWidth: .infinity)
        }
    }

    private func generate() {
        let filter = CIFilter(name: "CIQRCodeGenerator")
        filter?.setValue(Data(text.utf8), forKey: "inputMessage")
        filter?.setValue("M", forKey: "inputCorrectionLevel")
        guard let ciImage = filter?.outputImage else { return }
        let scaled = ciImage.transformed(by: CGAffineTransform(scaleX: 16, y: 16))
        let context = CIContext()
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return }
        output = UIImage(cgImage: cgImage).pngData()
    }
}

struct QRRecognizeView: View {
    @State private var data: Data?
    @State private var results: [String] = []
    @State private var scanned = false
    @State private var copied: String?

    var body: some View {
        ToolPage(title: "二维码识别") {
            SectionCard(title: "照片", icon: "viewfinder") {
                SingleImagePicker(data: $data)
                    .onChange(of: data) { _, newData in
                        if let newData { recognize(newData) }
                    }
            }
            if scanned {
                SectionCard(title: "识别结果", icon: "text.magnifyingglass") {
                    if results.isEmpty {
                        Text("没有识别到二维码或条码。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(results, id: \.self) { result in
                            Button {
                                UIPasteboard.general.string = result
                                copied = result
                            } label: {
                                HStack {
                                    Text(result)
                                        .font(.subheadline)
                                        .foregroundStyle(.primary)
                                        .multilineTextAlignment(.leading)
                                    Spacer()
                                    FluentIcon(name: copied == result ? "checkmark.circle.fill" : "doc.on.doc")
                                        .foregroundStyle(copied == result ? .green : .secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func recognize(_ data: Data) {
        guard let image = UIImage(data: data), let cgImage = image.cgImage else { return }
        let request = VNDetectBarcodesRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        try? handler.perform([request])
        results = (request.results ?? []).compactMap { $0.payloadStringValue }
        scanned = true
        copied = nil
    }
}

// MARK: - 哈希

struct HashView: View {
    @State private var data: Data?
    @State private var copied: String?

    var body: some View {
        ToolPage(title: "文件哈希") {
            SectionCard(title: "照片", icon: "photo") {
                SingleImagePicker(data: $data)
            }
            if let data {
                SectionCard(title: "哈希值（点按复制）", icon: "number") {
                    hashRow(name: "SHA-256",
                            value: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())
                    hashRow(name: "MD5",
                            value: Insecure.MD5.hash(data: data).map { String(format: "%02x", $0) }.joined())
                    Text("大小：\(ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file))")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func hashRow(name: String, value: String) -> some View {
        Button {
            UIPasteboard.general.string = value
            copied = value
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    FluentIcon(name: copied == value ? "checkmark.circle.fill" : "doc.on.doc")
                        .foregroundStyle(copied == value ? .green : .secondary)
                }
                Text(value)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
            }
        }
    }
}

// MARK: - 坐标换算

struct CoordinateView: View {
    @State private var decimal = "31.083300"
    @State private var degrees = "31"
    @State private var minutes = "4"
    @State private var seconds = "59.88"

    private var dmsText: String {
        guard let value = Double(decimal) else { return "—" }
        let sign = value < 0 ? "-" : ""
        let absValue = abs(value)
        let d = Int(absValue)
        let m = Int((absValue - Double(d)) * 60)
        let s = (absValue - Double(d) - Double(m) / 60) * 3600
        return "\(sign)\(d)° \(m)′ \(String(format: "%.2f", s))″"
    }

    private var decimalText: String {
        guard let d = Double(degrees), let m = Double(minutes), let s = Double(seconds) else { return "—" }
        let sign = d < 0 ? -1.0 : 1.0
        return String(format: "%.6f", sign * (abs(d) + m / 60 + s / 3600))
    }

    var body: some View {
        ToolPage(title: "坐标换算") {
            SectionCard(title: "十进制度 → 度分秒", icon: "location.circle") {
                TextField("如 31.083300", text: $decimal)
                    .keyboardType(.numbersAndPunctuation)
                    .font(.subheadline.monospacedDigit())
                    .padding(10)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text(dmsText)
                    .font(.title3.monospacedDigit().weight(.semibold))
            }
            SectionCard(title: "度分秒 → 十进制度", icon: "location") {
                HStack(spacing: 10) {
                    TextField("度", text: $degrees)
                    TextField("分", text: $minutes)
                    TextField("秒", text: $seconds)
                }
                .keyboardType(.numbersAndPunctuation)
                .font(.subheadline.monospacedDigit())
                .padding(10)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text(decimalText)
                    .font(.title3.monospacedDigit().weight(.semibold))
                Button {
                    UIPasteboard.general.string = decimalText
                } label: {
                    Label { Text("复制十进制度") } icon: { FluentIcon(name: "doc.on.doc") }
                }
                .buttonStyle(.glass)
                .font(.subheadline)
            }
        }
    }
}

// MARK: - 文本工具

struct TextToolsView: View {
    @State private var text = ""

    var body: some View {
        ToolPage(title: "文本工具") {
            SectionCard(title: "输入", icon: "textformat") {
                TextField("输入或粘贴文字", text: $text, axis: .vertical)
                    .lineLimit(4...10)
                    .font(.subheadline)
                    .padding(10)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                HStack(spacing: 16) {
                    Text("字符 \(text.count)")
                    Text("汉字 \(text.filter { $0.unicodeScalars.first.map { (0x4E00...0x9FFF).contains(Int($0.value)) } ?? false }.count)")
                    Text("行数 \(text.isEmpty ? 0 : text.components(separatedBy: "\n").count)")
                    Text("字节 \(text.utf8.count)")
                }
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
            }
            SectionCard(title: "编码", icon: "chevron.left.forwardslash.chevron.right") {
                resultRow(name: "Base64", value: Data(text.utf8).base64EncodedString())
                resultRow(name: "URL 编码",
                          value: text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")
                resultRow(name: "大写", value: text.uppercased())
                resultRow(name: "小写", value: text.lowercased())
            }
        }
    }

    private func resultRow(name: String, value: String) -> some View {
        Button {
            UIPasteboard.general.string = value
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    FluentIcon(name: "doc.on.doc")
                        .foregroundStyle(.secondary)
                }
                Text(value.isEmpty ? "—" : value)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
        }
    }
}


// MARK: - 调色盘解锁（摄影风格）

struct PaletteUnlockView: View {
    @EnvironmentObject private var presetStore: PresetStore
    @State private var items: [PhotosPickerItem] = []
    @State private var datas: [Data] = []
    @State private var targetIndex = 0
    @State private var keepDate = true
    @State private var keepGPS = true
    @State private var isSaving = false
    @State private var alertMessage: String?

    private let targets: [(name: String, model: String, lens: String, note: String)] = [
        ("iPhone 16 Pro Max", "iPhone 16 Pro Max",
         "iPhone 16 Pro Max back triple camera 6.765mm f/1.78", "摄影风格 2 代，调色盘最稳妥的选择"),
        ("iPhone 16 Pro", "iPhone 16 Pro",
         "iPhone 16 Pro back triple camera 6.765mm f/1.78", "摄影风格 2 代"),
        ("iPhone 16", "iPhone 16",
         "iPhone 16 back dual camera 5.96mm f/1.6", "摄影风格 2 代"),
        ("iPhone 17 Pro Max", "iPhone 17 Pro Max",
         "iPhone 17 Pro Max back triple camera 6.765mm f/1.78", "摄影风格 2 代"),
        ("iPhone 18 Pro", "iPhone 18 Pro",
         "iPhone 18 Pro back triple camera 6.765mm f/1.78", "摄影风格 3 代，带质感/颗粒（实验）")
    ]

    var body: some View {
        ToolPage(title: "调色盘解锁") {
            SectionCard(title: "原理", icon: "paintpalette.fill") {
                Text("照片 App 是否显示摄影风格「调色盘」，主要看照片是不是 iPhone 16 及更新机型以「高效」格式拍的。这个工具把照片转成 HEIC，并把机型、镜头、软件版本改成目标机型，补齐这两项判定条件；拍摄时写入的风格语义数据没法伪造，所以是尝试解锁，保存后去相册点「编辑」看有没有出现「风格」，以实测为准。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            SectionCard(title: "选择照片", icon: "photo.on.rectangle") {
                if !datas.isEmpty {
                    Text("已选 \(datas.count) 张")
                        .font(.subheadline.weight(.semibold))
                }
                PhotosPicker(selection: $items, maxSelectionCount: 50, matching: .images) {
                    Label { Text(datas.isEmpty ? "选择照片（可多选）" : "换一批") } icon: { FluentIcon(name: "photo.on.rectangle") }
                        .font(.headline)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.glassProminent)
                .frame(maxWidth: .infinity)
            }
            SectionCard(title: "伪装成", icon: "iphone") {
                Picker("目标机型", selection: $targetIndex) {
                    ForEach(Array(targets.enumerated()), id: \.offset) { index, target in
                        Text(target.name).tag(index)
                    }
                }
                .pickerStyle(.menu)
                Text(targets[targetIndex].note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Toggle("保留原拍摄时间", isOn: $keepDate)
                Toggle("保留原 GPS 地点", isOn: $keepGPS)
                Button {
                    Task { await unlockAndSave() }
                } label: {
                    Label { Text(isSaving ? "处理中…" : "解锁并保存到相册") } icon: { FluentIcon(name: "lock.open.fill") }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                .disabled(datas.isEmpty || isSaving)
            }
        }
        .onChange(of: items) { _, newItems in
            guard !newItems.isEmpty else { return }
            Task {
                var loaded: [Data] = []
                for item in newItems {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        loaded.append(data)
                    }
                }
                datas = loaded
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

    private func unlockAndSave() async {
        isSaving = true
        defer { isSaving = false }
        let target = targets[targetIndex]
        do {
            for data in datas {
                var meta = MetadataService.read(from: data)
                meta.make = "Apple"
                meta.model = target.model
                meta.lensModel = target.lens
                meta.software = "27.2.1"
                if !keepDate { meta.hasDate = false }
                if !keepGPS { meta.hasGPS = false }
                // 先转 HEIC（高效格式是判定条件之一），再写入伪装后的元信息
                let heic = try MetadataService.convert(data, format: "public.heic",
                                                       quality: 0.95, maxDimension: 0)
                let output = try MetadataService.write(meta, into: heic)
                try await PhotoSaver.save(output, meta: meta)
            }
            presetStore.addHistory("调色盘解锁 \(datas.count) 张 · 伪装 \(target.name)")
            alertMessage = "已保存 \(datas.count) 张到相册。去照片 App 打开新照片点「编辑」，看有没有出现「风格 / 调色盘」；没有的话换个目标机型再试，或发截图给我看。"
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}

// MARK: - 自建调色盘（摄影风格）

struct StylePreset: Identifiable {
    let id = UUID()
    let name: String
    let group: String
    let tone: Double      // -1...1
    let color: Double     // -1...1
    let intensity: Double // 0...1
    let mono: Bool
}

struct StylePaletteView: View {
    @EnvironmentObject private var presetStore: PresetStore
    @State private var item: PhotosPickerItem?
    @State private var original: UIImage?
    @State private var rendered: UIImage?
    @State private var selectedName = "中性"
    @State private var tone = 0.0
    @State private var color = 0.0
    @State private var intensity = 1.0
    @State private var mono = false
    @State private var isSaving = false
    @State private var alertMessage: String?

    private let presets: [StylePreset] = [
        StylePreset(name: "冷调玫瑰", group: "底色", tone: 0.05, color: -0.35, intensity: 0.8, mono: false),
        StylePreset(name: "中性", group: "底色", tone: 0, color: 0, intensity: 0.6, mono: false),
        StylePreset(name: "玫瑰金", group: "底色", tone: 0.10, color: 0.30, intensity: 0.8, mono: false),
        StylePreset(name: "金色", group: "底色", tone: 0.05, color: 0.55, intensity: 0.85, mono: false),
        StylePreset(name: "琥珀", group: "底色", tone: -0.05, color: 0.80, intensity: 0.9, mono: false),
        StylePreset(name: "鲜艳", group: "心情", tone: 0.10, color: 0.45, intensity: 1.0, mono: false),
        StylePreset(name: "自然", group: "心情", tone: 0, color: 0.10, intensity: 0.7, mono: false),
        StylePreset(name: "明亮", group: "心情", tone: 0.35, color: 0.15, intensity: 0.9, mono: false),
        StylePreset(name: "戏剧", group: "心情", tone: -0.45, color: 0.20, intensity: 1.0, mono: false),
        StylePreset(name: "安静", group: "心情", tone: 0.15, color: -0.45, intensity: 0.85, mono: false),
        StylePreset(name: "舒适", group: "心情", tone: -0.10, color: 0.35, intensity: 0.9, mono: false),
        StylePreset(name: "飘渺", group: "心情", tone: 0.45, color: -0.25, intensity: 0.85, mono: false),
        StylePreset(name: "黑白", group: "心情", tone: -0.10, color: 0, intensity: 1.0, mono: true)
    ]

    var body: some View {
        ToolPage(title: "调色盘") {
            SectionCard(title: "照片", icon: "photo") {
                if let rendered {
                    Image(uiImage: rendered)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    Text("选一张照片，用下面的风格和调色盘调色，效果和苹果摄影风格一样的玩法。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                PhotosPicker(selection: $item, matching: .images) {
                    Label { Text(original == nil ? "选择照片" : "换一张") } icon: { FluentIcon(name: "photo.on.rectangle") }
                        .font(.headline)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.glassProminent)
                .frame(maxWidth: .infinity)
            }

            SectionCard(title: "风格", icon: "paintpalette.fill") {
                ForEach(["底色", "心情"], id: \.self) { group in
                    Text(group)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(presets.filter { $0.group == group }) { preset in
                                Button(preset.name) { apply(preset) }
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(
                                        selectedName == preset.name
                                            ? winUIAccent
                                            : Color.white.opacity(0.55),
                                        in: RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    )
                                    .foregroundStyle(selectedName == preset.name ? .white : .primary)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .strokeBorder(Color.black.opacity(0.08), lineWidth: 1)
                                    )
                            }
                        }
                    }
                }
            }

            SectionCard(title: "调色盘", icon: "square.grid.3x3.fill") {
                palettePad
                HStack {
                    Text("强度")
                        .font(.subheadline)
                    Slider(value: $intensity, in: 0...1)
                        .tint(winUIAccent)
                    Text("\(Int(intensity * 100))")
                        .font(.subheadline.monospacedDigit())
                        .frame(width: 36, alignment: .trailing)
                }
                Text("左右拖调颜色，上下拖调色调。色调 \(Int(tone * 100)) · 颜色 \(Int(color * 100))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button {
                    Task { await save() }
                } label: {
                    Label { Text(isSaving ? "保存中…" : "保存到相册") } icon: { FluentIcon(name: "square.and.arrow.down") }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.glassProminent)
                .disabled(rendered == nil || isSaving)
            }
        }
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let image = UIImage(data: data) {
                    original = image
                    render()
                }
            }
        }
        .onChange(of: tone) { _, _ in render() }
        .onChange(of: color) { _, _ in render() }
        .onChange(of: intensity) { _, _ in render() }
        .alert("提示", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
    }

    private var palettePad: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, 280)
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.blue.opacity(0.35), Color.white.opacity(0.65),
                                     Color.orange.opacity(0.45)],
                            startPoint: .leading, endPoint: .trailing
                        )
                    )
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.55), Color.clear,
                                     Color.black.opacity(0.35)],
                            startPoint: .top, endPoint: .bottom
                        )
                    )
                // WinUI 网格线
                ForEach(1..<4) { i in
                    Rectangle()
                        .fill(Color.white.opacity(0.5))
                        .frame(width: 1)
                        .offset(x: -size / 2 + size * CGFloat(i) / 4)
                    Rectangle()
                        .fill(Color.white.opacity(0.5))
                        .frame(height: 1)
                        .offset(y: -size / 2 + size * CGFloat(i) / 4)
                }
                Circle()
                    .fill(.white)
                    .frame(width: 26, height: 26)
                    .overlay(Circle().strokeBorder(winUIAccent, lineWidth: 3))
                    .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                    .offset(x: CGFloat(color) * size / 2, y: -CGFloat(tone) * size / 2)
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let x = (value.location.x - (geo.size.width - size) / 2) / size * 2 - 1
                        let y = value.location.y / size * 2 - 1
                        color = min(1, max(-1, Double(x)))
                        tone = min(1, max(-1, -Double(y)))
                    }
            )
        }
        .frame(height: 280)
    }

    private func apply(_ preset: StylePreset) {
        selectedName = preset.name
        tone = preset.tone
        color = preset.color
        intensity = preset.intensity
        mono = preset.mono
        render()
    }

    private func render() {
        guard let original, let cgImage = original.cgImage else { return }
        let context = CIContext()
        var image = CIImage(cgImage: cgImage)
        let t = tone * intensity
        let c = color * intensity
        if mono {
            if let filter = CIFilter(name: "CIPhotoEffectMono") {
                filter.setValue(image, forKey: kCIInputImageKey)
                if let output = filter.outputImage { image = output }
            }
        } else {
            // 颜色：色温（冷暖）+ 饱和度/鲜艳度
            if let filter = CIFilter(name: "CITemperatureAndTint") {
                filter.setValue(image, forKey: kCIInputImageKey)
                filter.setValue(CIVector(x: 6500 - CGFloat(c) * 2200, y: CGFloat(c) * 60),
                                forKey: "inputNeutral")
                filter.setValue(CIVector(x: 6500, y: 0), forKey: "inputTargetNeutral")
                if let output = filter.outputImage { image = output }
            }
            if let filter = CIFilter(name: "CIVibrance") {
                filter.setValue(image, forKey: kCIInputImageKey)
                filter.setValue(NSNumber(value: c * 0.9), forKey: "inputAmount")
                if let output = filter.outputImage { image = output }
            }
        }
        // 色调：亮度 + 对比度 + 高光阴影
        if let filter = CIFilter(name: "CIColorControls") {
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(NSNumber(value: t * 0.14), forKey: kCIInputBrightnessKey)
            filter.setValue(NSNumber(value: 1.0 - t * 0.22), forKey: kCIInputContrastKey)
            filter.setValue(NSNumber(value: mono ? 0.0 : 1.0 + c * 0.25),
                            forKey: kCIInputSaturationKey)
            if let output = filter.outputImage { image = output }
        }
        if let filter = CIFilter(name: "CIHighlightShadowAdjust") {
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(NSNumber(value: 1.0 - max(0, t) * 0.5), forKey: "inputHighlightAmount")
            filter.setValue(NSNumber(value: max(0, t) * 0.6), forKey: "inputShadowAmount")
            if let output = filter.outputImage { image = output }
        }
        if let output = context.createCGImage(image, from: image.extent) {
            rendered = UIImage(cgImage: output, scale: original.scale,
                               orientation: original.imageOrientation)
        }
    }

    private func save() async {
        guard let rendered, let data = rendered.jpegData(compressionQuality: 0.95) else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await PhotoSaver.save(data)
            presetStore.addHistory("调色盘 \(selectedName) · 色调 \(Int(tone * 100)) 颜色 \(Int(color * 100))")
            alertMessage = "已保存到相册。"
        } catch {
            alertMessage = error.localizedDescription
        }
    }
}
