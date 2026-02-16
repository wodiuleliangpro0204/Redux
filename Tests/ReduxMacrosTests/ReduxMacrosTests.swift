//
//  ReduxMacrosTests.swift
//  Redux
//
//  Created by Zhixin Du on 2025/12/12.
//

import ReduxMacros
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import XCTest

@MainActor let testMacros: [String: Macro.Type] = [
    "ActionPath": ActionPathMacro.self
]

final class ActionPathMacroTests: XCTestCase {
    let macros: [String: Macro.Type] = [
        "ActionPath": ActionPathMacro.self
    ]

    func testActionPathMacro_NoAssociatedValue() throws {
        assertMacroExpansion(
            """
            @ActionPath
            enum AppAction {
                case didLoad
                case save
            }
            """,
            expandedSource:
                """
            enum AppAction {
                case didLoad
                case save

                struct AllActionPaths {
                    var didLoad: ActionPath<AppAction, Void> {
                        ActionPath(
                            embed: {
                                .didLoad
                            },
                            extract: {
                                guard case .didLoad = $0 else {
                                    return nil
                                }
                                return ()
                            }
                        )
                    }
                    var save: ActionPath<AppAction, Void> {
                        ActionPath(
                            embed: {
                                .save
                            },
                            extract: {
                                guard case .save = $0 else {
                                    return nil
                                }
                                return ()
                            }
                        )
                    }
                }
            }

            extension AppAction: ActionPathable {
                static var allActionPaths: AllActionPaths {
                    AllActionPaths()
                }
            }
            """,
            macros: macros
        )
    }

    func testActionPathMacro_SingleUnnamedAssociatedValue() throws {
        assertMacroExpansion(
            """
            @ActionPath
            enum AppAction {
                case child(ChildAction)
            }
            """,
            expandedSource:
                """
            enum AppAction {
                case child(ChildAction)

                struct AllActionPaths {
                    var child: ActionPath<AppAction, ChildAction> {
                        ActionPath(
                            embed: {
                                .child($0)
                            },
                            extract: {
                                guard case let .child(value) = $0 else {
                                    return nil
                                }
                                return value
                            }
                        )
                    }
                }
            }

            extension AppAction: ActionPathable {
                static var allActionPaths: AllActionPaths {
                    AllActionPaths()
                }
            }
            """,
            macros: macros
        )
    }

    func testActionPathMacro_MultipleAssociatedValues() throws {
        assertMacroExpansion(
            """
            @ActionPath
            enum AppAction {
                case updateProfile(name: String, age: Int)
            }
            """,
            expandedSource:
                """
            enum AppAction {
                case updateProfile(name: String, age: Int)

                struct AllActionPaths {
                    var updateProfile: ActionPath<AppAction, (String, Int)> {
                        ActionPath(
                            embed: {
                                .updateProfile(name: $0.0, age: $0.1)
                            },
                            extract: {
                                guard case let .updateProfile(v0, v1) = $0 else {
                                    return nil
                                }
                                return (v0, v1)
                            }
                        )
                    }
                }
            }

            extension AppAction: ActionPathable {
                static var allActionPaths: AllActionPaths {
                    AllActionPaths()
                }
            }
            """,
            macros: macros
        )
    }
}

final class StateObservableMacroTests: XCTestCase {
    let macros: [String: Macro.Type] = [
        "StateObservable": StateObservableMacro.self,
        "ObservableProperty": ObservablePropertyMacro.self
    ]

    func testStateObservableMacro_BasicProperties() throws {
        assertMacroExpansion(
            """
            @StateObservable
            struct AppState {
                var count: Int
            }
            """,
            expandedSource:
                """
            struct AppState {
                var count: Int {
                    @storageRestrictions(initializes: _count)
                    init(initialValue) {
                        _count = initialValue
                    }
                    get {
                        access(keyPath: \\.count)
                        return _count
                    }
                    set {
                        if _isEqual(_count, newValue) {
                            return
                        }
                        withMutation(keyPath: \\.count) {
                            _count = newValue
                        }
                    }
                    _modify {
                        access(keyPath: \\.count)
                        _registrar.willSet(self, keyPath: \\.count)
                        defer {
                            _registrar.didSet(self, keyPath: \\.count)
                        }
                        yield &_count
                    }
                }

                @ObservationIgnored
                private var _count: Int

                internal let observableId = ObservableId()

                @ObservationIgnored private var _registrar = Observation.ObservationRegistrar()

                internal nonisolated func access<Member>(
                    keyPath: KeyPath<AppState , Member>
                ) {
                  _registrar.access(self, keyPath: keyPath)
                }

                internal nonisolated func withMutation<Member, MutationResult>(
                    keyPath: KeyPath<AppState , Member>,
                    _ mutation: () throws -> MutationResult
                ) rethrows -> MutationResult {
                  try _registrar.withMutation(of: self, keyPath: keyPath, mutation)
                }
            }

            extension AppState: Observable {
            }
            """,
            macros: macros
        )
    }

