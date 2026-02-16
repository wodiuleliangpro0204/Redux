//
//  Store+Binding.swift
//
//  Created by Zhixin Du on 2025/11/27.
//

import SwiftUI

/// Conform your `Action` enum to `BindableAction` to enable two-way SwiftUI bindings
/// that dispatch actions through the store instead of mutating state directly.
public protocol BindableAction<State> {
    associatedtype State
    static func binding(_ action: BindingAction<State>) -> Self
}

/// Encapsulates a key path and a new value, used by `BindableAction` to apply
/// state mutations dispatched from SwiftUI bindings.
public struct BindingAction<R>: Sendable {
    let keyPath: SendablePartialKeyPath<R>
    private let _apply: @Sendable (inout R) -> Void

    init<V>(keyPath: SendableWritableKeyPath<R, V>, value: V) where V: Sendable {
        self.keyPath = keyPath as SendablePartialKeyPath<R>
        self._apply = { root in
            root[keyPath: keyPath] = value
        }
    }

    /// Pattern matching support: `case \State.fieldName = bindingAction`.
    public static func ~= <Value>(
        keyPath: WritableKeyPath<R, Value>,
        bindingAction: Self
    ) -> Bool {
        keyPath == bindingAction.keyPath
    }

    /// Applies the stored value to the given state.
    public func apply(to root: inout R) {
        _apply(&root)
    }
}

extension Store {
    /// Creates a SwiftUI `Binding` that reads from state and dispatches a `BindingAction` on write.
    public func binding<Value: Sendable>(_ keyPath: SendableWritableKeyPath<State, Value>) -> Binding<Value> where Action: BindableAction, Action.State == State {
        .init {
            self.state[keyPath: keyPath]
        } set: {
            self.send(.binding(.init(keyPath: keyPath, value: $0)))
        }
    }
}

extension Binding {
    /// Converts an optional binding into a `Bool` binding for presentation (e.g. `.sheet`).
    public func isPresented<V: Sendable>() -> Binding<Bool> where Value == V? {
        .init( get: { wrappedValue != nil }, set: { if !$0 { wrappedValue = nil} })
    }
}
