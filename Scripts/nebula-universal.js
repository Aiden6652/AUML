// ============================================================================
// Nebula Launcher — 合并 JIT 脚本 (StikJIT customBase64 注入)
// ============================================================================
// = StikJIT 官方 universal.js 的 TXM/JIT 页 bless 协议
// + R179 SIGSEGV 信号投递 (C<sig> 交回 mono handler 转 NRE)
//
// [R200] 已删除 brk #0x70 签名页代写：dylib 侧把签名 __TEXT 目标页换成匿名页后
// hook 直接写成功，不再发 0x70，脚本不需要 m/M 写回，从根本上杜绝 332 次同步
// 握手卡死 StikDebug。可见的 brk 只剩 JIT bless 的 0x68/0xf00d。
//
// 运行环境：StikJIT ScriptRunner (JavaScriptCore)，注入全局：
//   get_pid() / send_command(str) / prepare_memory_region(addr,len) / log(msg)
// 协议：vAttach;<pid> attach，循环 send_command('c') 收 T..stop，
//       m<pc>,4 读指令判 brk，P20=<pc+4> 跳 brk，D detach。
//
// 脚本是开发者固定配置，注入进 App，不需要用户在 StikDebug 里手动挂载。
// ============================================================================

// ---- JIT "syscalls"（AU 侧 dylib 调用，x16 -command）----
const CMD_DETACH = 0;
const CMD_PREPARE_REGION = 1;
const CMD_NEW_BREAKPOINTS = 2;

const commands = {
    [CMD_DETACH]: JIT26Detach,
    [CMD_PREPARE_REGION]: JIT26PrepareRegion,
    [CMD_NEW_BREAKPOINTS]: JIT26NewBreakpoints
};
const legacyCommands = {
    [0x68]: JIT26NewBreakpoints,
    [0xf00d]: JIT26HandleBrk0xf00d
    // [R200] 移除 [0x70]: NebulaWrite —— dylib 不再发 0x70
};

const LOG_INFO = 1, LOG_VERBOSE = 2;
let logLevel = LOG_INFO;
function log_verbose(msg) { if (logLevel >= LOG_VERBOSE) log(msg); }

let tid, x0, x1, x16, pc;
let detached = false;
let continuesWithSignal = true;
let pid = get_pid();
let attachResponse = send_command(`vAttach;${pid.toString(16)}`);

log(`[Nebula] pid=${pid} attach=${attachResponse}`);

let totalStops = 0;
let nebulaInvalid = 0;
const sigsegvForward = {};              // [R179] pc -> 次数

