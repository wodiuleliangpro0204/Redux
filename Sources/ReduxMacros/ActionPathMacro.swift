//
//  ActionPathMacro.swift
//  ReduxMacro
//
//  Created by Zhixin Du on 2025/12/01.
//

import SwiftCompilerPlugin
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

/// Implementation of the `@ActionPath` macro.
///
/// Generates an `AllActionPaths` struct containing an `ActionPath` computed property
/// for each enum case, enabling type-safe bidirectional action routing.
///
/// Handles three case patterns:
/// - No associated values -> `ActionPath<Enum, Void>`
/// - Single unlabeled value -> `ActionPath<Enum, ValueType>`
/// - Multiple/labeled values -> `ActionPath<Enum, (Types...)>`
public struct ActionPathMacro: ExtensionMacro, MemberMacro {
    // MARK: - MemberMacro (generate AllActionPaths struct)

    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let enumDecl = declaration.as(EnumDeclSyntax.self) else {
            throw MacroError.notAnEnum
        }

        let enumName = enumDecl.name.text
        let cases = try extractCases(from: enumDecl)

        let allCasePathsDecl = try generateAllActionPaths(
            enumName: enumName,
            cases: cases
        )

        return [allCasePathsDecl]
    }
    // MARK: - ExtensionMacro (add ActionPathable conformance)

    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard declaration.as(EnumDeclSyntax.self) != nil else {
            throw MacroError.notAnEnum
        }
        let extensionDecl: DeclSyntax =
            """
            extension \(raw: type): ActionPathable {
                static var allActionPaths: AllActionPaths { AllActionPaths() }
            }
            """

        return [extensionDecl.cast(ExtensionDeclSyntax.self)]
    }

    private static func extractCases(from enumDecl: EnumDeclSyntax) throws -> [EnumCase] {
        var cases: [EnumCase] = []

        for member in enumDecl.memberBlock.members {
            guard let caseDecl = member.decl.as(EnumCaseDeclSyntax.self) else {
                continue
            }

            for element in caseDecl.elements {
                let caseName = element.name.text

                let associatedValues: [AssociatedValue]
                if let params = element.parameterClause?.parameters {
                    associatedValues = params.map { param in
                        let typeText = "\(param.type)".filter { !$0.isWhitespace }
                        return AssociatedValue(
                            label: param.firstName?.text,
                            type: typeText
                        )
                    }
                } else {
                    associatedValues = []
                }

                cases.append(EnumCase(
                    name: caseName,
                    associatedValues: associatedValues
                ))
            }
        }

        return cases
    }

    private static func generateAllActionPaths(
        enumName: String,
        cases: [EnumCase]
    ) throws -> DeclSyntax {
        var properties: [DeclSyntax] = []

        for enumCase in cases {
            let property = generateCasePathProperty(
                enumName: enumName,
                enumCase: enumCase
            )
            properties.append(property)
        }
        let structDecl = try StructDeclSyntax("struct AllActionPaths") {
            for property in properties {
                property
            }
        }
        return .init(structDecl)
    }

    private static func generateCasePathProperty(
        enumName: String,
        enumCase: EnumCase
    ) -> DeclSyntax {
        let caseName = enumCase.name
        let associatedValues = enumCase.associatedValues
        if associatedValues.isEmpty {
            return """
            var \(raw: caseName): ActionPath<\(raw: enumName), Void> {
                ActionPath(
                    embed: { .\(raw: caseName) },
                    extract: {
                        guard case .\(raw: caseName) = $0 else { return nil }
                        return ()
                    }
                )
            }
            """
        } else if associatedValues.count == 1 && associatedValues[0].label == nil {
            let valueType = associatedValues[0].type
            return """
            var \(raw: caseName): ActionPath<\(raw: enumName), \(raw: valueType)> {
                ActionPath(
                    embed: { .\(raw: caseName)($0) },
                    extract: {
                        guard case let .\(raw: caseName)(value) = $0 else { return nil }
                        return value
                    }
                )
            }
            """
        } else {
            let tupleType = associatedValues.map { $0.type }.joined(separator: ", ")
            let tuplePattern = associatedValues.enumerated().map { "v\($0.offset)" }.joined(separator: ", ")
            let embedParams = associatedValues.enumerated()
                .map { index, value in
                    if let label = value.label {
                        return "\(label): $0.\(index)"
                    } else {
                        return "$0.\(index)"
                    }
                }
                .joined(separator: ", ")

            return """
            var \(raw: caseName): ActionPath<\(raw: enumName), (\(raw: tupleType))> {
                ActionPath(
                    embed: { .\(raw: caseName)(\(raw: embedParams)) },
                    extract: {
                        guard case let .\(raw: caseName)(\(raw: tuplePattern)) = $0 else { return nil }
                        return (\(raw: tuplePattern))
                    }
                )
            }
            """
        }
    }
}

/// Intermediate representation of a parsed enum case for code generation.
struct EnumCase {
    let name: String
    let associatedValues: [AssociatedValue]
}

struct AssociatedValue {
    let label: String?
    let type: String
}

enum MacroError: Error, CustomStringConvertible {
    case notAnEnum

    var description: String {
        switch self {
        case .notAnEnum:
            return "@ActionPathable can only be applied to enums"
        }
    }
}
