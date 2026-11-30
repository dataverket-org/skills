---
name: go-ddd
description: Domain-driven design for Go, in the form used by the MallBots code of "Event-Driven Architecture in Golang". Use when adding or changing domain logic in Go - choosing between value object, entity, aggregate, domain event, repository, domain service and application service, laying out a module, naming things in the domain's language, or deciding which tests a building block needs.
---

# Domain-driven design in Go

Apply these patterns when implementing domain logic in Go. For how the Go
itself is written (errors, functions, tests in general) follow `go-style`
when it is installed.

## Building block selection

| Type | Identity | Mutability | When to use | Go form |
| --- | --- | --- | --- | --- |
| **Value object** | None (equal by value) | Immutable | Ids, money, quantities, a line item | A defined type or small struct passed by value: `type BasketID string`, `Item` |
| **Entity** | Unique id | Mutable | Has a lifecycle, tracked over time | A struct with an id, changed only through its aggregate |
| **Aggregate** | Root entity + children | Root controls every change | Consistency boundary; enforces invariants | A struct whose methods check status, change state and return an event or a sentinel error. No I/O |
| **Domain event** | None | Immutable | A fact other code reacts to | A past-tense struct returned by the aggregate method |
| **Repository** | None | Stateless | Loading and saving whole aggregates, nothing else | An interface beside the aggregate, implemented in an adapter package |
| **Domain service** | None | Stateless | A rule that spans aggregates | A function that takes them |
| **Application service** | None | Stateless | One use case: load, let the aggregate decide, save, publish | A method on `Application` taking a command struct |

### Quick decision flow

```
Does it have an identity that matters?
├─ No  → Value object
└─ Yes → Does it enforce invariants over child objects?
         ├─ Yes → Aggregate root
         └─ No  → Entity (probably part of an aggregate)

Is it a rule that needs more than one aggregate?
└─ Yes → Domain service

Does it load, save or publish?
└─ Yes → Application service. It holds no rule of its own.
```

## Go patterns

Runnable examples are in `examples/` (`go test -race ./...`). Read the file
for the block you are writing.

| Block | File under `examples/baskets/internal/` |
| --- | --- |
| Value objects, sentinel errors, aggregate | `domain/basket.go` |
| Status as a closed set | `domain/basket_status.go` |
| Domain events | `domain/basket_events.go` |
| Repository port | `domain/basket_repository.go` |
| Repository adapter | `memory/basket_repository.go` |
| Command and application service | `application/application.go` |
| Tests | `domain/basket_test.go`, `application/application_test.go` |

Layout of a module:

```
baskets/internal/
  domain/        aggregates, events, repository interfaces. Imports nothing of ours.
  application/   commands and use cases. Imports domain.
  memory/        an adapter; postgres/, grpc/, nats/ sit beside it. Imports domain.
```

- Dependencies point inward. `internal/` makes the compiler stop another
  module from importing this one's domain.
- Modules talk through events and commands. Each module declares its own
  types for the ids it refers to: depot's `StoreID` is not baskets' `StoreID`.
- An aggregate refers to another aggregate by id, never by pointer.
- A status is loaded from storage, so it is a field checked in each method,
  not a type per state.
- The application service saves before it publishes.

## Ubiquitous language

Types, sentinels and doc comments are the glossary. Update them when a new
concept appears, a meaning is clarified, or two names collide. Put terms
that code cannot explain in the project documentation.

### Naming rules

- Use the domain expert's words, not technical ones.
- Aggregates are named for their root: `Basket`, not `BasketAggregate`.
- Commands are imperative: `CheckoutBasket`. Events are past tense:
  `BasketCheckedOut`. Statuses are states: `BasketIsOpen`.
- Errors are sentences about the domain: `ErrBasketHasNoItems`.
- Repositories are named for their aggregate: `BasketRepository`.

## Testing by building block

| Building block | Test |
| --- | --- |
| **Value object** | None when a type carries the rule. A unit test for a constructor that validates |
| **Aggregate, entity** | Unit test: one named case per rule, per status. Assert on the returned event and the sentinel |
| **Domain event** | None. It is a declaration |
| **Domain service** | Unit test |
| **Repository** | None for the interface. An adapter is exercised through the use-case test or an end-to-end test against the real store |
| **Application service** | Run it against a real adapter and a publisher that records. Pin only what it decides: save before publish, a refusal stores and publishes nothing. Do not replay the aggregate's rules |

Never test with a mock repository and a list of expected calls: such a test
passes when the calls are made and the outcome is wrong.

## Anti-patterns to avoid

- **Anemic domain model**: structs with fields only, rules in the application layer.
- **God aggregate**: too much under one root. Split by invariant.
- **Repository per entity**: only aggregate roots get one.
- **Leaking persistence**: the domain package importing a database or broker.
- **Publishing from the aggregate**: it returns events; the application publishes.
- **Reaching across modules**: importing another module's domain instead of reacting to its events.
