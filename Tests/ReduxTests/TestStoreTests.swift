//
//  TestStoreTests.swift
//  Redux
//

@testable import Redux
import ReduxCore
import XCTest

// MARK: - Test Reducer

private struct CounterReducer: Reducer {
    struct State: Observable, Sendable, Equatable {
        var count: Int = 0
        var label: String = ""
    }

    enum Action: Sendable, Equatable {
        case increment
        case decrement
        case setLabel(String)
        case asyncIncrement
        case asyncIncrementResponse
        case startCancellable
        case cancellableCompleted
        case cancelEffect
        case multiEffect
    }

    func reduce(_ state: inout State, action: Action) -> Effect<Action> {
        switch action {
        case .increment:
            state.count += 1
            return .none

        case .decrement:
            state.count -= 1
            return .none

        case .setLabel(let label):
            state.label = label
            return .none

        case .asyncIncrement:
            return .run { send in
                send(.asyncIncrementResponse)
            }

        case .asyncIncrementResponse:
            state.count += 1
            return .none

        case .startCancellable:
            return .run(id: "work") { send in
                try? await Task.sleep(nanoseconds: 999_000_000_000)
                send(.cancellableCompleted)
            }

        case .cancellableCompleted:
            state.label = "completed"
            return .none

        case .cancelEffect:
            return .cancel(id: "work")

        case .multiEffect:
            return Effect.run { send in
                send(.setLabel("first"))
            }.merge(with: .run { send in
                send(.increment)
            })
        }
    }
}

// MARK: - Chained Effect Reducer

private struct ChainedReducer: Reducer {
    struct State: Observable, Sendable, Equatable {
        var step: Int = 0
    }

    enum Action: Sendable, Equatable {
        case start
        case step1Done
        case step2Done
    }

    func reduce(_ state: inout State, action: Action) -> Effect<Action> {
        switch action {
        case .start:
            return .run { send in send(.step1Done) }
        case .step1Done:
            state.step = 1
            return .run { send in send(.step2Done) }
        case .step2Done:
            state.step = 2
            return .none
        }
    }
}

// MARK: - Dependency Reducer

private final class MockCounter: Sendable {
    let value: Int
    init(value: Int) { self.value = value }
}

private struct DepReducer: Reducer {
    struct State: Observable, Sendable, Equatable {
        var result: Int = 0
    }

    enum Action: Sendable, Equatable {
        case fetch
        case fetched(Int)
    }

    func reduce(_ state: inout State, action: Action) -> Effect<Action> {
        switch action {
        case .fetch:
            return .run { send in
                @Dependency var counter: MockCounter
                send(.fetched(counter.value))
            }
        case .fetched(let value):
            state.result = value
            return .none
        }
    }
}

// MARK: - Multiple Immediate Effects Reducer

private struct MultiEffectReducer: Reducer {
    struct State: Observable, Sendable, Equatable {
        var results: [String] = []
        var isLoading: Bool = false
    }

    enum Action: Sendable, Equatable {
        case fetchAll
        case fetchWithChain
        case resultA(String)
        case resultB(String)
        case resultC(String)
        case chainStep1
        case chainStep2
    }

    func reduce(_ state: inout State, action: Action) -> Effect<Action> {
        switch action {
        case .fetchAll:
            // 3 immediate effects — arrival order is task creation order: A, B, C
            state.isLoading = true
            return Effect.run { send in
                send(.resultA("from-A"))
            }
            .merge(with: .run { send in
                send(.resultB("from-B"))
            })
            .merge(with: .run { send in
                send(.resultC("from-C"))
            })

        case .fetchWithChain:
            // Effect1 chains (step1 → step2), Effect2 sends resultA
            // Task creation order: chainStep1, resultA, then chainStep2 (from chained effect)
            return Effect.run { send in
                send(.chainStep1)
            }
            .merge(with: .run { send in
                send(.resultA("parallel"))
            })

        case .resultA(let value):
            state.results.append("A:\(value)")
            return .none

        case .resultB(let value):
            state.results.append("B:\(value)")
            return .none

        case .resultC(let value):
            state.results.append("C:\(value)")
            state.isLoading = false
            return .none

        case .chainStep1:
            state.results.append("chain:step1")
            return .run { send in
                send(.chainStep2)
            }

        case .chainStep2:
            state.results.append("chain:step2")
            return .none
        }
    }
}

