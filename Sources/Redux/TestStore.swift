//
//  TestStore.swift
//  Redux
//
//  Created by Zhixin Du on 2025/11/27.
//

import Foundation
import Observation
import ReduxCore

/// A protocol for reporting test failures from ``TestStore``.
///
/// Conform to this protocol to customize how assertion failures are surfaced.
/// For example, in an XCTest target you can bridge failures to `XCTFail`.
public protocol IssueReporter: Sendable {
    func report(_ message: String, file: StaticString, line: UInt)
}

/// Default reporter that triggers `assertionFailure` at runtime.
public struct AssertionIssueReporter: IssueReporter {
    public init() {}
    public func report(_ message: String, file: StaticString, line: UInt) {
        assertionFailure(message, file: file, line: line)
    }
}

// Recommended: In test targets, replace the issueReporter:
//
//   import XCTest
//   import Redux
//
//   struct XCTestIssueReporter: IssueReporter {
//       func report(_ message: String, file: StaticString, line: UInt) {
//           XCTFail(message, file: file, line: line)
//       }
//   }
//
//   // e.g. in setUp:
//   issueReporter = XCTestIssueReporter()

/// Global issue reporter used by ``TestStore``. Replace with a custom implementation in tests.
public nonisolated(unsafe) var issueReporter: any IssueReporter = AssertionIssueReporter()
/// A testing harness for Redux reducers that enables deterministic, step-by-step assertions.
///
/// `TestStore` wraps a reducer and provides two core assertion methods:
/// - ``send(_:file:line:assert:)`` — dispatches a synchronous action and asserts the resulting state.
/// - ``receive(_:timeout:file:line:assert:)`` — waits for an asynchronous action produced by an effect and asserts the resulting state.
///
/// After all assertions, call ``finish(file:line:)`` to verify no unprocessed actions remain.
///
/// ## Example
/// ```swift
/// let store = TestStore(
///     initialState: Counter.State(),
///     reducer: Counter()
/// )
///
/// store.send(.increment) {
///     $0.count = 1
/// }
///
/// store.send(.startAsync)
/// await store.receive(.asyncResult) {
///     $0.count = 42
/// }
///
/// await store.finish()
/// ```
@MainActor
public final class TestStore<State: Observable & Sendable & Equatable, Action: Sendable & Equatable> {
    /// The current state of the store, updated after each `send` or `receive`.
    public private(set) var state: State

    /// Actions sent back by effects, waiting to be asserted via ``receive(_:timeout:file:line:assert:)``.
    public private(set) var receivedActions: [Action] = []

    private let reducer: any Reducer<State, Action>
    private let dependencies: DependencyContainer

    /// In-flight effect tasks keyed by their cancel ID.
    private var tasks: [AnyHashable: Task<Void, Never>] = [:]

    /// In-flight effect tasks that have no cancel ID.
    private var unidentifiedTasks: [Task<Void, Never>] = []

    /// Tracks whether ``finish(file:line:)`` was called before deallocation.
    private var didCallFinish = false

    public init<R: Reducer>(
        initialState: State,
        reducer: R,
        dependencies: DependencyContainer = .init()
    ) where R.State == State, R.Action == Action {
        self.state = initialState
        self.reducer = reducer
        self.dependencies = dependencies
    }

