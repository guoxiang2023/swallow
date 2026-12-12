# HarmonyOS 架构

## 分层

```text
domain/          值对象、标注文档、截图结果、录制状态
contracts/       服务接口，UI 只依赖接口
infrastructure/  HarmonyOS Kit 适配器（截图、OCR、剪贴板、图库、录屏、录音）
application/     跨页面状态（CaptureRepository）
composition/     AppContainer 组合根
pages/           ArkUI 页面与交互
```

依赖规则：

- `domain` 不引用页面、Kit 或基础设施实现。
- `contracts` 只声明能力，不包含平台调用。
- `infrastructure` 实现 `contracts`，所有 Kit 权限、文件、PixelMap 生命周期集中在这里。
- `pages` 只通过 `AppContainer` 和 `CaptureRepository` 获取依赖，不直接 new 平台服务。
- `composition/AppContainer.ets` 是唯一装配点；替换 OCR、存储或录制实现时只改这里。

## PixelMap 生命周期

- `HarmonyScreenshotService` 创建 PixelMap，`CaptureRepository` 持有截图。
- `EditorPage` 在 `take()` 后拥有截图，页面销毁或返回时调用 `release()`。
- 复制/保存使用带标注的导出 PixelMap，并在 `finally` 中释放；OCR 直接读取原始截图 PixelMap，不生成带标注输入。
- 剪贴板写入后不再引用 PixelMap。
- `CaptureRepository.set()` 替换旧截图时释放旧 PixelMap。

## 编辑器

- `AnnotationDocument` 只存标注，坐标是源图像素。
- `AnnotationRenderer` 同时服务：
  - 屏幕 Canvas：按 `fitScale/offset` 映射；
  - 导出 OffscreenCanvas：`LengthMetricsUnit.PX`，1:1 源像素。
- 马赛克使用 PX 离屏画布缩小采样，再 `transferToImageBitmap()` 放大绘制。
- 文字、撤销、工具切换由 `EditorPage` 协调；复制/保存成功后释放截图并返回，OCR 保留编辑状态；绘制算法与输入状态分离。

## 录制

- `IRecordingService` 统一屏幕录制和麦克风录音接口；`RecordingOptions` 携带开始前选择的麦克风/系统声音选项。
- `RecordingCoordinator` 是唯一录制所有者：单实例、共享 in-flight 停止结果、保留 Saved 直到页面取走路径；释放/停止前等待 in-flight start，避免权限回调在 teardown 之后启动原生录制；串行化后台任务 start/stop；启动中收到 Error/Idle 时保留 owner，等后台申请落地后复核录制仍活跃，取消迟到授权再释放，避免无 owner 的长时任务。
- `IRecordingBackgroundTask` / `HarmonyContinuousTaskService` 在原生命中录制启动后申请 `AUDIO_RECORDING` 长时任务；申请失败时降级为前台录制，并通过 `getBackgroundWarning()` 让页面提示用户保持前台。
- `AudioLevel` 把 `AVRecorder.getAudioCapturerMaxAmplitude()` 的 PCM 振幅换算为 -60..0 dB；`RecordingPage` 每 120 ms 采样并绘制柱状电平。
- `HarmonyScreenRecordingService` 只负责 AVScreenCaptureRecorder 状态机与文件 fd。
- `HarmonyAudioRecordingService` 只负责 AVRecorder 状态机与文件 fd。
- `RecordingPage` 先读取 `ISettingsStore` 的默认录制选项，允许本次选择麦克风后再开始；系统声音固定开启。录音页只观察状态、计时、电平、停止和保存，不直接持有媒体对象。
- `HarmonySettingsStore` 使用 Preferences 持久化默认麦克风选项；`systemAudio` 保留在共享选项中但当前平台固定为开启。
- `RecordingDirectory` 统一沙箱录制目录；`HarmonyRecordingFileStore` 扫描未导出的 mp4/m4a 供恢复页重新保存或删除。
- 录屏/录音保存路径先写应用沙箱，再由 `RecordingExporter` 统一导出：`HarmonyImageStore` 写入图库/文件选择器成功后，才通过 `IRecordingFileStore` 删除源文件；取消/失败保留源文件，供页面重试或恢复页处理。

## 扩展点

- 新增 OCR：实现 `IOcrService`，在 `AppContainer` 替换。
- 新增保存策略：实现 `IImageStore`。
- 新增设置项：扩展 `ISettingsStore` 与 `HarmonySettingsStore`，页面只依赖接口。
- 新增录制实现：实现 `IRecordingService`，在 `AppContainer` 注入 `RecordingCoordinator`。
- 新增后台策略：实现 `IRecordingBackgroundTask`，替换 `HarmonyContinuousTaskService`。
- 新增标注工具：扩展 `ToolKind`、`Annotation`、`AnnotationRenderer`，编辑器手势逻辑只需增加分支。

## 已知平台边界

系统截图全屏/长截图依赖受限权限；应用级全局快捷键从 API 14 起由 `inputConsumer` 提供，当前 API 13 baseline 未接入；录屏暂停从 API 26.0.0 起提供。跨应用贴图/系统托盘仍需单独验证。当前版本不伪造这些入口，相关限制见 README。
