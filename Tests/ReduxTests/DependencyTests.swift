//
//  DependencyTests.swift
//  Redux
//

@testable import Redux
import XCTest

struct MockService: Sendable {
    let name: String
}

struct AnotherService: Sendable {
    let value: Int
}

@MainActor
final class DependencyContainerTests: XCTestCase {

    // MARK: - Basic get/set

    func testContainer_SetAndGet() {
        var container = DependencyContainer()
        container[MockService.self] = MockService(name: "test")

        let service = container[MockService.self]
        XCTAssertEqual(service.name, "test")
    }

    func testContainer_MultipleDependencies() {
        var container = DependencyContainer()
        container[MockService.self] = MockService(name: "mock")
        container[AnotherService.self] = AnotherService(value: 42)

        XCTAssertEqual(container[MockService.self].name, "mock")
        XCTAssertEqual(container[AnotherService.self].value, 42)
    }

    func testContainer_OverwriteDependency() {
        var container = DependencyContainer()
        container[MockService.self] = MockService(name: "first")
        container[MockService.self] = MockService(name: "second")

        XCTAssertEqual(container[MockService.self].name, "second")
    }

    // MARK: - withValues

    func testWithValues_TemporarilyOverrides() {
        var container = DependencyContainer()
        container[MockService.self] = MockService(name: "original")

        DependencyContainer.$current.withValue(container) {
            let result = DependencyContainer.withValues({ deps in
                deps[MockService.self] = MockService(name: "overridden")
            }, operation: {
                DependencyContainer.current[MockService.self].name
            })

            XCTAssertEqual(result, "overridden")

            // Original should still be accessible outside the withValues scope
            XCTAssertEqual(DependencyContainer.current[MockService.self].name, "original")
        }
    }

    // MARK: - Store propagates dependencies to effects

    func testStore_EffectsReceiveDependencies() async {
        struct DepReducer: Reducer {
            struct State: Observable, Sendable {
                var result: String = ""
            }
            enum Action: Sendable {
                case fetch
                case setResult(String)
            }
            func reduce(_ state: inout State, action: Action) -> Effect<Action> {
                switch action {
                case .fetch:
                    return .run { send in
                        let service = DependencyContainer.current[MockService.self]
                        send(.setResult(service.name))
                    }
                case .setResult(let value):
                    state.result = value
                    return .none
                }
            }
        }

        var deps = DependencyContainer()
        deps[MockService.self] = MockService(name: "injected")

        let store = Store(
            initialState: DepReducer.State(),
            reducer: DepReducer(),
            dependencies: deps
        )

        store.send(.fetch)

        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertEqual(store.state.result, "injected")
    }
}
