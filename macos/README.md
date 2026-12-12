# Swallow（燕子截图与录屏）

一个轻量的 macOS 截图与录屏小工具，操作方式参考微信截图：呼出 → 框选 → 标注 → 复制 / 保存 / 贴图 / 识别文字；网页还可以滚动截取成一张长图。也可以框选屏幕区域录制带声音的视频。

应用图标是一只燕子，分叉的尾羽像一把张开的剪刀，呼应截图与裁剪；菜单栏也使用同一只小燕子。

以下命令都在 `macos/` 目录执行。

## 功能

- 全局快捷键 `⌥⌘A`（可在菜单栏切换为 `⌃⌘A` 或 `⌥⇧A`）
- 全局快捷键 `⌥⌘R` 录制屏幕：框选区域或全屏，支持系统声音和麦克风，输出 MP4
- 通用二进制：Apple Silicon 与 Intel Mac 原生支持
- 多显示器、Retina 屏幕支持
- 框选后可拖动选区移动，拖动边缘缩放
- 标注：矩形、椭圆、箭头、画笔、马赛克、文字
- 撤销 `⌘Z`
- 双击选区、`⌘C` 或绿色对勾复制；`⌘S` 保存；`Esc` 取消
- 贴图置顶、中英文 OCR 识别
- 滚动长截图：框选后点工具栏的「长截图」，向下滚动页面，自动拼接成一张长图
- 菜单栏常驻，无 Dock 图标

## 安装

要求 macOS 14+（Apple Silicon 或 Intel），并已安装 Xcode Command Line Tools（`xcode-select --install`）。截图功能支持 macOS 14，屏幕录制需要 macOS 15 或更高版本。

```bash
./install.sh
```

脚本会把应用安装到 `/Applications`（无写权限时退回 `~/Applications`）并启动。

首次启动按提示授权：

1. 点击“授权并打开设置”
2. 在「系统设置 › 隐私与安全性 › 屏幕与系统音频录制」中打开 Swallow
3. 回到 Swallow 点击“重启 Swallow”
4. 按 `⌥⌘A` 截图，或按 `⌥⌘R` 录制屏幕

只构建不安装：

```bash
./build.sh
open dist/Swallow.app
```

## 使用

| 操作 | 说明 |
| --- | --- |
| `⌥⌘A` | 呼出截图 |
| `⌥⌘R` | 呼出录屏区域选择；录制中再按一次停止 |
| 拖拽 | 框选区域 |
| 拖动选区内部 | 移动选区 |
| 拖动选区边缘 / 角 | 缩放选区 |
| `R` / `O` / `A` / `P` / `M` / `T` | 矩形 / 椭圆 / 箭头 / 画笔 / 马赛克 / 文字 |
| 选中标注工具后 | 在选区内按住拖动绘制；文字工具点击选区后输入 |
| 再次点击当前工具 | 退出该标注模式，可继续移动 / 缩放选区 |
| `⌘Z` | 撤销上一个标注 |
| `⌘C` / 双击选区 / 绿色对勾 | 复制到剪贴板并退出 |
| `⌘S` | 保存并退出 |
| `Esc` | 取消截图 |
| 工具栏滚动图标 | 进入滚动长截图 |
| 录制工具栏「系统声音」/「麦克风」 | 开始录制前切换声音来源 |
| `S` / `M` | 切换系统声音 / 麦克风 |
| `F` | 选择整块屏幕 |
| 录制工具栏「录制」或 `↵` | 开始录制 |
| 录制浮条上的方形按钮 | 停止录制 |

- 截图默认保存到 `~/Pictures/Swallow/`，可通过菜单栏“打开截图文件夹”访问。
- 长截图完成后会打开预览窗口，可直接复制或保存。
- 贴图按钮会把当前结果固定在其他窗口上方；拖动移动，双击或右键关闭，右键可拷贝 / 保存。
- OCR 按钮识别框选区域的中英文并写入剪贴板，覆盖层保持打开。

