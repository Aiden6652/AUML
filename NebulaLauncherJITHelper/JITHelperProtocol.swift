//  NebulaLauncherJITHelper/JITHelperProtocol.swift
//  host ↔ helper 的 XPC 契约。

import Foundation

protocol JITHelperProtocol {
    func enableJIT(
        targetPID: Int32,
        pairingFile: Data,
        scriptBase64: String,
        reply: @escaping (Result<[String], String>) -> Void
    )
}

/// XPC service 名字，host 和 helper 必须一致
let JIT_HELPER_XPC_NAME = "com.aumod.launcher.JITHelper"