    func testObservablePropertyMacro_Expansion() throws {
        assertMacroExpansion(
            """
            struct AppState {
                @ObservableProperty
                var value: String = "test"
            }
            """,
            expandedSource:
                """
            struct AppState {
                var value: String {
                    @storageRestrictions(initializes: _value)
                    init(initialValue) {
                        _value = initialValue
                    }
                    get {
                        access(keyPath: \\.value)
                        return _value
                    }
                    set {
                        if _isEqual(_value, newValue) {
                            return
                        }
                        withMutation(keyPath: \\.value) {
                            _value = newValue
                        }
                    }
                    _modify {
                        access(keyPath: \\.value)
                        _registrar.willSet(self, keyPath: \\.value)
                        defer {
                            _registrar.didSet(self, keyPath: \\.value)
                        }
                        yield &_value
                    }
                }

                @ObservationIgnored
                private var _value: String  = "test"
            }
            """,
            macros: ["ObservableProperty": ObservablePropertyMacro.self]
        )
    }
}

final class ChildMacroTests: XCTestCase {
    let macros: [String: Macro.Type] = [
        "Child": ChildMacro.self
    ]

    func testChildMacro_NonOptionalProperty() throws {
        assertMacroExpansion(
            """
            struct AppState {
                @Child var child: ChildState
            }
            """,
            expandedSource:
                """
            struct AppState {
                var child: ChildState {
                    @storageRestrictions(initializes: _child)
                    init(initialValue) {
                        _child = initialValue
                    }
                    get {
                        access(keyPath: \\.child)
                        return _child
                    }
                    set {
                        if _isEqual(_child, newValue) {
                        return
                        }
                        if _child.observableId == newValue.observableId {
                            _child = newValue
                        } else {
                            withMutation(keyPath: \\.child) {
                                _child = newValue
                            }
                        }
                    }
                }

                @ObservationIgnored
                private var _child: ChildState
            }
            """,
            macros: macros
        )
    }

    func testChildMacro_OptionalProperty() throws {
        assertMacroExpansion(
            """
            struct AppState {
                @Child var child: ChildState?
            }
            """,
            expandedSource:
                """
            struct AppState {
                var child: ChildState? {
                    @storageRestrictions(initializes: _child)
                    init(initialValue) {
                        _child = initialValue
                    }
                    get {
                        access(keyPath: \\.child)
                        return _child
                    }
                    set {
                        if _isEqual(_child, newValue) {
                        return
                        }
                        if _child?.observableId == newValue?.observableId {
                            _child = newValue
                        } else {
                            withMutation(keyPath: \\.child) {
                                _child = newValue
                            }
                        }
                    }
                }

                @ObservationIgnored
                private var _child: ChildState?
            }
            """,
            macros: macros
        )
    }
}

final class ReducerMacroTests: XCTestCase {
    let macros: [String: Macro.Type] = [
        "Reducer": ReducerMacro.self
    ]

    func testReducerMacro_Struct() throws {
        assertMacroExpansion(
            """
            @Reducer
            struct MyFeature {
                struct State {}
                enum Action {}
                var body: some Reducer<State, Action> {
                    EmptyReducer()
                }
            }
            """,
            expandedSource:
                """
            struct MyFeature {
                @StateObservable
                struct State {}
                @ActionPath
                enum Action {}
                @MainActor
                var body: some Reducer<State, Action> {
                    EmptyReducer()
                }
            }

            @MainActor
            extension MyFeature: Reducer {
            }
            """,
            macros: macros
        )
    }

