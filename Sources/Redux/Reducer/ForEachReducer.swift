//
//  ForEachReducer.swift
//
//  Created by Zhixin Du on 2025/12/01.
//

import Observation
import ReduxCore

/// Routes actions to a specific element in an `IdentifiedArray` and runs a child reducer on it.
///
/// The action carries an `IdentifiedAction` containing the target element's ID and the child action.
/// If the element no longer exists (e.g. removed), the action is silently ignored.
struct ForEachReducer<
    State: Observable & Sendable,
    Action: Sendable,
    ChildState: Observable & Identifiable & Sendable,
    ChildAction: Sendable,
    Child: Reducer<ChildState, ChildAction>
>: Reducer where ChildState.ID: Sendable {
    let toChildState: WritableKeyPath<State, IdentifiedArray<ChildState>>
    let toChildAction: ActionPath<Action, IdentifiedAction<ChildState.ID, ChildAction>>
    let child: Child

    init(
        toChildState: WritableKeyPath<State, IdentifiedArray<ChildState>>,
        toChildAction: KeyPath<Action.AllActionPaths, ActionPath<Action, IdentifiedAction<ChildState.ID, ChildAction>>>,
        child: Child
    ) where Action: ActionPathable {
        self.toChildState = toChildState
        self.toChildAction = Action.allActionPaths[keyPath: toChildAction]
        self.child = child
    }

    func reduce(_ state: inout State, action: Action) -> Effect<Action> {
        guard
            let identifiedAction = toChildAction.extract(action),
            state[keyPath: toChildState][id: identifiedAction.id] != nil
        else {
            return .none
        }

        let childEffect = child.reduce(&state[keyPath: toChildState][id: identifiedAction.id]!, action: identifiedAction.action )

        return childEffect.map { childOutputAction in
            toChildAction.embed(IdentifiedAction(id: identifiedAction.id, action: childOutputAction))
        }
    }
}

extension Reducer {
    /// Composes this reducer with a child reducer that operates on each element of an `IdentifiedArray`.
    public func forEach<ChildState: Observable & Identifiable, ChildAction: Sendable, Child: Reducer<ChildState, ChildAction>>(
        _ statePath: WritableKeyPath<State, IdentifiedArray<ChildState>>,
        action actionPath: IdentifiedActionKeyPath<Action, ChildState.ID, ChildAction>,
        child: Child
    ) -> some Reducer<State, Action> where Action: ActionPathable {
        CombinedReducer(
            reducers: [
                self,
                ForEachReducer(
                    toChildState: statePath,
                    toChildAction: actionPath,
                    child: child
                )
            ]
        )
    }
}
