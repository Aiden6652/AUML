# AUML (Among Us iOS Mod Launcher)

> 免电脑、免越狱，在 iOS 设备上一键：选版本 → 登录 Apple ID → 下载 Among Us → 解密 IPA → 签名安装 → 开 JIT（自动挂载脚本）→ 启动游戏。
> 玩家不用装 StikDebug、不用跳外部 App、不用挂任何脚本。

**许可证：AGPL-3.0**（见 `LICENSE`）。主仓 `Nebula-iOS-Port` 保持 GPL-3.0-only，两者分离。

## 界面语言
首次启动主动询问语言，选完存本地；设置页可随时改。支持 **简体中文 / English / 한국어**。
横竖屏自适应：宽屏（横屏/iPad）左控制右日志，竖屏单列。

## 工作流程
```
选版本 → Apple ID 登录（签名+下载共用）→ 下载 AU IPA → 未越狱解密
   → 注入 loader dylib → 签名安装 → 内置 JIT（导入配对文件）→ 启动 AU
  ipadn         FairPlayCore        Apple ID/证书     StikJIT+脚本    私有API
```
1. **登录**：Apple ID 登录一次，签名与下载共用会话。
2. **选版本**：列出该账号已购/可下载的版本，用户挑一个（不是只下最新）。
3. **下载**：借 ipadn 协议下加密 IPA。
4. **解密**：FairPlayCore `mremap_encrypted()`，纯用户态不越狱。
5. **注入**：把用户的 loader dylib 插进 `LC_LOAD_DYLIB`（不算改 IPA）。
6. **签名**：Apple ID 免费证书 / 用户 p12+mobileprovision 两条路径。
7. **JIT（StikDebug 内置）**：用户只导入一个配对文件，AUML 直接 `StikJIT.enableJIT`
   对 AU 进程 attach + 挂合并脚本，不跳外部 App、不用 helper/XPC。
8. **启动**：私有 API `LSApplicationWorkspace.openApplication` 启动 AU。

## 目录
```
Sources/App/         入口/主界面(横竖屏)/设置/语言引导/登录/版本/证书/配对/文件导入
Sources/Models/      LanguageManager / AppleIDSession(共享登录+后端协议) / AppModels
Sources/Resources/   三语 .lproj + Assets.xcassets/AppIcon.appiconset
Sources/Launcher/    LaunchFlow 全流程编排
Sources/Signing/     签名抽象 + 可替换 backend
Sources/IPA/         解密/注入/原生安装(可替换 backend)
Sources/JIT/         JITEnabler / JITMethodRouter / ProcessLauncher
Scripts/             nebula-universal.js（JIT协议+brk#0x70+SIGSEGV 合并）
Vendor/              ipadn 参考源码 / FairPlayCore / optool
docs/ARCHITECTURE.md 完整架构、许可证矩阵、后端接入点、验收点
```

## 构建
Linux 沙箱无法编译 iOS App；CI（GitHub Actions macOS runner）产出 unsigned IPA：
```sh
xcodegen generate
xcodebuild -scheme AUML -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO archive
# 手动 zip Payload → AUML-unsigned.ipa
```
真机用自有证书重签（带 get-task-allow + App Groups）后侧载。

## 当前状态
✅ **真实接入（SideSign, AGPL-3.0）**：
- Apple ID 登录（anisette v3 远程节点 + GrandSlam SRP-6a + 2FA）
- Apple ID 免费开发证书签名（Developer Portal → 证书/设备/AppID/描述文件 → CodeSignKit 重签）
- 用户自带 p12 + mobileprovision 重签（`KeyStore(p12Data:)` + `ProvisioningProfile(data:)` + `AppBundleSigner`）
- 未越狱 FairPlay 解密、loader dylib 注入、JIT（StikJIT 内置）、私有 API 启动

✅ 已完成：许可证策略、三语、首次语言引导、设置页、横竖屏 UI、App 图标、
共享登录 UI、版本选择 UI、证书/配对文件导入、全流程接线、合并脚本。

⚠️ **受上游闭源 core 限制、AUML 内无法真实落地（明确报错，绝不伪造成功）**：
- **App Store 已购版本下载**：ipadn 的下载请求必须带 FairPlay SAP 签名，
  其实现是 WKWebView 跑 Go WASM + Unicorn 模拟苹果私有 .so；v2.3.6 起源码闭源。
  → 当前路径：先用 ipadn 下载并解密 AU IPA，再用 AUML「导入 IPA」继续后续流程。
- **原生安装（保 App Store 更新能力）**：需要 LocalDevVPN entitlement +
  Rust NativeInstall dylib（`iPadnNativeInstall` 符号）走 installd 通道。
  → 当前路径：AUML 产出 signed IPA，用 SideStore / AltStore 安装。

两处仍以协议隔离（`AppleIDSession.backend` / `InstallService.backend`），
未来拿到可编译的 core 时是单文件替换，UI 与流程无需改。

⚠️ 待真机验收：合并脚本 `C0b` 信号投递、StikJIT iOS 26 TXM 行为、AU 进程名（sysctl）。

## Honest notes
- 上面两个缺口是**大型原生/闭源模块**，不是几行 Swift 能补的：SAP core 依赖
  WebKit+Go WASM+Unicorn 与苹果私有二进制；原生安装依赖苹果不发第三方的
  LocalDevVPN entitlement。Linux 沙箱无法编译、验证，故不搬、不伪造。
- AUML 把"登录 → 解密 → 注入 → 签名（含 p12）→ JIT → 启动"这条链做实，
  下载/安装这两步用明确的引导文案衔接外部工具，而不是给一个假的成功。
