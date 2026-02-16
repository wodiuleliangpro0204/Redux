//
//  StoreScopeTests.swift
//  Redux
//

@testable import Redux
import ReduxMacro
import XCTest

// MARK: - Test fixtures (plain Observable, no macros to avoid init issues)

private struct ScopeParentState: Observable, Sendable {
    var childValue: Int = 0
    var optionalChildValue: Int?
    var list: IdentifiedArray<ScopeListItem> = IdentifiedArray()
}

private struct ScopeListItem: Observable, Identifiable, Sendable, Equatable {
    let id: UUID
    var name: String

    init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
    }
}

@ActionPath
private enum ScopeParentAction: Sendable {
    case child(ScopeChildAction)
    case optionalChild(ScopeChildAction)
    case listItem(IdentifiedAction<UUID, ScopeChildAction>)
    case setOptionalChild(Int?)
    case addListItem(ScopeListItem)
}

private enum ScopeChildAction: Sendable {
    case increment
    case decrement
}

// Child state used for scope targets
private struct ScopeChildState: Observable, Sendable {
    var value: Int = 0
}

private struct ScopeParentReducer: Reducer {
    typealias State = ScopeParentState
    typealias Action = ScopeParentAction

    func reduce(_ state: inout ScopeParentState, action: ScopeParentAction) -> Effect<ScopeParentAction> {
        switch action {
        case .child(.increment):
            state.childValue += 1
            return .none
        case .child(.decrement):
            state.childValue -= 1
            return .none
        case .optionalChild(.increment):
            if let v = state.optionalChildValue {
                state.optionalChildValue = v + 1
            }
            return .none
        case .optionalChild(.decrement):
            if let v = state.optionalChildValue {
                state.optionalChildValue = v - 1
            }
            return .none
        case .listItem:
            return .none
        case .setOptionalChild(let val):
            state.optionalChildValue = val
            return .none
        case .addListItem(let item):
            state.list.append(item)
            return .none
        }
    }
}

@MainActor
final class StoreScopeTests: XCTestCase {
    var dependencies: DependencyContainer!

    override func setUp() async throws {
        dependencies = .init()
    }

    // MARK: - Basic scope (closure-based, internal API)

    func testScope_ClosureBased_ReadsChildState() {
        let store = Store(
            initialState: ScopeParentState(childValue: 5),
            reducer: ScopeParentReducer(),
            dependencies: dependencies
        )

        let childStore = store.scope(
            state: { ScopeChildState(value: $0.childValue) },
            action: { ScopeParentAction.child($0) }
        )

        XCTAssertEqual(childStore.state.value, 5)
    }

    func testScope_ClosureBased_ChildActionBubblesToParent() {
        let store = Store(
            initialState: ScopeParentState(childValue: 0),
            reducer: ScopeParentReducer(),
            dependencies: dependencies
        )

        let childStore = store.scope(
            state: { ScopeChildState(value: $0.childValue) },
            action: { ScopeParentAction.child($0) }
        )

        childStore.send(.increment)

        XCTAssertEqual(store.state.childValue, 1)
    }

    func testScope_ClosureBased_ParentUpdateReflectsInChild() {
        let store = Store(
            initialState: ScopeParentState(childValue: 0),
            reducer: ScopeParentReducer(),
            dependencies: dependencies
        )

        let childStore = store.scope(
            state: { ScopeChildState(value: $0.childValue) },
            action: { ScopeParentAction.child($0) }
        )

        store.send(.child(.increment))
        store.send(.child(.increment))
        store.send(.child(.increment))

        XCTAssertEqual(childStore.state.value, 3)
    }

    // MARK: - Optional scope (closure-based)

    func testScope_Optional_ReturnsNilWhenAbsent() {
        let store = Store(
            initialState: ScopeParentState(optionalChildValue: nil),
            reducer: ScopeParentReducer(),
            dependencies: dependencies
        )

        let childStore: Store<ScopeChildState, ScopeChildAction>? = store.scope(
            state: { $0.optionalChildValue.map { ScopeChildState(value: $0) } },
            action: { ScopeParentAction.optionalChild($0) }
        )

        XCTAssertNil(childStore)
    }

    func testScope_Optional_ReturnsStoreWhenPresent() {
        let store = Store(
            initialState: ScopeParentState(optionalChildValue: 10),
            reducer: ScopeParentReducer(),
            dependencies: dependencies
        )

        let childStore: Store<ScopeChildState, ScopeChildAction>? = store.scope(
            state: { $0.optionalChildValue.map { ScopeChildState(value: $0) } },
            action: { ScopeParentAction.optionalChild($0) }
        )

        XCTAssertNotNil(childStore)
        XCTAssertEqual(childStore?.state.value, 10)
    }

