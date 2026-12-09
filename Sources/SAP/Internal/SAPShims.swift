//  AUML/Sources/SAP/Internal/SAPShims.swift
//  ipadn SAP 运行时移植所需的唯一 shim：AppText。
//  其余类型（ToolError/HTTPStatusError/LocalResources/StoreProofRecord/
//  StoreProofStore/AccountBackupService）由 Business/ 下的原样移植文件提供。
//
//  AppText.text 在 ipadn 里查本地化表；AUML 的主 UI 用自己的三语，
//  SAP 内部这些只是诊断/错误提示，用系统本地化回退（中文原文）即可。

import Foundation

enum AppText {
    static func text(_ value: String.LocalizationValue, in locale: Locale? = nil) -> String {
        String(localized: value)
    }
}
