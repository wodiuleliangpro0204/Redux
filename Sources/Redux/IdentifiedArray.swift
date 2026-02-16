//
//  IdentifiedArray.swift
//
//  Created by Zhixin Du on 2025/12/01.
//

/// Pairs an element ID with a child action, used by `ForEachReducer` to route
/// actions to the correct element in an `IdentifiedArray`.
public struct IdentifiedAction<ID: Hashable & Sendable, Action: Sendable>: Sendable {
    public let id: ID
    public let action: Action
}

/// An ordered collection of `Identifiable` elements with O(1) lookup by ID.
///
/// Maintains both an array (for ordering) and a dictionary index (for fast access).
/// Conforms to `StateObservable` so the observation system can track identity changes.
public struct IdentifiedArray<Element: Identifiable>: StateObservable {
    public let observableId = ObservableId()

    private var elements: [Element] = []
    /// Maps element IDs to their current index in the `elements` array.
    private var indexById: [Element.ID: Int] = [:]

    public init(arrayLiteral elements: Element...) {
        self.init(elements)
    }

    public init(_ elements: [Element]) {
        self.elements = elements
        self.indexById = [:]
        self.buildIndex()
    }

    /// Rebuilds the ID-to-index mapping from scratch.
    private mutating func buildIndex() {
        indexById.removeAll(keepingCapacity: true)
        for (index, element) in elements.enumerated() {
            indexById[element.id] = index
        }
    }

    public subscript(id id: Element.ID) -> Element? {
        get {
            guard let index = indexById[id] else { return nil }
            return elements[index]
        }
        set {
            guard indexById[id] != nil else { return }
            if let newValue {
                update(newValue)
            } else {
                remove(id: id)
            }
        }
    }

    public mutating func append(_ element: Element) {
        indexById[element.id] = elements.count
        elements.append(element)
    }

    public mutating func update(_ element: Element) {
        guard let index = indexById[element.id] else { return }
        elements[index] = element
    }

    public mutating func remove(id: Element.ID) {
        guard let index = indexById[id] else { return }
        elements.remove(at: index)
        indexById[id] = nil

        for i in index..<elements.count {
            indexById[elements[i].id] = i
        }
    }

    @discardableResult
    public mutating func removeLast() -> Element? {
        guard !elements.isEmpty else { return nil }
        let last = elements.removeLast()
        indexById[last.id] = nil
        return last
    }

    @discardableResult
    public mutating func removeFirst() -> Element? {
        guard !elements.isEmpty else { return nil }
        let first = elements.removeFirst()
        indexById[first.id] = nil
        for i in 0..<elements.count {
            indexById[elements[i].id] = i
        }
        return first
    }

    /// O(1) removal by swapping the target with the last element. Does not preserve order.
    mutating func removeSwap(id: Element.ID) {
        guard let index = indexById[id] else { return }
        let last = elements.removeLast()
        indexById[id] = nil

        if index < elements.count {
            elements[index] = last
            indexById[last.id] = index
        }
    }

    public mutating func removeAll() {
        elements.removeAll()
        indexById.removeAll()
    }
}

extension IdentifiedArray: RandomAccessCollection {
    public var startIndex: Int { elements.startIndex }
    public var endIndex: Int { elements.endIndex }

    public subscript(position: Int) -> Element {
        elements[position]
    }
}

extension IdentifiedArray: Identifiable {
    public var id: String {
        observableId.id.uuidString
    }
}

extension IdentifiedArray: Equatable where Element: Equatable {
    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.elements == rhs.elements
    }
}

extension IdentifiedArray: Sendable where Element: Sendable, Element.ID: Sendable {
}
extension IdentifiedAction: Equatable where Action: Equatable, ID: Equatable {
}
