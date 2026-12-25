using System;
using System.Collections.Generic;
using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;
using System.Web.Script.Serialization;

namespace FreetifulDesk
{
    /// <summary>
    /// 프로그램 ↔ 웹 다리(Windows 쪽) — 약속은 apps/web/src/app/desk/bridge.ts 한 곳에 적혀 있다(바꾸면 Mac 의 Bridge.swift 와 셋을 같이 고친다).
    ///  · 다리는 freetiful.com 의 **최상위 문서**에만 심는다(iframe·다른 사이트·로그인 화면에는 없다).
    ///  · 받는 쪽도 다시 본다: 보낸 문서 주소 → 종류 → 방 번호(uuid) → 글자 길이. 하나라도 어긋나면 버린다.
    ///  · 로그인 정보는 어느 쪽으로도 오가지 않는다.
    /// </summary>
    static class Bridge
    {
        const int Limit = 20000;

        public static string Script()
        {
            var j = new JavaScriptSerializer();
            return "(function () {\n" +
                "  if (window.top !== window || location.origin !== " + j.Serialize(Sites.Origin) + " || !window.chrome || !window.chrome.webview) return;\n" +
                "  var wv = window.chrome.webview;\n" +
                "  Object.defineProperty(window, '__ftDesk', { value: Object.freeze({ os: 'windows', version: " + j.Serialize(App.Version) + ", post: function (m) { try { wv.postMessage(m); } catch (e) {} } }) });\n" +
                "  wv.addEventListener('message', function (e) { window.dispatchEvent(new CustomEvent('ftdesk', { detail: e.data })); });\n" +
                "})();";
        }

        public static Dictionary<string, object> Parse(string json)
        {
            if (json == null || json.Length > Limit) return null;
            try { return new JavaScriptSerializer { MaxJsonLength = Limit, RecursionLimit = 4 }.DeserializeObject(json) as Dictionary<string, object>; }
            catch (Exception) { return null; }
        }

        public static string Json(Dictionary<string, object> d) => new JavaScriptSerializer().Serialize(d);

        public static string Str(this Dictionary<string, object> d, string k) => d.TryGetValue(k, out var v) ? v as string : null;
        public static bool Flag(this Dictionary<string, object> d, string k) => d.TryGetValue(k, out var v) && v is bool b && b;
        public static int Count(this Dictionary<string, object> d, string k)
        {
            if (!d.TryGetValue(k, out var v) || v == null) return 0;
            try { return Math.Max(0, Math.Min(9999, Convert.ToInt32(v, CultureInfo.InvariantCulture))); } catch (Exception) { return 0; }
        }

        static readonly Regex Uuid = new Regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
        /// <summary>방·글 번호 = uuid 꼴만(아니면 null)</summary>
        public static string Room(string s) => s != null && s.Length == 36 && Uuid.IsMatch(s) ? s.ToLowerInvariant() : null;

        /// <summary>줄바꿈은 빈칸으로 · 보이지 않는 조종 글자(글 방향 뒤집기 포함)는 지움 · 길이 제한</summary>
        public static string Clean(string s, int max)
        {
            if (string.IsNullOrEmpty(s)) return "";
            var b = new StringBuilder(Math.Min(s.Length, max));
            foreach (var c in s)
            {
                if (c >= '\u202A' && c <= '\u202E' || c >= '\u2066' && c <= '\u2069' || c == '\u200E' || c == '\u200F') continue;
                b.Append(char.IsControl(c) ? ' ' : c);
                if (b.Length >= max) break;
            }
            if (b.Length > 0 && char.IsHighSurrogate(b[b.Length - 1])) b.Length--;
            return b.ToString().Trim();
        }
    }
}