// MARK: - Order > Payment > FraudCheck Reducers (all immediate, no sleep)

private struct FraudCheckState: Observable, Sendable, Equatable {
    var score: Int = 0
    var log: [String] = []
}

private enum FraudCheckAction: Sendable, Equatable {
    case verify
    case verifyCompleted(String)
}

private struct FraudCheckReducer: Reducer {
    func reduce(_ state: inout FraudCheckState, action: FraudCheckAction) -> Effect<FraudCheckAction> {
        switch action {
        case .verify:
            state.score += 1
            return .run { send in
                send(.verifyCompleted("verified"))
            }
        case .verifyCompleted(let msg):
            state.log.append(msg)
            return .none
        }
    }
}

private struct PaymentState: Observable, Sendable, Equatable {
    var amount: Int = 0
    var log: [String] = []
    var fraudCheck: FraudCheckState = FraudCheckState()
}

private enum PaymentAction: Sendable, Equatable, ActionPathable {
    case charge
    case chargeCompleted(String)
    case fraudCheck(FraudCheckAction)

    struct AllActionPaths {
        let fraudCheck = ActionPath<PaymentAction, FraudCheckAction>(
            embed: { .fraudCheck($0) },
            extract: { guard case let .fraudCheck(a) = $0 else { return nil }; return a }
        )
    }
    static var allActionPaths: AllActionPaths { AllActionPaths() }
}

private struct PaymentReducer: Reducer {
    func reduce(_ state: inout PaymentState, action: PaymentAction) -> Effect<PaymentAction> {
        switch action {
        case .charge:
            state.amount += 10
            return .run { send in
                send(.chargeCompleted("charged"))
            }
        case .chargeCompleted(let msg):
            state.log.append(msg)
            return .none
        case .fraudCheck:
            return .none
        }
    }
}

private struct OrderState: Observable, Sendable, Equatable {
    var status: String = ""
    var log: [String] = []
    var payment: PaymentState = PaymentState()
}

private enum OrderAction: Sendable, Equatable, ActionPathable {
    case submitOrder
    case orderConfirmed(String)
    case payment(PaymentAction)

    struct AllActionPaths {
        let payment = ActionPath<OrderAction, PaymentAction>(
            embed: { .payment($0) },
            extract: { guard case let .payment(a) = $0 else { return nil }; return a }
        )
    }
    static var allActionPaths: AllActionPaths { AllActionPaths() }
}

private struct OrderCoreReducer: Reducer {
    func reduce(_ state: inout OrderState, action: OrderAction) -> Effect<OrderAction> {
        switch action {
        case .submitOrder:
            state.status = "submitted"
            return .run { send in
                send(.orderConfirmed("confirmed"))
            }
        case .orderConfirmed(let msg):
            state.log.append(msg)
            return .none
        case .payment(.chargeCompleted(let msg)):
            state.log.append("order-saw:\(msg)")
            return .none
        case .payment(.fraudCheck(.verifyCompleted(let msg))):
            state.log.append("order-saw:\(msg)")
            return .none
        case .payment:
            return .none
        }
    }
}

@MainActor
private func makeOrderReducer() -> some Reducer<OrderState, OrderAction> {
    let core = OrderCoreReducer()

    let paymentWithFraudCheck = CombinedReducer<PaymentState, PaymentAction>(reducers: [
        PaymentReducer(),
        ScopedReducer(
            toChildState: \PaymentState.fraudCheck,
            toChildAction: \PaymentAction.AllActionPaths.fraudCheck,
            child: FraudCheckReducer()
        )
    ])

    let composed = CombinedReducer<OrderState, OrderAction>(reducers: [
        core,
        ScopedReducer(
            toChildState: \OrderState.payment,
            toChildAction: \OrderAction.AllActionPaths.payment,
            child: paymentWithFraudCheck
        )
    ])

    return AnyReducer<OrderState, OrderAction> { state, action in
        let baseEffect = composed.reduce(&state, action: action)

        if case .submitOrder = action {
            let chargeEffect = Effect<OrderAction>.run { send in
                send(.payment(.charge))
            }
            let fraudCheckEffect = Effect<OrderAction>.run { send in
                send(.payment(.fraudCheck(.verify)))
            }
            return baseEffect.merge(with: chargeEffect).merge(with: fraudCheckEffect)
        }

        return baseEffect
    }
}

