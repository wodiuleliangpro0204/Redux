//
//  ReduxMacroPlugin.swift
//  ReduxMacro
//
//  Created by Zhixin Du on 2025/11/26.
//

import SwiftCompilerPlugin
import SwiftSyntaxMacros

/// Entry point for the Swift compiler plugin. Registers all Redux macros
/// so the compiler can resolve `#externalMacro` references.
@main
struct ReduxMacroPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [
        ReducerMacro.self,
        StateObservableMacro.self,
        ObservablePropertyMacro.self,
        ChildMacro.self,
        ActionPathMacro.self
    ]
}