while (!detached) {
    totalStops++;
    let stop = send_command(`c`);

    // ---- [R179] SIGSEGV(T0b)：大写 C 投递信号给进程，交回 mono 转 NRE ----
    // 不能用小写 c 吞信号（旧行为导致 null 解引用硬崩），也不用 vCont;S（universal 原版对非 brk 的处理）。
    if (typeof stop === 'string' && stop.substring(0, 3) === 'T0b') {
        let pcM = /20:(?<reg>[0-9a-f]{16});/.exec(stop);
        let segvPc = pcM ? pcM.groups['reg'] : '?';
        sigsegvForward[segvPc] = (sigsegvForward[segvPc] || 0) + 1;
        let tM = /thread:(?<tid>[0-9a-f]+);/.exec(stop);
        let segvTid = tM ? tM.groups['tid'] : '0';
        log(`[Nebula] SIGSEGV@0x${segvPc} 第${sigsegvForward[segvPc]}次 → C0b 投递给进程(mono转NRE)`);
        if (sigsegvForward[segvPc] > 2) {
            log(`[Nebula] 同一 pc 反复 SIGSEGV，mono 未接住 → detach`);
            send_command(`D`);
            detached = true;
            break;
        }
        send_command(`C0b;thread:${segvTid}`);
        continue;
    }

    // ---- 解析寄存器 ----
    let tmpMatch = /T[0-9a-f]+thread:(?<tid>[0-9a-f]+);/.exec(stop);
    tid = tmpMatch ? tmpMatch.groups['tid'] : null;
    tmpMatch = /20:(?<reg>[0-9a-f]{16});/.exec(stop);
    pc = tmpMatch ? tmpMatch.groups['reg'] : null;
    tmpMatch = /10:(?<reg>[0-9a-f]{16});/.exec(stop);
    x16 = tmpMatch ? tmpMatch.groups['reg'] : null;
    if (!tid || !pc || !x16) {
        log(`[Nebula] 寄存器不全 tid=${tid} pc=${pc} x16=${x16}`);
        nebulaInvalid++;
        if (nebulaInvalid > 20) { log(`[Nebula] 连续无效过多，detach`); send_command(`D`); break; }
        continue;
    }
    pc = littleEndianHexStringToNumber(pc);
    x16 = littleEndianHexStringToNumber(x16);

    let instrResponse = send_command(`m${pc.toString(16)},4`);
    let instrU32 = littleEndianHexToU32(instrResponse);

    // ---- 非 brk：universal 原版行为（vCont;S 转发信号）----
    if ((instrU32 & 0xFFE0001F) >>> 0 !== 0xD4200000) {
        log_verbose(`非 brk 指令 0x${instrU32.toString(16)}，转发信号`);
        if (continuesWithSignal) {
            let signum = /^T(?<sig>[a-z0-9;]{2})/.exec(stop);
            signum = signum ? signum.groups['sig'] : null;
            if (signum) send_command(`vCont;S${signum}:${tid}`);
        }
        continue;
    }

    let brkImmediate = extractBrkImmediate(instrU32);
    log_verbose(`BRK imm=0x${brkImmediate.toString(16)} (${brkImmediate})`);

    const handler = legacyCommands[brkImmediate];
    if (handler === undefined) {
        log(`[Nebula] 未处理的 brk imm=0x${brkImmediate.toString(16)}，跳过`);
        continue;
    }

    // legacy handler 需要 x0/x1（JIT 页 bless）
    tmpMatch = /00:(?<reg>[0-9a-f]{16});/.exec(stop); x0 = tmpMatch ? littleEndianHexStringToNumber(tmpMatch.groups['reg']) : null;
    tmpMatch = /01:(?<reg>[0-9a-f]{16});/.exec(stop); x1 = tmpMatch ? littleEndianHexStringToNumber(tmpMatch.groups['reg']) : null;

    // 跳过 brk（pc+4）
    let pcPlus4 = numberToLittleEndianHexString(pc + 4n);
    let pcPlus4Response = send_command(`P20=${pcPlus4};thread:${tid};`);
    log_verbose(`pc+4 resp=${pcPlus4Response}`);

    handler(stop);
}

// ============================================================================
// handlers
// ============================================================================

function JIT26Detach() {
    send_command(`D`);
    detached = true;
}

// brk 0x68 / 0xf00d -> JIT 页 bless（universal 协议）
function JIT26NewBreakpoints(brkResponse) {
    if (x0 == 0n && x1 == 0n) return;
    let jitPageAddress = x0;
    if (x0 == 0n) {
        let requestRXResponse = send_command(`_M${x1.toString(16)},rx`);
        if (!requestRXResponse || requestRXResponse.length === 0) { log(`[Nebula] 分配 RX 内存失败`); return; }
        jitPageAddress = BigInt(`0x${requestRXResponse}`);
    }
    let r = prepare_memory_region(jitPageAddress, x1);
    log_verbose(`prepareJITPage=${r}`);
    send_command(`P0=${numberToLittleEndianHexString(jitPageAddress)};thread:${tid};`);
}

function JIT26PrepareRegion(brkResponse) { JIT26NewBreakpoints(brkResponse); }

function JIT26HandleBrk0xf00d(brkResponse) {
    const command = commands[x16];
    if (command === undefined) { log(`[Nebula] 未知命令 x16=0x${x16.toString(16)}`); return; }
    command(brkResponse);
}

// [R200] NebulaWrite(brk 0x70 代写) 已删除 —— dylib 匿名页直写，不再发 0x70。

// ============================================================================
// utilities（来自 universal.js）
// ============================================================================
function littleEndianHexStringToNumber(hexStr) {
    const bytes = [];
    for (let i = 0; i < hexStr.length; i += 2) bytes.push(parseInt(hexStr.substr(i, 2), 16));
    let num = 0n;
    for (let i = 4; i >= 0; i--) num = (num << 8n) | BigInt(bytes[i]);
    return num;
}
function numberToLittleEndianHexString(num) {
    const bytes = [];
    for (let i = 0; i < 5; i++) { bytes.push(Number(num & 0xFFn)); num >>= 8n; }
    while (bytes.length < 8) bytes.push(0);
    return bytes.map(b => b.toString(16).padStart(2, '0')).join('');
}
function littleEndianHexToU32(hexStr) { return parseInt(hexStr.match(/../g).reverse().join(''), 16); }
function extractBrkImmediate(u32) { return (u32 >> 5) & 0xFFFF; }
