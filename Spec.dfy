// Spec.dfy — formal specifications for Impl.dfy.
//
// This abstract module contains the contracts, specification definitions, and
// proof lemmas. Impl.dfy refines it and supplies the implementation.

abstract module Spec {
  import Std.Strings
  import opened Std.BoundedInts
  import API = Std.JSON.API
  import opened Std.JSON.Values
  import opened Std.Wrappers
  import opened Std.Unicode.UnicodeStringsWithUnicodeChar

  // True for strings beginning with `https://`.
  predicate IsHttpsUrl(s: string) {
    |s| >= 8 && s[..8] == "https://"
  }

  // Render a JSON value with two-space indentation. Object entries are sorted
  // by key first, so every object in the output (at any depth) has sorted
  // keys.
  //
  // Dafny's termination checker does not accept recursion from a datatype into
  // the elements of a sequence stored in that datatype, so the recursion is
  // bounded by an explicit `fuel` argument: each level of nesting consumes one
  // unit. `Main` supplies the input's byte count, which is always enough.
  method Pretty(v: JSON, depth: nat, fuel: nat) returns (r: Result<string, string>)
    decreases fuel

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
    ensures r[0] == kv || (|s| > 0 && r[0] == s[0])
    decreases |s|

  // Sort all key-value pairs of an object by key.
  // Postconditions: the result is sorted and is a permutation of the input.
  method SortByKey(s: seq<(string, JSON)>) returns (r: seq<(string, JSON)>)
    ensures SortedByKey(r)
    ensures multiset(r) == multiset(s)
    ensures |r| == |s|
}
