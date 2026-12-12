# Swallow for Windows

状态：**Windows x64 功能版**。截图、标注、OCR、长截图、贴图、录屏和单独录音均已接入；当前构建在 macOS 交叉编译，Windows 实机仍待逐项回归。

## 目标平台

- Windows 10 1903+ x64
- Windows 11 x64
- 仅 64 位；不提供 x86 版本

## 功能

- 系统托盘常驻，内嵌燕子图标
- 全局快捷键默认 `Ctrl+Alt+A`，可在「设置...」中切换 `Ctrl+Shift+A` / `Alt+Shift+A`
- 多显示器冻结截图；在任意显示器拖动框选
- 选区移动、边缘/角缩放
- 标注：矩形、椭圆、箭头、画笔、马赛克、文字
- 工具快捷键 `R` / `O` / `A` / `P` / `M` / `T`
- 撤销 `Ctrl+Z`
- `Ctrl+C` / 双击选区 / 工具栏「复制」：PNG 复制到剪贴板
- `Ctrl+S` / 工具栏「保存」：保存到 `图片\Swallow\Swallow_yyyy-MM-dd_HH-mm-ss.png`
- `Esc` 取消；`Enter` 复制
- OCR：Tesseract `chi_sim+eng`，识别结果写入剪贴板，覆盖层保持打开
- 贴图：把当前标注结果置顶显示，可拖动、右键复制/保存/关闭
- 长截图：向下滚动页面，自动检测重叠并拼接；完成后预览、复制或保存
- 录屏：框选区域录制 MP4，可选系统声音和麦克风，支持暂停/继续/停止
- 单独录音：麦克风录音，实时分贝曲线，保存 M4A（编码失败时回退 WAV；设备异常时会尽量保留已录 WAV）
- 高 DPI：按屏幕缩放系数采集物理像素，按原始分辨率输出
- 开机启动：写入当前用户 `Run` 注册表项，无需管理员权限
- 自包含发布，不依赖本机 .NET 运行时

## 运行要求

- Windows 10 1903+ / Windows 11 x64
- 录屏需要 **Microsoft Visual C++ 2015-2022 Redistributable (x64)**，以及系统 Media Foundation
- Windows N/KN 版本需安装对应 Media Feature Pack
- 系统声音依赖默认音频输出设备的 loopback；麦克风受 Windows 隐私设置控制
- OCR 使用随包的 `tessdata/chi_sim.traineddata`、`tessdata/eng.traineddata`

## 构建

在 macOS/Linux 上交叉构建（需要 .NET SDK 8+）：

```bash
cd windows
./publish.sh
```

在 Windows 上：

```powershell
cd windows\Swallow.Windows
dotnet publish -c Release -r win-x64 --self-contained true `
  -p:PublishSingleFile=false -p:DebugType=None -p:DebugSymbols=false `
  -o ..\dist\win-x64
```

产物：

```text
windows/dist/win-x64/
  Swallow.exe
  ScreenRecorderLib.dll
  NAudio*.dll
  x64/tesseract50.dll
  x64/leptonica-1.82.0.dll
  tessdata/chi_sim.traineddata
  tessdata/eng.traineddata
  ...
windows/dist/Swallow-win-x64.zip
```

**不要只移动 `Swallow.exe`**。`tessdata`、`x64` 和 `ScreenRecorderLib.dll` 必须和 EXE 保持相对目录。

## 使用

1. 解压 ZIP，运行 `Swallow.exe`，托盘出现燕子图标。
2. 按 `Ctrl+Alt+A` 或托盘菜单「截图」。
3. 拖动框选；拖动选区内部可移动，拖动边缘/角可缩放。
4. 选择标注、OCR、贴图、长截图或录屏。
5. 录屏前选择系统声音/麦克风；录制中可暂停、继续、停止，文件保存到 `视频\Swallow\`。
6. 托盘菜单「仅录音」录制麦克风，浮条显示实时分贝曲线，文件保存到 `视频\Swallow\`。

## 已知限制

- 框选限制在当前显示器内；开始框选后其他显示器覆盖层关闭。
- 长截图只支持向下滚动；固定页眉/页脚、动画或滚动过快时可能重复/错位。
- 长截图 HUD 依赖 `WDA_EXCLUDEFROMCAPTURE` 从捕获中排除；Windows 10 2004 之前会尽量把浮条放在选区外，极端全屏选区可能仍被录入。
- 录屏使用 ScreenRecorderLib（x64 / Media Foundation）。没有它所需的 VC++ 运行库时，录屏会失败，截图/OCR 不受影响。
- 单独录音默认使用系统默认麦克风；没有设备选择界面。AAC 编码失败时保留 WAV。
- 当前没有安装器或代码签名；首次运行可能出现 SmartScreen 提示。
- 本版本在 macOS 上交叉构建； Windows 实机仍需重点验证多显示器、混合 DPI、剪贴板、系统声音/麦克风、Tesseract 原生库和 ScreenRecorderLib 运行库。

## 代码架构

Windows 端分层、依赖规则和录制/退出互斥流程见 [`ARCHITECTURE.md`](ARCHITECTURE.md)。

## 技术栈

- UI/覆盖层：Avalonia 12
- 屏幕采集：Win32 GDI
- 标注渲染：SkiaSharp
- OCR：Tesseract + tessdata_fast
- 录屏：ScreenRecorderLib / Media Foundation
- 音频：NAudio WASAPI/WinMM
- 全局快捷键：`RegisterHotKey` + message-only window
- 托盘：Avalonia `TrayIcon`
