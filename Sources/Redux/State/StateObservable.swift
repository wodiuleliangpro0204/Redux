//
//  StateObservable.swift
//
//  Created by Zhixin Du on 2025/11/22.
//

import Foundation

/// A protocol for observable state types that carry a stable identity.
///
/// The `observableId` allows the `@Child` macro to compare identities before
/// triggering observation mutations, avoiding unnecessary UI updates when
/// the same logical state object is reassigned.
public protocol StateObservable: Observable {
    var observableId: ObservableId { get }
}

/// A unique, stable identity token for observable state instances.
public struct ObservableId: Identifiable, Equatable, Sendable {
    public let id = UUID()

    public init() { }
}

// MARK: - Runtime Equatable Check

/// Checks if two values of the same type are equal, returning `false` if the type is not `Equatable`.
///
/// Used by `@ObservableProperty` setter to skip mutation notifications when the value hasn't changed.
@inlinable
public func _isEqual<T>(_ lhs: T, _ rhs: T) -> Bool {
    guard let lhs = lhs as? any Equatable else { return false }
    return lhs._redux_isEqual(rhs)
}

extension Equatable {
    @usableFromInline
    func _redux_isEqual(_ other: Any) -> Bool {
        guard let other = other as? Self else { return false }
        return self == other
    }
}
