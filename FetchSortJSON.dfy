// FetchSortJSON.dfy — downloads a JSON document from an `https://` URL,
// parses it with the Dafny standard library's `Std.JSON` module, and
// pretty-prints the resulting value with every object's keys sorted
// alphabetically.
//
// `Main` can take a single `seq<string>` parameter to receive the command-line
// arguments. As with C's `argv`, args[0] holds the program name, so the first
// argument you supply on the command line is args[1].
//
// This program uses the Dafny standard library's `Std.JSON` module, so the
// `--standard-libraries` option is required.
//
// HTTPS downloads go through the shared `Http.Get` API below, which is backed
// by target-language externs:
//   * `HttpExterns.cs` uses .NET's `System.Net.Http.HttpClient`
//   * `HttpExterns.py` uses Python's `urllib.request`
//
//   dafny run --standard-libraries FetchSortJSON.dfy --input HttpExterns.cs https://example.com/data.json
//
// For Python, pass `HttpExterns.py` to the build:
//   dafny build --standard-libraries -t py FetchSortJSON.dfy HttpExterns.py
//   python3 FetchSortJSON-py https://example.com/data.json

import Std.Strings
import opened Std.BoundedInts
import API = Std.JSON.API
import opened Std.JSON.Values
import opened Std.Wrappers
import opened Std.Unicode.UnicodeStringsWithUnicodeChar

// High-level, target-independent HTTPS API used by `Main`.
module Http {
  import opened Std.Wrappers
  import HttpExterns

  // Download the body of `url` as text. Only `https://` URLs are accepted by
  // the target-language implementations.
  method Get(url: string) returns (r: Result<string, string>) {
    var isError, body, errorMsg := HttpExterns.Fetch(url);
    return if isError then Failure(errorMsg) else Success(body);
  }
}

// Implemented by `HttpExterns.cs` for .NET and `HttpExterns.py` for Python.
// Returning simple values (rather than a `Result`) keeps the target-language
// interface independent of Dafny's standard-library datatypes.
module {:extern} HttpExterns {
  method {:extern} Fetch(url: string)
    returns (isError: bool, body: string, errorMsg: string)
}

// True for strings beginning with `https://`.
predicate IsHttpsUrl(s: string) {
  |s| >= 8 && s[..8] == "https://"
}

method Main(args: seq<string>) {
  if |args| < 2 {
    print "Please pass an https:// URL as an argument.\n";
    return;
  }

  var source := args[1];
  if !IsHttpsUrl(source) {
    print "Only https:// URLs are supported.\n";
    return;
  }

  var response := Http.Get(source);
  if response.Failure? {
    print "Error downloading URL: ", response.error, "\n";
  } else {
    var encoded := ToUTF8Checked(response.value);
    if encoded.None? {
      print "Error: the downloaded response is not valid UTF-8.\n";
    } else {
      RenderJson(encoded.value);
    }
  }
}

method RenderJson(bytes: seq<byte>) {
  var parsed := API.Deserialize(bytes);
  if parsed.Failure? {
    print "Error parsing JSON: ", parsed.error.ToString(), "\n";
  } else {
    // A successfully parsed document cannot nest deeper than the number of
    // bytes it occupies, so the byte count is a safe recursion budget.
    var rendered := Pretty(parsed.value, 0, |bytes| + 1);
    if rendered.Failure? {
      print "Error rendering JSON: ", rendered.error, "\n";
    } else {
      print rendered.value, "\n";
    }
  }
}