    func testReducerMacro_Class() throws {
        assertMacroExpansion(
            """
            @Reducer
            class MyFeature {
                struct State {}
                enum Action {}
                var body: some Reducer<State, Action> {
                    EmptyReducer()
                }
            }
            """,
            expandedSource:
                """
            class MyFeature {
                @StateObservable
                struct State {}
                @ActionPath
                enum Action {}
                @MainActor
                var body: some Reducer<State, Action> {
                    EmptyReducer()
                }
            }

            @MainActor
            extension MyFeature: Reducer {
            }
            """,
            macros: macros
        )
    }

    func testReducerMacro_DoesNotAnnotateNonStateStructs() throws {
        assertMacroExpansion(
            """
            @Reducer
            struct MyFeature {
                struct State {}
                struct Helper {}
                enum Action {}
                var body: some Reducer<State, Action> {
                    EmptyReducer()
                }
            }
            """,
            expandedSource:
                """
            struct MyFeature {
                @StateObservable
                struct State {}
                struct Helper {}
                @ActionPath
                enum Action {}
                @MainActor
                var body: some Reducer<State, Action> {
                    EmptyReducer()
                }
            }

            @MainActor
            extension MyFeature: Reducer {
            }
            """,
            macros: macros
        )
    }

    func testReducerMacro_DoesNotAnnotateNonActionEnums() throws {
        assertMacroExpansion(
            """
            @Reducer
            struct MyFeature {
                struct State {}
                enum Action {}
                enum OtherEnum { case a }
                var body: some Reducer<State, Action> {
                    EmptyReducer()
                }
            }
            """,
            expandedSource:
                """
            struct MyFeature {
                @StateObservable
                struct State {}
                @ActionPath
                enum Action {}
                enum OtherEnum { case a\(" ")
            }
                @MainActor
                var body: some Reducer<State, Action> {
                    EmptyReducer()
                }
            }

            @MainActor
            extension MyFeature: Reducer {
            }
            """,
            macros: macros
        )
    }
}

// MARK: - Additional ActionPath tests

final class ActionPathMacroAdditionalTests: XCTestCase {
    let macros: [String: Macro.Type] = [
        "ActionPath": ActionPathMacro.self
    ]

    func testActionPathMacro_MixedCases() throws {
        assertMacroExpansion(
            """
            @ActionPath
            enum Action {
                case tap
                case child(ChildAction)
                case update(name: String, age: Int)
            }
            """,
            expandedSource:
                """
            enum Action {
                case tap
                case child(ChildAction)
                case update(name: String, age: Int)

                struct AllActionPaths {
                    var tap: ActionPath<Action, Void> {
                        ActionPath(
                            embed: {
                                .tap
                            },
                            extract: {
                                guard case .tap = $0 else {
                                    return nil
                                }
                                return ()
                            }
                        )
                    }
                    var child: ActionPath<Action, ChildAction> {
                        ActionPath(
                            embed: {
                                .child($0)
                            },
                            extract: {
                                guard case let .child(value) = $0 else {
                                    return nil
                                }
                                return value
                            }
                        )
                    }
                    var update: ActionPath<Action, (String, Int)> {
                        ActionPath(
                            embed: {
                                .update(name: $0.0, age: $0.1)
                            },
                            extract: {
                                guard case let .update(v0, v1) = $0 else {
                                    return nil
                                }
                                return (v0, v1)
                            }
                        )
                    }
                }
            }

            extension Action: ActionPathable {
                static var allActionPaths: AllActionPaths {
                    AllActionPaths()
                }
            }
            """,
            macros: macros
        )
    }

    func testActionPathMacro_SingleCase() throws {
        assertMacroExpansion(
            """
            @ActionPath
            enum Action {
                case only
            }
            """,
            expandedSource:
                """
            enum Action {
                case only

                struct AllActionPaths {
                    var only: ActionPath<Action, Void> {
                        ActionPath(
                            embed: {
                                .only
                            },
                            extract: {
                                guard case .only = $0 else {
                                    return nil
                                }
                                return ()
                            }
                        )
                    }
                }
            }

            extension Action: ActionPathable {
                static var allActionPaths: AllActionPaths {
                    AllActionPaths()
                }
            }
            """,
            macros: macros
        )
    }
}

// MARK: - Additional StateObservable tests

final class StateObservableMacroAdditionalTests: XCTestCase {
    let macros: [String: Macro.Type] = [
        "StateObservable": StateObservableMacro.self,
        "ObservableProperty": ObservablePropertyMacro.self
    ]

