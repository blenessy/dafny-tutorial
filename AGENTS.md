# AGENTS.md

## Project

FetchSortJSON is a small Dafny program that:

- downloads a JSON document from an `https://` URL,
- parses it with the standard library's `Std.JSON` module,
- sorts every object's keys alphabetically, and
- pretty-prints the result.

Only `https://` URLs are accepted; there is no local-file input.

## Environment

Use the Dafny pinned by `flake.nix`:

```sh
nix develop
```

Python 3 is required for the Python target and is not provided by the flake.

## Verify, build, run

Run these inside `nix develop`:

```sh
dafny verify --standard-libraries FetchSortJSON.dfy
dafny format --check FetchSortJSON.dfy

dafny build --standard-libraries -t py FetchSortJSON.dfy HttpExterns.py
python3 FetchSortJSON-py https://jsonplaceholder.typicode.com/todos/1
```

One-step build-and-run:

```sh
dafny run --standard-libraries -t py FetchSortJSON.dfy --input HttpExterns.py \
  https://jsonplaceholder.typicode.com/todos/1
```

There is no separate test suite; verification plus a smoke run are the checks.

## Key files

- `FetchSortJSON.dfy` — all Dafny logic: HTTPS API, JSON parsing, sorting, and
  pretty-printing.
- `HttpExterns.py` — Python `urllib.request` implementation of the HTTPS
  extern.
- `HttpExterns.cs` — .NET `HttpClient` implementation of the same extern; kept
  in the repository but not part of the documented Python workflow.
- `README.md` — Python-only user documentation.

## Conventions

- Keep `dafny verify --standard-libraries FetchSortJSON.dfy` passing. Do not
  use `assume` or axioms to bypass proofs.
- Preserve the sort contract: `SortedByKey(r)` and
  `multiset(r) == multiset(s)`.
- Keep the shared Dafny API (`Http.Get`) separate from the target-specific
  extern (`HttpExterns.Fetch`).
- Update `README.md` when user-facing behavior or commands change.
- Do not edit generated artifacts: `FetchSortJSON-py/`, `obj/`, `*.dll`,
  `*.dtr`, and generated `*.cs` files (hand-written `HttpExterns.cs` is the
  exception).
- Do not commit unless explicitly requested.
