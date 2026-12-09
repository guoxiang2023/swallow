# Swallow 1.0.0

Swallow 是一个轻量的 macOS 截图与录屏小工具，使用原生 Swift/AppKit 构建；通用二进制同时支持 Apple Silicon 与 Intel。

## 功能

- `⌥⌘A` 框选截图：矩形、椭圆、箭头、画笔、马赛克、文字、撤销、贴图、OCR、保存/复制
- 网页滚动长截图
- `⌥⌘R` 框选录屏：系统声音 + 麦克风，保存为 MP4
- 录制浮条：计时、声音状态、停止、完成/失败状态

## 本次更新

- 首次录屏请求麦克风权限前先收起选区浮层，系统授权弹窗显示在最前，避免误以为卡死
- 修复录制浮条右侧停止按钮被裁切
- 录屏错误提示改为非模态，提示存在时截图与录制快捷键仍可用
- 修复录制被系统提前结束时保存超时
- 增加实际录屏面板布局诊断

## 下载哪个安装包

- **Apple Silicon（M1/M2/M3/M4）**：`Swallow-1.0.0-macos-arm64.dmg`
- **Intel Mac**：`Swallow-1.0.0-macos-x86_64.dmg`
- **不确定或希望一个包通用**：`Swallow-1.0.0-macos-universal.dmg`
- 需要直接解压 App：`Swallow-1.0.0-macos-universal.zip`

通用包同时包含 `arm64` 与 `x86_64`，在任何受支持的 Mac 上都能运行；按芯片拆分的 DMG 体积更小。

## 安装

1. 下载对应芯片的 DMG，双击打开
2. 把 `Swallow.app` 拖到 `Applications` 文件夹
3. 首次启动若提示无法验证开发者，右键选择「打开」；或在终端执行：

   ```bash
   xattr -dr com.apple.quarantine /Applications/Swallow.app
   ```

4. 系统设置 › 隐私与安全性 › 屏幕与系统音频录制，授予 Swallow 权限并重启应用
5. 首次录屏会请求麦克风权限

## 系统要求

- 截图：macOS 14+
- 录屏：macOS 15+
- 当前构建为 ad-hoc 本地签名，未做 Apple 公证；升级或覆盖安装后可能需要重新授权

## 校验

下载 `SHA256SUMS.txt` 后执行：

```bash
shasum -a 256 -c SHA256SUMS.txt
```