    func testStateObservable_LetPropertiesAreSkipped() throws {
        assertMacroExpansion(
            """
            @StateObservable
            struct AppState {
                let id: String
                var count: Int
            }
            """,
            expandedSource:
                """
            struct AppState {
                let id: String
                var count: Int {
                    @storageRestrictions(initializes: _count)
                    init(initialValue) {
                        _count = initialValue
                    }
                    get {
                        access(keyPath: \\.count)
                        return _count
                    }
                    set {
                        if _isEqual(_count, newValue) {
                            return
                        }
                        withMutation(keyPath: \\.count) {
                            _count = newValue
                        }
                    }
                    _modify {
                        access(keyPath: \\.count)
                        _registrar.willSet(self, keyPath: \\.count)
                        defer {
                            _registrar.didSet(self, keyPath: \\.count)
                        }
                        yield &_count
                    }
                }

                @ObservationIgnored
                private var _count: Int

                internal let observableId = ObservableId()

                @ObservationIgnored private var _registrar = Observation.ObservationRegistrar()

                internal nonisolated func access<Member>(
                    keyPath: KeyPath<AppState , Member>
                ) {
                  _registrar.access(self, keyPath: keyPath)
                }

                internal nonisolated func withMutation<Member, MutationResult>(
                    keyPath: KeyPath<AppState , Member>,
                    _ mutation: () throws -> MutationResult
                ) rethrows -> MutationResult {
                  try _registrar.withMutation(of: self, keyPath: keyPath, mutation)
                }
            }

            extension AppState: Observable {
            }
            """,
            macros: macros
        )
    }

    func testStateObservable_ChildPropertiesAreSkipped() throws {
        assertMacroExpansion(
            """
            @StateObservable
            struct AppState {
                @Child var child: ChildState
                var count: Int
            }
            """,
            expandedSource:
                """
            struct AppState {
                @Child var child: ChildState
                var count: Int {
                    @storageRestrictions(initializes: _count)
                    init(initialValue) {
                        _count = initialValue
                    }
                    get {
                        access(keyPath: \\.count)
                        return _count
                    }
                    set {
                        if _isEqual(_count, newValue) {
                            return
                        }
                        withMutation(keyPath: \\.count) {
                            _count = newValue
                        }
                    }
                    _modify {
                        access(keyPath: \\.count)
                        _registrar.willSet(self, keyPath: \\.count)
                        defer {
                            _registrar.didSet(self, keyPath: \\.count)
                        }
                        yield &_count
                    }
                }

                @ObservationIgnored
                private var _count: Int

                internal let observableId = ObservableId()

                @ObservationIgnored private var _registrar = Observation.ObservationRegistrar()

                internal nonisolated func access<Member>(
                    keyPath: KeyPath<AppState , Member>
                ) {
                  _registrar.access(self, keyPath: keyPath)
                }

                internal nonisolated func withMutation<Member, MutationResult>(
                    keyPath: KeyPath<AppState , Member>,
                    _ mutation: () throws -> MutationResult
                ) rethrows -> MutationResult {
                  try _registrar.withMutation(of: self, keyPath: keyPath, mutation)
                }
            }

            extension AppState: Observable {
            }
            """,
            macros: macros
        )
    }