// Render a JSON value with two-space indentation. Object entries are sorted by
// key first, so every object in the output (at any depth) has sorted keys.
//
// Dafny's termination checker does not accept recursion from a datatype into
// the elements of a sequence stored in that datatype, so the recursion is
// bounded by an explicit `fuel` argument: each level of nesting consumes one
// unit. `Main` supplies the input's byte count, which is always enough.
method Pretty(v: JSON, depth: nat, fuel: nat) returns (r: Result<string, string>)
  decreases fuel
{
  if fuel == 0 {
    return Failure("JSON nesting is deeper than the input size");
  }
  match v {
    case Null =>
      return Success("null");
    case Bool(b) =>
      return Success(if b then "true" else "false");
    case String(s) =>
      return SerializeString(s);
    case Number(d) =>
      return Success(RenderDecimal(d));
    case Array(arr) => {
      if |arr| == 0 {
        return Success("[]");
      }
      var out := "[\n";
      var i := 0;
      while i < |arr|
        invariant 0 <= i <= |arr|
      {
        var elem := Pretty(arr[i], depth + 1, fuel - 1);
        if elem.Failure? {
          return Failure(elem.error);
        }
        out := out + Indent(depth + 1) + elem.value;
        out := out + if i + 1 < |arr| then ",\n" else "\n";
        i := i + 1;
      }
      return Success(out + Indent(depth) + "]");
    }
    case Object(obj) => {
      if |obj| == 0 {
        return Success("{}");
      }
      var ordered := SortByKey(obj);
      var out := "{\n";
      var i := 0;
      while i < |ordered|
        invariant 0 <= i <= |ordered|
      {
        var key := SerializeString(ordered[i].0);
        if key.Failure? {
          return Failure(key.error);
        }
        var val := Pretty(ordered[i].1, depth + 1, fuel - 1);
        if val.Failure? {
          return Failure(val.error);
        }
        out := out + Indent(depth + 1) + key.value + ": " + val.value;
        out := out + if i + 1 < |ordered| then ",\n" else "\n";
        i := i + 1;
      }
      return Success(out + Indent(depth) + "}");
    }
  }
}

// Lexicographic order on strings, by Unicode code point. Dafny's built-in
// `<=` on strings is not accompanied by a totality lemma, so we define and
// prove the order we need ourselves.
function StringLe(a: string, b: string): bool
  decreases |a| + |b|
{
  if a == [] then
    true
  else if b == [] then
    false
  else if a[0] < b[0] then
    true
  else if a[0] > b[0] then
    false
  else
    StringLe(a[1..], b[1..])
}

lemma StringLeReflexive(a: string)
  ensures StringLe(a, a)
  decreases |a|
{
  if a != [] {
    StringLeReflexive(a[1..]);
  }
}

lemma StringLeAntiSymmetric(a: string, b: string)
  requires StringLe(a, b) && StringLe(b, a)
  ensures a == b
  decreases |a| + |b|
{
  if a == [] {
    assert b == [];
  } else if b == [] {
  } else if a[0] < b[0] {
  } else if a[0] > b[0] {
  } else {
    StringLeAntiSymmetric(a[1..], b[1..]);
    assert a == [a[0]] + a[1..];
    assert b == [b[0]] + b[1..];
  }
}

lemma StringLeTransitive(a: string, b: string, c: string)
  requires StringLe(a, b) && StringLe(b, c)
  ensures StringLe(a, c)
  decreases |a| + |b| + |c|
{
  if a == [] {
  } else if b == [] {
  } else if c == [] {
  } else if a[0] < b[0] {
  } else if a[0] == b[0] {
    if b[0] < c[0] {
    } else if b[0] > c[0] {
    } else {
      StringLeTransitive(a[1..], b[1..], c[1..]);
    }
  } else {
  }
}

lemma StringLeTotal(a: string, b: string)
  ensures StringLe(a, b) || StringLe(b, a)
  decreases |a| + |b|
{
  if a == [] {
  } else if b == [] {
  } else if a[0] < b[0] {
  } else if a[0] > b[0] {
  } else {
    StringLeTotal(a[1..], b[1..]);
  }
}

// All key-value pairs in `s` are ordered by key.
predicate SortedByKey(s: seq<(string, JSON)>) {
  forall i, j | 0 <= i < j < |s| :: StringLe(s[i].0, s[j].0)
}

lemma PrependPreservesSorted(kv: (string, JSON), s: seq<(string, JSON)>)
  requires SortedByKey(s)
  requires |s| == 0 || StringLe(kv.0, s[0].0)
  ensures SortedByKey([kv] + s)
{
  forall i, j | 0 <= i < j < |([kv] + s)|
    ensures StringLe(([kv] + s)[i].0, ([kv] + s)[j].0)
  {
    if i == 0 {
      if j == 1 {
      } else {
        assert StringLe(s[0].0, s[j - 1].0);
        StringLeTransitive(kv.0, s[0].0, s[j - 1].0);
      }
    } else {
      assert StringLe(s[i - 1].0, s[j - 1].0);
    }
  }
}

