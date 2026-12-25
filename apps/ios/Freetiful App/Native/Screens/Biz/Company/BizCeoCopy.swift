// 웹에서 뽑은 글 — 손으로 고치지 말 것(tools/ios/gen-biz-pages.cjs text 가 만든다)

/// 기업소개(웹 biz/ceo · components/biz/ceo/content.ts)
enum BizCeoCopy {
    static let name = BizText("서나웅", "Naung Seo", "徐ナウン", "徐娜雄")
    static let role = BizText("대표이사", "CEO", "代表取締役", "代表理事")
    static let company = BizText("프리티풀", "Freetiful", "Freetiful", "Freetiful")
    static let eyebrow = BizText("CEO 인사말", "CEO's Message", "CEO 挨拶", "CEO 致辞")
    static let title: [BizText] = [BizText("안녕하세요,", "Hello.", "こんにちは。", "您好，"), BizText("프리티풀 대표이사", "I am Naung Seo,", "Freetiful 代表取締役の", "我是 Freetiful"), BizText("서나웅입니다", "CEO of Freetiful.", "徐ナウンです。", "代表理事徐娜雄。")]
    static let titleFull = BizText("안녕하세요. 프리티풀 대표이사 서나웅입니다.", "Hello. I am Naung Seo, CEO of Freetiful.", "こんにちは。Freetiful 代表取締役の徐ナウンです。", "您好，我是 Freetiful 代表理事徐娜雄。")
    static let sub = BizText("프리티풀의 비전과 철학을 소개합니다", "Our vision and philosophy", "Freetiful のビジョンと哲学", "Freetiful 的愿景与理念")
    static let motto = BizText("검증되지 않은 사람은 연결하지 않는다", "We don't connect anyone who isn't verified", "検証されていない人は繋がない", "未经认证者，绝不连接")
    static let portrait = "/images/biz-v2/ceo/ceo-portrait-1700.webp"
    static let face = "/images/biz-v2/ceo/ceo-face-240.webp"
    static let alt = BizText("서나웅 대표이사", "CEO Naung Seo", "代表取締役 徐ナウン", "代表理事 徐娜雄")
    static let scrollHint = BizText("아래로 내려 인사말 보기", "Scroll to read", "スクロールして読む", "向下滚动阅读")
    static let statSuffix = BizText("여 명", "+", "名以上", "余名")
    static let statLabel = BizText("전국 전문 진행자 네트워크", "Nationwide network of professional hosts", "全国のプロ司会者ネットワーク", "覆盖全国的专业主持人网络")
    static let statChips: [String] = ["KBS", "SBS", "MBC"]
    static let statChipsLabel = BizText("주요 방송사 출신 진행자", "Hosts from major broadcasters", "主要放送局出身の司会者", "主要广播公司出身的主持人")
    static let thanks = BizText("감사합니다.", "Thank you.", "ありがとうございます。", "感谢您的支持。")
    static let tagline = BizText("여러분의 소중한 시간을 아름다운 순간으로. 프리티풀.", "Turning your precious moments into beautiful memories. Freetiful.", "皆様の大切な時間を美しい瞬間へ。Freetiful.", "将您珍贵的时光化为美好回忆。Freetiful。")
    static let valuesTitle = BizText("경영 철학", "Management Philosophy", "経営哲学", "经营理念")
    static let values: [(num: String, title: BizText, desc: BizText, photo: String?, at: [Double]?)] = [
        ("01", BizText("신뢰 중심 경영", "Trust-First Management", "信頼中心の経営", "信任为本"), BizText("검증된 사회자만을 연결합니다. 시스템으로 신뢰를 설계하고, 데이터로 품질을 보장합니다.", "We connect only verified professionals. Trust is designed through systems, quality assured through data.", "検証された専門家のみを繋ぎます。システムで信頼を設計し、データで品質を保証します。", "仅连接经过认证的专业人士。以系统构建信任，以数据保障质量。"), "/images/biz-v2/photos/event-11.webp", [0.28, 0.4]),
        ("02", BizText("고객 가치 최우선", "Customer Value First", "お客様価値優先", "客户价值至上"), BizText("고객의 소중한 순간에 집중합니다. 결혼식, 기업행사 등 인생의 중요한 순간을 완벽하게 만드는 것이 우리의 사명입니다.", "We focus on our customers' precious moments. Making life's important events — weddings, corporate gatherings — perfect is our mission.", "お客様の大切な瞬間に集中します。結婚式、企業イベントなど人生の大切な瞬間を完璧に仕上げることが我々の使命です。", "专注于客户珍贵的瞬间。将婚礼、企业活动等人生重要时刻做到完美，是我们的使命。"), "/images/biz-v2/photos/event-09.webp", [0.5, 0.26]),
        ("03", BizText("상생의 생태계", "Win-Win Ecosystem", "共生のエコシステム", "共生生态"), BizText("프리랜서 진행자가 안정적으로 활동하고 성장할 수 있는 환경을 만듭니다. 플랫폼과 사회자가 함께 성장합니다.", "We build an environment where freelance hosts can work and grow stably. Platform and professionals grow together.", "フリーランス司会者が安定して活動し成長できる環境を作ります。プラットフォームと専門家が共に成長します。", "为自由主持人打造稳定的工作与成长环境。平台与专业人士共同成长。"), "/images/biz-v2/photos/event-05.webp", [0.62, 0.55]),
        ("04", BizText("기술 기반 혁신", "Tech-Driven Innovation", "技術基盤の革新", "技术驱动创新"), BizText("AI 매칭, 데이터 분석 등 최신 기술을 활용하여 매칭의 정확도와 서비스 품질을 끊임없이 높여갑니다.", "We leverage cutting-edge tech like AI matching and data analytics to continuously improve accuracy and service quality.", "AI マッチング、データ分析等の最新技術を活用し、マッチング精度とサービス品質を絶えず向上させます。", "运用 AI 匹配、数据分析等前沿技术，持续提升匹配精准度与服务品质。"), nil, nil),
    ]
    static let screens: [String] = ["/images/biz-v2/screens/pros.webp", "/images/biz-v2/screens/reviews-2026.webp"]
    static let leadersTitle = BizText("이사진 및 책임자 소개", "Executives & Managers", "役員・責任者紹介", "董事及负责人介绍")
    static let leadersSub = BizText("프리티풀을 이끄는 사람들", "The people behind Freetiful", "Freetiful を率いる人々", "引领 Freetiful 的人们")
    static let prev = BizText("이전 이사", "Previous", "前へ", "上一位")
    static let next = BizText("다음 이사", "Next", "次へ", "下一位")
    static let leaders: [(key: String, name: BizText, role: BizText, code: String?, src: String, tone: String, cut: Bool)] = [
        ("seo-nw", BizText("서나웅", "Naung Seo", "徐ナウン", "徐娜雄"), BizText("대표이사", "CEO", "代表取締役", "代表理事"), "CEO", "/images/biz-v2/ceo/leader-seo-nw.webp", "blue", true),
        ("kim-dy", BizText("김도윤", "Doyun Kim", "金ドユン", "金度允"), BizText("부대표", "Vice President", "副代表", "副总裁"), "COO", "/images/biz-v2/ceo/leader-kim-dy.webp", "frost", false),
        ("kim-mo", BizText("김명옥", "Myeongok Kim", "金明玉", "金明玉"), BizText("최고재무책임자", "Chief Financial Officer", "最高財務責任者", "首席财务官"), "CFO", "/images/biz-v2/ceo/leader-kim-mo.webp", "smoke", true),
        ("kim-jh", BizText("김정훈", "Jeonghun Kim", "金正勳", "金正勋"), BizText("최고기술책임자", "Chief Technology Officer", "最高技術責任者", "首席技术官"), "CTO", "/images/biz-v2/ceo/leader-kim-jh.webp", "blue", true),
        ("lim-hr", BizText("임하람", "Haram Lim", "林ハラム", "林哈蓝"), BizText("최고마케팅책임자", "Chief Marketing Officer", "最高マーケティング責任者", "首席营销官"), "CMO", "/images/biz-v2/ceo/leader-lim-hr.webp", "smoke", true),
        ("kim-sy", BizText("김수연", "Suyeon Kim", "金秀妍", "金秀妍"), BizText("최고인재책임자", "Chief People Officer", "最高人事責任者", "首席人才官"), "CPO", "/images/biz-v2/ceo/leader-kim-sy.webp", "blue", true),
        ("park-sy", BizText("박수용", "Suyong Park", "朴秀勇", "朴秀勇"), BizText("마케팅본부장", "Head of Marketing", "マーケティング本部長", "营销部门负责人"), nil, "/images/biz-v2/ceo/leader-park-sy.webp", "frost", false),
        ("cha-bk", BizText("차보경", "Bokyung Cha", "車ボギョン", "车宝京"), BizText("마케팅실장", "Marketing Director", "マーケティング室長", "营销室长"), nil, "/images/biz-v2/ceo/leader-cha-bk.webp", "smoke", false),
        ("hwang-ja", BizText("황지애", "Jiae Hwang", "黃志愛", "黄志爱"), BizText("마케팅팀장", "Marketing Team Lead", "マーケティングチームリーダー", "营销团队负责人"), nil, "/images/biz-v2/ceo/leader-hwang-ja.webp", "frost", false),
    ]
    static let orgTitle = BizText("조직도", "Organization Chart", "組織図", "组织架构")
    static let chart: [(id: String, name: BizText, title: BizText, src: String, cut: Bool, face: [Double], teams: [BizText])] = [
        ("CEO", BizText("서나웅", "Naung Seo", "徐ナウン", "徐娜雄"), BizText("CEO 대표이사", "CEO", "CEO 代表取締役", "CEO 代表理事"), "/images/biz-v2/ceo/leader-seo-nw.webp", true, [0.51, 0.288, 0.62], []),
        ("COO", BizText("김도윤", "Doyun Kim", "金ドユン", "金度允"), BizText("COO 부대표", "COO Vice President", "COO 副代表", "COO 副总裁"), "/images/biz-v2/ceo/leader-kim-dy.webp", false, [0.47, 0.277, 0.64], []),
        ("CFO", BizText("김명옥", "Myeongok Kim", "金明玉", "金明玉"), BizText("CFO 최고재무책임자", "CFO Chief Financial Officer", "CFO 最高財務責任者", "CFO 首席财务官"), "/images/biz-v2/ceo/leader-kim-mo.webp", true, [0.462, 0.312, 0.7], [BizText("재무회계팀", "Finance", "財務会計チーム", "财务会计"), BizText("경영지원팀", "Admin", "経営支援チーム", "经营支援")]),
        ("CTO", BizText("김정훈", "Jeonghun Kim", "金正勳", "金正勋"), BizText("CTO 최고기술책임자", "CTO Chief Technology Officer", "CTO 最高技術責任者", "CTO 首席技术官"), "/images/biz-v2/ceo/leader-kim-jh.webp", true, [0.565, 0.298, 0.66], [BizText("개발팀", "Engineering", "開発チーム", "开发"), BizText("인프라팀", "Infrastructure", "インフラチーム", "基础设施")]),
        ("CMO", BizText("임하람", "Haram Lim", "林ハラム", "林哈蓝"), BizText("CMO 최고마케팅책임자", "CMO Chief Marketing Officer", "CMO 最高マーケティング責任者", "CMO 首席营销官"), "/images/biz-v2/ceo/leader-lim-hr.webp", true, [0.47, 0.307, 0.69], [BizText("마케팅팀", "Marketing", "マーケティングチーム", "营销"), BizText("콘텐츠팀", "Content", "コンテンツチーム", "内容")]),
        ("CPO", BizText("김수연", "Suyeon Kim", "金秀妍", "金秀妍"), BizText("CPO 최고인재책임자", "CPO Chief People Officer", "CPO 最高人事責任者", "CPO 首席人才官"), "/images/biz-v2/ceo/leader-kim-sy.webp", true, [0.528, 0.299, 0.68], [BizText("인재개발팀", "Talent Dev", "人材開発チーム", "人才发展"), BizText("사회자지원팀", "Host Support", "専門家支援チーム", "专家支援")]),
        ("HB", BizText("박수용", "Suyong Park", "朴秀勇", "朴秀勇"), BizText("마케팅본부장", "Head of Marketing", "マーケティング本部長", "营销部门负责人"), "/images/biz-v2/ceo/leader-park-sy.webp", false, [0.5, 0.264, 0.68], [BizText("퍼포먼스팀", "Performance", "パフォーマンスチーム", "效果营销"), BizText("브랜드팀", "Brand", "ブランドチーム", "品牌")]),
    ]
    static let caption: [BizText] = [BizText("각 부문별 전문 임원이 독립적으로 책임을 맡아,", "Each domain is led independently by a specialized executive,", "各部門の専門役員が独立して責任を負い、", "各部门由专业高管独立负责，"), BizText("빠른 의사결정과 실행력 있는 조직 운영을 지향합니다.", "enabling fast decisions and agile execution.", "迅速な意思決定と実行力のある組織運営を目指します。", "追求快速决策与高效执行的组织运营。")]
    static let more = BizText("산하 팀 보기", "View teams", "傘下チームを見る", "查看下属团队")
    static let teams = BizText("산하 팀", "Teams", "傘下チーム", "下属团队")
    static let ceoMore = BizText("산하 조직 보기", "View organization", "傘下組織を見る", "查看下属组织")
    static let divisions = BizText("산하 조직", "Organization", "傘下組織", "下属组织")
    static let closingPhoto = "/images/biz-v2/photos/event-14.webp"
    static let ask = BizText("문의하기", "Contact Us", "お問合せ", "联系我们")
    static let links: [(label: BizText, href: String)] = [
        (BizText("연혁", "Milestones", "沿革", "发展历程"), "/biz/history"),
        (BizText("고객사", "Clients", "取引先", "客户"), "/biz/clients"),
        (BizText("뉴스·소식", "News", "ニュース", "新闻资讯"), "/biz/news"),
        (BizText("인재채용", "Careers", "採用情報", "人才招聘"), "/careers"),
    ]
}