    func testStateObservable_MultipleProperties() throws {
        assertMacroExpansion(
            """
            @StateObservable
            struct AppState {
                var name: String
                var age: Int
            }
            """,
            expandedSource:
                """
            struct AppState {
                var name: String {
                    @storageRestrictions(initializes: _name)
                    init(initialValue) {
                        _name = initialValue
                    }
                    get {
                        access(keyPath: \\.name)
                        return _name
                    }
                    set {
                        if _isEqual(_name, newValue) {
                            return
                        }
                        withMutation(keyPath: \\.name) {
                            _name = newValue
                        }
                    }
                    _modify {
                        access(keyPath: \\.name)
                        _registrar.willSet(self, keyPath: \\.name)
                        defer {
                            _registrar.didSet(self, keyPath: \\.name)
                        }
                        yield &_name
                    }
                }

                @ObservationIgnored
                private var _name: String
                var age: Int {
                    @storageRestrictions(initializes: _age)
                    init(initialValue) {
                        _age = initialValue
                    }
                    get {
                        access(keyPath: \\.age)
                        return _age
                    }
                    set {
                        if _isEqual(_age, newValue) {
                            return
                        }
                        withMutation(keyPath: \\.age) {
                            _age = newValue
                        }
                    }
                    _modify {
                        access(keyPath: \\.age)
                        _registrar.willSet(self, keyPath: \\.age)
                        defer {
                            _registrar.didSet(self, keyPath: \\.age)
                        }
                        yield &_age
                    }
                }

                @ObservationIgnored
                private var _age: Int

                internal let observableId = ObservableId()

                @ObservationIgnored private var _registrar = Observation.ObservationRegistrar()

                internal nonisolated func access<Member>(
                    keyPath: KeyPath<AppState , Member>
                ) {
                  _registrar.access(self, keyPath: keyPath)
                }

                internal nonisolated func withMutation<Member, MutationResult>(
                    keyPath: KeyPath<AppState , Member>,
                    _ mutation: () throws -> MutationResult
                ) rethrows -> MutationResult {
                  try _registrar.withMutation(of: self, keyPath: keyPath, mutation)
                }
            }

            extension AppState: Observable {
            }
            """,
            macros: macros
        )
    }
}

// MARK: - ObservableProperty additional tests

final class ObservablePropertyAdditionalTests: XCTestCase {

    func testObservableProperty_TypeOnlyNoInitializer() throws {
        assertMacroExpansion(
            """
            struct AppState {
                @ObservableProperty
                var value: String
            }
            """,
            expandedSource:
                """
            struct AppState {
                var value: String {
                    @storageRestrictions(initializes: _value)
                    init(initialValue) {
                        _value = initialValue
                    }
                    get {
                        access(keyPath: \\.value)
                        return _value
                    }
                    set {
                        if _isEqual(_value, newValue) {
                            return
                        }
                        withMutation(keyPath: \\.value) {
                            _value = newValue
                        }
                    }
                    _modify {
                        access(keyPath: \\.value)
                        _registrar.willSet(self, keyPath: \\.value)
                        defer {
                            _registrar.didSet(self, keyPath: \\.value)
                        }
                        yield &_value
                    }
                }

                @ObservationIgnored
                private var _value: String
            }
            """,
            macros: ["ObservableProperty": ObservablePropertyMacro.self]
        )
    }

    func testObservableProperty_InferredTypeFromInitializer() throws {
        assertMacroExpansion(
            """
            struct AppState {
                @ObservableProperty
                var value = 42
            }
            """,
            expandedSource:
                """
            struct AppState {
                var value {
                    @storageRestrictions(initializes: _value )
                    init(initialValue) {
                        _value  = initialValue
                    }
                    get {
                        access(keyPath: \\.value )
                        return _value
                    }
                    set {
                        if _isEqual(_value , newValue) {
                            return
                        }
                        withMutation(keyPath: \\.value ) {
                            _value  = newValue
                        }
                    }
                    _modify {
                        access(keyPath: \\.value )
                        _registrar.willSet(self, keyPath: \\.value )
                        defer {
                            _registrar.didSet(self, keyPath: \\.value )
                        }
                        yield &_value
                    }
                }

                @ObservationIgnored
                private var _value = 42
            }
            """,
            macros: ["ObservableProperty": ObservablePropertyMacro.self]
        )
    }
}

// MARK: - Child macro additional tests

final class ChildMacroAdditionalTests: XCTestCase {
    let macros: [String: Macro.Type] = [
        "Child": ChildMacro.self
    ]

    func testChildMacro_WithInitializer() throws {
        assertMacroExpansion(
            """
            struct AppState {
                @Child var child: ChildState = ChildState()
            }
            """,
            expandedSource:
                """
            struct AppState {
                var child: ChildState {
                    @storageRestrictions(initializes: _child)
                    init(initialValue) {
                        _child = initialValue
                    }
                    get {
                        access(keyPath: \\.child)
                        return _child
                    }
                    set {
                        if _isEqual(_child, newValue) {
                        return
                        }
                        if _child.observableId == newValue.observableId {
                            _child = newValue
                        } else {
                            withMutation(keyPath: \\.child) {
                                _child = newValue
                            }
                        }
                    }
                }

                @ObservationIgnored
                private var _child: ChildState  = ChildState()
            }
            """,
            macros: macros
        )
    }
}
