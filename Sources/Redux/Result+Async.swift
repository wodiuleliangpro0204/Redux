//
//  Result+Async.swift
//  Redux
//

extension Result where Failure == Error {
    /// Creates a `Result` by evaluating an async throwing closure.
    ///
    /// ```swift
    /// return .run { send in
    ///     let result = await Result { try await apiClient.fetch() }
    ///     send(.dataResponse(result))
    /// }
    /// ```
    public init(catching body: @Sendable () async throws -> Success) async where Success: Sendable {
        do {
            self = .success(try await body())
        } catch {
            self = .failure(error)
        }
    }
}
