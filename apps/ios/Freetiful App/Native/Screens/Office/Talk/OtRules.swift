import Foundation

/// 입력하는 동안 보이는 분류(규칙) — 웹 lib/office-chat/rules.ts 와 같은 판정. 멈추면 서버 AI 가 다시 본다
enum OtRules {
    // 웹(자바스크립트)의 낱말 경계는 영문 · 숫자만 낱말로 본다 — 'PW는' · '502에러'가 똑같이 걸리게 앞뒤를 영문 · 숫자로만 가른다
    private static func rx(_ p: String) -> NSRegularExpression { try! NSRegularExpression(pattern: p, options: .caseInsensitive) }
    private static let accountWord = rx("(비번|비밀번호|패스워드|password|passwd|(?<![A-Za-z0-9_])pw(?![A-Za-z0-9_])|아이디\\s*[:：/]|계정\\s*(정보|공유)|로그인\\s*정보)")
    private static let bug = rx("(버그|오류|에러|error|안\\s?돼|안\\s?됨|안\\s?되(요|네|는|고)|먹통|깨져|깨짐|튕(겨|김)|멈춰|멈춤|안\\s?나와|안\\s?떠|이상해|이상하|크래시|crash|(?<![A-Za-z0-9_])50[0-9](?![A-Za-z0-9_])|(?<![A-Za-z0-9_])40[34](?![A-Za-z0-9_])|실패해|실패함|느려|렉)")
    private static let meeting = rx("(미팅|회의|만나(요|서|기|자|는)|방문|화상|줌(?=[A-Za-z0-9_])|zoom|구글\\s?밋|통화\\s?(일정|약속)|콜\\s?(일정|잡)|일정\\s?(공유|잡|확정))")
    private static let notice = rx("(공지|필독|안내\\s?(드립|합니|사항)|알려\\s?드립|전달\\s?드립|참고\\s?바랍|모두\\s?(확인|참고))")
    private static let feature = rx("(추가\\s?개발|추가해\\s?(줘|주세요|주시|달라)|기능\\s?(추가|요청|개발|개선)|만들어\\s?(줘|주세요|주시)|개발\\s?(요청|해\\s?주)|구현|넣어\\s?(줘|주세요|주시)|바꿔\\s?(줘|주세요|주시)|변경\\s?(요청|해\\s?주)|개선\\s?(요청|해\\s?주)|있으면\\s?좋겠)")

