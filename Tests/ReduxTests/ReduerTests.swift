@testable import Redux
import XCTest

@StateObservable
struct TestChildState: Identifiable {
    var count: Int
    var id = UUID()
    init(count: Int) { self.count = count }
}

enum TestChildAction: Sendable, Equatable {
    case increment
    case decrement
}

struct TestChildReducer: Reducer {
    typealias State = TestChildState
    typealias Action = TestChildAction

    func reduce(_ state: inout TestChildState, action: TestChildAction) -> Effect<TestChildAction> {
        switch action {
        case .increment:
            state.count += 1
            return .none
        case .decrement:
            state.count -= 1
            return Effect.run { send in send(.increment) } // Simulate an effect
        }
    }
}

@StateObservable
struct TestAppState: Sendable {
    var value: String = "Root"
    var child: TestChildState? = TestChildState(count: 10)
    var list: IdentifiedArray<TestChildState> = IdentifiedArray()
    var rootCount: Int = 0
}

enum TestAppAction: ActionPathable, Equatable {
    case noOp
    case rootIncrement
    case child(TestChildAction)
    case identifiedChild(IdentifiedAction<UUID, TestChildAction>)

    struct AllActionPaths {
        let child: ActionPath<TestAppAction, TestChildAction>
        let identifiedChild: ActionPath<TestAppAction, IdentifiedAction<UUID, TestChildAction>>
    }

    static var allActionPaths: AllActionPaths {
        AllActionPaths(
            child: ActionPath(
                embed: { .child($0) },
                extract: { guard case let .child(action) = $0 else { return nil }; return action }
            ),
            identifiedChild: ActionPath(
                embed: { .identifiedChild($0) },
                extract: { guard case let .identifiedChild(action) = $0 else { return nil }; return action }
            )
        )
    }
}

struct TestRootReducer: Reducer {
    typealias State = TestAppState
    typealias Action = TestAppAction

    func reduce(_ state: inout TestAppState, action: TestAppAction) -> Effect<TestAppAction> {
        switch action {
        case .rootIncrement:
            state.rootCount += 1
            return .none
        default:
            return .none
        }
    }
}

@MainActor
final class ReduxTests: XCTestCase {
    // MARK: - IdentifiedArray Tests

    func testIdentifiedArray_InitializationAndSubscript() {
        let child1 = TestChildState(count: 1)
        let child2 = TestChildState(count: 2)

        let array = IdentifiedArray([child1, child2])

        XCTAssertEqual(array[id: child1.id]?.count, 1)
        XCTAssertEqual(array[id: child2.id]?.count, 2)
        XCTAssertEqual(array.count, 2)
    }

    func testIdentifiedArray_AppendAndRemove() {
        var array = IdentifiedArray<TestChildState>()
        let child1 = TestChildState(count: 1)
        let child2 = TestChildState(count: 2)

        array.append(child1)
        XCTAssertEqual(array.count, 1)
        XCTAssertNotNil(array[id: child1.id])

        array.append(child2)
        XCTAssertEqual(array.count, 2)

        array.remove(id: child1.id)
        XCTAssertEqual(array.count, 1)
        XCTAssertNil(array[id: child1.id])
        XCTAssertEqual(array[0].id, child2.id, "Removal should re-index subsequent elements")
    }

    func testIdentifiedArray_Update() {
        var array = IdentifiedArray<TestChildState>()
        let child1 = TestChildState(count: 1)
        array.append(child1)

        var updatedChild1 = TestChildState(count: 99)
        // Ensure ID is the same for update
        updatedChild1.id = child1.id

        array.update(updatedChild1)
        XCTAssertEqual(array[id: child1.id]?.count, 99)
    }

    func testIdentifiedArray_SubscriptSetToNil() {
        let child1 = TestChildState(count: 1)
        var array = IdentifiedArray([child1])

        XCTAssertEqual(array.count, 1)

        array[id: child1.id] = nil

        XCTAssertEqual(array.count, 0)
        XCTAssertNil(array[id: child1.id])
    }

    // MARK: - DependencyContainer Tests

    struct TestDependency: Sendable {
        let value: String
    }

    func testDependencyContainer_GetSet() {
        var container = DependencyContainer()
        let dep = TestDependency(value: "Injected")

        container[TestDependency.self] = dep

        let retrievedDep = container[TestDependency.self]
        XCTAssertEqual(retrievedDep.value, "Injected")
    }

