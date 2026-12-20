import Foundation
import ImageIO
import UniformTypeIdentifiers
import UIKit

/// 照片元信息的可编辑字段。
struct PhotoMetadata: Equatable, Codable {
    var make: String = ""            // 厂商，如 Apple
    var model: String = ""           // 机型，如 iPhone 13 Pro
    var lensModel: String = ""       // 镜头型号
    var software: String = ""        // 软件版本
    var imageDescription: String = "" // 图片说明
    var artist: String = ""          // 作者
    var date: Date = Date()          // 拍摄时间
    var hasDate: Bool = false
    var latitude: String = ""        // 纬度，十进制度，南纬为负
    var longitude: String = ""       // 经度，十进制度，西经为负
    var altitude: String = ""        // 海拔（米）
    var hasGPS: Bool = false
}

enum MetadataError: LocalizedError {
    case unreadableImage
    case writeFailed
    case invalidCoordinate

    var errorDescription: String? {
        switch self {
        case .unreadableImage: return "无法读取这张图片的元信息。"
        case .writeFailed: return "写入元信息失败，图片格式可能不受支持。"
        case .invalidCoordinate: return "经纬度格式不正确，纬度应在 -90 到 90 之间，经度应在 -180 到 180 之间。"
        }
    }
}

enum MetadataService {

    // MARK: - 读取

    static func read(from data: Data) -> PhotoMetadata {
        var meta = PhotoMetadata()
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else {
            return meta
        }

        if let tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            meta.make = tiff[kCGImagePropertyTIFFMake as String] as? String ?? ""
            meta.model = tiff[kCGImagePropertyTIFFModel as String] as? String ?? ""
            meta.software = tiff[kCGImagePropertyTIFFSoftware as String] as? String ?? ""
            meta.imageDescription = tiff[kCGImagePropertyTIFFImageDescription as String] as? String ?? ""
            meta.artist = tiff[kCGImagePropertyTIFFArtist as String] as? String ?? ""
            if let dateString = tiff[kCGImagePropertyTIFFDateTime as String] as? String,
               let date = exifDateFormatter.date(from: dateString) {
                meta.date = date
                meta.hasDate = true
            }
        }

