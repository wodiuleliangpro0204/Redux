//
//  StoreTests.swift
//  Redux
//
//  Created by Zhixin Du on 2025/12/12.
//

@testable import Redux
import ReduxMacro
import XCTest

@MainActor
struct TestReducer: Reducer {
    struct State: Observable, Sendable, Equatable {
        var value: Int = 0
        var item: ItemState?
    }

    @ActionPath
    enum Action: Sendable, BindableAction {
        case binding(BindingAction<State>)
        case increment
        case effectIncrement
        case item(ItemAction)
        case none
    }

    struct ItemState: Observable, Sendable, Equatable {
        var value: Int = 0
    }

    enum ItemAction: Sendable, Equatable {
        case add(Int)
    }

    func reduce(_ state: inout State, action: Action) -> Effect<Action> {
        switch action {
        case .increment:
            state.value += 1
            return .none

        case .effectIncrement:
            return .run { send in
                send(.increment)
            }

        case .item(.add(let num)):
            state.item?.value += num
            return .none
        case .binding(let action):
            action.apply(to: &state)
            return .none
        case .none:
            return .none
        }
    }
}

@MainActor
final class StoreTests: XCTestCase {
    var dependencies: DependencyContainer!

    override func setUp() async throws {
        dependencies = .init()
    }

    func testSendUpdatesState() {
        let store = Store(
            initialState: TestReducer.State(),
            reducer: TestReducer(),
            dependencies: dependencies
        )

        store.send(.increment)
        XCTAssertEqual(store.state.value, 1)

        store.send(.increment)
        XCTAssertEqual(store.state.value, 2)
    }

    func testRunEffectTriggersActions() async {
        let store = Store(
            initialState: TestReducer.State(),
            reducer: TestReducer(),
            dependencies: dependencies
        )

        store.send(.effectIncrement)

        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(store.state.value, 1)
    }

    func testEffectCancellation() async {
        actor Recorder {
            var count = 0

            func record() {
                count += 1
            }
        }
        let recorder = Recorder()

        struct CancelReducer: Reducer {
            struct State: Observable, Sendable {}
            enum Action: Sendable { case start; case cancel }
            func reduce(_ state: inout State, action: Action) -> Effect<Action> {
                switch action {
                case .start:
                    return .run(id: "id") { _ in
                        try? await Task.sleep(nanoseconds: 300_000_000)
                    }
                case .cancel:
                    return .cancel(id: "id")
                }
            }
        }

        let store = Store(
            initialState: CancelReducer.State(),
            reducer: CancelReducer(),
            dependencies: dependencies
        )

        store.send(.start)

        try? await Task.sleep(nanoseconds: 50_000_000)
        store.send(.cancel)    // cancel before running

        try? await Task.sleep(nanoseconds: 400_000_000)
        let val = await recorder.count
        XCTAssertEqual(val, 0)  // effect should NOT run
    }

    func testScope_ReflectsStateChanges() {
        let store = Store(
            initialState: TestReducer.State(item: .init(value: 10)),
            reducer: TestReducer(),
            dependencies: dependencies
        )

        let itemStore = store.scope(
            state: { $0.item! },
            action: { .item($0) }
        )

        XCTAssertEqual(itemStore.state.value, 10)

        store.send(.item(.add(5)))
        XCTAssertEqual(itemStore.state.value, 15)
    }

    func testScope_ActionBubblesToParent() {
        let store = Store(
            initialState: TestReducer.State(item: .init(value: 1)),
            reducer: TestReducer(),
            dependencies: dependencies
        )

        let itemStore = store.scope(
            state: { $0.item! },
            action: TestReducer.Action.item
        )

        itemStore.send(.add(4))
        XCTAssertEqual(store.state.item?.value, 5)
    }

    func testOptionalScope_BecomesNilAfterReset() {
        var state = TestReducer.State()
        state.item = .init(value: 3)

        let store = Store(
            initialState: state,
            reducer: TestReducer(),
            dependencies: dependencies
        )

        let itemStore = store.scope(
            state: \.item,
            action: TestReducer.Action.item
        )

        XCTAssertNotNil(itemStore)

        store.send(.binding(.init(keyPath: \.item, value: nil)))

        let itemStore2 = store.scope(
            state: \.item,
            action: TestReducer.Action.item
        )
        XCTAssertNil(itemStore2)
    }
}
