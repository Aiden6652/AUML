# AUML 架构设计

> 目标：设备端点一下 → 用户上传 IPA（或选版本下载）→ 不越狱解密 → 注入 loader（服务器拉取或上传）→ 不签名直接安装 → 开 JIT（脚本自动挂载）→ 启动 AU。
> 全程 0 电脑、玩家不用装/挂任何脚本、不用跳 StikDebug App。

## 仓库与许可证

- **本仓库 AGPL-3.0**（借鉴 StikDebug AGPL-3.0 + SideStore AGPL-3.0）。
- 主仓 `Aiden6652/Nebula-iOS-Port` 保持 **GPL-3.0-only**，不放任何 AGPL 代码。

| 依赖 | 许可证 | 用法 |
|---|---|---|
| StikJIT (XCFramework) | MPL-2.0 | 静态链接，文件级 copyleft，不改其源文件即合规 |
| StikDebug | AGPL-3.0 | 借鉴「导入配对文件 + enableJIT」功能，不复制其 UI |
| SideStore/apple-private-apis | MPL-2.0 | Rust core 四个 crate，FFI 接入 |
| ipadn | GPL-2.0-or-later | 复用 FairPlayCore.c / 下载协议（or-later 可并入 AGPL-3.0） |
| idevice | MIT | 原生安装 |

## 设计原则：只搬功能，不搬 UI

**所有借鉴的开源项目（StikDebug、ipadn、StikJIT、SideStore…）一律只提取功能逻辑，
不复制、不搬运、不嵌入它们的任何 UI 代码或界面资源。** 全部交互用 AUML 自研界面承载。

- 第三方只以 **功能库 / 源码逻辑** 形式引入：StikJIT 以 XCFramework 静态链接、FairPlayCore.c 编进 target、ipadn 下载/解密协议按需接入。
- `Vendor/ipadn-Sources/*.swift` 等参考源码**不进编译 target**，仅作协议参考；其中的 HTTP `body:` 字段与 SwiftUI 无关。
- 所有界面在 `Sources/App/` 下自研：`MainView` / `SettingsView` / `AppleIDLoginView` / `VersionPickerView` / `CertificateImportView` / `PairingImportView` / `FileImportViews` / `LanguageOnboardingView`。
- 用户跨项目看到的是**同一套 AUML 界面与交互**，不会跳到 StikDebug 或 ipadn 的页面。

## 进程模型（简化为单进程）

早期设计用双进程 + XPC helper，理由是「进程自己 attach 调试器会死锁」。
但 AUML 场景里：**AUML 是调试器、AU 是被调试者**，attach 目标是 AU（另一个 PID），
不是 AUML 自己——不存在自 attach 死锁。所以去掉 helper/XPC，改成单进程：

```
┌──────────────────────────────────────────────┐
│ AUML（宿主 = 调试器）                          │
│  1. 导入配对文件（StikDebug 唯一需要的配置）    │
│  2. 启动 AU，sysctl 拿 AU 的 PID               │
│  3. JITMethodRouter → JITEnabler               │
│     后台串行队列同步跑 StikJIT.enableJIT        │
│     （attach AU + 注入合并脚本 + detach）       │
│  4. 导入/解密/注入/不签名直装（同进程）         │
└──────────────────────────────────────────────┘
        │ attach
        ▼
   AU 进程（被调试者，com.innersloth.spacemafia）
```

- `enableJIT` 同步阻塞，必须在 `JITQueue.serial`（后台串行队列）跑，不能并发拆分。
- host 通过 `onLog`/`onStage` 回主线程更新 UI；`onFinish` 回传结果。
- `get-task-allow` 用 `csops(CS_OPS_STATUS)` 检测，缺失则拒绝（需自有证书重签）。

## 模块清单