        if let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] {
            meta.lensModel = exif[kCGImagePropertyExifLensModel as String] as? String ?? ""
            if let dateString = exif[kCGImagePropertyExifDateTimeOriginal as String] as? String,
               let date = exifDateFormatter.date(from: dateString) {
                meta.date = date
                meta.hasDate = true
            }
        }

        if let gps = props[kCGImagePropertyGPSDictionary as String] as? [String: Any],
           let lat = gps[kCGImagePropertyGPSLatitude as String] as? Double,
           let lon = gps[kCGImagePropertyGPSLongitude as String] as? Double {
            let latRef = gps[kCGImagePropertyGPSLatitudeRef as String] as? String ?? "N"
            let lonRef = gps[kCGImagePropertyGPSLongitudeRef as String] as? String ?? "E"
            meta.latitude = formatCoordinate(latRef == "S" ? -lat : lat)
            meta.longitude = formatCoordinate(lonRef == "W" ? -lon : lon)
            if let alt = gps[kCGImagePropertyGPSAltitude as String] as? Double {
                let altRef = gps[kCGImagePropertyGPSAltitudeRef as String] as? Int ?? 0
                meta.altitude = formatCoordinate(altRef == 1 ? -alt : alt)
            }
            meta.hasGPS = true
        }

        return meta
    }

    // MARK: - 写入（生成新图片数据，不改动原图）

    static func write(_ meta: PhotoMetadata, into data: Data) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let type = CGImageSourceGetType(source) else {
            throw MetadataError.unreadableImage
        }

        var props = (CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]) ?? [:]

        // TIFF 字典：厂商 / 机型 / 软件 / 说明 / 作者 / 时间
        var tiff = (props[kCGImagePropertyTIFFDictionary as String] as? [String: Any]) ?? [:]
        setOrRemove(&tiff, key: kCGImagePropertyTIFFMake as String, value: meta.make)
        setOrRemove(&tiff, key: kCGImagePropertyTIFFModel as String, value: meta.model)
        setOrRemove(&tiff, key: kCGImagePropertyTIFFSoftware as String, value: meta.software)
        setOrRemove(&tiff, key: kCGImagePropertyTIFFImageDescription as String, value: meta.imageDescription)
        setOrRemove(&tiff, key: kCGImagePropertyTIFFArtist as String, value: meta.artist)
        if meta.hasDate {
            tiff[kCGImagePropertyTIFFDateTime as String] = exifDateFormatter.string(from: meta.date)
        }
        props[kCGImagePropertyTIFFDictionary as String] = tiff

        // EXIF 字典：拍摄时间 / 镜头
        var exif = (props[kCGImagePropertyExifDictionary as String] as? [String: Any]) ?? [:]
        setOrRemove(&exif, key: kCGImagePropertyExifLensModel as String, value: meta.lensModel)
        if meta.hasDate {
            let stamp = exifDateFormatter.string(from: meta.date)
            exif[kCGImagePropertyExifDateTimeOriginal as String] = stamp
            exif[kCGImagePropertyExifDateTimeDigitized as String] = stamp
        }
        props[kCGImagePropertyExifDictionary as String] = exif

        // GPS 字典：地点
        if meta.hasGPS {
            guard let lat = Double(meta.latitude.trimmingCharacters(in: .whitespaces)),
                  let lon = Double(meta.longitude.trimmingCharacters(in: .whitespaces)),
                  (-90...90).contains(lat), (-180...180).contains(lon) else {
                throw MetadataError.invalidCoordinate
            }
            var gps = (props[kCGImagePropertyGPSDictionary as String] as? [String: Any]) ?? [:]
            gps[kCGImagePropertyGPSLatitude as String] = abs(lat)
            gps[kCGImagePropertyGPSLatitudeRef as String] = lat >= 0 ? "N" : "S"
            gps[kCGImagePropertyGPSLongitude as String] = abs(lon)
            gps[kCGImagePropertyGPSLongitudeRef as String] = lon >= 0 ? "E" : "W"
            if let alt = Double(meta.altitude.trimmingCharacters(in: .whitespaces)) {
                gps[kCGImagePropertyGPSAltitude as String] = abs(alt)
                gps[kCGImagePropertyGPSAltitudeRef as String] = alt >= 0 ? 0 : 1
            } else {
                gps.removeValue(forKey: kCGImagePropertyGPSAltitude as String)
                gps.removeValue(forKey: kCGImagePropertyGPSAltitudeRef as String)
            }
            if meta.hasDate {
                let utc = Calendar(identifier: .gregorian)
                var components = utc.dateComponents(in: TimeZone(secondsFromGMT: 0)!, from: meta.date)
                components.calendar = utc
                gps[kCGImagePropertyGPSDateStamp as String] = gpsDateFormatter.string(from: meta.date)
                gps[kCGImagePropertyGPSTimeStamp as String] = [
                    Double(components.hour ?? 0),
                    Double(components.minute ?? 0),
                    Double(components.second ?? 0)
                ]
            }
            props[kCGImagePropertyGPSDictionary as String] = gps
        } else {
            props.removeValue(forKey: kCGImagePropertyGPSDictionary as String)
        }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, type, 1, nil) else {
            throw MetadataError.writeFailed
        }
        // AddImageFromSource 尽量原样拷贝压缩数据，只换元信息，不重新压缩画质。
        CGImageDestinationAddImageFromSource(destination, source, 0, props as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw MetadataError.writeFailed
        }
        return output as Data
    }

    /// 全部元信息平铺成键值对，供 EXIF 查看器展示。
    static func allProperties(from data: Data) -> [(key: String, value: String)] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else {
            return []
        }
        var rows: [(key: String, value: String)] = []
        func walk(_ dict: [String: Any], prefix: String) {
            for key in dict.keys.sorted() {
                let value = dict[key]!
                let fullKey = prefix.isEmpty ? key : "\(prefix).\(key)"
                if let sub = value as? [String: Any] {
                    walk(sub, prefix: fullKey)
                } else if let array = value as? [Any] {
                    rows.append((fullKey, array.map { "\($0)" }.joined(separator: ", ")))
                } else {
                    rows.append((fullKey, "\(value)"))
                }
            }
        }
        walk(props, prefix: "")
        return rows
    }

    /// 转格式 / 压缩 / 缩放。format 为 UTType 标识，如 public.jpeg、public.heic、public.png。
    static func convert(_ data: Data, format: String, quality: Double, maxDimension: Int) throws -> Data {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw MetadataError.unreadableImage
        }
        var cgImage = image
        if maxDimension > 0, max(image.width, image.height) > maxDimension {
            let scale = Double(maxDimension) / Double(max(image.width, image.height))
            let width = max(1, Int(Double(image.width) * scale))
            let height = max(1, Int(Double(image.height) * scale))
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height))
            let resized = renderer.image { _ in
                UIImage(cgImage: image).draw(in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            if let resizedCG = resized.cgImage { cgImage = resizedCG }
        }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, format as CFString, 1, nil) else {
            throw MetadataError.writeFailed
        }
        let options: [String: Any] = [kCGImageDestinationLossyCompressionQuality as String: quality]
        CGImageDestinationAddImage(destination, cgImage, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw MetadataError.writeFailed
        }
        return output as Data
    }

    /// 建议的导出文件名后缀（按原图格式）。
    static func fileExtension(for data: Data) -> String {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let type = CGImageSourceGetType(source),
              let utType = UTType(type as String),
              let ext = utType.preferredFilenameExtension else {
            return "jpg"
        }
        return ext
    }

    // MARK: - 工具

    private static func setOrRemove(_ dict: inout [String: Any], key: String, value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            dict.removeValue(forKey: key)
        } else {
            dict[key] = trimmed
        }
    }

    private static func formatCoordinate(_ value: Double) -> String {
        String(format: "%.6f", value)
    }

    private static let exifDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        return formatter
    }()

    private static let gpsDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy:MM:dd"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()
}
