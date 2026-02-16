//
//  StateObservableMacro.swift
//  ReduxMacro
//
//  Created by Zhixin Du on 2025/11/20.
//

import SwiftSyntax
import SwiftSyntaxMacros

/// Implementation of the `@StateObservable` macro.
///
/// As a `MemberMacro`, synthesizes observation infrastructure members:
/// `observableId`, `_registrar`, `access(keyPath:)`, `withMutation(keyPath:_:)`.
///
/// As a `MemberAttributeMacro`, auto-applies `@ObservableProperty` to stored `var` properties
/// (skipping `let` properties and those already marked with `@Child`).
///
/// As an `ExtensionMacro`, adds `Observable` protocol conformance.
public struct StateObservableMacro: MemberMacro, MemberAttributeMacro {
    // MARK: - MemberMacro (synthesize observation members)

    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let identified = declaration.asProtocol(NamedDeclSyntax.self) else {
            return []
        }

        let parentName = identified.name
        let observableId: DeclSyntax =
            """
            internal let observableId = ObservableId()
            """
        let registrar: DeclSyntax =
            """
      @ObservationIgnored private var _registrar = Observation.ObservationRegistrar()
      """

        let access: DeclSyntax =
            """
      internal nonisolated func access<Member>(
          keyPath: KeyPath<\(parentName), Member>
      ) {
        _registrar.access(self, keyPath: keyPath)
      }
      """

        let withMutation: DeclSyntax =
            """
      internal nonisolated func withMutation<Member, MutationResult>(
          keyPath: KeyPath<\(parentName), Member>,
          _ mutation: () throws -> MutationResult
      ) rethrows -> MutationResult {
        try _registrar.withMutation(of: self, keyPath: keyPath, mutation)
      }
      """
        return [
            observableId,
            registrar,
            access,
            withMutation
        ]
    }

    // MARK: - MemberAttributeMacro (auto-apply @ObservableProperty)

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [SwiftSyntax.AttributeSyntax] {
        guard member.isObservableStoredProperty, !member.isLetProperty else {
            return []
        }
        if member.as(VariableDeclSyntax.self)?.hasMacroApplication("Child") ?? false {
            return []
        }
        return [
            AttributeSyntax(
                attributeName: IdentifierTypeSyntax(
                    name: .identifier("ObservableProperty")
                )
            )
        ]
    }
}

extension StateObservableMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        [try ExtensionDeclSyntax("extension \(type): Observable {}")]
    }
}

// MARK: - Syntax Helpers

extension DeclSyntaxProtocol {
    /// Returns `true` for stored `var` properties (excluding `_registrar` and `@Child`-annotated ones).
    var isObservableStoredProperty: Bool {
        if let property = self.as(VariableDeclSyntax.self),
           let binding = property.bindings.first,
           let identifier = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier,
           identifier.text != "_registrar",
           binding.accessorBlock == nil,
           !property.hasMacroApplication("Child"),
           !self.isLetProperty {
            return true
        }

        return false
    }

    var isLetProperty: Bool {
        if
            let property = self.as(VariableDeclSyntax.self),
            property.bindingSpecifier.tokenKind == .keyword(.let)
        {
            return true
        }
        return false
    }
}

extension VariableDeclSyntax {
    /// Checks if this variable declaration has a specific macro attribute applied.
    func hasMacroApplication(_ name: String) -> Bool {
        for attribute in attributes {
            switch attribute {
            case .attribute(let attr):
                if attr.attributeName.tokens(viewMode: .all).map({ $0.tokenKind }) == [.identifier(name)] {
                    return true
                }
            default:
                break
            }
        }
        return false
    }
}

extension DeclModifierListSyntax {
    /// Replaces access-level modifiers with `private` for backing storage generation.
    func privatePrefixed(_ prefix: String) -> DeclModifierListSyntax {
        let modifier = DeclModifierSyntax(name: "private", trailingTrivia: .space)
        return [modifier]
            + filter {
                switch $0.name.tokenKind {
                case .keyword(let keyword):
                    switch keyword {
                    case .fileprivate, .private, .internal, .public, .package:
                        return false
                    default:
                        return true
                    }
                default:
                    return true
                }
            }
    }

    init(keyword: Keyword) {
        self.init([DeclModifierSyntax(name: .keyword(keyword))])
    }
}
extension PatternBindingListSyntax {
    /// Prefixes binding identifiers (e.g. `count` -> `_count`) for backing storage.
    func privatePrefixed(_ prefix: String) -> PatternBindingListSyntax {
        var bindings = self.map { $0 }
        for index in 0..<bindings.count {
            let binding = bindings[index]
            if let identifier = binding.pattern.as(IdentifierPatternSyntax.self) {
                bindings[index] = PatternBindingSyntax(
                    leadingTrivia: binding.leadingTrivia,
                    pattern: IdentifierPatternSyntax(
                        leadingTrivia: identifier.leadingTrivia,
                        identifier: identifier.identifier.privatePrefixed(prefix),
                        trailingTrivia: identifier.trailingTrivia
                    ),
                    typeAnnotation: binding.typeAnnotation,
                    initializer: binding.initializer,
                    accessorBlock: binding.accessorBlock,
                    trailingComma: binding.trailingComma,
                    trailingTrivia: binding.trailingTrivia
                )
            }
        }

        return PatternBindingListSyntax(bindings)
    }
}

extension TokenSyntax {
    /// Prepends a prefix to an identifier token (e.g. `_` prefix for backing fields).
    func privatePrefixed(_ prefix: String) -> TokenSyntax {
        switch tokenKind {
        case .identifier(let identifier):
            return TokenSyntax(
                .identifier(prefix + identifier),
                leadingTrivia: leadingTrivia,
                trailingTrivia: trailingTrivia,
                presence: presence
            )
        default:
            return self
        }
    }
}
