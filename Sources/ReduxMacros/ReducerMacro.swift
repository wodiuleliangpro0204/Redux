//
//  ReducerMacro.swift
//  Redux
//
//  Created by Zhixin Du on 2025/12/12.
//

import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

/// Implementation of the `@Reducer` macro.
///
/// As a `MemberAttributeMacro`, it attaches:
/// - `@StateObservable` to the nested `State` struct
/// - `@ActionPath` to the nested `Action` enum
/// - `@MainActor` to the `body` property
///
/// As an `ExtensionMacro`, it generates a `Reducer` protocol conformance extension.
public struct ReducerMacro: MemberAttributeMacro, ExtensionMacro {
    // MARK: - MemberAttributeMacro

    /// Attaches appropriate attributes to the `State`, `Action`, and `body` members.
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingAttributesFor member: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AttributeSyntax] {
        if let structDecl = member.as(StructDeclSyntax.self) {
            if structDecl.name.text == "State" {
                return ["@StateObservable"]
            }
        }
        if let enumDecl = member.as(EnumDeclSyntax.self) {
            if enumDecl.name.text == "Action" {
                return ["@ActionPath"]
            }
        }
        if let varDecl = member.as(VariableDeclSyntax.self),
           let binding = varDecl.bindings.first,
           let identPattern = binding.pattern.as(IdentifierPatternSyntax.self),
           identPattern.identifier.text == "body" {
            return ["@MainActor"]
        }

        return []
    }

    // MARK: - ExtensionMacro

    /// Generates `extension TypeName: Reducer {}` with `@MainActor` isolation.
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        let typeName: String
        if let structDecl = declaration.as(StructDeclSyntax.self) {
            typeName = structDecl.name.text
        } else if let classDecl = declaration.as(ClassDeclSyntax.self) {
            typeName = classDecl.name.text
        } else if let actorDecl = declaration.as(ActorDeclSyntax.self) {
            typeName = actorDecl.name.text
        } else {
            return []
        }

        let extensionDecl: DeclSyntax =
            """
            @MainActor
            extension \(raw: typeName): Reducer {}
            """

        return [extensionDecl.cast(ExtensionDeclSyntax.self)]
    }
}

enum ReducerMacroError: Error, CustomStringConvertible {
    case notAValidType

    var description: String {
        switch self {
        case .notAValidType:
            return "@Reducer can only be applied to struct, class, or actor types"
        }
    }
}
