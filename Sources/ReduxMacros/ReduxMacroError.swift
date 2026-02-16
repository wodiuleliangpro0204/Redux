//
//  ReduxMacroError.swift
//  ReduxMacro
//
//  Created by Zhixin Du on 2025/11/26.
//

import SwiftDiagnostics
import SwiftSyntax

/// Diagnostic errors emitted by Redux macros during compilation.
public enum ReduxMacroError: DiagnosticMessage {
    case mustConformToStateObservable

    public var message: String {
        switch self {
        case .mustConformToStateObservable:
            return "This property must conform to 'StateObservable'."
        }
    }

    public var diagnosticID: MessageID {
        MessageID(domain: "ReduxMacros", id: "\(self)")
    }

    public var severity: DiagnosticSeverity {
        .error
    }
}
