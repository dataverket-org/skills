## Check

- Run `bin/check` after a change to Go code and before a commit. It checks the format, builds, vets,
  lints new code and runs the unit tests of the changed packages under the race detector.
- `ok` means those passed. It does not cover the unit tests of packages the change did not touch, or
  tests behind a build tag such as `e2e`.
- On a failure, fix what the printed lines name and run it again. The full output is in the file it
  names.
- On `not ready:`, stop and tell the user what it printed. Install and configure nothing.
