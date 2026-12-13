using System;
using System.Net.Http;
using Dafny;

namespace HttpExterns {
  public class __default {
    /// <summary>
    /// Downloads the body of an https:// URL as text.
    /// </summary>
    public static void Fetch(ISequence<Dafny.Rune> url, out bool isError,
      out ISequence<Dafny.Rune> body, out ISequence<Dafny.Rune> errorMsg) {
      isError = true;
      body = Sequence<Rune>.Empty;
      errorMsg = Sequence<Rune>.Empty;
      try {
        string urlStr = url?.ToVerbatimString(false) ?? "";
        if (!urlStr.StartsWith("https://", StringComparison.Ordinal)) {
          errorMsg = Sequence<Rune>.UnicodeFromString("Only https:// URLs are supported");
          return;
        }

        using (var client = new HttpClient()) {
          client.Timeout = TimeSpan.FromSeconds(30);
          client.DefaultRequestHeaders.UserAgent.ParseAdd("dafny-tutorial/1.0");
          string text = client.GetStringAsync(urlStr).GetAwaiter().GetResult();
          body = Sequence<Rune>.UnicodeFromString(text);
        }
        isError = false;
      } catch (Exception e) {
        errorMsg = Sequence<Rune>.UnicodeFromString(e.ToString());
      }
    }
  }
}