| 目录 | 模块 | 状态 |
|---|---|---|
| `Sources/App/` | 入口/主界面(横竖屏自适应)/设置/语言引导/登录/版本/证书/配对/文件导入 | ✅ UI 全部完成 |
| `Sources/Models/LanguageManager.swift` | 三语（首次询问+本地保存+设置页改） | ✅ 完成 |
| `Sources/Models/AppleIDSession.swift` | 共享 Apple ID 会话 + 后端协议 + stub | ✅ 完成（backend 待接 core） |
| `Sources/Models/AppModels.swift` | AUVersion / BackendError | ✅ 完成 |
| `Sources/Resources/*.lproj` | 简中/EN/한국어 本地化（全 key 覆盖） | ✅ 完成 |
| `Sources/Resources/Assets.xcassets/AppIcon.appiconset` | App 图标（修复装完无 icon） | ✅ 完成 |
| `Sources/Launcher/LaunchFlow.swift` | 全流程编排（导入/下载→解密→注入→不签名直装→JIT→启动） | ✅ 流程接线完成 |
| `Sources/Models/ResourceServer.swift` | 可配置资源服务器（IPA / loader / 模组共用，先占位） | ✅ 配置与拉取通道完成 |
| `Sources/JIT/JITEnabler.swift` | StikJIT.enableJIT 封装 | ✅ API 已核实源码 |
| `Sources/JIT/JITMethodRouter.swift` | 内置 StikJIT / 等调试器路由 | ✅ 完成 |
| `Sources/JIT/ProcessLauncher.swift` | 启动 AU + sysctl 查 PID | ✅ 完成 |
| `Scripts/nebula-universal.js` | universal JIT bless + SIGSEGV 合并脚本（[R200] 已删 brk#0x70 代写） | ✅ 语法通过 |
| `Sources/Signing/` | Apple ID 签名 + 证书签名（可替换 backend） | ⚠️ 接口完成，Rust core 未接入 |
| `Sources/IPA/` | 解密/注入完成；下载走 AppleIDSession；原生安装可替换 backend | ⚠️ 两 backend 待接 core |

## 三个重型后端 core（不在本仓库，明确标注）

这三个是闭源/大型原生模块，无法在 Linux 沙箱实现或编译。
AUML 用协议隔离，拿到 core 后替换一处 backend 即可全链路生效，UI/流程不动：

| 后端 | 协议 | 默认实现 | 接入点 |
|---|---|---|---|
| Apple ID 登录 + 下载版本/IPA | `AppleBackendProtocol` | `StubAppleBackend`（明确报未接入） | `AppleIDSession.backend` |
| Apple ID / 证书重签（默认流程已停用，代码保留） | `SigningService` | `StubSigningService` | `AppSigner.backend` |
| 原生安装（installd） | `InstallBackendProtocol` | `StubInstallBackend` | `InstallService.backend` |

资源服务器（预留占位）：设置页填基础 URL，`ResourceServer.Kind` 约定 `/loader`、`/ipa`、`/mods` 三个目录；
当前不请求任何写死地址，服务器搭好后直接可用。

真实来源：
- **下载**：ipadn `TFLogin`/`TFAPI`/`TFDownload`（依赖私有 `AppleAuth` module = Go WASM +
  Unicorn x86_64 模拟器 + Rust idevice）。原始源码在 `Vendor/ipadn-Sources/` 仅作参考，
  因缺 `AppleAuth` module 不入 target。ipadn v2.3.6+ 已闭源。
- **签名**：SideStore `apple-private-apis` 四 crate（omnisette / icloud-auth / apple-dev-apis /
  apple-codesign-wrapper），自述 "very early stage"。
- **安装**：ipadn Rust `idevice` + LocalDevVPN(10.7.0.1) + pairing，对话 installd。

## 已完成（本次）

1. **App 图标**：用 `Assets.xcassets/AppIcon.appiconset`（universal 1024），修复「装完没图标」。
2. **横屏 UI**：Info.plist + project.yml 开四向；MainView 用 GeometryReader，宽屏左右两栏。
3. **StikDebug 内置**：去掉 `stikdebug://` 跳转和 XPC helper；用户在 UI 导入配对文件，AUML 直接开 JIT。
4. **Apple ID 登录**：仅在「选版本下载」时使用 `AppleIDSession.shared`；签名流程已停用。
5. **版本选择**：`VersionPickerView` 列出已购版本，用户挑选，不再写死最新版。
6. **证书签名文件选择**：`CertificateImportView` 选 p12 + mobileprovision + 密码。
7. **全流程接线**：LaunchFlow 每步调真实模块；后端 core 缺失处明确报错，不伪造成功。

## 待真机验收

- 合并脚本 `C0b`（投递 SIGSEGV 给 mono 转 NRE）在 ScriptRunner 下是否正确。
- StikJIT iOS 26 TXM 机型脚本 bless 每页是否覆盖。
- sysctl 查 AU 进程的 `p_comm` 名称（默认 "Among Us"，设置里可改）。
- 后端 core 接入后的真机端到端（登录风控 / 原生安装）；资源服务器搭好后的 `/loader`、`/ipa`、`/mods` 拉取。

## 构建

Linux 沙箱无法编译 iOS App；CI（macOS runner）产出 unsigned IPA：
```sh
xcodegen generate
xcodebuild -scheme AUML -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO archive
# 手动 zip Payload → AUML-unsigned.ipa
```
真机用自有证书重签（带 get-task-allow + App Groups）后侧载。