## 录制屏幕

1. 按 `⌥⌘R`，屏幕冻结后拖动框选录制区域；也可以按 `F` 或点工具栏「全屏」选择整块屏幕。
2. 在下方工具栏切换「系统声音」和「麦克风」，点「录制」或按 `↵` 开始。系统声音和麦克风默认开启；首次使用麦克风时系统会请求权限，选区会先收起，让授权弹窗显示在最前，授权后立即开始录制。如果不想录入自己的声音，开始前把「麦克风」关掉。
3. 开始后顶部出现控制浮条，显示红色状态点、录制时长、暂停、停止按钮。点暂停/继续按钮可暂停录制；暂停期间不计时，继续后自动拼接前后片段。点方形按钮或再按 `⌥⌘R` 停止。
4. 停止后文件保存到 `~/Movies/Swallow/`，浮条会显示「已保存」和「显示」按钮。

## 单独录音

- 在录制选区工具栏点「录音」，或从菜单栏选择「仅录音」。
- 只使用麦克风，不需要屏幕录制权限；文件保存为 `~/Movies/Swallow/Swallow_日期.m4a`。
- 录音浮条实时显示输入电平（分贝曲线），支持暂停、继续和停止。
- 首次录音需要麦克风权限；如果之前拒绝过，请到「系统设置 › 隐私与安全性 › 麦克风」中重新允许。

说明：

- 屏幕录制需要 macOS 15 或更高版本；单独录音和截图支持 macOS 14+。
- 系统声音需要「屏幕与系统音频录制」权限，麦克风需要单独的麦克风权限。
- 如果麦克风未授权，会提示并继续录制系统声音；两者都关闭时视频不会包含声音。
- 暂停录屏时画面和系统声音会分段保存，继续后自动拼接；暂停期间不写入。
- 系统声音和麦克风由 ScreenCaptureKit 混合成一条音轨，常见播放器可直接播放。
- 录制范围只包含框选的屏幕区域，鼠标指针会出现在画面中。
- Swallow 的控制浮条和选区界面不会被录进视频。
- 录制中或正在保存时不能退出应用，避免 MP4 尚未写完；请先停止录制。
- 保存失败时，已经写入的分片会保留到 `~/Movies/Swallow/Swallow-recovered-日期-随机码/`，不会随失败清理。

## 长截图

1. 框选网页（或任意可滚动内容）中需要截取的区域，尽量避开右侧滚动条和固定页脚。
2. 点击标注工具栏里的滚动图标，屏幕会显示一条“长截图”浮条。
3. 在浮条提示下**缓慢向下滚动**页面；浮条会实时显示已拼合的像素高度。
4. 滚动到需要的位置后，点浮条上的绿色对勾；稍等片刻会打开长图预览，可复制或保存。

说明：

- 只支持向下滚动；向上滚动不会追加内容。
- 一次滚动跨度太大会提示“滚动过快”，此时往回滚一点即可继续。
- 页面有固定头部/尾部、视频或持续动画时，拼接可能出现重复或错位；普通文章页效果最好。
- 长图有最大高度限制，超过后会提示“已达长度上限”，可以点勾保存当前结果。

## 权限

- **屏幕与系统音频录制**：必需，用于截图、录制画面和系统声音。
- **麦克风**：仅在录屏工具栏开启麦克风时需要。
- 不需要辅助功能或键盘监听权限，全局快捷键通过 Carbon 注册。
- 应用使用本地 ad-hoc 签名。重新构建并覆盖安装后签名会变化，截图、长截图和录屏都依赖同一项屏幕录制权限；麦克风授权也绑定签名。
- macOS 15 首次直接访问屏幕和音频时，可能弹出“请求直接访问屏幕和音频”的确认，选择允许即可。
- 如果系统设置里已经勾选屏幕录制、应用却仍显示“未授权”，说明授权绑定的是旧构建的签名：在「屏幕与系统音频录制」列表中选中 Swallow，点「−」移除，再重新打开应用授权。只切换开关不会更新已保存的签名。

