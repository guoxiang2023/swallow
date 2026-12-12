# Swallow 1.1.0

Swallow 是一个跨平台的轻量截图、标注、OCR 与录屏工具。macOS 使用原生 Swift/AppKit 构建；Windows 和 HarmonyOS 采用各自的平台实现。

## 功能

- `⌥⌘A` 框选截图：矩形、椭圆、箭头、画笔、马赛克、文字、撤销、贴图、OCR、保存/复制
- 网页滚动长截图
- `⌥⌘R` 框选录屏：系统声音 + 麦克风，保存为 MP4
- 录制浮条：计时、声音状态、停止、完成/失败状态

## 本次更新

- 录屏支持暂停和继续；暂停期间不计时，继续后自动拼接前后片段
- 新增单独录音：麦克风录音保存为 M4A，浮条显示实时输入电平曲线
- 点击录音按钮或菜单栏「仅录音」即可开始，不需要屏幕录制权限
- 重新布局录制浮条：首次录制、暂停、录音和停止按钮均保持完整留白，不再裁切或拉伸
- 首次录屏请求麦克风权限前先收起选区浮层，系统授权弹窗显示在最前
- 录屏错误提示改为非模态，提示存在时截图与录制快捷键仍可用
- 修复录制被系统提前结束时保存超时
- 录音被系统提前结束或编码失败时，浮条和计时会结束并显示错误，不再停留在录音状态
- 修复录制收尾期间立即开始新录制时，旧收尾任务可能清理新录制文件的问题
- 保存失败时已写入的分片保留到 `Swallow-recovered-...` 目录

## 源码

macOS 1.1.0 的发布标签保持不变；跨平台增量源码位于 `main` 分支，构建提交为 [`fff0e21`](https://github.com/guoxiang2023/swallow/commit/fff0e21c88ad2c11c4f9b1800002acf92adbd65b)。

## 各平台包

- macOS：arm64 / x86_64 / universal DMG 与 universal ZIP
- Windows：`Swallow-1.1.0-windows-x64.zip`，解压后运行 `Swallow.exe`
- HarmonyOS：`Swallow-1.1.0-harmonyos-source.zip` 为源码包；需 DevEco Studio 5.0.1+ / API 13 配置签名后构建 HAP，当前未提供已签名 HAP

## macOS 下载哪个安装包

- **Apple Silicon（M1/M2/M3/M4）**：`Swallow-1.1.0-macos-arm64.dmg`
- **Intel Mac**：`Swallow-1.1.0-macos-x86_64.dmg`
- **不确定或希望一个包通用**：`Swallow-1.1.0-macos-universal.dmg`
- 需要直接解压 App：`Swallow-1.1.0-macos-universal.zip`

通用包同时包含 `arm64` 与 `x86_64`，在任何受支持的 Mac 上都能运行；按芯片拆分的 DMG 体积更小。

## Windows

1. 解压 `Swallow-1.1.0-windows-x64.zip`
2. 运行 `Swallow.exe`；不要只移动 EXE，`x64` 与 `tessdata` 必须随目录保留
3. 录屏需要 x64 VC++ 运行库与 Media Foundation

## HarmonyOS

源码包需要在 DevEco Studio 中打开 `harmonyos/`，配置签名后 Build HAP；当前仓库环境没有 HarmonyOS SDK，因此发布资产不包含已签名 HAP。

## macOS 安装

1. 下载对应芯片的 DMG，双击打开
2. 把 `Swallow.app` 拖到 `Applications` 文件夹
3. 首次启动若提示无法验证开发者：
   - 先双击 `Swallow.app`，让系统显示一次拦截提示，然后关闭提示
   - 打开「系统设置 › 隐私与安全性」，在「安全性」区域点击「仍要打开」
   - 输入 Mac 登录密码并确认打开
   - macOS 15 及以上不再支持按住 Control 点击绕过 Gatekeeper。如果看不到「仍要打开」，再尝试打开一次应用后回到该页面；该按钮通常只保留约一小时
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

Windows 与 HarmonyOS 资产使用 `SHA256SUMS-windows-harmony.txt`：

```bash
shasum -a 256 -c SHA256SUMS-windows-harmony.txt
```
