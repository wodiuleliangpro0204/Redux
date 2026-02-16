# Redux

A lightweight, type-safe Redux architecture library for Swift, built on modern Swift concurrency and the Observation framework.

## Requirements

- Swift 6.0+
- iOS 17+ / macOS 15+

## Installation

Add the package to your `Package.swift`:

```swift
dependencies: [
    .package(url: "<repository-url>", from: "1.0.0")
]
```

Then add `"Redux"` as a dependency to your target:

```swift
.target(name: "MyApp", dependencies: ["Redux"])
```

## Overview

Redux provides unidirectional data flow for Swift applications:

```
Action -> Reducer -> State -> View
              |
              v
           Effect -> async work -> Action (feedback)
```

### Core Concepts

| Concept | Description |
|---------|-------------|
| **Store** | Holds the state, dispatches actions, and runs side effects |
| **Reducer** | Pure function that transforms state in response to actions |
| **Effect** | Async side effect returned by a reducer (network calls, timers, etc.) |
| **Action** | A value describing what happened |

## Quick Start

### 1. Define a Feature

```swift
import Redux

@Reducer
struct Counter {
    struct State {
        var count: Int = 0
    }

    enum Action {
        case increment
        case decrement
        case reset
    }

    var body: some Reducer<State, Action> {
        AnyReducer { state, action in
            switch action {
            case .increment:
                state.count += 1
                return .none
            case .decrement:
                state.count -= 1
                return .none
            case .reset:
                state.count = 0
                return .none
            }
        }
    }
}
```

### 2. Create a Store

```swift
let store = Store(
    initialState: Counter.State(),
    reducer: Counter(),
    dependencies: DependencyContainer()
)
```

### 3. Use in SwiftUI

```swift
struct CounterView: View {
    @State var store = Store(
        initialState: Counter.State(),
        reducer: Counter(),
        dependencies: DependencyContainer()
    )

    var body: some View {
        VStack {
            Text("Count: \(store.state.count)")
            Button("+") { store.send(.increment) }
            Button("-") { store.send(.decrement) }
        }
    }
}
```

## Side Effects

Return an `Effect` from your reducer to perform async work:

```swift
AnyReducer { state, action in
    switch action {
    case .fetchData:
        state.isLoading = true
        return .run { send in
            @Dependency var apiClient: APIClient
            let result = await Result { try await apiClient.fetch() }
            send(.dataResponse(result))
        }

    case .dataResponse(.success(let data)):
        state.isLoading = false
        state.data = data
        return .none

    case .dataResponse(.failure(let error)):
        state.isLoading = false
        state.errorMessage = error.localizedDescription
        return .none
    }
}
```

### Effect Cancellation

Assign an ID to effects for cancellation support:

```swift
case .startPolling:
    return .run(id: "polling") { send i
        let data = await apiClient.fetch()
        send(.dataReceived(data))
    }

case .stopPolling:
    return .cancel(id: "polling")
```

## Composition

### Scope (Child Features)

Embed a child reducer into a parent using `scope`:

```swift
@Reducer
struct Parent {
    struct State {
        @Child var child: Child.State = .init()
    }

    enum Action {
        case child(Child.Action)
    }

    var body: some Reducer<State, Action> {
        AnyReducer { state, action in
            // Handle parent-level logic
            return .none
        }
        .scope(\.child, action: \.child, child: Child())
    }
}
```

### Optional State (ifLet)

For features that may or may not be active:

```swift
@Reducer
struct Parent {
    struct State {
        @Child var detail: Detail.State? = nil
    }

    enum Action {
        case detail(Detail.Action)
        case showDetail
        case hideDetail
    }

    var body: some Reducer<State, Action> {
        AnyReducer { state, action in
            switch action {
            case .showDetail:
                state.detail = Detail.State()
                return .none
            case .hideDetail:
                state.detail = nil
                return .none
            case .detail:
                return .none
            }
        }
        .ifLet(\.detail, action: \.detail, child: Detail())
    }
}
```

### Collections (forEach)

For lists of identifiable elements:

```swift
@Reducer
struct TodoList {
    struct State {
        @Child var todos: IdentifiedArray<TodoItem.State> = IdentifiedArray()
    }

    enum Action {
        case todo(IdentifiedAction<UUID, TodoItem.Action>)
        case addTodo(String)
        case removeTodo(UUID)
    }

    var body: some Reducer<State, Action> {
        AnyReducer { state, action in
            switch action {
            case .addTodo(let title):
                state.todos.append(TodoItem.State(title: title))
                return .none
            case .removeTodo(let id):
                state.todos.remove(id: id)
                return .none
            case .todo:
                return .none
            }
        }
        .forEach(\.todos, action: \.todo, child: TodoItem())
    }
}
```

## Dependency Injection

Register dependencies on the store's `DependencyContainer` and access them in reducers with `@Dependency`:

```swift
// Register
var deps = DependencyContainer()
deps[APIClient.self] = LiveAPIClient()

let store = Store(
    initialState: MyFeature.State(),
    reducer: MyFeature(),
    dependencies: deps
)

// Access in reducer
@Dependency var apiClient: APIClient
```

## SwiftUI Bindings

Conform your action to `BindableAction` for two-way bindings:

```swift
enum Action: BindableAction {
    case binding(BindingAction<State>)

    static func binding(_ action: BindingAction<State>) -> Self {
        .binding(action)
    }
}

// In your view
TextField("Name", text: store.binding(\.name))
```

## Macros

Redux provides Swift macros to eliminate boilerplate:

| Macro | Purpose |
|-------|---------|
| `@Reducer` | Auto-applies `@StateObservable` to `State`, `@ActionPath` to `Action`, and adds `Reducer` conformance |
| `@StateObservable` | Synthesizes Observation infrastructure for state structs |
| `@ObservableProperty` | Generates observation-tracked accessors for stored properties |
| `@Child` | Like `@ObservableProperty` but skips mutation notifications when identity hasn't changed |
| `@ActionPath` | Generates bidirectional `ActionPath` properties for each enum case |

## Architecture

```
Sources/
├── ReduxCore/              # Foundation protocols (no dependencies)
│   ├── Reducer.swift       # Reducer protocol
│   ├── ReducerBuilder.swift # @resultBuilder for composing reducers
│   ├── Effect.swift        # Effect type with run/cancel/merge
│   ├── AnyReducer.swift    # Type-erased reducer
│   └── ActionPathable.swift # Protocol for action path extraction
├── Redux/                  # High-level API
│   ├── Store.swift         # Main store with scoping support
│   ├── Store+Binding.swift # SwiftUI binding integration
│   ├── ActionPath.swift    # Bidirectional action embed/extract
│   ├── IdentifiedArray.swift # O(1) ID-indexed collection
│   ├── Dependency.swift    # DI container with @TaskLocal
│   ├── TypeAliases.swift   # Convenience type aliases
│   ├── State/              # Observable state protocol
│   ├── Reducer/            # Reducer combinators (Scope, ForEach, IfLet)
│   └── Tool/               # Debug utilities
├── ReduxMacro/             # Public macro declarations
└── ReduxMacros/            # Macro implementations (compiler plugin)
```

## License

See [LICENSE](LICENSE) for details.
