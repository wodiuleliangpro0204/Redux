//
//  CombinedReducer.swift
//
//  Created by Zhixin Du on 2025/12/01.
//

import Observation
import ReduxCore

/// Runs multiple reducers sequentially on the same state and merges their effects.
///
/// This is the fundamental composition primitive: `scope`, `forEach`, and `ifLet`
/// all produce a `CombinedReducer` pairing the parent reducer with a child reducer.
public struct CombinedReducer<State: Observable & Sendable, Action: Sendable>: Reducer {
    let reducers: [any Reducer<State, Action>]

    public func reduce(_ state: inout State, action: Action) -> Effect<Action> {
        var combinedEffect: Effect<Action> = .none
        for reducer in reducers {
            combinedEffect = combinedEffect.merge(with: reducer.reduce(&state, action: action))
        }
        return combinedEffect
    }
}
