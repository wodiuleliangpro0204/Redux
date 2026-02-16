//
//  BindingTests.swift
//  Redux
//

@testable import Redux
import SwiftUI
import XCTest

@MainActor
final class BindingTests: XCTestCase {

    // MARK: - Test fixtures

    struct BindState: Observable, Sendable, Equatable {
        var name: String = "initial"
        var count: Int = 0
        var optional: String? = "hello"
    }

    enum BindAction: Sendable, BindableAction {
        case binding(BindingAction<BindState>)
        case increment
    }

    struct BindReducer: Reducer {
        typealias State = BindState
        typealias Action = BindAction

        func reduce(_ state: inout BindState, action: BindAction) -> Effect<BindAction> {
            switch action {
            case .binding(let action):
                action.apply(to: &state)
                return .none
            case .increment:
                state.count += 1
                return .none
            }
        }
    }

    // MARK: - BindingAction.apply

    func testBindingAction_AppliesValueToState() {
        var state = BindState()
        let action = BindingAction<BindState>(keyPath: \.name, value: "updated")

        action.apply(to: &state)

        XCTAssertEqual(state.name, "updated")
    }

    func testBindingAction_AppliesIntValueToState() {
        var state = BindState()
        let action = BindingAction<BindState>(keyPath: \.count, value: 42)

        action.apply(to: &state)

        XCTAssertEqual(state.count, 42)
    }

    // MARK: - BindingAction pattern matching (~=)

    func testBindingAction_PatternMatching_Matches() {
        let action = BindingAction<BindState>(keyPath: \.name, value: "test")
        let matches = (\BindState.name ~= action)
        XCTAssertTrue(matches)
    }

    func testBindingAction_PatternMatching_DoesNotMatch() {
        let action = BindingAction<BindState>(keyPath: \.name, value: "test")
        let matches = (\BindState.count ~= action)
        XCTAssertFalse(matches)
    }

    // MARK: - Store.binding

    func testStoreBinding_ReadsStateValue() {
        let store = Store(
            initialState: BindState(name: "hello"),
            reducer: BindReducer(),
            dependencies: DependencyContainer()
        )

        let binding = store.binding(\.name)
        XCTAssertEqual(binding.wrappedValue, "hello")
    }

    func testStoreBinding_WriteSendsBindingAction() {
        let store = Store(
            initialState: BindState(name: "hello"),
            reducer: BindReducer(),
            dependencies: DependencyContainer()
        )

        let binding = store.binding(\.name)
        binding.wrappedValue = "world"

        XCTAssertEqual(store.state.name, "world")
    }

    func testStoreBinding_MultipleWrites() {
        let store = Store(
            initialState: BindState(count: 0),
            reducer: BindReducer(),
            dependencies: DependencyContainer()
        )

        let binding = store.binding(\.count)
        binding.wrappedValue = 10
        binding.wrappedValue = 20
        binding.wrappedValue = 30

        XCTAssertEqual(store.state.count, 30)
    }

    // MARK: - Binding.isPresented

    func testIsPresented_NonNil_ReturnsTrue() {
        let store = Store(
            initialState: BindState(optional: "hello"),
            reducer: BindReducer(),
            dependencies: DependencyContainer()
        )

        let optionalBinding = store.binding(\.optional)
        let presented = optionalBinding.isPresented()

        XCTAssertTrue(presented.wrappedValue)
    }

    func testIsPresented_Nil_ReturnsFalse() {
        let store = Store(
            initialState: BindState(optional: nil),
            reducer: BindReducer(),
            dependencies: DependencyContainer()
        )

        let optionalBinding = store.binding(\.optional)
        let presented = optionalBinding.isPresented()

        XCTAssertFalse(presented.wrappedValue)
    }

    func testIsPresented_SetFalse_NilsOutValue() {
        let store = Store(
            initialState: BindState(optional: "hello"),
            reducer: BindReducer(),
            dependencies: DependencyContainer()
        )

        let optionalBinding = store.binding(\.optional)
        let presented = optionalBinding.isPresented()

        presented.wrappedValue = false

        XCTAssertNil(store.state.optional)
    }
}
