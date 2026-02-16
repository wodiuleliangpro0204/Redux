//
//  TypeAliases.swift
//  Redux
//
//  Created by Zhixin Du on 2025/12/03.
//

import ReduxCore

/// Convenience alias: `StoreOf<MyFeature>` instead of `Store<MyFeature.State, MyFeature.Action>`.
public typealias StoreOf<R: Reducer> = Store<R.State, R.Action>

// Sendable key path aliases for strict concurrency compliance.
public typealias SendableWritableKeyPath<R, V> = Sendable & WritableKeyPath<R, V>
public typealias SendableKeyPath<R, V> = Sendable & KeyPath<R, V>
public typealias SendablePartialKeyPath<R> = Sendable & PartialKeyPath<R>

/// Key path into `AllActionPaths` that resolves to an `ActionPath` for a child action.
public typealias ActionKeyPath<A: ActionPathable, ChildAction> = KeyPath<A.AllActionPaths, ActionPath<A, ChildAction>>

/// Key path for identified (collection-element) child actions, pairing an element ID with its action.
public typealias IdentifiedActionKeyPath<A: ActionPathable, ChildStateId: Hashable & Sendable, ChildAction> = KeyPath<A.AllActionPaths, ActionPath<A, IdentifiedAction<ChildStateId, ChildAction>>>
