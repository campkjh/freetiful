import Foundation

/// 우리가 고른 업체 사진(웹 lib/wedding-partner-images) — 서버에 있는 사진보다 먼저 보인다.
/// 파일은 모두 /images/wedding-partners/<묶음>/<폴더>/01.webp … 차례라 이름:폴더:장수 만 적는다
enum PartnerPhotos {
    struct Album { let category: String; let folder: String; let images: [String] }

    /// 이름으로 찾기 — 띄어쓰기 · 괄호 · 기호를 뺀 이름이 같거나, 한쪽이 다른 쪽을 품는 것이 딱 하나일 때
    static func album(_ name: String) -> Album? {
        let key = plain(name)
        guard !key.isEmpty else { return nil }
        if let hit = table[key] { return hit }
        guard key.utf16.count >= 4 else { return nil }
        let near = table.keys.filter { $0.utf16.count >= 4 && ($0.contains(key) || key.contains($0)) }
        return near.count == 1 ? table[near[0]] : nil
    }
    private static func plain(_ s: String) -> String {
        s.precomposedStringWithCanonicalMapping.lowercased()
            .replacing(#/[()\[\]{}（）]/#, with: "").replacing(#/주식회사|유한회사|㈜/#, with: "").replacing(#/[\s·ㆍ.,'"`~!@#$%^&*_+=\/\\|:;?<>\-]/#, with: "")
    }
    private static let table: [String: Album] = {
        let pass = Album(category: "스튜디오", folder: "studio", images: ["00.png"].map { "/images/wedding-partners/studio/studio-pass/\($0)" } + (1...7).map { "/images/wedding-partners/studio/studio-pass/0\($0).jpeg" })
        var out: [String: Album] = ["스튜디오패스": pass, "studiopass": pass]
        for (category, folder, rows) in source {
            for row in rows.split(whereSeparator: \.isWhitespace) {
                let p = row.split(separator: ":")
                guard p.count == 3, let n = Int(p[2]) else { continue }
                out[String(p[0])] = Album(category: category, folder: folder, images: (1...n).map { "/images/wedding-partners/\(folder)/\(p[1])/" + ($0 < 10 ? "0" : "") + "\($0).webp" })
            }
        }
        return out
    }()
    private static let source: [(String, String, String)] = [
        ("웨딩홀", "wedding-hall", """
        그래머시코엑스:001-8c46123f:6 그랜드힐컨벤션:002-2d00b3fb:7 노블레스웨딩컨벤션:003-ac7c6fff:8 더바실리움:004-e5815269:8 더센트럴웨딩홀:005-db4a8a3d:7 라마다송도호텔웨딩홀:006-6ea1d523:7
        라비니움:007-5dcc1334:8 라이즈오토그래프컬렉션:008-f7440cd7:7 메리빌리아더프레스티지:009-21eb89a9:8 베리컨벤션:010-3b456620:7 브라이드밸리:011-2e458fde:5 빌라드아모르이천:012-86b24202:6
        빌라드지디안산:villadegd-ansan:27 빌라드지디청담:villadegd-cheongdam:23 빌라드지디수서:villadegd-suseo:20 빌라드지디안양:villadegd-anyang:29 빌라드지디논현:villadegd-nonhyeon:19
        서울드래곤시티:014-cad70375:7 서울올림픽파크텔:015-4c0142c4:6 소노휴양평컨벤션홀:016-06383aa1:6 스카이컨벤션웨딩홀:017-51dbd098:7 시그니엘웨딩:018-44ed226b:9 아레나파크웨딩:019-0aa4c4c9:8
        아르떼웨딩컨벤션:020-f2ac9b56:6 아이티컨벤션:021-5e75ad87:6 월드컵컨벤션:022-ccb2543b:12 판교엔씨소프트컨벤션:023-364a96e1:9 퍼스트가든:024-d53025f8:5 페어몬트앰배서더서울:025-f3354ea4:8
        프라움:026-18041046:6 호텔icc웨딩홀:027-ef382454:7 휘겸재:028-ecdcae7c:8 cn천년부페웨딩홀주안점:029-9b9e5296:5 dmc타워웨딩:030-ff1f3def:5 ict밸리컨벤션:031-406506cb:10
        w스퀘어컨벤션:032-b943d45a:6
        """),
        ("피부과", "dermatology", """
        더플랜업의원:033-fa716cb9:8 리셋의원분당:034-f44baabe:10 샤인의원논현:035-edcf8a56:9 포엔의원강남점:036-4e911ba2:11 황금희에스테틱청담본점:037-25f3c1d5:13 데이뷰의원:dayview-clinic:4
        """),
        ("DVD", "dvd", """
        라스트노트필름:038-4c719c6f:6 라이크필름:039-ecf6b107:8 룩어라운드필름:040-c0335ab3:8 비바그라피:041-db5ca6ca:13 필름인데이:042-a150a73c:10 필름한즈:043-05998782:7
        weddingstc:044-0a238253:8
        """),
        ("스튜디오", "studio", """
        나비아스튜디오:045-91fda3f0:8 다다스튜디오:046-d5e4b931:8 로이스튜디오:047-bb6cb1d8:11 에반스스튜디오:048-bf508965:5 청스튜디오:049-d5582d0f:10 프로필라이즈:050-57dbdcae:8
        """),
        ("드레스", "dress", """
        몬트샤인:051-e5353bf7:12 앨리브라이덜인천점:052-d700ce6b:13 제이엔부띠끄:053-dce707f1:5 쥬시드레스:054-a9546b90:7
        """),
        ("메이크업", "hair-makeup", """
        다교청담:055-80eb4e51:9 더블앤:056-8620cde3:11 디데이헤어메이크업:057-612d5801:7 르보청담:058-7235e68a:11 리즈뷰티강남본점:059-7185b359:9 뷰티플로우:060-fbdb51ef:9 브랜미:061-5ff1ff23:8
        영뷰티메이크업:062-3b368a3b:9 제니하우스:063-70ea4053:9 제이솜메이크업:064-d3f70f46:11 the화사메이크업:065-b4f22903:8
        """),
        ("스냅", "ceremony-snap", """
        더버리엔스냅:066-658a7da2:10 디아필름:067-6b21070a:10 루이루체:068-b7504298:11 르모망:069-ce45c738:9 베르엔느:070-069f238f:7 업라이트본식스냅:071-3d0a5bf9:10 오브로즈:072-95848223:6
        이플스냅:073-c3343a0f:8 체리쉬스냅:074-662fec9c:8
        """),
    ]
}
