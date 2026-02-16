//
//  Dependency.swift
//  Redux
//
//  Created by Zhixin Du on 2025/10/27.
//

/// A lightweight dependency injection container that stores dependencies by type.
///
/// Uses `@TaskLocal` to propagate dependencies through the async call chain,
/// ensuring each store's effects run with the correct dependency context.
public struct DependencyContainer: @unchecked Sendable {
    @TaskLocal public static var current = Self()
    private var storage: [ObjectIdentifier: Any] = [:]

    public init() { }

    /// Type-based subscript for getting/setting dependencies. Crashes if a dependency is missing.
    public subscript<Value>(value: Value.Type) -> Value {
        get {
            guard let value = storage[ObjectIdentifier(value)] as? Value else {
                fatalError(
                    "Missing dependency. Ensure that all dependencies are set on the store to guarantee correct DI."
                )
            }
            return value
        }
        set {
            storage[ObjectIdentifier(value)] = newValue
        }
    }

    /// Runs an operation with a modified copy of the current dependency container.
    public static func withValues<R>(
        _ updateValues: (inout Self) -> Void,
        operation: () throws -> R
    ) rethrows -> R {
        var values = current
        updateValues(&values)
        return try $current.withValue(values, operation: operation)
    }
}

/// A property wrapper that reads a dependency from the current `DependencyContainer`.
///
/// Usage: `@Dependency var apiClient: APIClient`
@propertyWrapper
public struct Dependency<Value: Sendable> {
    public var wrappedValue: Value {
        DependencyContainer.current[Value.self]
    }

    public init() {}
}
