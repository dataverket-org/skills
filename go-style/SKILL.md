---
name: go-style
description: Go code and test style - small packages, decisions kept apart from I/O, classified errors, unit tests only for our own logic, end-to-end tests only for real components. Use whenever writing, editing or reviewing Go code or Go tests, or deciding what deserves a test, even when style is not mentioned.
---

# Go style

The aim is code a reader can follow top to bottom and tests that fail only
when our own logic is wrong. Rules are below. Runnable examples are in
`examples/`: the MallBots depot from *Event-Driven Architecture in Golang*,
as one component on NATS. Read an example when a rule alone does not show
what the code should look like. For domain modelling (aggregates, events,
repositories, module layout) use the `go-ddd` skill.

| When writing | Read |
| --- | --- |
| An error vocabulary, a pure transformation | `examples/depot/shopping_list.go` |
| A component: constructor, options, handlers, setup with undo | `examples/depot/depot.go`, `options.go`, `revert.go` |
| A client for a remote component | `examples/depot/client.go` |
| A unit test | `examples/depot/depot_test.go` |
| An end-to-end test | `examples/depot/depot_e2e_test.go` |

Check the examples still pass with `cd examples && go test -race -tags e2e ./...`.

If the repository already has a convention that conflicts with a rule here,
follow the repository and say so.

## Terms

- **Decision**: a branch, calculation, mapping, ordering, default or error
  classification we wrote.
- **Wiring**: code that moves data between a decision and I/O. It holds no
  decision.
- **Component**: a value a public constructor makes and a caller can stop.
- **Promise**: a behaviour of a component that our documentation would have
  to change a sentence for.
- **Sentinel**: a package-level error value callers match with `errors.Is`.
- **Error class**: a sentinel that groups others, such as `ErrBadRequest`.

## Simplicity

1. Add no file, type, package or dependency the change can be written without.
2. Name a file for its role (`basket.go`, `options.go`, `client.go`), so a
   reader can guess where a change belongs.
3. Define an interface only when two real implementations exist. A test
   double is not one. Until then take a concrete type, a function value or
   a standard library interface such as `io.Reader`. The exception is a
   port `go-ddd` names, such as a repository. A stand-in that runs as a
   component others connect to, and refuses what the real one refuses,
   counts as a real implementation; a double that lives inside a test
   does not.
4. Keep state in a value someone constructed and can stop, never in package
   variables. At package level only a sentinel error, a compiled pattern or
   an interface check.
5. Standard library first.
6. Nothing speculative: no option without a caller, no layer with one user.
7. Delete dead code; do not disable it.

## Shape

- **Decisions apart from wiring.** Put a decision in a function that takes
  values and returns values. I/O lives in thin functions that call it
  (`create` and `cancel` decide; `serve` is wiring).
- **Transformations are pure and stable**: data in, data out, sorted where a
  map is involved, so output can be compared exactly.
- **Remote calls are typed methods of one shape**: call, wrap the error with
  what was attempted, return. Callers never build a subject or payload.
- **Policy is a table** next to its default (`errorCodes`), not scattered `if`s.
  The table is a function with a `switch`, or a function that returns it, not
  a package variable: Go has no map or slice that cannot be written, so a
  linter cannot tell a table that is only read from state.
- When implementing a wire protocol ourselves, use three files that each know
  only the one below: `wire.go` (framing, ids, deadlines), `session.go`
  (is the peer alive), `commands.go` (typed methods).

## Code

**Constructors.** Required collaborators are arguments; the rest are
`...Option`, where `type Option func(*Options) error`. An option validates
before it assigns. The constructor returns an error or an object that
already works: `New` flushes its subscriptions before it returns.
Inside a package, pass an `opts` struct instead.

**Errors.**
- Sentinels in one place, each with a comment. Callers use `errors.Is` and
  `errors.As`, never message text.
- Every sentinel belongs to a class by wrapping it:
  `var ErrCannotBeCanceled = fmt.Errorf("%w: the shopping list cannot be canceled", ErrBadRequest)`.
