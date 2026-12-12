# Swallow

跨平台的轻量截图、标注、OCR 与录屏工具。目录按平台隔离，平台之间不共享 Swift/AppKit 或系统采集实现。

| 平台 | 目录 | 状态 | 目标架构 |
|---|---|---|---|
| macOS | [`macos/`](macos/) | 1.1.0 已发布 | arm64 + x86_64（universal） |
| Windows | [`windows/`](windows/) | 1.1.0 功能版：截图/标注/OCR/长截图/贴图/录屏/录音 | Windows 10 1903+ / 11 x64 |
| HarmonyOS | [`harmonyos/`](harmonyos/) | 1.1.0 实现版源码包：截图/标注/OCR/录屏/录音/实时电平/后台长时任务；需 DevEco 编译签名 | HarmonyOS NEXT PC/2in1 64 位 |

## macOS

```bash
cd macos
./install.sh
```

功能、权限、快捷键和开发命令见 [`macos/README.md`](macos/README.md)。

## Windows

```bash
cd windows
./publish.sh
```

产物为 `windows/dist/win-x64/` 目录和 `windows/dist/Swallow-win-x64.zip`。使用 `Ctrl+Alt+A` 截图，支持选区移动/缩放、标注、OCR、长截图、贴图、录屏和单独录音。录屏需要 x64 VC++ 运行库和 Media Foundation；详见 [`windows/README.md`](windows/README.md)。

当前 Windows 构建在 macOS 上交叉编译，Windows 实机回归仍待完成。

## HarmonyOS

已实现 HarmonyOS NEXT PC/2in1 的截图编辑、OCR、复制/保存、录屏、麦克风录音、实时电平与后台长时任务。需要 DevEco Studio 5.0.1+ / API 13 编译签名；平台能力边界和目录说明见 [`harmonyos/README.md`](harmonyos/README.md)。

## 目录约定

- `macos/`：SwiftPM 工程、macOS App、构建与发布脚本
- `windows/`：Windows x64 工程
- `harmonyos/`：HarmonyOS 工程
- `.github/workflows/`：仓库级 CI；平台发布 workflow 通过 `working-directory` 指向对应平台目录
- 平台源码、图标和安装包不跨目录混放
