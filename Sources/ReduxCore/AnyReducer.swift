//
//  AnyReducer.swift
//
//  Created by Zhixin Du on 2025/12/01.
//

import Observation

/// A type-erased reducer that wraps a closure-based reduce function.
///
/// Useful for inline reducer definitions and as the output type of `@ReducerBuilder`.
@MainActor
public struct AnyReducer<State: Observable & Sendable, Action: Sendable>: Reducer {
    private let _reduce: (inout State, Action) -> Effect<Action>

    public init(_ reduce: @escaping (inout State, Action) -> Effect<Action>) {
        _reduce = reduce
    }

    public func reduce(_ state: inout State, action: Action) -> Effect<Action> {
        _reduce(&state, action)
    }
}
