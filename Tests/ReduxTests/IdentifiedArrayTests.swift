//
//  IdentifiedArrayTests.swift
//  Redux
//

@testable import Redux
import XCTest

// Reuse TestChildState from ReduerTests.swift (already @StateObservable, Identifiable)

/// A simple Equatable + Identifiable + Observable type for Equatable tests.
private struct EqItem: Identifiable, Observable, Equatable, Sendable {
    let id: String
    var value: Int
}

@MainActor
final class IdentifiedArrayTests: XCTestCase {

    // MARK: - Initialization

    func testInit_Empty() {
        let array = IdentifiedArray<TestChildState>([])
        XCTAssertEqual(array.count, 0)
        XCTAssertTrue(array.isEmpty)
    }

    func testInit_WithElements() {
        let c1 = TestChildState(count: 1)
        let c2 = TestChildState(count: 2)
        let c3 = TestChildState(count: 3)

        let array = IdentifiedArray([c1, c2, c3])
        XCTAssertEqual(array.count, 3)
        XCTAssertEqual(array[id: c1.id]?.count, 1)
        XCTAssertEqual(array[id: c2.id]?.count, 2)
        XCTAssertEqual(array[id: c3.id]?.count, 3)
    }

    // MARK: - removeLast

    func testRemoveLast_RemovesAndReturnsLastElement() {
        let c1 = TestChildState(count: 1)
        let c2 = TestChildState(count: 2)
        var array = IdentifiedArray([c1, c2])

        let removed = array.removeLast()
        XCTAssertEqual(removed?.count, 2)
        XCTAssertEqual(removed?.id, c2.id)
        XCTAssertEqual(array.count, 1)
        XCTAssertNil(array[id: c2.id])
        XCTAssertNotNil(array[id: c1.id])
    }

    func testRemoveLast_EmptyArray_ReturnsNil() {
        var array = IdentifiedArray<TestChildState>([])
        let removed = array.removeLast()
        XCTAssertNil(removed)
    }

    func testRemoveLast_SingleElement_EmptiesArray() {
        let c1 = TestChildState(count: 1)
        var array = IdentifiedArray([c1])

        let removed = array.removeLast()
        XCTAssertEqual(removed?.id, c1.id)
        XCTAssertTrue(array.isEmpty)
    }

    // MARK: - removeFirst

    func testRemoveFirst_RemovesAndReturnsFirstElement() {
        let c1 = TestChildState(count: 1)
        let c2 = TestChildState(count: 2)
        let c3 = TestChildState(count: 3)
        var array = IdentifiedArray([c1, c2, c3])

        let removed = array.removeFirst()
        XCTAssertEqual(removed?.count, 1)
        XCTAssertEqual(removed?.id, c1.id)
        XCTAssertEqual(array.count, 2)
        XCTAssertNil(array[id: c1.id])

        // Indices should be re-built correctly
        XCTAssertEqual(array[0].id, c2.id)
        XCTAssertEqual(array[1].id, c3.id)
        XCTAssertEqual(array[id: c2.id]?.count, 2)
        XCTAssertEqual(array[id: c3.id]?.count, 3)
    }

    func testRemoveFirst_EmptyArray_ReturnsNil() {
        var array = IdentifiedArray<TestChildState>([])
        let removed = array.removeFirst()
        XCTAssertNil(removed)
    }

    // MARK: - removeSwap

    func testRemoveSwap_MiddleElement_SwapsWithLast() {
        let c1 = TestChildState(count: 1)
        let c2 = TestChildState(count: 2)
        let c3 = TestChildState(count: 3)
        var array = IdentifiedArray([c1, c2, c3])

        array.removeSwap(id: c1.id)

        XCTAssertEqual(array.count, 2)
        XCTAssertNil(array[id: c1.id])
        // c3 should have been swapped to index 0
        XCTAssertEqual(array[0].id, c3.id)
        XCTAssertEqual(array[1].id, c2.id)
    }

    func testRemoveSwap_LastElement_JustRemoves() {
        let c1 = TestChildState(count: 1)
        let c2 = TestChildState(count: 2)
        var array = IdentifiedArray([c1, c2])

        array.removeSwap(id: c2.id)

        XCTAssertEqual(array.count, 1)
        XCTAssertEqual(array[0].id, c1.id)
    }

    func testRemoveSwap_NonExistentId_NoOp() {
        let c1 = TestChildState(count: 1)
        var array = IdentifiedArray([c1])

        array.removeSwap(id: UUID())
        XCTAssertEqual(array.count, 1)
    }

    // MARK: - removeAll

    func testRemoveAll_ClearsEverything() {
        let c1 = TestChildState(count: 1)
        let c2 = TestChildState(count: 2)
        var array = IdentifiedArray([c1, c2])

        array.removeAll()

        XCTAssertTrue(array.isEmpty)
        XCTAssertEqual(array.count, 0)
        XCTAssertNil(array[id: c1.id])
        XCTAssertNil(array[id: c2.id])
    }

