//
//  Reducer.swift
//  Redux
//
//  Created by Zhixin Du on 2025/10/24.
//

import Observation

/// The core protocol for defining state reducers in the Redux architecture.
///
/// A `Reducer` transforms the current state in response to an action and optionally
/// returns an `Effect` to perform asynchronous side effects. Reducers can be composed
/// using a `body` property (similar to SwiftUI's `View.body`) built with `@ReducerBuilder`.
@MainActor
public protocol Reducer<State, Action>: Sendable {
    associatedtype State: Observable, Sendable
    associatedtype Action: Sendable

    /// Applies the given action to the state and returns any side effects to execute.
    func reduce(_ state: inout State, action: Action) -> Effect<Action>

    associatedtype Body

    /// A composable body that combines child reducers using `@ReducerBuilder`.
    @ReducerBuilder
    var body: Body { get }
}

// Default `body` for leaf reducers that implement `reduce(_:action:)` directly.
extension Reducer {
    public var body: Never { fatalError("This function should never be called") }
}

// When `Body` is itself a Reducer, delegate `reduce` to the composed body.
extension Reducer where Body: Reducer<State, Action> {
    public func reduce(_ state: inout State, action: Action) -> Effect<Action> {
        body.reduce(&state, action: action)
    }
}
