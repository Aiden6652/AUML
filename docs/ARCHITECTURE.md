# AUML 架构设计

> 目标：设备端点一下 → 下载 AU IPA → 不越狱解密 → 签名安装 → 开 JIT（脚本自动挂载）→ 启动 AU。
> 全程 0 电脑、玩家不用装/挂任何脚本。

## 仓库与许可证

- **本仓库 AGPL-3.0**（因为借鉴 StikDebug AGPL-3.0 + SideStore AGPL-3.0）。
- 主仓 `Aiden6652/Nebula-iOS-Port` 保持 **GPL-3.0-only**，不放任何 AGPL 代码，保持干净。

| 依赖 | 许可证 | 用法 |
|---|---|---|
| StikJIT (XCFramework) | MPL-2.0 | 静态链接，文件级 copyleft，不改其源文件即合规 |
| StikDebug | AGPL-3.0 | 借鉴 URL scheme + 脚本协议；不复制源码则只需遵守 AGPL 分发条款 |
| SideStore/apple-private-apis | MPL-2.0 | Rust core 四个 crate，FFI 接入 |
| ipadn | GPL-2.0-or-later | 复用 FairPlayCore.c / 下载逻辑（or-later 允许并入 AGPL-3.0） |
| idevice | MIT | 任意 |

## 双进程模型（StikJIT 硬性要求）

进程自己 attach 调试器会死锁，所以：

```
┌─────────────────────────┐        XPC        ┌──────────────────────────┐
│ Host App (NebulaLauncher)│ ───────────────→ │ JIT Helper Extension      │
│ - 拿 targetPID / 配对文件 │                  │ - 跑 StikJIT.enableJIT    │
│ - 参与 breakpoint 协议    │ ←─────────────── │ - DDI 缓存 / 阻塞工作     │
│ - UI / 下载 / 解密 / 签名  │   进度/结果      │ - iOS 17.4+ 才加载框架    │
└─────────────────────────┘                  └──────────────────────────┘
```

### XPC 契约（`NebulaLauncherJITHelper/JITXPCProtocol.swift` 待实现）

```swift
protocol JITHelperProtocol {
    func enableJIT(
        targetPID: Int32,
        pairingFile: Data,          // 主机读入，helper 写临时文件后立即删除（避免 App Group）
        scriptBase64: String,
        reply: @escaping (Result<[String], String>) -> Void
    )
}
```

- helper 用串行 queue 同步跑 `StikJIT.enableJIT`（不能 Task/并发拆分）。
- host 传 `targetPID`（AU 的 PID）。注意：AU 由本 App 安装，但 JIT 要 attach 的是 AU 进程——
  两种模式：①先启动 AU 再 attach（拿 AU 的 PID）；②AU 作为宿主自己调起 JIT。
  当前 Flow 用模式①，`launchAU()` 后 `waitForProcess(bundleID:)` 拿 PID。

## 模块清单

| 目录 | 模块 | 状态 |
|---|---|---|
| `Sources/App/` | 入口 / 主界面 / 设置 / 首次语言引导 | ✅ 骨架完成 |
| `Sources/Models/LanguageManager.swift` | 三语（首次询问+本地保存+设置页改） | ✅ 完成 |
| `Sources/Resources/*.lproj` | 简中/EN/한국어 本地化 | ✅ 完成 |
| `Sources/Launcher/LaunchFlow.swift` | 五步流程状态机 | ✅ 骨架，待接实现 |
| `Sources/JIT/JITEnabler.swift` | StikJIT.enableJIT 封装 | ✅ API 已核实源码 |
| `Sources/JIT/JITMethodRouter.swift` | 三方法路由 + get-task-allow 检测 | ✅ 骨架，XPC client 待实现 |
| `Scripts/nebula-universal.js` | universal + brk#0x70 + SIGSEGV 合并脚本 | ✅ 语法通过 |
| `NebulaLauncherJITHelper/` | helper extension + XPC | ⬜ 待实现 |
| `Sources/Signing/` | Apple ID 签名 + 证书签名 | ⬜ 待接 Rust FFI |
| `Sources/IPA/` | 下载 + FairPlay 解密 + 原生安装 | ⬜ 待移植 |

## 待实现点（按依赖顺序）

1. **IPA 下载/解密**：移植 ipadn 的 `FairPlayCore.c`（762 行纯 C，只依赖系统头，
   `mremap_encrypted()` 无特权检查）+ `TestFlightKit` 下载逻辑。解密只需把 SINF 放 Mach-O 旁。
2. **签名 Rust core**：编译 `SideStore/apple-private-apis` 四 crate 为 iOS staticlib，
   Swift 通过 FFI 调。两方案共 codesign 一步。
   - 风险：`apple-private-apis` 自述 "very early stage"，部分功能可能未完成，需实测。
3. **helper extension + XPC**：建 App Extension target，按上面契约接线。
4. **Info.plist entitlements**：`get-task-allow`（自有证书）、本地网络、bonjour、文件共享。
5. **启动 AU**：`LSApplicationWorkspace.openApplication(withBundleID:)`（私有 API，侧载可用）。

## 已知风险 / 待真机验收

- **SIGSEGV 转发命令**：合并脚本用 `C0b`（大写 C，投递信号给 mono 转 NRE），
  而 universal.js 原版用 `vCont;S<sig>`。哪个在 ScriptRunner 下正确，需真机验收。
  验收点：崩点出现后 AU 不退出、继续进大厅。
- **StikJIT iOS 26 行为**：TXM 机型必须脚本 bless 每个可执行页；合并脚本保留了 universal 的
  CMD_PREPARE_REGION 协议，理论覆盖，需真机确认。
- **LiveContainer 内不可用**：LC 建不了 helper extension，必须独立侧载（符合"侧载非 LC"）。
- **Apple ID 签名风控**：公共 Anisette server 多人共用可能被 Apple 限流。

## 构建

需要 macOS + Xcode（Linux 沙箱无法编译/签名 iOS App）：

```sh
xcodegen generate
open NebulaLauncher.xcodeproj
# 选自有证书签名（必须带 get-task-allow + App Groups），连真机 Run
```

`StikJIT.xcframework` 从 GitHub Releases 下载后放进 `Frameworks/`。
