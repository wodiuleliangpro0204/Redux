//
//  EffectTests.swift
//  Redux
//

@testable import Redux
import XCTest

@MainActor
final class EffectTests: XCTestCase {

    // MARK: - Effect.none

    func testEffectNone_IsNoneOperation() {
        let effect: Effect<String> = .none
        if case .none = effect.operation {
            // expected
        } else {
            XCTFail("Expected .none operation")
        }
    }

    // MARK: - Effect.cancel

    func testEffectCancel_CreatesCorrectCancelIds() {
        let effect: Effect<String> = .cancel(id: "myId")
        if case .cancel(let ids) = effect.operation {
            XCTAssertEqual(ids, Set([AnyHashable("myId")]))
        } else {
            XCTFail("Expected .cancel operation")
        }
    }

    // MARK: - Effect.run

    func testEffectRun_ExecutesWork() async {
        let expectation = XCTestExpectation(description: "Effect work executed")

        let effect: Effect<String> = .run { _ in
            expectation.fulfill()
        }

        if case let .run(work, _) = effect.operation {
            await work(Send { _ in })
        }

        await fulfillment(of: [expectation], timeout: 1.0)
    }

    func testEffectRun_WithId() {
        let effect: Effect<String> = .run(id: "timer") { _ in }
        if case let .run(_, id) = effect.operation {
            XCTAssertEqual(id, AnyHashable("timer"))
        } else {
            XCTFail("Expected .run operation")
        }
    }

    func testEffectRun_WithoutId() {
        let effect: Effect<String> = .run { _ in }
        if case let .run(_, id) = effect.operation {
            XCTAssertNil(id)
        } else {
            XCTFail("Expected .run operation")
        }
    }

    // MARK: - Effect.map

    func testMap_None_ReturnsNone() {
        let effect: Effect<Int> = .none
        let mapped: Effect<String> = effect.map { "\($0)" }

        if case .none = mapped.operation {
            // expected
        } else {
            XCTFail("Mapping .none should produce .none")
        }
    }

    func testMap_Cancel_PreservesIds() {
        let effect: Effect<Int> = .cancel(id: "x")
        let mapped: Effect<String> = effect.map { "\($0)" }

        if case .cancel(let ids) = mapped.operation {
            XCTAssertEqual(ids, Set([AnyHashable("x")]))
        } else {
            XCTFail("Mapping .cancel should preserve cancel IDs")
        }
    }

    func testMap_Run_TransformsAction() async {
        var received: [String] = []

        let effect: Effect<Int> = .run(id: "test") { send in
            send(42)
        }

        let mapped: Effect<String> = effect.map { "value:\($0)" }

        if case let .run(work, id) = mapped.operation {
            XCTAssertEqual(id, AnyHashable("test"))
            await work(Send { action in
                received.append(action)
            })
        }

        XCTAssertEqual(received, ["value:42"])
    }

    // MARK: - Effect.merge

    func testMerge_NoneWithNone_ReturnsNone() {
        let a: Effect<Int> = .none
        let b: Effect<Int> = .none
        let merged = a.merge(with: b)

        // none merged with none should be none (first case: (_, .none) returns self which is .none)
        if case .none = merged.operation {
            // expected
        } else {
            XCTFail("Merging two .none effects should produce .none")
        }
    }

    func testMerge_RunWithNone_ReturnsSelf() async {
        var ran = false
        let a: Effect<Int> = .run { _ in ran = true }
        let b: Effect<Int> = .none

        let merged = a.merge(with: b)

        if case let .run(work, _) = merged.operation {
            await work(Send { _ in })
            XCTAssertTrue(ran)
        } else {
            XCTFail("Merging .run with .none should return the .run")
        }
    }

    func testMerge_NoneWithRun_ReturnsOther() async {
        var ran = false
        let a: Effect<Int> = .none
        let b: Effect<Int> = .run { _ in ran = true }

        let merged = a.merge(with: b)

        if case let .run(work, _) = merged.operation {
            await work(Send { _ in })
            XCTAssertTrue(ran)
        } else {
            XCTFail("Merging .none with .run should return the .run")
        }
    }

    func testMerge_RunWithRun_ProducesCombined() {
        let a: Effect<Int> = .run(id: "a") { _ in }
        let b: Effect<Int> = .run(id: "b") { _ in }

        let merged = a.merge(with: b)

        if case .combined(let effects) = merged.operation {
            XCTAssertEqual(effects.count, 2, "Should contain both effects")
            // Each effect should preserve its own ID
            if case .run(_, let id1) = effects[0].operation,
               case .run(_, let id2) = effects[1].operation {
                XCTAssertEqual(id1, AnyHashable("a"))
                XCTAssertEqual(id2, AnyHashable("b"))
            } else {
                XCTFail("Combined effects should both be .run")
            }
        } else {
            XCTFail("Merging two .run effects should produce .combined")
        }
    }

