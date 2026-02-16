//
//  ReducerBuilder.swift
//
//  Created by Zhixin Du on 2025/11/26.
//

/// A result builder that composes multiple reducers into a single `AnyReducer`.
///
/// Each reducer is applied sequentially to the state, and their effects are merged together.
/// This enables the declarative reducer composition syntax used in `Reducer.body`.
@resultBuilder
public struct ReducerBuilder {
    @MainActor
    public static func buildBlock<State, Action>(_ reducers: any Reducer<State, Action>...) -> AnyReducer<State, Action> {
        AnyReducer { state, action in
            var combinedEffect: Effect<Action> = .none
            for reducer in reducers {
                combinedEffect = combinedEffect.merge(with: reducer.reduce(&state, action: action))
            }
            return combinedEffect
        }
    }
}
