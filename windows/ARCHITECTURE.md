# Windows 架构

Windows 端按“领域 → 契约 → 基础设施 → 功能 → 组合根”分层。依赖只允许向内：
`Composition` → `Features` → `Contracts/Domain`，`Infrastructure` 实现 `Contracts`；`Domain` 不引用任何 Windows/Avalonia 窗口代码。

```text
Composition/        TrayApplication：唯一组合根，构造服务、菜单、快捷键
Domain/             标注模型、录屏选项、设置模型、录屏结果
Contracts/          Capturing/OCR/存储/剪贴板/快捷键/录屏协调接口
Infrastructure/     Win32、GDI、Skia 渲染、Tesseract、NAudio、ScreenRecorderLib、JSON 设置
Features/Capture/   截图会话、冻结屏覆盖层、标注工具、贴图、长截图
Features/Recording/ 录屏/录音会话、HUD、RecordingCoordinator
Features/Settings/  设置窗口
Features/Common/    共用对话框
```

## 规则

- 窗口只负责显示和输入；文件、剪贴板、OCR、编码、Win32 调用放在 `Infrastructure`。
- `Features` 通过 `CaptureServices` 和 `IRecordingCoordinator` 获取依赖，不直接使用静态服务。
- 录屏状态只由 `RecordingCoordinator` 持有；截图窗口、托盘菜单和退出流程都经过它。
- `ScreenRecorderEngine`/`AudioRecorderEngine` 在后台完成设备与编码，UI 线程只更新 HUD。
- 新增采集、OCR 或编码实现时：在 `Contracts` 加接口，在 `Infrastructure` 实现，最后只在 `TrayApplication` 替换构造。

## 退出与录制互斥

1. 托盘退出先调用 `RecordingCoordinator.BeginExit()`，阻止新的截图、录音和录屏。
2. 关闭仍打开的截图覆盖层/选项框，避免用户在等待保存时再次确认录屏。
3. `StopForExitAsync` 依次等待 MP4、M4A/WAV 完成；超时或失败保持应用打开并提示重试。
4. 单个 `RecordingCoordinator` 同时只允许一个屏幕录制或音频录制，避免第二个文件覆盖/丢失完成信号。

## 构建与自检

```bash
cd windows
./publish.sh
```

```bash
dotnet Swallow.Windows/bin/Release/net8.0/Swallow.dll --self-test /tmp/s.png
dotnet Swallow.Windows/bin/Release/net8.0/Swallow.dll --scrolltest
dotnet Swallow.Windows/bin/Release/net8.0/Swallow.dll --audiotest
```
