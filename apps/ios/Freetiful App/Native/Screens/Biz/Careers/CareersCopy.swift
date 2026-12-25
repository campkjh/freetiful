// 웹에서 뽑은 글 — 손으로 고치지 말 것(tools/ios/gen-biz-pages.cjs text 가 만든다)

/// 채용(웹 careers)
enum CareersCopy {
    static let menuCulture = BizText("문화", "Culture", "文化", "文化")
    static let menuPositions = BizText("채용공고", "Positions", "募集職種", "职位")
    static let menuBenefits = BizText("복지", "Benefits", "福利厚生", "福利")
    static let apply = BizText("지원하기", "Apply", "応募", "申请")
    static let about = BizText("회사소개", "About", "会社紹介", "公司简介")
    static let home = BizText("홈으로", "Home", "ホーム", "返回首页")
    static let title = BizText("소중한 순간을 만드는\n사람들을 찾습니다", "Looking for people who\ncreate precious moments", "大切な瞬間を作る\n仲間を探しています", "寻找创造珍贵时刻的\n伙伴")
    static let lead = BizText("전국 1,000여 명의 전문 진행자와 함께하는\n프리랜서 진행자 매칭 플랫폼, 프리티풀에서 함께 성장하세요.", "Grow together at Freetiful — a matching platform\nwith over 1,000 professional hosts nationwide.", "全国 1,000 名以上のプロ司会者と共にある\nフリーランス司会者マッチングプラットフォーム、Freetiful で共に成長しましょう。", "携手全国 1,000 余名专业主持人的\n自由主持人匹配平台 Freetiful,共同成长。")
    static let seePositions = BizText("채용공고 보기", "See Open Positions", "募集職種を見る", "查看职位")
    static let seeCulture = BizText("우리 문화 알아보기", "Learn About Our Culture", "当社文化を知る", "了解企业文化")
    static let valuesTitle = BizText("프리티풀이\n일하는 방식", "How Freetiful\nworks", "Freetiful の\n働き方", "Freetiful 的\n工作方式")
    static let values: [(title: BizText, desc: BizText)] = [
        (BizText("신뢰를 설계합니다", "We engineer trust", "信頼を設計します", "我们设计信任"), BizText("검증되지 않은 것은 연결하지 않습니다. 시스템으로 신뢰를 만들어갑니다.", "We never connect the unverified — we build trust through systems.", "検証されていないものは繋がない。システムで信頼を築きます。", "不连接未经认证的事物。我们通过系统构建信任。")),
        (BizText("고객의 순간에 집중합니다", "We focus on customer moments", "お客様の瞬間に集中します", "专注于客户时刻"), BizText("결혼식, 기업행사 — 누군가에게는 인생에서 가장 중요한 순간입니다.", "Weddings, corporate events — these can be someone's most important moments.", "結婚式、企業イベント — 誰かにとって人生で最も大切な瞬間です。", "婚礼、企业活动——对有些人来说,是人生中最重要的时刻。")),
        (BizText("함께 성장합니다", "We grow together", "共に成長します", "共同成长"), BizText("프리랜서 진행자가 안정적으로 성장할 수 있는 생태계를 만듭니다.", "We build an ecosystem where freelance hosts can grow stably.", "フリーランス司会者が安定して成長できるエコシステムを築きます。", "打造自由主持人稳定成长的生态。")),
        (BizText("빠르게 실행합니다", "We execute fast", "素早く実行します", "快速执行"), BizText("완벽한 계획보다 빠른 실행과 학습을 통해 더 나은 서비스를 만듭니다.", "Better to execute fast and learn than to plan perfectly.", "完璧な計画より素早い実行と学習でより良いサービスを作ります。", "相比完美计划,快速执行与学习更能打造更好的服务。")),
    ]
    static let positionsTitle = BizText("채용 중인 포지션", "Open Positions", "募集中のポジション", "招聘中的职位")
    static let full = BizText("정규직", "Full-time", "正社員", "正式员工")
    static let intern = BizText("정규직/인턴", "Full-time/Intern", "正社員/インターン", "正式员工/实习生")
    static let seoul = BizText("서울", "Seoul", "ソウル", "首尔")
    static let remote = BizText("서울/리모트", "Seoul/Remote", "ソウル/リモート", "首尔/远程")
    static let teams: [(name: BizText, icon: String, color: [Int], roles: [(title: BizText, desc: BizText, type: String, place: String)])] = [
        (BizText("개발", "Engineering", "開発", "开发"), "lu-Code", [15726335, 3900150], [(BizText("프론트엔드 개발자", "Frontend Engineer", "フロントエンド開発者", "前端工程师"), BizText("React/Next.js 기반 프리티풀 웹·앱 개발", "Build Freetiful web/app on React & Next.js", "React/Next.js で Freetiful Web・アプリ開発", "基于 React/Next.js 开发 Freetiful Web/App"), "full", "seoul"), (BizText("백엔드 개발자", "Backend Engineer", "バックエンド開発者", "后端工程师"), BizText("Node.js/NestJS 기반 API 및 매칭 시스템 개발", "Build API & matching system on Node.js & NestJS", "Node.js/NestJS ベースの API とマッチングシステム開発", "基于 Node.js/NestJS 开发 API 与匹配系统"), "full", "seoul"), (BizText("AI/ML 엔지니어", "AI/ML Engineer", "AI/ML エンジニア", "AI/ML 工程师"), BizText("AI 기반 사회자 매칭 알고리즘 고도화", "Advance AI-based expert matching algorithms", "AI ベース専門家マッチングアルゴリズム高度化", "升级 AI 驱动的专家匹配算法"), "full", "remote")]),
        (BizText("마케팅", "Marketing", "マーケティング", "营销"), "lu-Megaphone", [16773618, 16007006], [(BizText("그로스 마케터", "Growth Marketer", "グロースマーケター", "增长营销经理"), BizText("유저 획득·리텐션 전략 수립 및 실행", "Plan and execute user acquisition & retention strategies", "ユーザー獲得・リテンション戦略の立案と実行", "用户获取与留存战略的制定与执行"), "full", "seoul"), (BizText("콘텐츠 마케터", "Content Marketer", "コンテンツマーケター", "内容营销经理"), BizText("SNS 채널 운영 및 브랜드 콘텐츠 기획", "Manage social channels and plan brand content", "SNS チャネル運営とブランドコンテンツ企画", "社交媒体运营与品牌内容策划"), "intern", "seoul")]),
        (BizText("디자인", "Design", "デザイン", "设计"), "lu-Palette", [16118783, 9133302], [(BizText("프로덕트 디자이너", "Product Designer", "プロダクトデザイナー", "产品设计师"), BizText("프리티풀 앱·웹 UX/UI 설계 및 디자인 시스템 구축", "Design Freetiful app/web UX/UI and build the design system", "Freetiful アプリ・Web UX/UI 設計とデザインシステム構築", "设计 Freetiful App/Web UX/UI,构建设计系统"), "full", "seoul")]),
        (BizText("운영", "Operations", "運営", "运营"), "lu-Headphones", [15531509, 1096065], [(BizText("사회자 매니저", "Pro Manager", "専門家マネージャー", "专家经理"), BizText("진행자 온보딩, 품질 관리, 파트너십 운영", "Host onboarding, quality control, partnerships", "司会者オンボーディング、品質管理、パートナーシップ運営", "主持人入职、质量管理、合作伙伴运营"), "full", "seoul"), (BizText("고객 경험 매니저", "Customer Experience Mgr.", "カスタマーエクスペリエンスマネージャー", "客户体验经理"), BizText("고객 문의 대응 및 서비스 품질 개선", "Handle customer inquiries & improve service quality", "お客様対応及びサービス品質改善", "客户咨询处理与服务品质提升"), "full", "seoul")]),
    ]
    static let benefitsTitle = BizText("함께하면 누리는 것들", "Benefits of joining us", "一緒に働くと得られるもの", "加入我们的福利")
    static let benefits: [(title: BizText, desc: BizText, icon: String, color: [Int])] = [
        (BizText("유연근무제", "Flexible Work", "フレックス勤務", "弹性工作"), BizText("자율 출퇴근, 리모트 워크 가능", "Self-directed hours, remote-friendly", "自由出退勤、リモートワーク可能", "自主上下班,可远程工作"), "lu-Clock", [15726335, 3900150]),
        (BizText("건강 지원", "Health Support", "健康支援", "健康支持"), BizText("종합건강검진, 심리상담 지원", "Annual checkups, counseling support", "総合健康診断、心理カウンセリング支援", "综合体检、心理咨询支持"), "lu-Heart", [16773618, 16007006]),
        (BizText("성장 지원", "Learning Support", "成長支援", "成长支持"), BizText("도서비, 컨퍼런스, 교육비 전액 지원", "Books, conferences, and training fully covered", "書籍費、カンファレンス、教育費全額支援", "图书、会议、培训费全额支持"), "lu-Star", [16776171, 16096779]),
        (BizText("최신 장비", "Top-Tier Gear", "最新機器", "顶级设备"), BizText("맥북 프로, 모니터 등 원하는 장비 지급", "MacBook Pro, monitors, any gear you need", "MacBook Pro、モニターなど希望機器支給", "提供 MacBook Pro、显示器等所需设备"), "lu-Zap", [16118783, 9133302]),
        (BizText("팀 문화", "Team Culture", "チーム文化", "团队文化"), BizText("수평적 소통, 분기별 팀 워크샵", "Flat communication, quarterly team workshops", "フラットなコミュニケーション、四半期チームワークショップ", "扁平化沟通、季度团队工坊"), "lu-Users", [15531509, 1096065]),
        (BizText("보상 체계", "Rewards", "報酬制度", "奖励体系"), BizText("성과 기반 인센티브, 스톡옵션 제도", "Performance-based incentives, stock options", "成果ベースのインセンティブ、ストックオプション制度", "基于绩效的激励、股票期权制度"), "lu-Briefcase", [15531775, 440020]),
    ]
    static let applyLead = BizText("프리티풀과 함께 성장할 인재를 기다립니다", "Waiting for talents who will grow with Freetiful", "Freetiful と共に成長する人材を待っています", "期待与 Freetiful 共同成长的人才")
    static let name = BizText("이름 *", "Name *", "氏名 *", "姓名 *")
    static let phone = BizText("연락처", "Phone", "連絡先", "联系电话")
    static let email = BizText("이메일 *", "Email *", "メール *", "邮箱 *")
    static let pick = BizText("지원 포지션 선택", "Select position", "応募ポジションを選択", "选择申请职位")
    static let other = BizText("기타 / 열린 지원", "Other / Open Application", "その他 / オープン応募", "其他 / 开放申请")
    static let message = BizText("자기소개 및 지원동기 *", "Introduction and motivation *", "自己紹介と志望動機 *", "自我介绍及申请动机 *")
    static let submit = BizText("지원서 제출", "Submit Application", "応募書提出", "提交申请")
    static let sending = BizText("전송 중...", "Sending...", "送信中...", "发送中...")
    static let after = BizText("지원서 검토 후 영업일 기준 3~5일 내 연락드립니다", "We will contact you within 3-5 business days after review", "応募書類審査後、営業日 3~5 日以内にご連絡いたします", "审核申请后,我们将在 3-5 个工作日内联系您")
    static let missing = BizText("필수 항목을 입력해주세요", "Please fill in the required fields", "必須項目を入力してください", "请填写必填项")
    static let done = BizText("지원서가 접수되었습니다. 검토 후 연락드리겠습니다.", "Application received. We will review and get back to you.", "応募を受け付けました。審査後にご連絡いたします。", "已收到您的申请。我们将审核后与您联系。")
    static let company = BizText("프리티풀", "Freetiful", "Freetiful", "Freetiful")
    static let address = BizText("서울시 중구 퇴계로36길 2, 충무로관 본관 130호", "Room 130, Chungmuro-gwan Main Building, 2 Toegye-ro 36-gil, Jung-gu, Seoul", "ソウル特別市中区退渓路36ギル2, 忠武路館本館130号", "首尔市中区退溪路36街2号 忠武路馆本馆130号")
}
