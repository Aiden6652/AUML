# AUI Mod Loader (Among Us iOS Mod Loader)

> 免电脑、免越狱，在 iOS 设备上一键：选版本 → 登录 Apple ID → 下载 Among Us → 解密 IPA → 签名安装 → 开 JIT（自动挂载脚本）→ 启动游戏。
> 玩家不用装 StikDebug、不用跳外部 App、不用挂任何脚本。
>
> 简称 **AUI Mod Loader**（旧称 AUML / Among Us iOS Mod Launcher）。

**许可证：GPL-3.0-only**（见 `LICENSE`）。主仓 `Nebula-iOS-Port` 同为 GPL-3.0-only。

> 协议说明：本仓库只含自研代码与 GPL 兼容依赖，不含 AGPL 源码。借鉴项目（StikDebug 等 AGPL）
> 只提取功能思路、不复制代码，故可以 GPL-3.0-only 分发。AGPL 后端以协议隔离方式外置，不并入本仓库。

## 界面语言
首次启动主动询问语言，选完存本地；设置页可随时改。支持 **简体中文 / English / 한국어**。
横竖屏自适应：宽屏（横屏/iPad）为 Air 风格三栏启动器，竖屏自动收成顶部标签 + 单列。

## 界面结构（Air 风格启动器骨架）
参考 Amethyst/Air 的桌面级启动器布局，用 SwiftUI 原生重制（不引入任何 MC 核心）：
- **左侧图标导航栏**（横屏/iPad）：首页 / 下载 / 配置 / 日志，底部固定设置入口。
- **底部启动栏**：`一键启动` 常驻所有页面，带实时阶段进度。
- **右侧信息面板**（横屏/iPad）：当前版本 / loader dylib / 配对文件的就绪概览 + 模组商店预告。
- **首页**：品牌头 + 三步流程 + 就绪清单。
- **下载中心**（独立页，保留下载能力）：选版本下载 / 导入 IPA 两条路，均为后续 **AU 模组商店** 预留了入口位。
- **配置页**：IPA 来源 / 签名方式 / JIT 方式 / loader 导入。
- **日志页**：每步详细日志，等宽字体，可清空、可长按复制。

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
Scripts/             nebula-universal.js（JIT页bless+SIGSEGV 合并；R200 已删代写）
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
✅ **签名（借鉴 SideSign 功能思路，后端协议隔离外置）**：
- Apple ID 登录（anisette v3 远程节点 + GrandSlam SRP-6a + 2FA）
- Apple ID 免费开发证书签名（Developer Portal → 证书/设备/AppID/描述文件 → CodeSignKit 重签）
- 用户自带 p12 + mobileprovision 重签（`KeyStore(p12Data:)` + `ProvisioningProfile(data:)` + `AppBundleSigner`）

✅ **下载（借鉴 ipadn v2.3.5 功能，GPL-2.0-or-later 与 GPL-3.0-only 兼容）**：
- App Store 已购版本列表（第三方公开 API）+ 指定版本加密 IPA 下载
- FairPlay SAP 签名经内置 `SAPRuntime`（53M wasm + WKWebView）计算 `X-Apple-ActionSignature`
- 下载走**独立 iTunes Store 登录**（与 SideSign 开发者登录是两套账号体系，需第二次输密码+2FA）
- 下载产物为加密 IPA，交由 `FairPlayBridge` 逐 Mach-O 解密

✅ **原生安装（移植 ipadn NativeInstall）**：
- Rust 静态库 `libipadn_native.a`（CI 交叉编译 `aarch64-apple-ios` + `-force_load` 链接）
- LocalDevVPN + RPPairing 直连本机 installd，保留 App Store 购买记录、可原地覆盖
- 需用户在设备上装 LocalDevVPN 并连接（独立 App Store App，AUML 无需特殊 entitlement）

✅ 已完成：未越狱 FairPlay 解密、loader dylib 注入、JIT（StikJIT 内置）、私有 API 启动、
三语、首次语言引导、设置页、横竖屏 UI、App 图标、版本/证书/配对文件导入、全流程接线。

⚠️ **产品取舍**：SAP 下载让包体从 ~7M 增到 ~60M，且需登录两次。
选择用 ipadn 外部下载的用户，仍可走「导入 IPA」跳过内置下载。

⚠️ 待真机验收：SAP WKWebView 运行时与 store 登录/下载、合并脚本 `C0b` 信号投递、
StikJIT iOS 26 TXM 行为、AU 进程名（sysctl）、LocalDevVPN 原生安装。

## Honest notes
- SAP 下载与原生安装均为**从开源 ipadn v2.3.5 搬入的真实实现**，非 stub。
  Linux 沙箱无法运行 iOS 运行时，只能保证 CI 编译通过；真机行为需用户验收。
- SAP 签名硬性依赖 53M wasm + WKWebView + 苹果私有 `.so`，无法轻量绕过，故包体较大。
- 原生安装依赖用户设备的 LocalDevVPN App；不装则仍可用 SideStore/AltStore 安装 AUML 产出的 signed IPA。
