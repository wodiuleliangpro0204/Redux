//
//  Store.swift
//  Redux
//
//  Created by Zhixin Du on 2025/10/24.
//

import Observation
import ReduxCore

/// The central state container that holds the application state, dispatches actions,
/// and manages side effects.
///
/// `Store` follows unidirectional data flow: actions are dispatched via `send(_:)`,
/// the reducer transforms the state, and any returned effects are executed asynchronously.
/// Child stores can be derived using `scope(...)` to isolate sub-features.
@MainActor
public final class Store<State: Observable & Sendable, Action: Sendable> {
    /// Indicates whether this store owns its state or derives it from a parent.
    private enum Source {
        case original
        case fromParent(() -> State)
    }

    /// Guard flag to return cached state during reducer execution, preventing re-entrant reads.
    private var isSending = false

    public var state: State {
        switch source {
        case .original:
            // During reduce, return the cached snapshot to avoid reading mid-mutation state
            if isSending { return cached!  }
            return _state
        case .fromParent(let toChildState):
            return toChildState()
        }
    }

    private var _state: State
    private let reducer: any Reducer<State, Action>
    private var source: Source
    /// Tracks running effect tasks by their cancellation IDs.
    private var tasks: [AnyHashable: Task<Void, Never>] = [:]
    private let dependencies: DependencyContainer
    private var cached: State?
    /// Caches scoped child stores to avoid re-creation on every access.
    private var scopeCache: [ScopeCacheKey: Any] = [:]

    public init<R: Reducer>(
        initialState: State,
        reducer: R,
        dependencies: DependencyContainer
    ) where R.State == State, R.Action == Action {
        self._state = initialState
        self.source = .original
        self.reducer = reducer
        self.dependencies = dependencies
    }

    /// Private initializer for scoped child stores that derive state from a parent.
    private init<R: Reducer>(
        toChildState: @escaping () -> State,
        reducer: R,
        dependencies: DependencyContainer
    ) where R.State == State, R.Action == Action {
        self._state = toChildState()
        self.source = .fromParent(toChildState)
        self.reducer = reducer
        self.dependencies = dependencies
    }

    /// Dispatches an action to the reducer, updates state, and executes any returned effects.
    public func send(_ action: Action) {
        #if DEBUG
        StackInspector.log("send")
        #endif
        DependencyContainer.$current.withValue(dependencies) {
            self.cached = state
            isSending = true
            defer { isSending = false}
            #if DEBUG
            StackInspector.log("reduce")
            #endif
            let effect = reducer.reduce(&_state, action: action)
            runEffect(effect)
        }
    }
    #if DEBUG
    deinit {
        print("Store deinit")
    }
    #endif
}

// MARK: - Store Scoping

extension Store {
    /// Creates a child store with non-optional state derived from the parent.
    /// Child actions are mapped back to parent actions via `fromChildAction`.
    func scope<ChildState, ChildAction>(
        state toChildState: @escaping @Sendable (State) -> ChildState,
        action fromChildAction: @escaping (ChildAction) -> Action
    ) -> Store<ChildState, ChildAction> {
        let childStore = Store<ChildState, ChildAction>(
            toChildState: {  [weak self] in
                guard let self else { fatalError("Parent Store has been deallocated unexpectedly when accessing child state.\nThis usually indicates that the parent Store is not retained strongly.") }
                return toChildState(self.state)
            },
            reducer: AnyReducer {[weak self] _, childAction in
                self?.send(fromChildAction(childAction))
                return .none
            },
            dependencies: dependencies
        )
        return childStore
    }

    /// Creates a child store with optional state. Returns `nil` if the child state is currently nil.
    /// Uses a `Box` to weakly reference the child store for state fallback when parent state becomes nil.
    func scope<ChildState, ChildAction>(
        state toChildState: @escaping @Sendable (State) -> ChildState?,
        action fromChildAction: @escaping (ChildAction) -> Action
    ) -> Store<ChildState, ChildAction>? {
        guard let initialChildState = toChildState(self.state) else {
            return nil
        }
        let box = Box<ChildState, ChildAction>()

        let childStore = Store<ChildState, ChildAction>(
            toChildState: { [weak self] in
                guard
                    let self,
                    let state = toChildState(self.state)
                else {
                    return box.value?.cached ?? initialChildState
                }

                box.value?.cached = state
                return state
            },
            reducer: AnyReducer { [weak self] _, childAction in
                guard let self else { return .none }
                self.send(fromChildAction(childAction))
                return .none
            },
            dependencies: dependencies
        )

        box.value = childStore
        return childStore
    }

