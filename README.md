# Swallow（燕子截图）

一个轻量的 macOS 截图小工具，操作方式参考微信截图：呼出 → 框选 → 标注 → 复制 / 保存 / 贴图 / 识别文字；网页还可以滚动截取成一张长图。

应用图标是一只燕子，分叉的尾羽像一把张开的剪刀，呼应截图与裁剪；菜单栏也使用同一只小燕子。

以下命令都在仓库根目录执行。

## 功能

- 全局快捷键 `⌥⌘A`（可在菜单栏切换为 `⌃⌘A` 或 `⌥⇧A`）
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

要求 macOS 14+（Apple Silicon 或 Intel），并已安装 Xcode Command Line Tools（`xcode-select --install`）。

```bash
./install.sh
```

脚本会把应用安装到 `/Applications`（无写权限时退回 `~/Applications`）并启动。

首次启动按提示授权：

1. 点击“授权并打开设置”
2. 在「系统设置 › 隐私与安全性 › 屏幕录制」中打开 Swallow
3. 回到 Swallow 点击“重启 Swallow”
4. 按 `⌥⌘A` 截图

只构建不安装：

```bash
./build.sh
open dist/Swallow.app
```

## 使用

| 操作 | 说明 |
| --- | --- |
| `⌥⌘A` | 呼出截图 |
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

- 截图默认保存到 `~/Pictures/Swallow/`，可通过菜单栏“打开截图文件夹”访问。
- 长截图完成后会打开预览窗口，可直接复制或保存。
- 贴图按钮会把当前结果固定在其他窗口上方；拖动移动，双击或右键关闭，右键可拷贝 / 保存。
- OCR 按钮识别框选区域的中英文并写入剪贴板，覆盖层保持打开。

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

- **屏幕录制**：必需，用于读取屏幕画面。
- 不需要辅助功能或键盘监听权限，全局快捷键通过 Carbon 注册。
- 应用使用本地 ad-hoc 签名。重新构建并覆盖安装后签名会变化，长截图和截图都依赖同一项屏幕录制权限。
- 如果系统设置里已经勾选屏幕录制、应用却仍显示“未授权”，说明授权绑定的是旧构建的签名：在「屏幕录制」列表中选中 Swallow，点「−」移除，再重新打开应用授权。只切换开关不会更新已保存的签名。

## 开发

纯 Swift + AppKit + ScreenCaptureKit + Vision，无第三方依赖，使用 SwiftPM 构建。

```bash
swift build                 # 编译（本机架构）
swift run Swallow --selftest   # 渲染标注示例到 /tmp/swallow-selftest-render.png
swift run Swallow --uitest     # 渲染编辑器界面到 /tmp/swallow-selftest-overlay.png
swift run Swallow --ocrtest    # 对合成图片做 OCR
swift run Swallow --scrolltest # 用合成帧测试长截图拼接
swift run Swallow --diagnose   # 打印权限、屏幕与快捷键注册状态
./build.sh                  # 生成 arm64 + x86_64 通用 App
swift Support/make-icons.swift  # 重新生成 App 图标与菜单栏图标（GPT-Image-2 风格参考 → 墨迹清理 → 白色纸张底）
```

目录结构：

```
Sources/Swallow/
  AppMain.swift           入口与命令行自检
  AppDelegate.swift       菜单栏、快捷键、开机启动
  HotKey.swift            Carbon 全局快捷键
  ScreenPermission.swift  屏幕录制权限
  ScreenCapture.swift     ScreenCaptureKit 截屏
  OverlayController.swift 多屏覆盖层管理
  OverlayContentView.swift 截图底层 + 透明交互层
  OverlayWindow.swift     全屏覆盖窗口
  OverlayView.swift       框选、移动、缩放、标注、文字输入
  ToolbarView.swift       工具栏
  ScrollStitcher.swift    长截图帧重叠检测与拼接
  ScrollCaptureSession.swift 滚动截屏、HUD 与完成流程
  LongShotPreviewWindow.swift 长图预览、复制/保存
  Annotation.swift        标注模型
  AnnotationRenderer.swift 标注渲染 / 导出图片
  ImageOutput.swift       剪贴板与文件保存
  OCRService.swift        Vision 文字识别
  PinPanel.swift          贴图窗口
  OnboardingWindow.swift  权限引导
  SelfTest.swift          无权限自检
Support/AppIcon.icns      燕子应用图标（由 make-icons.swift 生成）
Support/swallow-ink.png    燕子墨迹（白色肚皮/翅纹为透明）
Support/swallow-solid.png  小尺寸/菜单栏实心剪影
Support/MenuBarSwallow.*  菜单栏燕子图标
Support/                   Info.plist 与应用图标
```

## 卸载

```bash
pkill -f "Swallow.app/Contents/MacOS/Swallow" || true
rm -rf /Applications/Swallow.app ~/Applications/Swallow.app
```

如需清除屏幕录制授权记录：

```bash
tccutil reset ScreenCapture com.minitools.swallow
```