- Add what was attempted with `%w`: `fmt.Errorf("subscribe %q: %w", subject, err)`.
- Across a process boundary send the class as a code and rebuild it on the
  other side. Unclassified errors cross as "internal" without their text.
- Errors nobody can receive go to an `OnError func(error)` from the caller.
- Lower case, no trailing punctuation.

**Functions.**
- Read as a list of steps: a one-sentence comment ending in a period, the
  call, the check. A comment gives the reason as a fact, in a line or two,
  with no history.
- Assign, then check, on two lines. No `if err := f(); err != nil`.
- Return early. Leave a blank line after a block and before a `return` that
  follows other statements.
- One function, one job.
- Every exported name has a doc comment starting with the name.

**Resources.**
- Whoever creates a resource closes it. `Stop` removes what the constructor
  created and leaves what was passed in.
- Multi-step setup: `defer revert.fail()`, add an undo right after each step,
  `revert.success()` before the final return.
- Every wait has a deadline. One field, one lock, every access.

## Types

Before writing a check or a test for a rule, ask whether a type can make the
mistake fail to build.

- One type per kind of id: `type BasketID string`.
- A closed set is a typed constant set whose zero value is "unknown". A
  `switch` over one names each member, the unknown one included; a `default`
  branch does not stand in for a missing member.
- Payloads we define are structs, not `map[string]any`.
- State reached inside one flow can be its own type with one constructor.
  State known only at run time is a field, checked in one place and unit
  tested.

## Tests

Two kinds only: unit tests of our decisions, end-to-end tests of real
components. For each rule, stop at the first yes:

1. Can a type make it fail to build? Do that. No test.
2. Is it implemented by a dependency or the standard library? No test.
3. Is it a decision our code makes? Unit test.
4. Is it a promise our component makes to its users? End-to-end test.

**The ownership question.** Before a unit test, say in one sentence which
line of our code would have to change for it to fail. If only breaking a
dependency could fail it, do not write it. If the decision is tangled with
I/O, move it into a function of plain values and test that; do not mock.

A test is someone else's if it needs a mock of a dependency, asserts on a
dependency's error text, asserts that a call was made, or checks that a
setter set. Wiring (handlers, typed client methods, plain setters) and
declarations get no unit test; one end-to-end path covers them.

**Unit tests.** Standard `testing`, table-driven, each case named for the
rule it pins. Build the value by hand when the constructor needs I/O.
Compare errors with `errors.Is` against sentinels. No sleeps, no network.

**End-to-end tests.** A real component is built by its public constructor,
has real dependencies (an embedded server, a real socket, `t.TempDir()`),
is driven only through what users have, and is judged only on what a user
can observe.
- Put them in `*_e2e_test.go` in `package x_test`, so the compiler keeps
  them on the exported API. Each file starts with `//go:build e2e`, so they
  run only with `-tags e2e`.
- One scenario per promise. Do not replay the unit table.
- One table entry per deployment we claim to support, declared in the test;
  scenarios run in each.
- Each scenario starts its own server, so nothing an earlier one left
  behind can answer for it.
- Do not walk a dependency's feature matrix. One case proves our wiring.
- Helpers arrange and clean up; they assert nothing about behaviour.
- Take results from callbacks over a channel.

**Every assertion must be able to fail.** For a new test, break the line it
names and watch it fail, then restore the line.

**Every rule that gets a test gets a negative test.** One case shows the rule
refusing what
it must refuse, and that nothing came of it.

**A fake is strict.** It refuses what the real thing refuses. A fake that
accepts more hides the bug.

## Before finishing

- `bin/check` prints `ok`, where the repository has it; where it has none,
  `gofmt`, `go vet` and `go test -race ./...` pass.
- No new interface, package variable or dependency without a stated reason.
- Each new decision is in a function without I/O, and was first tried as a type.
- Each new unit test answers the ownership question; each new promise has one
  end-to-end scenario.
- No test depends on a dependency's behaviour or wording.
- Every error leaving the package matches a sentinel.