/// 폰 속 키워드 판(웹 CeoReviewPhone) — 한국어는 캡처 속 판과 같은 글, 다른 언어는 비즈 홈 판의 글
enum BizCeoOrbCopy {
    static let top = BizText("리뷰 13건을 모아 보니,", "From 13 reviews,", "口コミ13件をまとめると、", "汇总 13 条评价，")
    static let strong = BizText("이승진 사회자의 이런 점", "what clients loved", "この司会者のこんな点", "客户最满意这位主持人的")
    static let rest = BizText("에 만족했어요", " about this MC", "に満足しています", "这些地方")
    static let inner: [BizText] = [BizText("리뷰로 본", "This MC", "口コミで見た", "评价中的"), BizText("이승진 사회자", "in reviews", "この司会者", "这位主持人")]
    static let words: [BizText] = [BizText("분위기 리드", "Great vibe", "盛り上げ力", "带动气氛"), BizText("꼼꼼한 준비", "Prepared", "入念な準備", "准备周到"), BizText("편안함", "Relaxed", "安心感", "让人放松"), BizText("매끄러운 진행", "Seamless", "スムーズ", "主持流畅"), BizText("안정적인 목소리", "Steady voice", "落ち着いた声", "声音沉稳"), BizText("친절한 소통", "Kind replies", "親切な対応", "沟通亲切"), BizText("감동적인 순간", "Moving moments", "感動の瞬間", "感人瞬间"), BizText("하객 호응", "Guest response", "ゲストの反応", "宾客反响")]
}