    static func category(_ text: String) -> OtCategory {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .free }
        if hasCredential(text) || test(accountWord, text) { return .account }
        if test(bug, text) { return .bug }
        if test(meeting, text) { return .meeting }
        if test(notice, text) { return .notice }
        if test(feature, text) { return .feature }
        return .free
    }
    /// 비밀번호가 들어 있을 만한 글 — 기기에 남기는 자리(첫 그림 기억)에서 가린다. 넓게 본다
    static func secretive(_ m: OtMessage) -> Bool { m.category == .account || secretive(m.body) }
    static func secretive(_ text: String) -> Bool { test(accountWord, text) || test(secretWord, text) || test(secretPair, text) || hasCredential(text) }
    private static let secretWord = rx("(암호(?!화)|(?<![A-Za-z0-9_])pass(?![a-z])|(?<![A-Za-z0-9_])pwd?(?![a-z])|계정|아이디|(?<![A-Za-z0-9_])id\\s*[:：=/]|인증\\s*(번호|코드)|(?<![A-Za-z0-9_])otp(?![A-Za-z0-9_])|api\\s*(키|key)|토큰|token|시크릿|secret)")
    private static let secretPair = rx("(?:^|\\s)[A-Za-z][\\w.@+-]{2,}\\s*/\\s*(?=\\S*\\d)\\S{4,}")

    private static func test(_ r: NSRegularExpression, _ s: String) -> Bool { r.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) != nil }
    private static func groups(_ r: NSRegularExpression, _ s: String) -> [String]? {
        let ns = s as NSString
        guard let m = r.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
    }

    // ── 로그인 + 비밀번호 짝이 있나 ──
    private static let email = rx("[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}")
    private static let emailKo = rx("(?:^|[^가-힣A-Za-z0-9._%+-])([가-힣][가-힣A-Za-z0-9._%+-]*@[A-Za-z0-9.-]+\\.[A-Za-z]{2,})")
    private static let loginKey = rx("(?:아이디|계정|로그인|(?:^|[^A-Za-z])(?:id|login|user(?:name)?)(?![A-Za-z0-9_]))(?:은|는|이|가|을|를)?\\s*[:：=]?\\s*([^\\s/|,]+)")
    private static let pwKey = rx("(?:비번|비밀번호|패스워드|암호(?!화)|(?:^|[^A-Za-z])(?:password|passwd|pass|pwd?)(?![A-Za-z]))(?:은|는|이|가|을|를)?\\s*[:：=]?\\s*([^\\s|,]+)")
    private static let pairKey = rx("(?:아이디|(?:^|[^A-Za-z])id)\\s*/\\s*(?:비번|비밀번호|패스워드|pw|password)\\s*[:：=]?\\s*([^\\s/|,]+)\\s*/\\s*([^\\s|,]+)")
    private static let stop = rx("^(비번|비밀번호|패스워드|password|passwd|pass|pw|아이디|id|계정|입니다|이에요|예요|이고|그리고|/|-|:|입니다\\.?)$")
    private static let hangul = rx("[가-힣ㄱ-ㅎㅏ-ㅣ]"), hangulOnly = rx("^[가-힣ㄱ-ㅎㅏ-ㅣ]+$")
    private static let bareNo = [
        rx("^www\\."), rx("^[\\w-]+(\\.[\\w-]+)*\\.(com|net|org|kr|io|co|app|dev|me)(/|$)"), rx("^\\d{1,4}([-./:]\\d{1,4}){1,3}$"), rx("^v?\\d+(\\.\\d+)+$"),
        rx("^0\\d{8,10}$"), rx("^0\\d{1,2}-\\d{3,4}-\\d{4}$"),
    ]

    private static func clean(_ s: String) -> String {
        s.replacingOccurrences(of: "^[\\s\"'`“”‘’(<\\[]+|[\\s\"'`“”‘’)>\\],.。]+$", with: "", options: .regularExpression)
            .replacingOccurrences(of: "(입니다|이에요|예요|이고|요)$", with: "", options: .regularExpression)
    }
    private static func secret(_ s: String) -> Bool {
        s.count >= 3 && s.count <= 64 && !s.lowercased().hasPrefix("http:") && !s.lowercased().hasPrefix("https:") && !test(stop, s) && !test(hangulOnly, s)
    }
    /// 표식 없이 홀로 온 낱말이 비밀번호 꼴인가 — 말 · 주소 · 날짜 · 전화 · 금액 · 버전은 아니다
    private static func bareSecret(_ s: String) -> Bool {
        guard secret(s), s.count >= 4, !test(hangul, s), s.range(of: "[A-Za-z0-9]", options: .regularExpression) != nil, !s.hasPrefix("@"), !s.hasPrefix("#"), !test(email, s) else { return false }
        if bareNo.contains(where: { test($0, s) }) { return false }
        if s.range(of: "^[\\d,]+(\\.\\d+)?[%원]?$", options: .regularExpression) != nil, s.contains(where: { ",%원".contains($0) }) { return false }
        return s.range(of: "\\d|[^A-Za-z0-9]", options: .regularExpression) != nil
    }
    private static func emailIn(_ line: String) -> String? { groups(email, line)?[0] ?? groups(emailKo, line)?[1] }
    private static func loginIn(_ line: String) -> String? {
        if let e = emailIn(line) { return e }
        guard let g = groups(loginKey, line) else { return nil }
        let v = clean(g[1])
        return v.isEmpty || test(stop, v) || test(hangulOnly, v) || v.lowercased().hasPrefix("http") ? nil : v
    }
    /// 로그인만 있는 줄인가 — 다음 줄의 낱말 하나를 비밀번호로 볼 수 있다
    private static func loginOnly(_ line: String, _ login: String) -> Bool {
        var s = line.replacingOccurrences(of: login, with: " ")
        for p in ["(?:아이디|계정|로그인)(?:은|는|이|가|을|를)?", "(?i)(?<![A-Za-z])(?:id|login|user(?:name)?)(?![A-Za-z0-9_])", "(?<=^|\\s)@[^\\s@]+(?=\\s|$)", "(?<=^|\\s)\\d{1,2}[.)](?=\\s|$)", "[\\s:：=/|,.\\-·•~*()\\[\\]>]+"] {
            s = s.replacingOccurrences(of: p, with: "", options: .regularExpression)
        }
        return s.isEmpty
    }
    static func hasCredential(_ text: String) -> Bool {
        // 짝이 되려면 로그인 꼴이 하나는 있어야 한다 — 글자 칠 때마다 도는 판정이라 먼저 거른다
        guard text.contains("@") || test(loginKey, text) || test(pairKey, text) else { return false }
        var pending = false, only: String?
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }
            if let g = groups(pairKey, line) {
                let a = clean(g[1]), b = clean(g[2])
                if !a.isEmpty, secret(b), a != b, !test(hangulOnly, a) { return true }
            }
            let mail = emailIn(line), login = loginIn(line)
            var pw = groups(pwKey, line).map { clean($0[1]) }
            if let v = pw, !secret(v) { pw = nil }
            if pw == nil, let mail, let r = line.range(of: mail) {
                let after = line[r.upperBound...].split(whereSeparator: { " \t/|,".contains($0) }).map { clean(String($0)) }.filter { !$0.isEmpty }
                if let c = after.first(where: { !test(stop, $0) }), secret(c), !test(email, c) { pw = c }
            }
            if let login, let pw, login != pw { return true }
            if login == nil, pw != nil, pending { return true }
            if login == nil, pw == nil, let before = only {
                let bare = clean(line)
                if !line.contains(where: \.isWhitespace), bareSecret(bare), bare != before { return true }
            }
            if login != nil { pending = true }
            only = login.flatMap { pw == nil && loginOnly(line, $0) ? $0 : nil }
        }
        return false
    }
}
