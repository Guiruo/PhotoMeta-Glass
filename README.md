# 照片元信息（PhotoMeta）

原生 SwiftUI + 液态玻璃（Liquid Glass）界面，修改照片元信息：

- 拍摄厂商 / 机型 / 镜头 / 软件（带 iPhone 13 Pro 等机型预设）
- 拍摄时间（日期 + 时分）
- GPS 地点（手动经纬度、当前位置、地图选点、海拔），也可移除 GPS
- 图片说明 / 作者
- 一键清空全部元信息，或恢复原信息

原照片不会被改动：修改后生成一张带新元信息的新照片，可保存到相册或分享为文件。写入时尽量原样拷贝压缩数据，只换元信息，不重新压缩画质。JPEG / HEIC 效果最好，PNG 对机型和地点信息支持有限。

## 系统要求

- iOS 26 或更高（液态玻璃 API 要求）

## 怎么得到 IPA

本机（Linux）没有 Xcode，无法直接编译。工程里带了 GitHub Actions 工作流
`.github/workflows/build-ipa.yml`，用 GitHub 的 macOS 机器编译出**未签名 IPA**：

1. 把本工程推到 GitHub 仓库（main 分支），工作流会自动运行；或在 Actions 页手动 Run workflow。
2. 运行完成后，在该次运行的 Artifacts 里下载 `PhotoMeta-unsigned-ipa`，解压得到 `PhotoMeta-unsigned.ipa`。

## 怎么安装

未签名 IPA 不能直接装，需要签名，二选一：

- **LiveContainer 客人 App（推荐）**：把 IPA 导入 LiveContainer，不占免费签名名额。
- **SideStore 签名安装**：占一个免费签名名额，7 天续签一次。

## 工程结构

- `PhotoMeta/ContentView.swift` — 液态玻璃界面、选图、地图选点、保存/分享
- `PhotoMeta/MetadataService.swift` — EXIF/TIFF/GPS 元信息读写（ImageIO）
- `PhotoMeta.xcodeproj` — Xcode 工程，Bundle ID `com.guiruo.photometa`
