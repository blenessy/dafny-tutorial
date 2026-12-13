import traceback
import urllib.request

import _dafny


class default__:
    @staticmethod
    def Fetch(url):
        url_str = url.VerbatimString(False)
        try:
            if not url_str.startswith("https://"):
                return (True, _dafny.Seq(""),
                        _dafny.Seq("Only https:// URLs are supported"))

            request = urllib.request.Request(
                url_str, headers={"User-Agent": "dafny-tutorial/1.0"})
            with urllib.request.urlopen(request, timeout=30) as response:
                data = response.read()

            body = data.decode("utf-8")
            return (False, _dafny.Seq(body), _dafny.Seq(""))
        except Exception:
            return (True, _dafny.Seq(""), _dafny.Seq(traceback.format_exc()))
