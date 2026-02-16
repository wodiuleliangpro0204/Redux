//
//  ChildMacro.swift
//  ReduxMacro
//
//  Created by Zhixin Du on 2025/11/20.
//

import SwiftCompilerPlugin
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

/// Implementation of the `@Child` macro.
///
/// Similar to `@ObservableProperty`, but the setter compares `observableId` before
/// triggering a mutation notification. This avoids unnecessary SwiftUI view updates
/// when a child state is reassigned with the same logical identity.
///
/// Handles both optional and non-optional child state types.
public struct ChildMacro: AccessorMacro {
    // MARK: - AccessorMacro

    public static func expansion(
        of node: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        guard let property = declaration.as(VariableDeclSyntax.self),
              let binding = property.bindings.first,
              let identifier = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier,
              binding.accessorBlock == nil
        else {
            return []
        }

        let initAccessor: AccessorDeclSyntax =
            """
            @storageRestrictions(initializes: _\(identifier))
            init(initialValue) {
                _\(identifier) = initialValue
            }
            """

        let getAccessor: AccessorDeclSyntax =
            """
            get {
                access(keyPath: \\.\(identifier))
                return _\(identifier)
            }
            """
        let isOpt = isOptional(binding.typeAnnotation?.type)

        let compareCode: String
        if isOpt {
            compareCode =
                """
                if _isEqual(_\(identifier), newValue) {
                    return
                }
                if _\(identifier)?.observableId == newValue?.observableId {
                    _\(identifier) = newValue
                } else {
                    withMutation(keyPath: \\.\(identifier)) {
                        _\(identifier) = newValue
                    }
                }
                """
        } else {
            compareCode =
                """
                if _isEqual(_\(identifier), newValue) {
                    return
                }
                if _\(identifier).observableId == newValue.observableId {
                    _\(identifier) = newValue
                } else {
                    withMutation(keyPath: \\.\(identifier)) {
                        _\(identifier) = newValue
                    }
                }
                """
        }

        let setAccessor: AccessorDeclSyntax =
            """
            set {
                \(raw: compareCode)
            }
            """

        return [initAccessor, getAccessor, setAccessor]
    }
}

// MARK: - PeerMacro (generate backing storage)

extension ChildMacro: PeerMacro {
    public static func expansion<
        Context: MacroExpansionContext,
        Declaration: DeclSyntaxProtocol
    >(
        of node: SwiftSyntax.AttributeSyntax,
        providingPeersOf declaration: Declaration,
        in context: Context
    ) throws -> [DeclSyntax] {
        guard let variable = declaration.as(VariableDeclSyntax.self),
              let binding = variable.bindings.first,
              let identifierPattern = binding.pattern.as(IdentifierPatternSyntax.self)
        else {
            return []
        }

        let originalName = identifierPattern.identifier.text
        let backingName = "_" + originalName
        let typeSyntax = binding.typeAnnotation?.type
        let initializer = binding.initializer?.value.description
        let backingDecl: DeclSyntax

        if let typeSyntax, let initializer {
            backingDecl =
                """
            @ObservationIgnored
            private var \(raw: backingName): \(typeSyntax) = \(raw: initializer)
            """
        } else if let typeSyntax {
            backingDecl =
                """
            @ObservationIgnored
            private var \(raw: backingName): \(typeSyntax)
            """
        } else if let initializer {
            backingDecl =
                """
            @ObservationIgnored
            private var \(raw: backingName) = \(raw: initializer)
            """
        } else {
            return []
        }

        return [backingDecl]
    }
}
/// Checks whether a type syntax node represents an optional type (`T?` or `T!`).
func isOptional(_ type: TypeSyntax?) -> Bool {
    guard let type else { return false }
    return type.is(OptionalTypeSyntax.self)
        || type.is(ImplicitlyUnwrappedOptionalTypeSyntax.self)
}