    func testScope_Optional_ChildActionUpdatesParent() {
        let store = Store(
            initialState: ScopeParentState(optionalChildValue: 5),
            reducer: ScopeParentReducer(),
            dependencies: dependencies
        )

        let childStore: Store<ScopeChildState, ScopeChildAction>? = store.scope(
            state: { $0.optionalChildValue.map { ScopeChildState(value: $0) } },
            action: { ScopeParentAction.optionalChild($0) }
        )

        childStore?.send(.increment)

        XCTAssertEqual(store.state.optionalChildValue, 6)
    }

    // MARK: - ActionPathable scope (key path-based, public API)

    func testScope_KeyPathBased_IdentifiedArray_ReturnsStoreForExistingId() {
        let item = ScopeListItem(name: "Item 1")
        let store = Store(
            initialState: ScopeParentState(list: IdentifiedArray([item])),
            reducer: ScopeParentReducer(),
            dependencies: dependencies
        )

        let childStore = store.scope(\.list, action: \.listItem, id: item.id)
        XCTAssertNotNil(childStore)
        XCTAssertEqual(childStore?.state.name, "Item 1")
    }

    func testScope_KeyPathBased_IdentifiedArray_ReturnsNilForMissingId() {
        let store = Store(
            initialState: ScopeParentState(list: IdentifiedArray()),
            reducer: ScopeParentReducer(),
            dependencies: dependencies
        )

        let childStore = store.scope(\.list, action: \.listItem, id: UUID())
        XCTAssertNil(childStore)
    }

    func testScope_KeyPathBased_IdentifiedArray_CachesById() {
        let item = ScopeListItem(name: "Item 1")
        let store = Store(
            initialState: ScopeParentState(list: IdentifiedArray([item])),
            reducer: ScopeParentReducer(),
            dependencies: dependencies
        )

        let child1 = store.scope(\.list, action: \.listItem, id: item.id)
        let child2 = store.scope(\.list, action: \.listItem, id: item.id)

        XCTAssertNotNil(child1)
        XCTAssertTrue(child1 === child2, "Same ID scope should return cached store")
    }

    func testScope_KeyPathBased_IdentifiedArray_DifferentIdsDifferentStores() {
        let item1 = ScopeListItem(name: "Item 1")
        let item2 = ScopeListItem(name: "Item 2")
        let store = Store(
            initialState: ScopeParentState(list: IdentifiedArray([item1, item2])),
            reducer: ScopeParentReducer(),
            dependencies: dependencies
        )

        let child1 = store.scope(\.list, action: \.listItem, id: item1.id)
        let child2 = store.scope(\.list, action: \.listItem, id: item2.id)

        XCTAssertNotNil(child1)
        XCTAssertNotNil(child2)
        XCTAssertFalse(child1 === child2, "Different IDs should produce different stores")
    }

    // MARK: - Effect ID replacement

    func testStore_EffectWithSameId_CancelsPrevious() async {
        struct EffectReducer: Reducer {
            struct State: Observable, Sendable {
                var result: String = ""
            }
            enum Action: Sendable {
                case startSlow
                case startFast
                case setResult(String)
            }
            func reduce(_ state: inout State, action: Action) -> Effect<Action> {
                switch action {
                case .startSlow:
                    return .run(id: "task") { send in
                        try? await Task.sleep(nanoseconds: 300_000_000)
                        send(.setResult("slow"))
                    }
                case .startFast:
                    return .run(id: "task") { send in
                        send(.setResult("fast"))
                    }
                case .setResult(let val):
                    state.result = val
                    return .none
                }
            }
        }

        let store = Store(
            initialState: EffectReducer.State(),
            reducer: EffectReducer(),
            dependencies: DependencyContainer()
        )

        store.send(.startSlow)
        // Immediately replace with fast - slow should be cancelled
        store.send(.startFast)

        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(store.state.result, "fast")

        // Wait for the slow one to have completed if it wasn't cancelled
        try? await Task.sleep(nanoseconds: 400_000_000)
        // Should still be "fast" since slow was cancelled
        XCTAssertEqual(store.state.result, "fast")
    }

    // MARK: - Multiple sequential sends

    func testStore_MultipleSends_AccumulateStateChanges() {
        struct CountReducer: Reducer {
            struct State: Observable, Sendable {
                var count: Int = 0
            }
            enum Action: Sendable { case add(Int) }
            func reduce(_ state: inout State, action: Action) -> Effect<Action> {
                switch action {
                case .add(let n):
                    state.count += n
                    return .none
                }
            }
        }

        let store = Store(
            initialState: CountReducer.State(),
            reducer: CountReducer(),
            dependencies: DependencyContainer()
        )

        store.send(.add(1))
        store.send(.add(2))
        store.send(.add(3))
        store.send(.add(4))

        XCTAssertEqual(store.state.count, 10)
    }
}
