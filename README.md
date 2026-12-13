# dafny-tutorial

A minimal "Hello, World!" project for [Dafny](https://dafny.org), a
verification-aware programming language. On top of compiling and running your
code, Dafny lets you write specifications (preconditions, postconditions,
invariants) and *mechanically proves* that your implementation satisfies them.

The program reads a JSON file, validates and parses it with the Dafny standard
library, and pretty-prints the result with the keys of every object sorted
alphabetically.

## Requirements

- Dafny 4.11+ on your `PATH` — check with `dafny --version`.

## Usage

`data.json` is a small sample input:

```json
{
  "language": "Dafny",
  "version": 4.11,
  "verified": true
}
```

Pass its path as the first command-line argument:

```sh
dafny run --standard-libraries Hello.dfy data.json
```

```text
{
  "language": "Dafny",
  "verified": true,
  "version": 4.11
}
```

The program parses the JSON and prints a pretty-printed copy with two-space
indentation and object keys sorted alphabetically. Formatting may therefore
differ from the input: whitespace is normalized, keys are reordered, and
numbers are rendered in ordinary decimal notation (for example, `1e3` becomes
`1000`).

With no argument it prints `Please pass a JSON file path as an argument.`; if
the file cannot be read it prints `Error reading file: ...`; and if the file is
not valid JSON it prints `Error parsing JSON: ...` followed by the library's
diagnostic.

The `--standard-libraries` option is required because the program uses the
standard library's `Std.FileIO` and `Std.JSON` modules. `Std.FileIO` is
implemented via target-language utilities (available for the C#, Java,
JavaScript, Go and Python backends).

## How it works

1. `FileIO.ReadBytesFromFile` reads the file as raw bytes.
2. `API.Deserialize` parses those bytes into `Std.JSON.Values.JSON`, an
   abstract syntax tree of objects, arrays, strings, numbers, booleans and
   nulls.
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
| `dafny verify --standard-libraries Hello.dfy` | Prove the code correct only (no execution, no files written) |
| `dafny run --standard-libraries Hello.dfy <path>` | Verify, then run |
| `dafny build --standard-libraries Hello.dfy` | Verify, then compile to a .NET executable (`./Hello`) |

> **Note:** Dafny verifies as well as runs. It reported `17 verified, 0 errors`
> here. The standard libraries are verified ahead of time, so using
> `--standard-libraries` adds no extra verification burden. Add your own
> preconditions / postconditions and Dafny will prove properties of your code.

## Compiling to Python

Dafny can also translate your program to Python. Verify and build with the `py`
target (`-t` is short for `--target`):

```sh
dafny build --standard-libraries -t py Hello.dfy
```

This writes a Python package to `Hello-py/` — a `__main__.py` entry point, the
translated `module_.py`, and the bundled `_dafny` runtime. Run it with Python 3,
passing a JSON file path:

```sh
python3 Hello-py data.json
```

which prints the pretty-printed JSON, just like the .NET build. Compiling to
Python requires Python 3 on your `PATH`. The generated `Hello-py/` directory and
its bytecode caches (`__pycache__/`, `*.pyc`) are gitignored.

## Build artifacts

`dafny run` and `dafny build` emit generated files next to the source (`Hello`,
`Hello.dll`, `Hello.cs`, `obj/`, …). They are covered by `.gitignore`, so they
never end up in version control.

## Layout

```text
.
├── Hello.dfy    # parses a JSON file, sorts each object's keys, and pretty-prints it
├── data.json    # sample JSON input
├── README.md
└── .gitignore
```

## Learn more

- Official site: <https://dafny.org>
- Source & documentation: <https://github.com/dafny-lang/dafny>
- Standard libraries: <https://github.com/dafny-lang/dafny/blob/master/Source/DafnyStandardLibraries/README.md>
- JSON library: <https://github.com/dafny-lang/dafny/blob/master/Source/DafnyStandardLibraries/src/Std/JSON/JSON.md>
