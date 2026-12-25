using System;

namespace FreetifulDesk
{
    /// <summary>우리 사이트 — 이 프로그램이 믿는 곳은 https://freetiful.com 하나뿐이다(하위 도메인·http·다른 포트는 아님).</summary>
    static class Sites
    {
        public static readonly Uri Base = Debugging.Url ?? new Uri("https://freetiful.com");
        public static readonly string Origin = Base.GetLeftPart(UriPartial.Authority);

        public static Uri Url(string path) => new Uri(Base, path);

        public static bool IsOurs(Uri u) => u != null && u.IsAbsoluteUri && u.Scheme == Base.Scheme && string.Equals(u.Host, Base.Host, StringComparison.OrdinalIgnoreCase) && u.Port == Base.Port && string.IsNullOrEmpty(u.UserInfo);
        public static bool IsOurs(string s) => Uri.TryCreate(s, UriKind.Absolute, out var u) && IsOurs(u);

        /// <summary>로그인할 때만 창 안에서 여는 바깥 화면(카카오·네이버 로그인)</summary>
        public static bool IsLogin(Uri u)
        {
            if (u.Scheme != "https" || !u.IsDefaultPort) return false;
            var h = u.Host.ToLowerInvariant();
            return h.EndsWith(".kakao.com", StringComparison.Ordinal) || h == "logins.daum.net" || h == "nid.naver.com"; // 다음 계정을 합친 카카오계정은 logins.daum.net 을 거친다
        }

        public static bool IsWeb(Uri u) => u != null && u.IsAbsoluteUri && (u.Scheme == "https" || u.Scheme == "http");
    }

    /// <summary>왼쪽 메뉴</summary>
    enum Section { Talk, Calendar, Workspace, Admin }

    static class Sections
    {
        public static readonly Section[] All = { Section.Talk, Section.Calendar, Section.Workspace, Section.Admin };
        public static string Title(this Section s) => s == Section.Talk ? "톡방" : s == Section.Calendar ? "캘린더" : s == Section.Workspace ? "워크스페이스" : "어드민";
        public static string Key(this Section s) => s.ToString().ToLowerInvariant();
        public static string Path(this Section s) => s == Section.Talk ? "/desk" : s == Section.Admin ? "/admin" : "/desk/" + s.Key();
        public static bool TryParse(string k, out Section s)
        {
            foreach (var x in All) if (x.Key() == k) { s = x; return true; }
            s = Section.Talk;
            return false;
        }
    }
}
