# 基米斗 (JimiDou) — iOS 原生横屏端（支持与安卓跨端局域网联机）

- **技术栈**：纯原生 Swift (`iOS 14.0+`, 零第三方依赖)，`CADisplayLink` 60/120Hz 驱动 + `CoreGraphics` + `AVFoundation` + BSD Socket 跨端 P2P。
- **跨端联机协议**：与安卓端完全对齐（TCP `24680` + UDP `24681` 广播 + `/24` 网段扫描），**安卓开房 iOS 加入** 或 **iOS 开房安卓加入** 均可直接同 Wi-Fi / 手机热点对战。
- **构建方式**：
  1. 在 Mac 上安装 XcodeGen（`brew install xcodegen`），在工程根目录执行 `xcodegen generate` 生成 `JimiDou.xcodeproj`，用 Xcode 打开即可真机运行或打包；
  2. 或直接推送至 GitHub 触发 `.github/workflows/build-ios.yml` 自动生成无签名 IPA（可用爱思助手/AltStore/Sideloadly 签名安装）。
  3. **音频说明**：工程内 `JimiDou/Resources/*.ogg` 为原版语音，GitHub Actions 会自动用 `ffmpeg` 转为 `.m4a`；若本地 Xcode 构建，可先执行 `for f in JimiDou/Resources/*.ogg; do ffmpeg -i "$f" "${f%.ogg}.m4a"; done`（未转换时游戏会自动回退为合成猫叫音效，不影响编译运行）。