    // MARK: - RandomAccessCollection

    func testRandomAccessCollection_IterationOrder() {
        let c1 = TestChildState(count: 10)
        let c2 = TestChildState(count: 20)
        let c3 = TestChildState(count: 30)
        let array = IdentifiedArray([c1, c2, c3])

        let counts = array.map(\.count)
        XCTAssertEqual(counts, [10, 20, 30])
    }

    func testRandomAccessCollection_StartAndEndIndex() {
        let c1 = TestChildState(count: 1)
        let c2 = TestChildState(count: 2)
        let array = IdentifiedArray([c1, c2])

        XCTAssertEqual(array.startIndex, 0)
        XCTAssertEqual(array.endIndex, 2)
    }

    func testRandomAccessCollection_SubscriptByPosition() {
        let c1 = TestChildState(count: 100)
        let c2 = TestChildState(count: 200)
        let array = IdentifiedArray([c1, c2])

        XCTAssertEqual(array[0].count, 100)
        XCTAssertEqual(array[1].count, 200)
    }

    // MARK: - Identifiable conformance

    func testIdentifiable_UniqueIds() {
        let array1 = IdentifiedArray<TestChildState>([])
        let array2 = IdentifiedArray<TestChildState>([])

        XCTAssertNotEqual(array1.id, array2.id, "Each IdentifiedArray should have a unique ID")
    }

    // MARK: - Equatable conformance
    // Equatable compares only elements, not observableId.

    func testEquatable_SameInstance() {
        let item1 = EqItem(id: "a", value: 1)
        let array = IdentifiedArray([item1])

        XCTAssertEqual(array, array)
    }

    func testEquatable_CopiedInstance() {
        let item1 = EqItem(id: "a", value: 1)
        let array1 = IdentifiedArray([item1])
        let array2 = array1

        XCTAssertEqual(array1, array2)
    }

    func testEquatable_DifferentInstances_SameElements_AreEqual() {
        let item1 = EqItem(id: "a", value: 1)

        let array1 = IdentifiedArray([item1])
        let array2 = IdentifiedArray([item1])

        // Same elements → equal, regardless of observableId
        XCTAssertEqual(array1, array2)
    }

    func testEquatable_DifferentElements_AreNotEqual() {
        let array1 = IdentifiedArray([EqItem(id: "a", value: 1)])
        let array2 = IdentifiedArray([EqItem(id: "a", value: 2)])

        XCTAssertNotEqual(array1, array2)
    }

    // MARK: - Subscript set with update

    func testSubscriptSet_WithNewValue_Updates() {
        let c1 = TestChildState(count: 1)
        var array = IdentifiedArray([c1])

        var updated = TestChildState(count: 99)
        updated.id = c1.id
        array[id: c1.id] = updated

        XCTAssertEqual(array[id: c1.id]?.count, 99)
    }

    func testSubscriptSet_NonExistentId_NoOp() {
        let c1 = TestChildState(count: 1)
        var array = IdentifiedArray([c1])

        let newElement = TestChildState(count: 999)
        array[id: newElement.id] = newElement

        // Should not insert since ID doesn't exist
        XCTAssertEqual(array.count, 1)
    }

    // MARK: - Remove non-existent ID

    func testRemove_NonExistentId_NoOp() {
        let c1 = TestChildState(count: 1)
        var array = IdentifiedArray([c1])

        array.remove(id: UUID())
        XCTAssertEqual(array.count, 1)
    }

    // MARK: - Update non-existent ID

    func testUpdate_NonExistentId_NoOp() {
        let c1 = TestChildState(count: 1)
        var array = IdentifiedArray([c1])

        let c2 = TestChildState(count: 999)
        array.update(c2)

        XCTAssertEqual(array.count, 1)
        XCTAssertEqual(array[0].count, 1)
    }

    // MARK: - Index consistency after multiple operations

    func testIndexConsistency_AfterMultipleOperations() {
        let c1 = TestChildState(count: 1)
        let c2 = TestChildState(count: 2)
        let c3 = TestChildState(count: 3)
        let c4 = TestChildState(count: 4)

        var array = IdentifiedArray([c1, c2, c3])

        // Remove middle element
        array.remove(id: c2.id)
        XCTAssertEqual(array.count, 2)

        // Append a new element
        array.append(c4)
        XCTAssertEqual(array.count, 3)

        // Verify all lookups still work
        XCTAssertEqual(array[id: c1.id]?.count, 1)
        XCTAssertNil(array[id: c2.id])
        XCTAssertEqual(array[id: c3.id]?.count, 3)
        XCTAssertEqual(array[id: c4.id]?.count, 4)

        // Verify positional access
        XCTAssertEqual(array[0].id, c1.id)
        XCTAssertEqual(array[1].id, c3.id)
        XCTAssertEqual(array[2].id, c4.id)
    }
}
