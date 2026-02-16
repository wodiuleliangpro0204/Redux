//
//  StateObservableTests.swift
//  Redux
//

@testable import Redux
import XCTest

@MainActor
final class StateObservableTests: XCTestCase {

    // MARK: - ObservableId

    func testObservableId_UniquePerInstance() {
        let id1 = ObservableId()
        let id2 = ObservableId()

        XCTAssertNotEqual(id1, id2)
    }

    func testObservableId_SameInstanceIsEqual() {
        let id1 = ObservableId()
        let id2 = id1

        XCTAssertEqual(id1, id2)
    }

    func testObservableId_HasUniqueUUID() {
        let id1 = ObservableId()
        let id2 = ObservableId()

        XCTAssertNotEqual(id1.id, id2.id)
    }

    // MARK: - IdentifiedAction

    func testIdentifiedAction_Equatable() {
        let a1 = IdentifiedAction(id: "x", action: 1)
        let a2 = IdentifiedAction(id: "x", action: 1)
        let a3 = IdentifiedAction(id: "y", action: 1)
        let a4 = IdentifiedAction(id: "x", action: 2)

        XCTAssertEqual(a1, a2)
        XCTAssertNotEqual(a1, a3)
        XCTAssertNotEqual(a1, a4)
    }

    func testIdentifiedAction_Properties() {
        let action = IdentifiedAction(id: 42, action: "hello")

        XCTAssertEqual(action.id, 42)
        XCTAssertEqual(action.action, "hello")
    }

    // MARK: - ActionPath

    func testActionPath_EmbedAndExtract_Roundtrip() {
        let path = ActionPath<String, Int>(
            embed: { "value:\($0)" },
            extract: {
                guard $0.hasPrefix("value:"),
                      let num = Int($0.dropFirst(6))
                else { return nil }
                return num
            }
        )

        let embedded = path.embed(42)
        XCTAssertEqual(embedded, "value:42")

        let extracted = path.extract("value:42")
        XCTAssertEqual(extracted, 42)

        let failed = path.extract("other:42")
        XCTAssertNil(failed)
    }
}