    func testActionPath_EmbedAndExtract() {
        let path = TestAppAction.allActionPaths.child

        // Test Embed
        let embeddedAction = path.embed(.increment)
        XCTAssertEqual(embeddedAction, .child(.increment))

        // Test Extract
        let extractedAction = path.extract(.child(.increment))
        XCTAssertEqual(extractedAction, .increment)

        // Test Extract Failure
        let failureExtraction = path.extract(.rootIncrement)
        XCTAssertNil(failureExtraction)
    }

    // MARK: - CombinedReducer Tests

    struct MockReducer: Reducer {
        typealias State = TestAppState
        typealias Action = TestAppAction
        let id: Int

        func reduce(_ state: inout TestAppState, action: TestAppAction) -> Effect<TestAppAction> {
            if case .rootIncrement = action {
                state.rootCount += 100 * id // Unique side-effect
                return Effect.run { $0(.noOp) } // Unique effect
            }
            return .none
        }
    }

    @MainActor func testCombinedReducer_StateUpdateAndEffectMerge() {
        var state = TestAppState()
        state.rootCount = 0 // Reset state

        let reducer1 = MockReducer(id: 1) // Updates rootCount by 100
        let reducer2 = MockReducer(id: 2) // Updates rootCount by 200

        let combined = CombinedReducer(reducers: [reducer1, reducer2])

        _ = combined.reduce(&state, action: .rootIncrement)

        // State Check: Both reducers should have modified the state
        XCTAssertEqual(state.rootCount, 300, "State updates from all reducers should combine.") // 100 + 200
    }

    // MARK: - ScopedReducer Tests

    @MainActor func testScopedReducer_BasicScope() {
        var state = TestAppState()
        let initialCount = state.child!.count

        let rootReducer = TestRootReducer() // Does rootIncrement
        let childReducer = TestChildReducer()

        let scopedReducer = rootReducer.scope(
            \.child!,
            action: \.child,
            child: childReducer
        )

        _ = scopedReducer.reduce(&state, action: .child(.increment))
        XCTAssertEqual(state.child!.count, initialCount + 1, "Child state should be updated by scoped reducer.")
        XCTAssertEqual(state.rootCount, 0, "Root state should be unchanged by child action.")

        _ = scopedReducer.reduce(&state, action: .rootIncrement)
        XCTAssertEqual(state.rootCount, 1, "Root reducer should still process its actions.")
        XCTAssertEqual(state.child!.count, initialCount + 1, "Child state should be unchanged by root action.")
    }

    // MARK: - IfLetScopedReducer Tests

    func testIfLetScopedReducer_WhenPresent() {
        var state = TestAppState() // child is initially present (count: 10)
        let childReducer = TestChildReducer()

        let scopedReducer = TestRootReducer().ifLet(
            \.child,
            action: \.child,
            child: childReducer
        )

        _ = scopedReducer.reduce(&state, action: .child(.decrement))

        XCTAssertEqual(state.child!.count, 9, "Child state should be updated when non-nil.")
    }

    func testIfLetScopedReducer_WhenNil() {
        var state = TestAppState()
        state.child = nil // Set child state to nil
        let childReducer = TestChildReducer()

        let scopedReducer = TestRootReducer().ifLet(
            \.child,
            action: \.child,
            child: childReducer
        )

        _ = scopedReducer.reduce(&state, action: .child(.increment))

        XCTAssertNil(state.child, "Child state should remain nil.")
    }

    // MARK: - ForEachReducer Tests

    func testForEachReducer_ProcessIdentifiedAction() {
        let child1 = TestChildState(count: 1)
        let child2 = TestChildState(count: 2)

        var state = TestAppState()
        state.list.append(child1)
        state.list.append(child2)

        let childReducer = TestChildReducer()

        let scopedReducer = TestRootReducer().forEach(
            \.list,
            action: \.identifiedChild,
            child: childReducer
        )

        let action = TestAppAction.identifiedChild(
            IdentifiedAction(id: child1.id, action: .increment)
        )

        _ = scopedReducer.reduce(&state, action: action)

        // State Check
        XCTAssertEqual(state.list[id: child1.id]?.count, 2, "The targeted child's state should be incremented.")
        XCTAssertEqual(state.list[id: child2.id]?.count, 2, "Other child's state should be unchanged.")

        // Test with non-existent ID
        let nonExistentAction = TestAppAction.identifiedChild(
            IdentifiedAction(id: UUID(), action: .increment)
        )
        _ = scopedReducer.reduce(&state, action: nonExistentAction)
    }
}
