# Swallow for HarmonyOS

状态：**HarmonyOS NEXT PC / 2in1 x64 实现版**。截图、标注、OCR、复制/保存、录屏、麦克风录音、后台长时任务和实时录音电平已接入；当前工程尚未在 DevEco/HarmonyOS SDK 中编译，需实机逐项验证。

## 目标平台

- HarmonyOS NEXT PC / 2in1（`deviceTypes: ["2in1"]`）
- 64 位设备
- API baseline：`5.0.1(13)`；截图选择器 API 12+，OCR PC 能力 API 13+

## 已实现

- 使用 `@ohos.screenshot` 的 `pick()` 拉起系统区域选择器；不申请屏幕录制权限
- 截图编辑：
  - 矩形、椭圆、箭头、画笔、马赛克、文字
  - 撤销、复制、保存；复制/保存使用带标注导出并成功后关闭编辑器，OCR 使用原始截图且保持编辑状态
  - 快捷键 `R/O/A/P/M/T`、`Ctrl+Z`、`Ctrl+C`、`Ctrl+S`、`Esc`、`Enter`
  - Canvas 实时预览，最终使用 PX 单位离屏画布导出原分辨率
- OCR：Core Vision Kit `textRecognition` 识别原始截图，不把标注覆盖层送入识别；识别结果写入系统剪贴板
- 复制：PixelMap 写入系统剪贴板
- 保存图片：应用沙箱 + `showAssetsCreationDialog` 写入系统图库，不申请相册写权限
- 保存录音：应用沙箱 + `AudioViewPicker.save()` 选择文档目标
- 录屏：`AVScreenCaptureRecorder`，H.264/AAC MP4，系统隐私提示
- 单独录音：`AVRecorder`，M4A
- 录制页面：开始前选择麦克风、计时、停止、录音暂停/继续、实时分贝电平、保存图片到图库/录音到文件
- 设置页：持久化默认麦克风开关，支持恢复默认；系统声音固定采集，当前公共 API 不支持单独关闭
- 录制保存：正常保存、页面重试和恢复页共用同一导出流程；目标复制成功后才删除沙箱源文件，取消/失败保留源文件
- 录制文件恢复：设置页进入“管理录制文件”，列出应用沙箱中未导出的录屏/录音，可重新保存或删除
- 录制协调：`RecordingCoordinator` 统一持有屏幕/音频录制，单实例、共享停止结果、释放前等待进行中的权限申请/启动完成
- 后台录制：先在前台启动原生录制，再由 `HarmonyContinuousTaskService` 申请 `AUDIO_RECORDING` 长时任务；申请失败时保持前台录制并在页面提示
- 麦克风权限仅在开启麦克风时动态申请

## 平台限制（不是代码 TODO，而是第三方应用能力边界）

- HarmonyOS 公共 `screenshot.capture()` 需要受限屏幕权限；本版本使用系统区域选择器 `pick()`，因此没有自定义冻结屏覆盖层，也不做完整长截图。
- 当前 API 13 baseline 未接入全局快捷键；`inputConsumer.on('hotkeyChange', …)` 从 API 14 起可用，提高 baseline 后可实现。系统托盘/菜单栏仍未验证。
- 截图入口在当前版本位于应用主窗口；PC 系统截屏键仍可用。
- 跨应用置顶贴图需要系统级窗口权限，本版本不提供。
- 当前 baseline 未接入录屏暂停；`AVScreenCaptureRecorder.pauseRecording/resumeRecording` 从 API 26.0.0 起提供，提高 SDK/设备版本后可补。当前基线 13 下只支持开始/停止。
- 系统声音由 `AVScreenCaptureRecorder` 固定采集，API 13 没有单独关闭系统声音的公共接口；设置页和录制页展示为固定开启，仅麦克风可切换。
- 后台录制依赖 `ohos.permission.KEEP_BACKGROUND_RUNNING` 与系统长时任务通知；用户移除通知时系统会结束长时任务，录制可能无法继续。
- 保存弹窗的图库 URI 由系统返回；取消弹窗时录制文件仍在应用沙箱中。

## 分层与目录

```text
entry/src/main/ets/
  domain/          纯模型：标注、几何、截图结果、录制状态、录制选项、音频电平换算
  contracts/       截图/OCR/存储/剪贴板/权限/录制接口
  infrastructure/  Core Vision、ImageKit、MediaKit、Background Tasks、Preferences、沙箱与图库、剪贴板
  application/     CaptureRepository 等跨页面状态
  composition/     AppContainer 组合根
  pages/           Index / EditorPage / RecordingPage / RecordingFilesPage / SettingsPage
  infrastructure/rendering/AnnotationRenderer.ets
  infrastructure/background/HarmonyContinuousTaskService.ets
  infrastructure/settings/HarmonySettingsStore.ets
  infrastructure/recording/HarmonyRecordingFileStore.ets
```

依赖方向：`pages` → `contracts/application` → `infrastructure`；`composition` 是唯一构造服务的地方。`domain` 不依赖页面或系统服务。

详见 [`ARCHITECTURE.md`](ARCHITECTURE.md)。

## 构建

需要 DevEco Studio 5.0.1+、HarmonyOS NEXT SDK（API 13+）和 2in1 模拟器/设备。

```bash
# 在 DevEco Studio 中打开 harmonyos/，配置签名后 Build HAP
# 或使用已安装的 hvigor：
hvigorw assembleHap --mode module -p product=default
```

当前仓库环境只有 macOS 的 .NET/Swift 工具链，没有 DevEco/hvigor/HarmonyOS SDK，因此无法在这里执行 ArkTS 编译或生成 HAP；已做静态结构/导入检查，但真机编译结果仍需补验。

## 权限

`entry/src/main/module.json5` 声明：

- `ohos.permission.MICROPHONE`：录屏/录音时动态申请
- `ohos.permission.KEEP_BACKGROUND_RUNNING`：录制期间申请长时任务

不申请相册写权限或屏幕录制权限。

## 图标

`AppScope/resources/base/media/app_icon.png` 与 entry 资源共用同一 1024×1024 燕子图标，来源为 macOS 图标资源。

## 已知待验证

- DevEco 编译与 API 13 签名
- `screenshot.pick()` 在目标 PC/2in1 的系统选择器行为
- `AVScreenCaptureRecorder` 的麦克风开关、系统隐私弹窗与 2in1 录屏窗口
- `AVRecorder` 麦克风权限、M4A 编码、`getAudioCapturerMaxAmplitude()` 电平采样
- 长时任务通知、后台切换与用户移除通知后的录制行为
- `showAssetsCreationDialog` 的图片/视频保存
- OCR 首次初始化耗时
- 高 DPI 下 Canvas PX 单位与最终 PixelMap 尺寸
