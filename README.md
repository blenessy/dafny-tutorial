# FetchSortJSON

FetchSortJSON is a small Dafny application for [Dafny](https://dafny.org), a
verification-aware programming language. On top of compiling and running your
code, Dafny lets you write specifications (preconditions, postconditions,
invariants) and *mechanically proves* that your implementation satisfies them.

The program downloads a JSON document from an `https://` URL, validates and
parses it with the Dafny standard library, and pretty-prints the result with
the keys of every object sorted alphabetically.

## Requirements

- Dafny 4.11+ on your `PATH` — check with `dafny --version`.
- For `https://` input, working network access and CA certificates trusted by
  the platform.
- Python 3 on your `PATH` for the Python target.

## Usage

Pass the `https://` URL as the first command-line argument. On .NET, also pass
the hand-written extern implementation with `--input`:

```sh
dafny run --standard-libraries FetchSortJSON.dfy --input HttpExterns.cs \
  https://jsonplaceholder.typicode.com/todos/1
```

```text
{
  "completed": false,
  "id": 1,
  "title": "delectus aut autem",
  "userId": 1
}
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
standard library's `Std.JSON` module.

## HTTPS API and target-language externs

`FetchSortJSON.dfy` defines a small shared API:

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
in a standard-library `Result`. The extern is implemented twice, once per
target:

- `HttpExterns.cs` — .NET's high-level `System.Net.Http.HttpClient`, with a
  30-second timeout.
- `HttpExterns.py` — Python's high-level `urllib.request`, with a 30-second
  timeout.

Both implementations accept only `https://` URLs and rely on the platform's
normal TLS certificate validation. The extern implementation is passed to the
build separately:

- .NET: `dafny run ... --input HttpExterns.cs`, or
  `dafny build ... HttpExterns.cs`.
- Python: `dafny build ... HttpExterns.py`, which copies it into the generated
  `FetchSortJSON-py/` package.

## How it works

1. `Main` downloads the URL with `Http.Get`.
2. The response is converted to UTF-8 bytes, and `API.Deserialize` parses them
   into `Std.JSON.Values.JSON`, an abstract syntax tree of objects, arrays,
   strings, numbers, booleans and nulls.
3. `SortByKey` sorts each object's key-value pairs by key before they are
   rendered. Its contract proves the two properties that make a sort correct:
   the result is sorted (`SortedByKey(r)`) and it is a permutation of the input
   (`multiset(r) == multiset(s)`). Comparisons use `StringLe`, a lexicographic
   string order that is itself proved reflexive, antisymmetric, transitive and
   total.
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
| `dafny verify --standard-libraries FetchSortJSON.dfy` | Prove the code correct only (no execution, no files written) |
| `dafny run --standard-libraries FetchSortJSON.dfy --input HttpExterns.cs <url>` | Verify, then run |
| `dafny build --standard-libraries FetchSortJSON.dfy HttpExterns.cs` | Verify, then compile to a .NET executable (`./FetchSortJSON`) |

`dafny verify` does not need the extern implementation because verification
never executes it.

> **Note:** Dafny verifies as well as runs. It reported `20 verified, 0 errors`
> here. The standard libraries are verified ahead of time, so using
> `--standard-libraries` adds no extra verification burden. Add your own
> preconditions / postconditions and Dafny will prove properties of your code.

## Compiling to Python

Dafny can also translate your program to Python. Verify and build with the `py`
target (`-t` is short for `--target`), passing `HttpExterns.py` as an input:

```sh
dafny build --standard-libraries -t py FetchSortJSON.dfy HttpExterns.py
```

This writes a Python package to `FetchSortJSON-py/` — a `__main__.py` entry
point, the translated modules, the bundled `_dafny` runtime, and a copy of
`HttpExterns.py`. Run it with Python 3, passing a URL:

```sh
python3 FetchSortJSON-py https://jsonplaceholder.typicode.com/todos/1
```

Build and run can also be combined:

```sh
dafny run --standard-libraries -t py FetchSortJSON.dfy --input HttpExterns.py \
  https://jsonplaceholder.typicode.com/todos/1
```

Compiling to Python requires Python 3 on your `PATH`. The generated
`FetchSortJSON-py/` directory and its bytecode caches (`__pycache__/`, `*.pyc`)
are gitignored.

## Build artifacts

`dafny run` and `dafny build` emit generated files next to the source
(`FetchSortJSON`, `FetchSortJSON.dll`, `FetchSortJSON.cs`, `obj/`, …). They are
covered by `.gitignore`, so they never end up in version control. The
hand-written `HttpExterns.cs` is explicitly unignored so it stays in the
repository.

## Layout

```text
.
├── FetchSortJSON.dfy  # shared JSON/HTTPS logic; sorts object keys and pretty-prints
├── HttpExterns.cs   # .NET HttpClient implementation of the HTTPS extern
├── HttpExterns.py   # Python urllib.request implementation of the HTTPS extern
├── README.md
├── flake.nix        # Nix dev shell (Dafny)
├── flake.lock
└── .gitignore
```

## Learn more

- Official site: <https://dafny.org>
- Source & documentation: <https://github.com/dafny-lang/dafny>
- Standard libraries: <https://github.com/dafny-lang/dafny/blob/master/Source/DafnyStandardLibraries/README.md>
- JSON library: <https://github.com/dafny-lang/dafny/blob/master/Source/DafnyStandardLibraries/src/Std/JSON/JSON.md>
- C# externs: <https://github.com/dafny-lang/dafny/blob/master/docs/DafnyRef/integration-cs/IntegrationCS.md>
- Python integration: <https://github.com/dafny-lang/dafny/blob/master/docs/DafnyRef/integration-py/IntegrationPython.md>