    /// Scopes into a specific element of an `IdentifiedArray` by ID.
    /// The resulting child store is cached by (statePath, actionPath, id) to avoid duplication.
    /// Returns `nil` and cleans up the cache if the element no longer exists.
    public func scope<ChildState: Sendable, ChildAction>(
        _ statePath: SendableKeyPath<State, IdentifiedArray<ChildState>>,
        action actionPath: IdentifiedActionKeyPath<Action, ChildState.ID, ChildAction>,
        id: ChildState.ID
    ) -> Store<ChildState, ChildAction>? where Action: ActionPathable {
        let key = ScopeCacheKey(
            stateKeyPath: ObjectIdentifier(statePath),
            actionKeyPath: ObjectIdentifier(actionPath),
            additionalIdentifier: AnyHashable(id)
        )
        guard state[keyPath: statePath][id: id] != nil else {
            scopeCache[key] = nil
            return nil
        }
        if let cachedStore = scopeCache[key] as? Store<ChildState, ChildAction> {
            return cachedStore
        }
        let childStore = scope(
            state: { $0[keyPath: statePath][id: id] },
            action: { Action.allActionPaths[keyPath: actionPath].embed(.init(id: id, action: $0)) }
        )
        scopeCache[key] = childStore
        return childStore
    }

    /// Scopes into a non-optional child state using key paths and `ActionPathable`.
    public func scope<ChildState, ChildAction>(
        _ statePath: SendableKeyPath<State, ChildState>,
        action actionPath: ActionKeyPath<Action, ChildAction>
    ) -> Store<ChildState, ChildAction> where Action: ActionPathable {
        let key = ScopeCacheKey(
            stateKeyPath: ObjectIdentifier(statePath),
            actionKeyPath: ObjectIdentifier(actionPath)
        )
        if let cachedStore = scopeCache[key] as? Store<ChildState, ChildAction> {
            return cachedStore
        }
        let childStore = scope(
            state: { $0[keyPath: statePath] },
            action: { Action.allActionPaths[keyPath: actionPath].embed($0) }
        )
        scopeCache[key] = childStore
        return childStore
    }

    /// Scopes into an optional child state. Returns `nil` when the child state is `nil`.
    public func scope<ChildState, ChildAction>(
        _ statePath: SendableKeyPath<State, ChildState?>,
        action actionPath: ActionKeyPath<Action, ChildAction>
    ) -> Store<ChildState, ChildAction>? where Action: ActionPathable {
        let key = ScopeCacheKey(
            stateKeyPath: ObjectIdentifier(statePath),
            actionKeyPath: ObjectIdentifier(actionPath)
        )
        guard state[keyPath: statePath] != nil else {
            scopeCache[key] = nil
            return nil
        }
        if let cachedStore = scopeCache[key] as? Store<ChildState, ChildAction> {
            return cachedStore
        }
        let childStore = scope(
            state: { $0[keyPath: statePath] },
            action: { Action.allActionPaths[keyPath: actionPath].embed($0) }
        )
        scopeCache[key] = childStore
        return childStore
    }
}

// MARK: - Effect Execution

extension Store {
    /// Executes the effect returned by a reducer. Handles running async work,
    /// cancelling existing tasks by ID, and tracking running tasks.
    // swiftlint:disable:next private_functions
    private func runEffect(_ effect: Effect<Action>) {
        #if DEBUG
        StackInspector.log("runEffect")
        #endif
        switch effect.operation {
        case .none:
            break
        case let .run(work, id):
            let task = Task { [weak self, dependencies] in
                guard let self else { return }
                await DependencyContainer.$current.withValue(dependencies) {
                    await work(.init(send: self.send))
                }
            }
            if let id {
                tasks[id]?.cancel()
                tasks[id] = task
            }
        case .cancel(let ids):
            for id in ids {
                tasks[id]?.cancel()
                tasks[id] = nil
            }
        case .combined(let effects):
            for effect in effects {
                runEffect(effect)
            }
        }
    }
}

/// Weak reference box used by optional-scope stores to hold a fallback cached state.
private final class Box<State: Observable & Sendable, Action: Sendable> {
    weak var value: Store<State, Action>?

    init(_ value: Store<State, Action>? = nil) {
        self.value = value
    }
}

/// Composite key for caching scoped child stores, based on state/action key paths and optional element ID.
private struct ScopeCacheKey: Hashable {
    let stateKeyPath: ObjectIdentifier
    let actionKeyPath: ObjectIdentifier
    let additionalIdentifier: AnyHashable?

    init(
        stateKeyPath: ObjectIdentifier,
        actionKeyPath: ObjectIdentifier,
        additionalIdentifier: AnyHashable? = nil
    ) {
        self.stateKeyPath = stateKeyPath
        self.actionKeyPath = actionKeyPath
        self.additionalIdentifier = additionalIdentifier
    }
}