    deinit {
        MainActor.assumeIsolated {
            if !didCallFinish && !receivedActions.isEmpty {
                issueReporter.report(
                    "TestStore was deallocated with \(receivedActions.count) unprocessed action(s). "
                    + "Call await store.finish() at the end of your test.",
                    file: #filePath,
                    line: #line
                )
            }
        }
    }
    /// Sends an action synchronously and asserts the resulting state change.
    ///
    /// The `assert` closure receives a mutable copy of the state *before* the action.
    /// Mutate it to describe the expected state *after* the action. If the expected and
    /// actual states diverge, a failure is reported with a property-level diff.
    ///
    /// Any effects returned by the reducer are immediately scheduled (but run asynchronously).
    ///
    /// - Parameters:
    ///   - action: The action to dispatch.
    ///   - updateStateToExpectedResult: A closure that mutates the pre-action state to the expected post-action state.
    public func send(
        _ action: Action,
        file: StaticString = #filePath,
        line: UInt = #line,
        assert updateStateToExpectedResult: (inout State) -> Void = { _ in }
    ) {
        var expectedState = state
        let effect = DependencyContainer.$current.withValue(dependencies) {
            reducer.reduce(&state, action: action)
        }
        executeEffect(effect)
        updateStateToExpectedResult(&expectedState)
        if expectedState != state {
            let diff = stateDiff(expected: expectedState, actual: state)
            issueReporter.report(
                "State change mismatch after sending \(action):\n\(diff)",
                file: file,
                line: line
            )
        }
    }
    /// Waits for an asynchronous action from an effect and asserts the resulting state change.
    ///
    /// Polls ``receivedActions`` until the expected action arrives or the `timeout` elapses.
    /// Once the action is dequeued, the reducer processes it and the state is compared against
    /// the expected mutation — identical to ``send(_:file:line:assert:)``.
    ///
    /// - Parameters:
    ///   - expectedAction: The action expected to be sent by an in-flight effect.
    ///   - timeout: Maximum time (in seconds) to wait for the action. Defaults to 1 second.
    ///   - updateStateToExpectedResult: A closure that mutates the pre-action state to the expected post-action state.
    public func receive(
        _ expectedAction: Action,
        timeout: TimeInterval = 1.0,
        file: StaticString = #filePath,
        line: UInt = #line,
        assert updateStateToExpectedResult: (inout State) -> Void = { _ in }
    ) async {
        let deadline = Date().addingTimeInterval(timeout)
        while receivedActions.isEmpty {
            if Date() >= deadline {
                issueReporter.report(
                    "Expected to receive \(expectedAction), but no action arrived within \(timeout)s.",
                    file: file,
                    line: line
                )
                return
            }
            await Task.yield()
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
        let action = receivedActions.removeFirst()
        if action != expectedAction {
            issueReporter.report(
                "Received unexpected action:\n  Expected: \(expectedAction)\n  Received: \(action)",
                file: file,
                line: line
            )
        }
        var expectedState = state
        let effect = DependencyContainer.$current.withValue(dependencies) {
            reducer.reduce(&state, action: action)
        }
        executeEffect(effect)
        updateStateToExpectedResult(&expectedState)
        if expectedState != state {
            let diff = stateDiff(expected: expectedState, actual: state)
            issueReporter.report(
                "State change mismatch after receiving \(action):\n\(diff)",
                file: file,
                line: line
            )
        }
    }
    /// Awaits all in-flight effects and verifies that no unprocessed actions remain.
    ///
    /// Call this at the end of every test to ensure all effects have completed
    /// and every emitted action has been asserted via ``receive(_:timeout:file:line:assert:)``.
    /// If unprocessed actions remain, a failure is reported listing each one.
    public func finish(
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        for task in unidentifiedTasks {
            await task.value
        }
        for (_, task) in tasks {
            await task.value
        }
        try? await Task.sleep(nanoseconds: 50_000_000)
        if !receivedActions.isEmpty {
            let listing = receivedActions
                .enumerated()
                .map { "  [\($0.offset + 1)] \($0.element)" }
                .joined(separator: "\n")
            issueReporter.report(
                "Finished with \(receivedActions.count) unprocessed action(s):\n\(listing)",
                file: file,
                line: line
            )
        }
        receivedActions = []
        unidentifiedTasks = []
        tasks = [:]
        didCallFinish = true
    }
    /// Schedules an effect returned by the reducer.
    ///
    /// - `.none`: No-op.
    /// - `.run`: Spawns a `Task` that executes the work closure. If the effect has
    ///   a cancel ID, any existing task with the same ID is cancelled first.
    /// - `.cancel`: Cancels and removes tasks matching the given IDs.
    /// - `.combined`: Recursively executes each child effect in order.
    private func executeEffect(_ effect: Effect<Action>) {
        switch effect.operation {
        case .none:
            break
        case let .run(work, id):
            let task = Task { [weak self, dependencies] in
                guard let self else { return }
                await DependencyContainer.$current.withValue(dependencies) {
                    await work(Send { [weak self] action in
                        self?.receivedActions.append(action)
                    })
                }
            }
            if let id {
                tasks[id]?.cancel()
                tasks[id] = task
            } else {
                unidentifiedTasks.append(task)
            }
        case .cancel(let ids):
            for id in ids {
                tasks[id]?.cancel()
                tasks[id] = nil
            }
        case .combined(let effects):
            for effect in effects {
                executeEffect(effect)
            }
        }
    }
}
/// Produces a human-readable diff between two `Equatable` values.
///
/// When both values are structs with labeled children, the diff is shown per-property
/// (with `−` for expected, `+` for actual). Observation-internal properties
/// (`_registrar`, `_$observationRegistrar`, etc.) are excluded from the output.
internal func stateDiff<T: Equatable>(expected: T, actual: T) -> String {
    guard expected != actual else {
        return "(no differences)"
    }
    let expectedMirror = Mirror(reflecting: expected)
    let actualMirror = Mirror(reflecting: actual)
    let expectedChildren = Array(expectedMirror.children)
    let actualChildren = Array(actualMirror.children)
    let observationInfraNames: Set<String> = [
        "_registrar", "_$observationRegistrar", "observableId", "_$id"
    ]
    if !expectedChildren.isEmpty,
       expectedChildren.count == actualChildren.count,
       expectedChildren.allSatisfy({ $0.label != nil })
    {
        var lines: [String] = []
        for (expectedChild, actualChild) in zip(expectedChildren, actualChildren) {
            guard let label = expectedChild.label else { continue }
            if observationInfraNames.contains(label) { continue }
            let displayLabel: String
            if label.hasPrefix("_") && !observationInfraNames.contains(label) {
                displayLabel = String(label.dropFirst())
            } else {
                displayLabel = label
            }
            let expectedDesc = String(describing: expectedChild.value)
            let actualDesc = String(describing: actualChild.value)
            if expectedDesc != actualDesc {
                lines.append("  \u{2212} \(displayLabel): \(expectedDesc)")
                lines.append("  + \(displayLabel): \(actualDesc)")
            }
        }
        if lines.isEmpty {
            return "  \u{2212} \(expected)\n  + \(actual)"
        }
        return lines.joined(separator: "\n")
    }
    return "  \u{2212} \(expected)\n  + \(actual)"
}