// MARK: - Tests

@MainActor
final class TestStoreTests: XCTestCase {

    // MARK: - send

    func testSend_UpdatesStateImmediately() async {
        let store = TestStore(
            initialState: CounterReducer.State(),
            reducer: CounterReducer()
        )

        store.send(.increment) { $0.count = 1 }
        store.send(.increment) { $0.count = 2 }
        store.send(.decrement) { $0.count = 1 }
        await store.finish()
    }

    func testSend_EffectDoesNotChangeStateUntilReceived() async {
        let store = TestStore(
            initialState: CounterReducer.State(),
            reducer: CounterReducer()
        )

        store.send(.asyncIncrement) { _ in }

        await store.receive(.asyncIncrementResponse) {
            $0.count = 1
        }
        await store.finish()
    }

    // MARK: - receive

    func testReceive_ProcessesQueuedAction() async {
        let store = TestStore(
            initialState: CounterReducer.State(),
            reducer: CounterReducer()
        )

        store.send(.asyncIncrement) { _ in }

        await store.receive(.asyncIncrementResponse) {
            $0.count = 1
        }
        await store.finish()
    }

    func testReceive_ChainedEffects() async {
        let store = TestStore(
            initialState: ChainedReducer.State(),
            reducer: ChainedReducer()
        )

        store.send(.start) { _ in }

        await store.receive(.step1Done) {
            $0.step = 1
        }
        await store.receive(.step2Done) {
            $0.step = 2
        }
        await store.finish()
    }

    // MARK: - Cancellation

    func testCancellation_CancelledEffectDoesNotSend() async {
        let store = TestStore(
            initialState: CounterReducer.State(),
            reducer: CounterReducer()
        )

        store.send(.startCancellable) { _ in }
        store.send(.cancelEffect) { _ in }

        await store.finish()
    }

    func testCancellation_SameIdReplacesEffect() async {
        let store = TestStore(
            initialState: CounterReducer.State(),
            reducer: CounterReducer()
        )

        // First startCancellable launches a long-lived effect with id "work".
        // Second startCancellable replaces it (same id), also long-lived.
        // cancelEffect cancels the current "work" effect.
        // Nothing should arrive.
        store.send(.startCancellable) { _ in }
        store.send(.startCancellable) { _ in }
        store.send(.cancelEffect) { _ in }

        await store.finish()
    }

    // MARK: - finish

    func testFinish_SucceedsWhenAllProcessed() async {
        let store = TestStore(
            initialState: CounterReducer.State(),
            reducer: CounterReducer()
        )

        store.send(.asyncIncrement) { _ in }
        await store.receive(.asyncIncrementResponse) {
            $0.count = 1
        }
        await store.finish()
    }

    // MARK: - Dependencies

    func testDependencyInjection() async {
        var deps = DependencyContainer()
        deps[MockCounter.self] = MockCounter(value: 42)

        let store = TestStore(
            initialState: DepReducer.State(),
            reducer: DepReducer(),
            dependencies: deps
        )

        store.send(.fetch) { _ in }

        await store.receive(.fetched(42)) {
            $0.result = 42
        }
        await store.finish()
    }

    // MARK: - Combined Effects

    /// multiEffect merges two immediate effects. Tasks on @MainActor run in creation order,
    /// so setLabel("first") arrives before increment.
    func testCombinedEffects() async {
        let store = TestStore(
            initialState: CounterReducer.State(),
            reducer: CounterReducer()
        )

        store.send(.multiEffect) { _ in }

        await store.receive(.setLabel("first")) {
            $0.label = "first"
        }
        await store.receive(.increment) {
            $0.count = 1
        }
        await store.finish()
    }

    // MARK: - Full Flow

    func testFullFlow_FetchWithMockAPI() async {
        var deps = DependencyContainer()
        deps[MockCounter.self] = MockCounter(value: 100)

        let store = TestStore(
            initialState: DepReducer.State(),
            reducer: DepReducer(),
            dependencies: deps
        )

        store.send(.fetch) { _ in }

        await store.receive(.fetched(100)) {
            $0.result = 100
        }
        await store.finish()
    }

    // MARK: - Multiple Immediate Effects