## 开发

纯 Swift + AppKit + ScreenCaptureKit + AVFoundation + Vision，无第三方依赖，使用 SwiftPM 构建。系统能力都通过协议注入，界面与业务流程可以独立替换或测试。

```bash
swift build                 # 编译（本机架构）
swift run Swallow --selftest   # 渲染标注示例到 /tmp/swallow-selftest-render.png
swift run Swallow --uitest     # 渲染编辑器界面到 /tmp/swallow-selftest-overlay.png
swift run Swallow --ocrtest    # 对合成图片做 OCR
swift run Swallow --scrolltest # 用合成帧测试长截图拼接
swift run Swallow --recordingtest # 渲染录屏选区、录制浮条和完成状态
swift run Swallow --hudpaneltest # 用实际录屏面板验证首次录制、暂停、录音和停止按钮留白
swift run Swallow --mergetest    # 合成两段视频并验证暂停分片拼接
swift run Swallow --recoverytest # 验证录制失败时分片会保留到恢复目录
swift run Swallow --audiotest    # 测试麦克风录音与暂停/继续（需麦克风权限）
swift run Swallow --recordtest    # 实际录制 2 秒并检查视频/音轨（需屏幕录制权限）
swift run Swallow --recordtest --mic # 同时测试麦克风，检查音轨峰值（需麦克风权限）
swift run Swallow --diagnose   # 打印权限、屏幕与快捷键注册状态
./build.sh                  # 生成 arm64 + x86_64 通用 App
swift Support/make-icons.swift  # 重新生成 App 图标与菜单栏图标（GPT-Image-2 风格参考 → 墨迹清理 → 白色纸张底）
```

## 架构

按依赖方向分层，避免 UI、系统能力和数据模型互相耦合：

- `App/`：应用生命周期、菜单栏与依赖装配。
- `Domain/`：`Tool`、`Annotation`、`Shot`、`LongShot`、`Recording`、样式和几何值对象，不依赖界面流程。
- `Core/`：纯渲染与滚动拼接（`AnnotationRenderer`、`ScrollStitcher`）。
- `Services/`：系统能力以协议暴露，并提供默认实现：
  - `ScreenCapturing` / `ScreenCaptureService`
  - `ScreenPermissionProviding` / `ScreenPermissionService`
  - `ScreenRecordingProviding` / `ScreenRecordingService`
  - `MicrophonePermissionProviding` / `MicrophonePermissionService`
  - `ShotExporting` / `ShotExporter`
  - `RecordingExporting` / `RecordingExporter`
  - `TextRecognizing` / `OCRService`
- `Features/`：按业务功能拆分：
  - `Capture/`：覆盖层窗口、交互、渲染、选区几何、文字输入、工具栏。
  - `Recording/`：录屏选区、声音选项、录制控制、完成浮条。
  - `Scroll/`：滚动截屏流程、HUD、错误和长图预览。
  - `Pin/`：贴图窗口。
  - `Onboarding/`：屏幕录制权限引导。
- `UI/`：跨功能复用的基础控件（`ToolbarButton`、`OverlayChrome`、`ToolbarSeparatorView`）。
- `Diagnostics/`：无权限自检、录屏 UI/实际录制检查与回归快照。

依赖规则：`App -> Features -> Core/Domain`；`Features` 只依赖 `Services` 的协议，不直接依赖具体系统实现。控制器和覆盖层通过初始化参数接收服务，默认使用真实实现，测试或扩展时可以注入 fake。

扩展方式：

- 新增标注工具：在 `Domain/Tool.swift` 的枚举和 `Domain/Annotation.swift` 中增加类型，在 `Core/AnnotationRenderer.swift` 增加绘制分支，在 `CaptureOverlayView` 增加输入处理；工具栏会自动按 `Tool.allCases` 生成按钮。
- 新增系统能力：在 `Services` 定义协议和默认实现，由 `CaptureOverlayController` 或 `AppDelegate` 注入，不在 UI 内调用全局单例。