/// 남색 바닥글(웹 toss/TossChrome BizFooter)
enum BizNightCopy {
    static let slogan: [BizText] = [BizText("기업행사부터", "From corporate events", "企業イベントから", "从企业活动"), BizText("웨딩홀 전속까지", "to resident wedding MCs,", "式場専属司会まで", "到婚礼堂专属主持"), BizText("프리티풀 비즈", "Freetiful Biz", "Freetiful Biz", "Freetiful Biz")]
    static let links: [(label: BizText, href: String, external: Bool)] = [
        (BizText("비즈 홈", "Biz home", "ビズ ホーム", "企业首页"), "/biz", false),
        (BizText("연혁", "Milestones", "沿革", "发展历程"), "/biz/history", false),
        (BizText("고객사", "Clients", "取引先", "客户"), "/biz/clients", false),
        (BizText("뉴스·소식", "News", "ニュース", "新闻资讯"), "/biz/news", false),
        (BizText("자주묻는질문", "FAQ", "よくある質問", "常见问题"), "/biz/faq", false),
        (BizText("문의하기", "Contact Us", "お問合せ", "联系我们"), "/biz/inquiry", false),
        (BizText("인재채용", "Careers", "採用情報", "人才招聘"), "/careers", false),
        (BizText("개인정보처리방침", "Privacy Policy", "プライバシーポリシー", "隐私政策"), "/terms/privacy", false),
        (BizText("블로그", "Blog", "ブログ", "博客"), "https://blog.naver.com/freetiful2025", true),
        (BizText("Instagram"), "https://instagram.com/freetiful_", true),
        (BizText("YouTube"), "https://www.youtube.com/@freetiful", true),
        (BizText("TikTok"), "https://www.tiktok.com/@freetiful", true),
        (BizText("프리티풀로", "To Freetiful", "Freetifulへ", "前往 Freetiful"), "/main", false),
    ]
    static let name = BizText("프리티풀", "Freetiful", "Freetiful", "Freetiful")
    static let ceo = BizText("대표", "CEO", "代表", "代表")
    static let phone = "02-765-8882"
    static let email = "freetiful2025@gmail.com"
    static let address = BizText("서울시 중구 퇴계로36길 2, 충무로관 본관 130호", "Room 130, Chungmuro-gwan Main Building, 2 Toegye-ro 36-gil, Jung-gu, Seoul", "ソウル特別市中区退渓路36ギル2, 忠武路館本館130号", "首尔市中区退溪路36街2号 忠武路馆本馆130号")
    static let lands: [[Int]] = [[-168, 66, -162, 70, -140, 70, -125, 70, -95, 72, -80, 73, -65, 62, -56, 52, -66, 45, -70, 42, -76, 35, -81, 31, -80, 25, -83, 29, -90, 30, -97, 27, -97, 21, -90, 21, -87, 15, -83, 10, -79, 8, -85, 12, -92, 15, -105, 20, -112, 30, -117, 33, -124, 40, -125, 48, -135, 58, -150, 60, -165, 60], [-73, 78, -60, 82, -30, 83, -20, 75, -22, 70, -42, 60, -50, 64, -56, 72], [-80, 9, -72, 12, -62, 10, -50, 0, -35, -6, -38, -13, -40, -22, -48, -26, -53, -34, -58, -38, -65, -42, -68, -52, -72, -50, -75, -40, -72, -30, -70, -18, -76, -14, -81, -5, -80, 1], [-10, 36, -9, 43, -2, 44, -5, 48, 2, 51, 5, 53, 8, 57, 10, 54, 12, 56, 18, 60, 22, 65, 15, 68, 25, 71, 40, 68, 45, 60, 40, 48, 30, 45, 28, 41, 23, 37, 18, 40, 12, 44, 13, 38, 8, 44, 3, 43, -2, 37], [-6, 50, 1, 51, 2, 53, -1, 58, -5, 58, -6, 54], [-17, 21, -10, 30, -5, 36, 10, 37, 20, 32, 32, 31, 35, 28, 43, 12, 51, 12, 42, -2, 40, -10, 35, -23, 32, -29, 20, -35, 17, -30, 12, -17, 13, -6, 9, 4, -5, 5, -12, 8, -17, 14], [44, -25, 47, -25, 50, -15, 49, -12, 44, -17], [35, 28, 38, 20, 43, 13, 53, 16, 59, 22, 56, 26, 50, 30, 48, 30, 40, 32], [26, 41, 40, 42, 45, 40, 48, 30, 56, 26, 62, 25, 67, 24, 72, 20, 77, 8, 80, 15, 88, 22, 92, 22, 98, 16, 100, 5, 104, 1, 104, 10, 109, 12, 108, 20, 117, 24, 122, 30, 121, 37, 126, 38, 129, 35, 130, 43, 140, 48, 142, 54, 135, 55, 140, 60, 160, 62, 163, 70, 180, 68, 180, 72, 140, 73, 110, 77, 100, 78, 80, 73, 70, 73, 60, 69, 45, 68, 40, 68, 45, 60, 40, 48, 30, 45], [130, 31, 135, 34, 140, 36, 142, 40, 141, 45, 145, 44, 140, 41, 137, 37, 132, 34], [95, 5, 105, -6, 115, -8, 120, -9, 125, -8, 120, -5, 106, -3, 100, 2], [109, 2, 117, 7, 119, 1, 116, -4, 110, -3], [131, -1, 141, -3, 150, -10, 141, -9, 135, -4], [114, -22, 122, -18, 130, -12, 137, -12, 142, -11, 145, -15, 153, -25, 150, -37, 140, -38, 135, -34, 130, -32, 115, -34, 113, -26]]
}

