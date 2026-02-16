//
//  ReduxMacro.swift
//  Redux
//
//  Created by Zhixin Du on 2025/12/12.
//
import Observation
import ReduxCore

// MARK: - Macro Declarations
// These macros eliminate boilerplate by auto-generating conformances and property wrappers.

/// Marks a struct/class/actor as a Redux reducer. Automatically applies:
/// - `@StateObservable` to the nested `State` struct
/// - `@ActionPath` to the nested `Action` enum
/// - `@MainActor` to the `body` property
/// - `Reducer` protocol conformance via extension
@attached(memberAttribute)
@attached(extension, conformances: Reducer, ActionPathable, names: named(AllActionPaths), named(allActionPaths))
public macro Reducer() = #externalMacro(
module: "ReduxMacros",
type: "ReducerMacro"
)

/// Makes a struct observable by synthesizing the Observation infrastructure:
/// `observableId`, `_registrar`, `access(keyPath:)`, and `withMutation(keyPath:_:)`.
/// Stored `var` properties are automatically wrapped with `@ObservableProperty`.
@attached(
member,
names:
named(observableId),
named(_registrar),
named(access),
named(withMutation)
)
@attached(memberAttribute)
@attached(extension, conformances: Observable)
public macro StateObservable() = #externalMacro(module: "ReduxMacros", type: "StateObservableMacro")

/// Generates observation-tracked accessors (init/get/set/_modify) for a stored property,
/// backed by a private `_`-prefixed storage variable marked `@ObservationIgnored`.
@attached(accessor, names: named(init), named(get), named(set))
@attached(peer, names: prefixed(_))
public macro ObservableProperty() =
#externalMacro(module: "ReduxMacros", type: "ObservablePropertyMacro")

/// Like `@ObservableProperty`, but compares `observableId` before triggering mutation notifications.
/// Use this for child state properties to avoid unnecessary observation updates when the identity hasn't changed.
@attached(accessor, names: named(init), named(get), named(set))
@attached(peer, names: prefixed(_))
public macro Child() =
#externalMacro(module: "ReduxMacros", type: "ChildMacro")

/// Generates an `AllActionPaths` struct with `ActionPath` properties for each enum case,
/// and conforms the enum to `ActionPathable`.
@attached(extension, conformances: ActionPathable, names: named(AllActionPaths), named(allActionPaths))
@attached(member, names: named(AllActionPaths), named(allActionPaths))
public macro ActionPath() = #externalMacro(
module: "ReduxMacros",
type: "ActionPathMacro"
)
