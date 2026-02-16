//
//  Effect.swift
//  Redux
//
//  Created by Zhixin Du on 2025/10/24.
//

import Foundation

/// Represents a side effect returned by a reducer after processing an action.
///
/// Effects can be:
/// - `.none`: No side effect.
/// - `.run`: An async operation that can send new actions back to the store.
/// - `.cancel`: Cancels running effects by their IDs.
public struct Effect<Action> where Action: Sendable {
    public enum Operation {
        case none
        case run(@Sendable (_ send: Send<Action>) async -> Void, id: AnyHashable? = nil)
        case cancel(ids: Set<AnyHashable>)
        case combined([Effect<Action>])
    }

    public let operation: Operation

    public static var none: Self {
        Self(operation: .none)
    }

    public static func cancel(id: AnyHashable) -> Self {
        Self(operation: .cancel(ids: .init(arrayLiteral: id)))
    }

    /// Creates an async effect. Provide an `id` to enable cancellation.
    public static func run(id: AnyHashable? = nil, _ work: @escaping @MainActor @Sendable (_ send: Send<Action>) async -> Void) -> Self {
        Self(operation: .run(work, id: id))
    }
}

extension Effect {
    /// Transforms the action type of this effect using the given closure.
    public func map<T>(_ transform: @Sendable @escaping (Action) -> T) -> Effect<T> {
        switch operation {
        case .none:
            return .none
        case let .run(work, id):
            return .init(operation: .run({ sendT in
                let sendA = await Send<Action> { action in
                    sendT(transform(action))
                }
                await work(sendA)
            }, id: id))
        case .cancel(let ids):
            return .init(operation: .cancel(ids: ids))
        case .combined(let effects):
            return .init(operation: .combined(effects.map { $0.map(transform) }))
        }
    }

    /// Merges two effects into one. Each effect preserves its own ID for cancellation tracking.
    /// Cancel-and-run pairs with matching IDs resolve the cancellation.
    public func merge(with other: Self) -> Self {
        switch (self.operation, other.operation) {
        case (_, .none):
            return self
        case (.none, _):
            return other
        case (.cancel(let lhsIds), .cancel(let rhsIds)):
            return .init(operation: .cancel(ids: lhsIds.union(rhsIds)))
        case (.cancel(let cancelIds), .run(_, let runId)):
            if let runId, cancelIds.contains(runId) {
                let remaining = cancelIds.subtracting([runId])
                return remaining.isEmpty ? .none : .init(operation: .cancel(ids: remaining))
            }
            return Self(operation: .combined(Self.flatten(self, other)))
        case (.run(_, let runId), .cancel(let cancelIds)):
            if let runId, cancelIds.contains(runId) {
                let remaining = cancelIds.subtracting([runId])
                return remaining.isEmpty ? .none : .init(operation: .cancel(ids: remaining))
            }
            return Self(operation: .combined(Self.flatten(self, other)))
        default:
            return Self(operation: .combined(Self.flatten(self, other)))
        }
    }

    /// Flattens two effects into an array, unwrapping nested `.combined` and dropping `.none`.
    private static func flatten(_ lhs: Self, _ rhs: Self) -> [Self] {
        var result: [Self] = []
        switch lhs.operation {
        case .combined(let effects): result.append(contentsOf: effects)
        case .none: break
        default: result.append(lhs)
        }
        switch rhs.operation {
        case .combined(let effects): result.append(contentsOf: effects)
        case .none: break
        default: result.append(rhs)
        }
        return result
    }
}

/// A callable wrapper for dispatching actions back to the store from within an effect.
/// Automatically checks for task cancellation before sending.
@MainActor
public struct Send<Action> {
    let send: @MainActor @Sendable (Action) -> Void

    public init(send: @escaping @MainActor @Sendable (Action) -> Void) {
        self.send = send
    }

    public func callAsFunction(_ action: Action) {
        guard !Task.isCancelled else { return }
        self.send(action)
    }
}
