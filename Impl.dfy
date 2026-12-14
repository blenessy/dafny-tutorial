// Impl.dfy — downloads a JSON document from an `https://` URL,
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
//   dafny run --standard-libraries Impl.dfy --input HttpExterns.cs https://example.com/data.json
//
// For Python, pass `HttpExterns.py` to the build:
//   dafny build --standard-libraries -t py Impl.dfy HttpExterns.py
//   python3 Impl-py https://example.com/data.json

include "Spec.dfy"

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

module Impl refines Spec {
  method Pretty(v: JSON, depth: nat, fuel: nat) returns (r: Result<string, string>) {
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

  // Insert one key-value pair into an already sorted sequence.
  method InsertByKey(kv: (string, JSON), s: seq<(string, JSON)>)
    returns (r: seq<(string, JSON)>)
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
  method SortByKey(s: seq<(string, JSON)>) returns (r: seq<(string, JSON)>) {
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
}

method Main(args: seq<string>) {
  if |args| < 2 {
    print "Please pass an https:// URL as an argument.\n";
    return;
  }

  var source := args[1];
  if !Impl.IsHttpsUrl(source) {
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
      Impl.RenderJson(encoded.value);
    }
  }
}