/// 인사말 문단 — [문단][언어] = 글 조각
enum BizCeoLetterCopy {
    static let paragraphs: [[BizLang: [BizCeoSeg]]] = [
        [.ko: [BizCeoSeg("여러분의 결혼식, 기업 행사, 공식 의전, 그리고 인생의 중요한 순간들. 특별한 자리에는 언제나 그 순간의 품격과 분위기를 완성하는 사람이 있습니다. 프리티풀은 바로 그 가치를 누구보다 잘 알기에, "), BizCeoSeg("전문 진행자와 고객을 가장 정확하고 신뢰도 높게 연결하는 플랫폼", .hl), BizCeoSeg("을 만들고 있습니다.")],
         .en: [BizCeoSeg("Weddings, corporate events, official ceremonies, and life's most important moments — every special occasion needs someone who elevates its tone and atmosphere. Because we understand that value better than anyone, Freetiful is building "), BizCeoSeg("the most accurate and trustworthy platform connecting professional hosts with clients", .hl), BizCeoSeg(".")],
         .ja: [BizCeoSeg("結婚式、企業イベント、公式行事、そして人生の大切な瞬間。特別な場には、その瞬間の品格と雰囲気を完成させる人が必要です。Freetiful はその価値を誰よりもよく理解しているからこそ、"), BizCeoSeg("プロ司会者とお客様を最も正確かつ信頼できる形で結ぶプラットフォーム", .hl), BizCeoSeg("を構築しています。")],
         .zh: [BizCeoSeg("婚礼、企业活动、官方典礼，以及人生中重要的时刻。特别的场合总需要能够成就品格与氛围的人。Freetiful 比任何人都更理解这一价值，因此我们正在打造 "), BizCeoSeg("以最准确、最值得信赖的方式连接专业主持人与客户的平台", .hl), BizCeoSeg("。")]],
        [.ko: [BizCeoSeg("프리티풀은 KBS, SBS, MBC 등 주요 방송사 출신을 비롯해, 풍부한 현장 경험과 전문성을 갖춘 아나운서, MC, 쇼호스트를 엄선하여 "), BizCeoSeg("전국 1,000여 명의 전문 진행자 네트워크", .strong), BizCeoSeg("를 구축해왔습니다.")],
         .en: [BizCeoSeg("Freetiful carefully selects announcers, MCs, and show hosts — including alumni of KBS, SBS, and MBC — with extensive field experience and proven expertise, building a "), BizCeoSeg("nationwide network of over 1,000 professional hosts", .strong), BizCeoSeg(".")],
         .ja: [BizCeoSeg("Freetiful は KBS、SBS、MBC 等の主要放送局出身をはじめ、豊富な現場経験と専門性を持つアナウンサー、MC、ショーホストを厳選し、"), BizCeoSeg("全国 1,000 名以上のプロ司会者ネットワーク", .strong), BizCeoSeg("を築いてきました。")],
         .zh: [BizCeoSeg("Freetiful 精心挑选来自 KBS、SBS、MBC 等主要广播公司的主播、MC、购物主持人，他们拥有丰富的现场经验与专业能力，已建成 "), BizCeoSeg("覆盖全国 1,000 余名专业主持人的网络", .strong), BizCeoSeg("。")]],
        [.ko: [BizCeoSeg("이를 바탕으로 고객의 소중한 시간을 가장 아름다운 순간으로 완성하고, 프리랜서 진행자들이 더욱 안정적으로 성장할 수 있는 환경을 조성해 "), BizCeoSeg("모두가 함께 성장하는 건강한 생태계", .hl), BizCeoSeg("를 만들어가고자 합니다.")],
         .en: [BizCeoSeg("On this foundation, we complete our clients' precious moments as truly beautiful memories, while creating an environment where freelance hosts can grow more stably — building "), BizCeoSeg("a healthy ecosystem where everyone grows together", .hl), BizCeoSeg(".")],
         .ja: [BizCeoSeg("これを基盤に、お客様の大切な時間を最も美しい瞬間に仕上げ、フリーランス司会者がより安定的に成長できる環境を整え "), BizCeoSeg("皆が共に成長する健全なエコシステム", .hl), BizCeoSeg("を築いていきます。")],
         .zh: [BizCeoSeg("以此为基础，我们将客户珍贵的时光打造为最美的回忆，同时为自由主持人创造更稳定的成长环境，构建 "), BizCeoSeg("共同成长的健康生态", .hl), BizCeoSeg("。")]],
        [.ko: [BizCeoSeg("단순히 사람을 연결하는 것을 넘어, 고객이 원하는 분위기와 목적에 가장 적합한 검증된 진행자를 제안하는 것, 그것이 프리티풀의 역할이라고 믿습니다.")],
         .en: [BizCeoSeg("Beyond simply connecting people, our role is to recommend the verified host that best matches each client's desired atmosphere and purpose.")],
         .ja: [BizCeoSeg("単に人を繋ぐだけでなく、お客様が望む雰囲気と目的に最も適した認証済み司会者を提案すること、それが Freetiful の役割だと信じています。")],
         .zh: [BizCeoSeg("不仅仅是连接人与人，更是向客户推荐最契合期望氛围与目的的认证主持人——这才是 Freetiful 的使命。")]],
        [.ko: [BizCeoSeg("앞으로도 체계적인 품질 관리 시스템을 바탕으로, 고객이 행사진행의 모든 순간을 "), BizCeoSeg("믿고 맡길 수 있는 최고의 서비스", .hl), BizCeoSeg("를 제공하겠습니다.")],
         .en: [BizCeoSeg("Going forward, backed by a systematic quality management system, we will deliver "), BizCeoSeg("the best service that clients can trust with every moment of their event", .hl), BizCeoSeg(".")],
         .ja: [BizCeoSeg("今後も体系的な品質管理システムを基に、お客様がイベント進行のすべての瞬間を "), BizCeoSeg("安心して任せられる最高のサービス", .hl), BizCeoSeg("をご提供いたします。")],
         .zh: [BizCeoSeg("未来，我们将基于体系化的品质管理系统，为客户提供 "), BizCeoSeg("可以放心托付每一个活动瞬间的顶级服务", .hl), BizCeoSeg("。")]],
    ]
}
