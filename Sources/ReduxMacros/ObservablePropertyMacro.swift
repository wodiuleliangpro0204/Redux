//
//  ObservablePropertyMacro.swift
//  ReduxMacro
//
//  Created by Zhixin Du on 2025/11/20.
//

import SwiftSyntax
import SwiftSyntaxMacros

/// Implementation of the `@ObservableProperty` macro.
///
/// As an `AccessorMacro`, generates `init`, `get`, `set`, and `_modify` accessors
/// that hook into the Observation registrar for change tracking.
///
/// As a `PeerMacro`, creates a private `@ObservationIgnored` backing storage variable
/// with a `_` prefix (e.g. `var count` -> `private var _count`).
public struct ObservablePropertyMacro: AccessorMacro {
    // MARK: - AccessorMacro (generate observation-tracked accessors)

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

        let setAccessor: AccessorDeclSyntax =
            """
            set {
                if _isEqual(_\(identifier), newValue) {
                    return
                }
                withMutation(keyPath: \\.\(identifier)) {
                    _\(identifier) = newValue
                }
            }
            """
        let modifyAccessor: AccessorDeclSyntax =
            """
            _modify {
                access(keyPath: \\.\(identifier))
                _registrar.willSet(self, keyPath: \\.\(identifier))
                defer {
                    _registrar.didSet(self, keyPath: \\.\(identifier))
                }
                yield &_\(identifier)
            }
            """

        return [initAccessor, getAccessor, setAccessor, modifyAccessor]
    }
}

// MARK: - PeerMacro (generate backing storage)

extension ObservablePropertyMacro: PeerMacro {
    public static func expansion<
        Context: MacroExpansionContext,
        Declaration: DeclSyntaxProtocol
    >(
        of node: SwiftSyntax.AttributeSyntax,
        providingPeersOf declaration: Declaration,
        in context: Context
    ) throws -> [DeclSyntax] {
        guard let property = declaration.as(VariableDeclSyntax.self),
              property.isObservableStoredProperty,
              let binding = property.bindings.first,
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
