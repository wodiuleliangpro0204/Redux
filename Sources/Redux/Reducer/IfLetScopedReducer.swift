//
//  IfLetScopedReducer.swift
//
//  Created by Zhixin Du on 2025/12/01.
//

import Observation
import ReduxCore

/// Scopes a child reducer to operate on optional parent state.
///
/// If the child state is `nil`, the action is ignored. This enables conditional
/// feature composition where a sub-feature may or may not be active.
struct IfLetScopedReducer<
    State: Observable & Sendable,
    Action: Sendable,
    ChildState: Observable & Sendable,
    ChildAction: Sendable,
    Child: Reducer<ChildState, ChildAction>
>: Reducer {
    let toChildState: WritableKeyPath<State, ChildState?>
    let toChildAction: ActionPath<Action, ChildAction>
    let child: Child

    init(toChildState: WritableKeyPath<State, ChildState?>, toChildAction: KeyPath<Action.AllActionPaths, ActionPath<Action, ChildAction>>, child: Child) where Action: ActionPathable {
        self.toChildState = toChildState
        self.toChildAction = Action.allActionPaths[keyPath: toChildAction]
        self.child = child
    }

    func reduce(_ state: inout State, action: Action) -> Effect<Action> {
        guard let childAction = toChildAction.extract(action), state[keyPath: toChildState] != nil else {
            return .none
        }
        let childEffect = child.reduce(&state[keyPath: toChildState]!, action: childAction)
        return childEffect.map { childOutputAction in
            toChildAction.embed(childOutputAction)
        }
    }
}

extension Reducer {
    /// Composes this reducer with a child reducer that only runs when the child state is non-nil.
    public func ifLet<ChildState: Observable, ChildAction: Sendable, Child: Reducer<ChildState, ChildAction>>(
        _ statePath: WritableKeyPath<State, ChildState?>,
        action actionPath: KeyPath<Action.AllActionPaths, ActionPath<Action, ChildAction>>,
        child: Child
    ) -> some Reducer <State, Action> where Action: ActionPathable {
        CombinedReducer(
            reducers: [
                self,
                IfLetScopedReducer(
                    toChildState: statePath,
                    toChildAction: actionPath,
                    child: child
                )
            ]
        )
    }
}
