//
//  ScopedReducer.swift
//
//  Created by Zhixin Du on 2025/12/01.
//

import Observation
import ReduxCore

/// Isolates a child reducer to operate on a subset of the parent state and action.
///
/// Extracts the child action from the parent action using `ActionPath`, runs the child
/// reducer on the child state slice, and maps any resulting effects back to parent actions.
struct ScopedReducer<
    State: Observable & Sendable,
    Action: Sendable,
    ChildState: Observable & Sendable,
    ChildAction: Sendable,
    Child: Reducer<ChildState, ChildAction>
>: Reducer {
    let toChildState: WritableKeyPath<State, ChildState>
    let toChildAction: ActionPath<Action, ChildAction>
    let child: Child

    init(toChildState: WritableKeyPath<State, ChildState>, toChildAction: KeyPath<Action.AllActionPaths, ActionPath<Action, ChildAction>>, child: Child) where Action: ActionPathable {
        self.toChildState = toChildState
        self.toChildAction = Action.allActionPaths[keyPath: toChildAction]
        self.child = child
    }

    func reduce(_ state: inout State, action: Action) -> Effect<Action> {
        // Only handle actions that match this child's action path
        guard let childAction = toChildAction.extract(action) else {
            return .none
        }
        let childEffect = child.reduce(&state[keyPath: toChildState], action: childAction)
        // Re-embed child effects back into the parent action space
        return childEffect.map { childOutputAction in
            toChildAction.embed(childOutputAction)
        }
    }
}

extension Reducer {
    /// Composes this reducer with a child reducer scoped to a subset of state and actions.
    public func scope<ChildState: Observable, ChildAction: Sendable, Child: Reducer<ChildState, ChildAction>>(
        _ statePath: WritableKeyPath<State, ChildState>,
        action actionPath: KeyPath<Action.AllActionPaths, ActionPath<Action, ChildAction>>,
        child: Child
    ) -> some Reducer<State, Action> where Action: ActionPathable {
        CombinedReducer(
            reducers: [
                self,
                ScopedReducer(
                    toChildState: statePath,
                    toChildAction: actionPath,
                    child: child
                )
            ]
        )
    }
}