    /// 3 merged immediate effects — order is deterministic: A, B, C (task creation order).
    func testMultipleEffects_AllArrive() async {
        let store = TestStore(
            initialState: MultiEffectReducer.State(),
            reducer: MultiEffectReducer()
        )

        store.send(.fetchAll) {
            $0.isLoading = true
        }

        await store.receive(.resultA("from-A")) {
            $0.results = ["A:from-A"]
        }
        await store.receive(.resultB("from-B")) {
            $0.results = ["A:from-A", "B:from-B"]
        }
        await store.receive(.resultC("from-C")) {
            $0.results = ["A:from-A", "B:from-B", "C:from-C"]
            $0.isLoading = false
        }
        await store.finish()
    }

    /// Parallel effects: Effect1 chains (step1 → step2), Effect2 sends resultA.
    /// Task creation order: chainStep1, resultA, then chainStep2 (from chained effect).
    func testMultipleEffects_WithChainedEffect() async {
        let store = TestStore(
            initialState: MultiEffectReducer.State(),
            reducer: MultiEffectReducer()
        )

        store.send(.fetchWithChain) { _ in }

        await store.receive(.chainStep1) {
            $0.results = ["chain:step1"]
        }
        await store.receive(.resultA("parallel")) {
            $0.results = ["chain:step1", "A:parallel"]
        }
        await store.receive(.chainStep2) {
            $0.results = ["chain:step1", "A:parallel", "chain:step2"]
        }
        await store.finish()
    }

    // MARK: - Order > Payment > FraudCheck Composition

    /// All effects are immediate — order is determined by task creation, not timing.
    ///
    /// Action flow (deterministic):
    ///   send(.submitOrder) → status = "submitted"
    ///     merged effects: orderConfirmed, charge, fraudCheck (task creation order)
    ///   receive .orderConfirmed → log = ["confirmed"]
    ///   receive .payment(.charge) → payment.amount = 10, chains chargeCompleted
    ///   receive .payment(.fraudCheck(.verify)) → fraudCheck.score = 1, chains verifyCompleted
    ///   receive .payment(.chargeCompleted) → payment.log, order observes
    ///   receive .payment(.fraudCheck(.verifyCompleted)) → fraudCheck.log, order observes
    func testOrder_SubmitTriggersAllLayers() async {
        let reducer = makeOrderReducer()
        let store = TestStore(
            initialState: OrderState(),
            reducer: reducer
        )

        store.send(.submitOrder) {
            $0.status = "submitted"
        }

        // Immediate effects in task creation order: base(orderConfirmed), charge, fraudCheck
        await store.receive(.orderConfirmed("confirmed")) {
            $0.log = ["confirmed"]
        }
        await store.receive(.payment(.charge)) {
            $0.payment.amount = 10
        }
        await store.receive(.payment(.fraudCheck(.verify))) {
            $0.payment.fraudCheck.score = 1
        }

        // Chained effects in task creation order: chargeCompleted, then verifyCompleted
        await store.receive(.payment(.chargeCompleted("charged"))) {
            $0.payment.log = ["charged"]
            $0.log = ["confirmed", "order-saw:charged"]
        }
        await store.receive(.payment(.fraudCheck(.verifyCompleted("verified")))) {
            $0.payment.fraudCheck.log = ["verified"]
            $0.log = ["confirmed", "order-saw:charged", "order-saw:verified"]
        }

        await store.finish()
    }

    /// Directly dispatch payment action — only payment and order react.
    func testOrder_DirectPaymentAction() async {
        let reducer = makeOrderReducer()
        let store = TestStore(
            initialState: OrderState(),
            reducer: reducer
        )

        store.send(.payment(.charge)) {
            $0.payment.amount = 10
        }

        await store.receive(.payment(.chargeCompleted("charged"))) {
            $0.payment.log = ["charged"]
            $0.log = ["order-saw:charged"]
        }
        await store.finish()
    }

    /// Directly dispatch fraud check action — bubbles up through payment to order.
    func testOrder_DirectFraudCheckAction() async {
        let reducer = makeOrderReducer()
        let store = TestStore(
            initialState: OrderState(),
            reducer: reducer
        )

        store.send(.payment(.fraudCheck(.verify))) {
            $0.payment.fraudCheck.score = 1
        }

        await store.receive(.payment(.fraudCheck(.verifyCompleted("verified")))) {
            $0.payment.fraudCheck.log = ["verified"]
            $0.log = ["order-saw:verified"]
        }
        await store.finish()
    }
}
