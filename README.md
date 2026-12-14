# Impl

Impl is a small Dafny application for [Dafny](https://dafny.org), a
verification-aware programming language. On top of compiling and running your
code, Dafny lets you write specifications (preconditions, postconditions,
invariants) and *mechanically proves* that your implementation satisfies them.

The program downloads a JSON document from an `https://` URL, validates and
parses it with the Dafny standard library, and pretty-prints the result with
the keys of every object sorted alphabetically.

## Requirements

- [Nix](https://nixos.org/) with flakes enabled. The included `flake.nix` pins
  Dafny, so no separate Dafny installation is needed.
- Python 3 on your `PATH` for the Python target. Python is not provided by the
  flake.
- For `https://` input, working network access and CA certificates trusted by
  the platform.

## Development environment

The flake provides Dafny (and a Nix formatter). Enter the development shell:

```sh
nix develop
```

This puts the flake's `dafny` on your `PATH`; check it with:

```sh
dafny --version
```

All `dafny` commands below are run inside this shell. To run a single command
without entering the shell first, prefix it with `nix develop --command`, for
example:

```sh
nix develop --command dafny --version
```

## Usage

Inside `nix develop`, build the Python package, passing `HttpExterns.py` as an
input:

```sh
dafny build --standard-libraries --verify-included-files -t py Impl.dfy HttpExterns.py
```

This writes a Python package to `Impl-py/` — a `__main__.py` entry
point, the translated modules, the bundled `_dafny` runtime, and a copy of
`HttpExterns.py`.

Run the package with Python 3, passing an `https://` URL:

```sh
python3 Impl-py https://jsonplaceholder.typicode.com/todos/1
```

```text
{
  "completed": false,
  "id": 1,
  "title": "delectus aut autem",
  "userId": 1
}
```

Build and run can also be combined:

```sh
dafny run --standard-libraries --verify-included-files -t py Impl.dfy --input HttpExterns.py \
  https://jsonplaceholder.typicode.com/todos/1
```

The argument must be an `https://` URL; anything else prints
`Only https:// URLs are supported.`

The program parses the JSON and prints a pretty-printed copy with two-space
indentation and object keys sorted alphabetically. Formatting may therefore
differ from the input: whitespace is normalized, keys are reordered, and
numbers are rendered in ordinary decimal notation (for example, `1e3` becomes
`1000`).

With no argument it prints `Please pass an https:// URL as an argument.`; a
failed download prints `Error downloading URL: ...`; and invalid JSON prints
`Error parsing JSON: ...` followed by the library's diagnostic.

The `--standard-libraries` option is required because the program uses the
standard library's `Std.JSON` module. `--verify-included-files` ensures that
the specifications and lemmas in the included `Spec.dfy` are verified too.

## Formal Verification

Dafny verifies the program with an SMT solver: the preconditions,
postconditions and invariants written in `Impl.dfy` and `Spec.dfy` are turned
into proof obligations, and the solver is asked to discharge each one. The
`--isolate-assertions` flag checks every assertion on its own (so one failure
does not mask another), and `--log-format csv` makes Dafny write a per-assertion
report for the whole run. `--allow-warnings:false` makes warnings (for
instance an unproved item) fail the run instead of being printed and ignored.

Run the full verification, writing assertion results to `TestResults/*.csv`:

```sh
dafny verify --standard-libraries --verify-included-files --isolate-assertions \
  --log-format csv --allow-warnings:false Impl.dfy
```

`dafny run` and `dafny build` verify too, but the command above is the one to
use when you want the assertion-level report.

Copy `TestResults/Impl.csv` to `assertions.csv` only when you intend to
*update* the baseline of expected assertions, for example after adding new
proofs on purpose. Otherwise leave it alone.

### Anti-Cheat

The correctness properties are not fixed by the code under test: most of them
live in `Spec.dfy`, so an implementation could "pass" by simply weakening the
specification — dropping a postcondition, softening a predicate such as
`SortedByKey`, or deleting a lemma's contract so the obligations become trivial.
Weakening a property, or removing it, is not a fix.

To rule this out, compare your run against the unmodified `assertions.csv`
that is checked in with the repository: the *same set of assertions* must be
verified (same names, same count, and none of them missing). Re-run with
`--log-format csv`, then diff the generated report against `assertions.csv`.
A proof that passes but covers fewer assertions than the baseline is a
regression, not progress. `git diff Spec.dfy` is a quick way to see whether any
specification was touched at all.

## HTTPS API and Python extern

`Impl.dfy` defines a small shared API:

```dafny
module Http {
  method Get(url: string) returns (r: Result<string, string>)
}

module {:extern} HttpExterns {
  method {:extern} Fetch(url: string)
    returns (isError: bool, body: string, errorMsg: string)
}
```

`Http.Get` is the high-level API used by `Main`; it wraps the raw extern result
in a standard-library `Result`. The extern is implemented in `HttpExterns.py`
using Python's high-level `urllib.request`, with a 30-second timeout and normal
TLS certificate validation.

The implementation accepts only `https://` URLs. Pass it to the build with
`--input HttpExterns.py` for `dafny run`, or as a positional input for
`dafny build`, which copies it into `Impl-py/`.

## How it works

1. `Main` downloads the URL with `Http.Get`.
2. The response is converted to UTF-8 bytes, and `API.Deserialize` parses them
   into `Std.JSON.Values.JSON`, an abstract syntax tree of objects, arrays,
   strings, numbers, booleans and nulls.
3. `SortByKey` sorts each object's key-value pairs by key before they are
   rendered. Its contract (in `Spec.dfy`) proves the two properties that make
   a sort correct: the result is sorted (`SortedByKey(r)`) and it is a
   permutation of the input (`multiset(r) == multiset(s)`). Comparisons use
   `StringLe`, a lexicographic string order that is itself proved reflexive,
   antisymmetric, transitive and total. The formal specifications, predicates,
   functions and proof lemmas live in `Spec.dfy`; `Impl.dfy`
   contains the implementation and refines the abstract `Specs` module.
4. `Pretty` walks that tree and renders it with indentation. Strings are
   escaped by asking `API.Serialize` to serialize the string, and numbers are
   rendered from the library's `Decimal(n, e10)` representation of the value
   `n * 10^e10`.

Because Dafny's termination checker does not accept recursion from a datatype
into the elements of a sequence stored in that datatype, `Pretty` takes an
explicit `fuel` budget: each level of nesting consumes one unit, and `Main`
supplies the number of bytes in the input, which is always sufficient for a
successfully parsed document.

`dafny run` first *verifies* the program and only then executes it. Other
useful commands:

| Command | What it does |
| --- | --- |
| `dafny verify --standard-libraries --verify-included-files Impl.dfy` | Prove the code and specs correct only (no execution, no files written) |
| `dafny run --standard-libraries --verify-included-files -t py Impl.dfy --input HttpExterns.py <url>` | Verify, then build and run with Python |
| `dafny build --standard-libraries --verify-included-files -t py Impl.dfy HttpExterns.py` | Verify, then write `Impl-py/` |

`dafny verify` does not need the extern implementation because verification
never executes it.

> **Note:** Dafny verifies as well as runs. It reported `21 verified, 0 errors`
> here. The standard libraries are verified ahead of time, so using
> `--standard-libraries` adds no extra verification burden. Add your own
> preconditions / postconditions and Dafny will prove properties of your code.

## Build artifacts

`dafny build -t py` writes the generated package to `Impl-py/`. The
directory and its bytecode caches (`__pycache__/`, `*.pyc`) are covered by
`.gitignore`. The hand-written `HttpExterns.py` is source and stays in the
repository.

## Layout

```text
.
├── Impl.dfy  # implementation: shared JSON/HTTPS logic, sorting and rendering
├── Spec.dfy          # formal specifications and proof lemmas for Impl.dfy
├── HttpExterns.py     # Python urllib.request implementation of the HTTPS extern
├── README.md
├── flake.nix          # Nix dev shell (Dafny)
├── flake.lock
└── .gitignore
```

## Learn more

- Official site: <https://dafny.org>
- Source & documentation: <https://github.com/dafny-lang/dafny>
- Standard libraries: <https://github.com/dafny-lang/dafny/blob/master/Source/DafnyStandardLibraries/README.md>
- JSON library: <https://github.com/dafny-lang/dafny/blob/master/Source/DafnyStandardLibraries/src/Std/JSON/JSON.md>
- Python integration: <https://github.com/dafny-lang/dafny/blob/master/docs/DafnyRef/integration-py/IntegrationPython.md>