// Insert one key-value pair into an already sorted sequence.
// The contract states both correctness properties of insertion:
// the result is sorted, and it is a permutation of the input plus `kv`.
method InsertByKey(kv: (string, JSON), s: seq<(string, JSON)>)
  returns (r: seq<(string, JSON)>)
  requires SortedByKey(s)
  ensures SortedByKey(r)
  ensures |r| == |s| + 1
  ensures multiset(r) == multiset(s) + multiset{kv}
  ensures |s| == 0 || (r[0] == kv || r[0] == s[0])
  decreases |s|
{
  if s == [] {
    r := [kv];
  } else if StringLe(kv.0, s[0].0) {
    PrependPreservesSorted(kv, s);
    r := [kv] + s;
    assert multiset(r) == multiset(s) + multiset{kv};
  } else {
    StringLeTotal(kv.0, s[0].0);
    assert StringLe(s[0].0, kv.0);
    var rest := InsertByKey(kv, s[1..]);
    if rest[0] == kv {
      assert StringLe(s[0].0, rest[0].0);
    } else {
      assert |s[1..]| > 0;
      assert rest[0] == s[1..][0];
      assert s[1..][0] == s[1];
      assert StringLe(s[0].0, s[1].0);
      assert StringLe(s[0].0, rest[0].0);
    }
    PrependPreservesSorted(s[0], rest);
    r := [s[0]] + rest;
    assert s == [s[0]] + s[1..];
    calc {
      multiset(r);
      multiset([s[0]] + rest);
      multiset([s[0]]) + multiset(rest);
      multiset([s[0]]) + multiset(s[1..]) + multiset{kv};
      multiset(s) + multiset{kv};
    }
  }
}

// Sort all key-value pairs of an object by key.
// Postconditions: the result is sorted and is a permutation of the input.
method SortByKey(s: seq<(string, JSON)>) returns (r: seq<(string, JSON)>)
  ensures SortedByKey(r)
  ensures multiset(r) == multiset(s)
  ensures |r| == |s|
{
  r := [];
  var i := 0;
  while i < |s|
    invariant 0 <= i <= |s|
    invariant SortedByKey(r)
    invariant multiset(r) == multiset(s[..i])
    invariant |r| == i
  {
    var nr := InsertByKey(s[i], r);
    assert multiset(nr) == multiset(r) + multiset{s[i]};
    assert s[..i + 1] == s[..i] + [s[i]];
    assert multiset(s[..i + 1]) == multiset(s[..i]) + multiset{s[i]};
    r := nr;
    i := i + 1;
  }
  assert s[..i] == s;
}

// JSON-escape a string by letting the library's serializer do the work.
function SerializeString(s: string): Result<string, string> {
  match API.Serialize(String(s)) {
    case Failure(err) => Failure(err.ToString())
    case Success(bs) =>
      match FromUTF8Checked(bs) {
        case Failure(err) => Failure(err)
        case Success(text) => Success(text)
      }
  }
}

// Render a JSON number. The library represents numbers as `n * 10^e10`, so
// this recovers ordinary decimal notation (for example, `4.11` was parsed as
// `Decimal(411, -2)`).
function RenderDecimal(d: Decimal): string {
  if d.e10 == 0 then
    Strings.OfInt(d.n)
  else if d.e10 > 0 then
    Strings.OfInt(d.n * Pow10(d.e10 as nat))
  else
    var places := (-d.e10) as nat;
    var negative := d.n < 0;
    var digits := Strings.OfInt(if negative then -d.n else d.n);
    var body :=
      if |digits| <= places then
        "0." + Zeros(places - |digits|) + digits
      else
        digits[..|digits| - places] + "." + digits[|digits| - places..];
    if negative then "-" + body else body
}

function Pow10(k: nat): nat {
  if k == 0 then 1 else 10 * Pow10(k - 1)
}

function Zeros(k: nat): string {
  if k == 0 then "" else "0" + Zeros(k - 1)
}

function Indent(depth: nat): string {
  if depth == 0 then "" else "  " + Indent(depth - 1)
}