目录结构：

```
Sources/Swallow/
  App/
    AppMain.swift                 入口与命令行自检分发
    AppDelegate.swift             菜单栏、快捷键、开机启动
    AppRelauncher.swift           应用重启
  Domain/
    Annotation.swift              标注值对象
    AnnotationStyle.swift         标注颜色/线宽/字体
    Geometry.swift                几何辅助
    LongShot.swift                长图结果
    Recording.swift               录屏请求、音频选项与结果
    Shot.swift                    截图结果（PNG/TIFF/NSImage）
    Tool.swift                    标注工具定义
  Core/
    AnnotationRenderer.swift      标注渲染与图片合成
    CaptureImageCropper.swift     点空间选区到像素裁切/成图
    ScrollStitcher.swift          长截图帧重叠检测与拼接
  Services/
    GlobalHotKey.swift            Carbon 全局快捷键
    MicrophonePermissionService.swift 麦克风权限
    OCRService.swift              Vision 文字识别
    RecordingExporter.swift       录制目录与文件名
    ScreenCaptureService.swift    ScreenCaptureKit 截屏
    ScreenPermissionService.swift 屏幕与系统音频权限
    ScreenRecordingService.swift  ScreenCaptureKit 录屏与音频
    ShotExporter.swift            剪贴板、保存和截图目录
  Features/
    Capture/
      AnnotationToolbarView.swift 标注工具栏
      CaptureOverlayController.swift 多屏覆盖层编排
      CaptureOverlayContentView.swift 截图底层 + 透明交互层
      CaptureOverlayPhase.swift   交互状态
      CaptureOverlayRenderer.swift 选区遮罩/边框/提示渲染
      CaptureOverlayView.swift    框选、移动、缩放、标注、快捷键
      CaptureOverlayWindow.swift  全屏覆盖窗口
      SelectionGeometry.swift     选区边缘命中、移动、缩放
      TextAnnotationEditor.swift  文字输入生命周期
    Onboarding/
      OnboardingWindowController.swift 权限引导
    Pin/
      PinnedScreenshotPanel.swift 贴图窗口
    Recording/
      RecordingHUDController.swift 录制控制浮条窗口
      RecordingHUDView.swift      录制中/保存中/完成状态
      RecordingSelectionContentView.swift 录屏冻结画面 + 交互层
      RecordingSelectionView.swift 录制选区、快捷键与声音选项
      RecordingSelectionWindow.swift 录屏选区窗口
      RecordingToolbarView.swift  系统声音/麦克风/全屏/录制工具栏
      ScreenRecordingController.swift 录屏流程编排
    Scroll/
      ScrollCaptureError.swift    滚动截屏错误
      ScrollCaptureHUD.swift      滚动截屏浮条
      ScrollCapturePreviewWindow.swift 长图预览、复制/保存
      ScrollCaptureSession.swift  滚动截屏流程
  UI/
    OverlayChrome.swift           共享选区边框/尺寸/提示绘制
    ToolbarButton.swift           共享图标按钮
    ToolbarSeparatorView.swift    共享分隔线
  Diagnostics/
    SelfTest.swift                无权限自检
Support/AppIcon.icns              燕子应用图标（由 make-icons.swift 生成）
Support/swallow-ink.png           燕子墨迹（白色肚皮/翅纹为透明）
Support/swallow-solid.png         小尺寸/菜单栏实心剪影
Support/MenuBarSwallow.*          菜单栏燕子图标
Support/                          Info.plist 与应用图标
```

## 卸载

```bash
pkill -f "Swallow.app/Contents/MacOS/Swallow" || true
rm -rf /Applications/Swallow.app ~/Applications/Swallow.app
```

如需清除屏幕录制和麦克风授权记录：

```bash
tccutil reset ScreenCapture com.minitools.swallow
tccutil reset Microphone com.minitools.swallow
```