    func testMerge_CancelWithCancel_UnionIds() {
        let a: Effect<Int> = .cancel(id: "a")
        let b: Effect<Int> = .cancel(id: "b")
        let merged = a.merge(with: b)

        if case .cancel(let ids) = merged.operation {
            XCTAssertEqual(ids, Set([AnyHashable("a"), AnyHashable("b")]))
        } else {
            XCTFail("Merging two .cancel should union their IDs")
        }
    }

    func testMerge_CancelWithRun_MatchingId_ResolvesToCancel() {
        let cancel: Effect<Int> = .cancel(id: "x")
        let run: Effect<Int> = .run(id: "x") { _ in }

        let merged = cancel.merge(with: run)

        // Cancel with ID "x" merged with run ID "x": cancel wins, ID "x" removed from cancel set
        if case .cancel(let ids) = merged.operation {
            XCTAssertTrue(ids.isEmpty, "Matched cancel+run should resolve, leaving empty cancel set")
        } else if case .none = merged.operation {
            // also acceptable
        } else {
            XCTFail("Expected cancel resolution")
        }
    }

    func testMerge_CancelWithRun_NonMatchingId_ProducesCombined() {
        let cancel: Effect<Int> = .cancel(id: "a")
        let run: Effect<Int> = .run(id: "b") { _ in }

        let merged = cancel.merge(with: run)

        if case .combined(let effects) = merged.operation {
            XCTAssertEqual(effects.count, 2, "Both cancel and run should be preserved")
        } else {
            XCTFail("Non-matching cancel+run should produce .combined")
        }
    }

    func testMerge_RunWithCancel_MatchingId_ResolvesToCancel() {
        let run: Effect<Int> = .run(id: "x") { _ in }
        let cancel: Effect<Int> = .cancel(id: "x")

        let merged = run.merge(with: cancel)

        if case .cancel(let ids) = merged.operation {
            XCTAssertTrue(ids.isEmpty)
        } else if case .none = merged.operation {
            // also acceptable
        } else {
            XCTFail("Expected cancel resolution")
        }
    }

    func testMerge_RunWithCancel_NonMatchingId_ProducesCombined() {
        let run: Effect<Int> = .run(id: "a") { _ in }
        let cancel: Effect<Int> = .cancel(id: "b")

        let merged = run.merge(with: cancel)

        if case .combined(let effects) = merged.operation {
            XCTAssertEqual(effects.count, 2, "Both run and cancel should be preserved")
        } else {
            XCTFail("Non-matching run+cancel should produce .combined")
        }
    }

    // MARK: - Effect.combined

    func testMerge_ThreeRuns_FlattensToCombined() {
        let a: Effect<Int> = .run(id: "a") { _ in }
        let b: Effect<Int> = .run(id: "b") { _ in }
        let c: Effect<Int> = .run(id: "c") { _ in }

        let merged = a.merge(with: b).merge(with: c)

        if case .combined(let effects) = merged.operation {
            XCTAssertEqual(effects.count, 3, "Three merged runs should flatten into 3 effects")
        } else {
            XCTFail("Expected .combined")
        }
    }

    func testMap_Combined_MapsAllEffects() async {
        var received: [String] = []

        let a: Effect<Int> = .run(id: "a") { send in send(1) }
        let b: Effect<Int> = .run(id: "b") { send in send(2) }

        let merged = a.merge(with: b)
        let mapped: Effect<String> = merged.map { "v:\($0)" }

        if case .combined(let effects) = mapped.operation {
            XCTAssertEqual(effects.count, 2)
            for effect in effects {
                if case let .run(work, _) = effect.operation {
                    await work(Send { received.append($0) })
                }
            }
            XCTAssertEqual(Set(received), Set(["v:1", "v:2"]))
        } else {
            XCTFail("Expected .combined after mapping")
        }
    }

    func testMerge_CancelWithRun_MatchingId_ResolvesToNone() {
        let cancel: Effect<Int> = .cancel(id: "x")
        let run: Effect<Int> = .run(id: "x") { _ in }

        let merged = cancel.merge(with: run)

        // Single cancel ID matched single run ID → resolves to .none
        if case .none = merged.operation {
            // expected
        } else if case .cancel(let ids) = merged.operation, ids.isEmpty {
            // also acceptable
        } else {
            XCTFail("Matching cancel+run with single ID should resolve to .none, got \(merged.operation)")
        }
    }

    // MARK: - Send

    func testSend_CallAsFunction_DispatchesAction() {
        var received: [Int] = []
        let send = Send<Int> { received.append($0) }

        send(1)
        send(2)

        XCTAssertEqual(received, [1, 2])
    }
}
