# AUML (Among Us iOS Mod Launcher)

> 免电脑、免越狱，在 iOS 设备上一键：下载 Among Us → 解密 IPA → 签名安装 → 开 JIT（自动挂载脚本）→ 启动游戏。
> 玩家不用装 StikDebug、不用挂任何脚本。

**许可证：AGPL-3.0**（见 `LICENSE`）。主仓 `Nebula-iOS-Port` 保持 GPL-3.0-only，两者分离。

## 界面语言

首次启动主动询问语言，选完存本地，之后不再问；设置页可随时改。
支持 **简体中文 / English / 한국어**。

## 工作流程

```
下载 AU IPA ─→ 未越狱解密 ─→ 签名安装 ─→ 开 JIT ─→ 启动 AU
   ipadn      FairPlayCore   Apple ID/证书   StikJIT    私有API
                            (两方案)      +合并脚本
```

1. **下载**：借 ipadn 的下载逻辑，用用户自己的 Apple ID 已购记录下 AU IPA。
2. **解密**：FairPlayCore 用 `mremap_encrypted()`（无特权检查），纯用户态，不越狱。
3. **签名**（两条都实现，UI 里选）：
   - **Apple ID 签名**：`apple-private-apis` 四 crate（omnisette/icloud-auth/apple-dev-apis/apple-codesign-wrapper）。
   - **证书签名**：导入 `.p12` + `.mobileprovision` 重签。
4. **JIT**：三种方式路由：
   - **内置 StikJIT**（iOS 17.4+，推荐）：helper 进程跑框架，脚本用 `.customBase64` 注入。
   - **StikDebug 跳转**（低版本兜底）：`stikdebug://enable-jit?...&script-data=<base64>`。
   - **等待调试器**（兼容兜底）。
5. **脚本**：`Scripts/nebula-universal.js` = universal JIT 协议 + Nebula `brk #0x70` 代写（332 次）+ SIGSEGV 信号投递。作为开发者固定资源注入，用户不可见。

## 目录

```
Sources/App/           App 入口 / 主界面 / 设置 / 首次语言引导
Sources/Models/        LanguageManager（三语）
Sources/Resources/     zh-Hans / en / ko 本地化
Sources/Launcher/      LaunchFlow 五步状态机
Sources/Signing/       签名层（协议 + 两实现骨架 + Rust FFI）
Sources/IPA/           下载 / 解密 / 安装（待移植）
Sources/JIT/           JITEnabler（StikJIT 封装）+ JITMethodRouter（三方法路由）
Scripts/               合并 JIT 脚本
NebulaLauncherJITHelper/  helper 进程（XPC/分布式通知骨架）
docs/ARCHITECTURE.md   完整架构、许可证矩阵、待实现点、验收点
assets/                AppIcon-1024.png + 生成脚本
```

## 构建（需要 macOS + Xcode，Linux 无法编译 iOS App）

```sh
# 1. 下载 StikJIT.xcframework 放到 Frameworks/
# 2. 填 entitlements 里的 DEVELOPMENT_TEAM
# 3. 生成工程
xcodegen generate
open NebulaLauncher.xcodeproj
# 4. 选自有证书（必须带 get-task-allow + App Groups），连真机 Run
```

## 当前状态

✅ 已完成：许可证策略、三语、首次语言引导、设置页、主界面、流程骨架、
JIT 封装（API 已核实源码）、三方法路由、合并脚本、App icon、架构文档。

⬜ 待实现：IPADownloader/Decryptor（移植 ipadn）、签名 Rust FFI 接入、
helper 进程 XPC 实测、启动 AU。

⚠️ 待真机验收：合并脚本的 `C0b` vs `vCont;S` 信号投递、StikJIT iOS 26 TXM 行为。
详见 `docs/ARCHITECTURE.md`。

## Honest notes

- 这是新仓库、大工程，`apple-private-apis` 自述 "very early stage"，落地有风险。
- 无法在 Linux 沙箱编译/签名/真机测试；代码骨架按已核实的真实 API 写，但需要你在 Mac 上验收。
