// 웹에서 뽑은 글 — 손으로 고치지 말 것(tools/ios/gen-biz.cjs text 가 만든다)

/// 비즈 홈 장면 글(웹 components/biz/toss/content.ts) — 네 언어
enum BizCopy {
    static let dock: [(id: String, label: BizText)] = [
        ("dock-intro", BizText("프리티풀", "Freetiful", "Freetiful", "Freetiful")),
        ("dock-chat", BizText("일정", "Schedule", "日程", "日程")),
        ("dock-hosts", BizText("진행자", "Hosts", "司会者", "主持人")),
        ("dock-match", BizText("매칭", "Matching", "マッチング", "匹配")),
        ("dock-career", BizText("경력", "Career", "経歴", "经历")),
        ("dock-door", BizText("웨딩홀", "Halls", "式場", "婚礼堂")),
        ("dock-book", BizText("예약", "Reserve", "予約", "预订")),
        ("dock-events", BizText("행사", "Events", "イベント", "活动")),
        ("dock-scale", BizText("규모", "Network", "規模", "规模")),
        ("dock-clients", BizText("고객사", "Clients", "取引先", "客户")),
        ("dock-stage", BizText("무대", "Stage", "ステージ", "舞台")),
        ("dock-moments", BizText("순간", "Moments", "瞬間", "瞬间")),
    ]
    enum Intro {
        static let heroWords: [BizText] = [BizText("기업행사부터", "From corporate events", "企業イベントから", "从企业活动"), BizText("웨딩홀 전속까지", "to resident wedding MCs,", "式場専属司会まで", "到婚礼堂专属主持"), BizText("프리티풀 비즈", "Freetiful Biz", "Freetiful Biz", "Freetiful Biz")]
        static let chatTitle: [BizText] = [BizText("예식 타임표도 행사 순서도", "Timetables, programs,", "挙式の時間表も進行表も", "婚礼时间表、活动流程"), BizText("채팅 한 번으로", "shared in one chat", "チャットひとつで", "一次聊天就够了")]
        static let chatDesc: [BizText] = [BizText("일정을 보내 주시면", "Send us your schedule,", "スケジュールを送るだけで、", "把日程发给我们，"), BizText("프리티풀이 사회자 배정까지 맞춰 드려요.", "and Freetiful assigns the MCs.", "Freetifulが司会者を配置します。", "Freetiful 就为您安排主持人。")]
        static let chatPartnerName = BizText("프리티풀 비즈", "Freetiful Biz", "Freetiful Biz", "Freetiful Biz")
        static let chatHostName = BizText("프리티풀 사회자", "Freetiful Host", "Freetiful 司会者", "Freetiful 主持人")
        static let chatMessages: [(me: Bool, text: BizText)] = [
            (true, BizText("안녕하세요! 11월 14일 토요일 예식 타임표 보내드려요.", "Hi! Here’s our wedding timetable for Saturday, Nov 14.", "こんにちは！11月14日（土）の挙式タイムテーブルをお送りします。", "您好！发给您11月14日（周六）的婚礼时间表。")),
            (false, BizText("받았어요! 타임마다 전속 사회자를 배정해서 일정표로 보내드릴게요 😊", "Got it! We’ll assign a resident MC to each slot and send you the schedule 😊", "受け取りました！各回に専属司会者を配置して、スケジュール表でお送りしますね 😊", "收到！我们会为每个时段安排专属主持人，再把日程表发给您 😊")),
            (true, BizText("확인했어요. 12월 18일 저희 홀 기업 송년회 순서도 보내드려요.", "Perfect. Here’s the program for a corporate year-end party in our hall on Dec 18.", "確認しました。12月18日に当館で行う企業忘年会の進行表もお送りします。", "确认了。12月18日在我们会馆举办的企业年会流程也发给您。")),
            (false, BizText("네! 송년회 사회자도 배정하고, 리허설은 17시로 잡아 둘게요.", "Sure! We’ll assign an MC for the party and set the rehearsal for 5 PM.", "かしこまりました！忘年会の司会者も配置して、リハーサルは17時に入れておきますね。", "好的！年会主持人也会安排好，彩排就定在17点。")),
        ]
        enum ChatTimetable {
            static let title = BizText("11/14(토) 예식 타임표", "Nov 14 (Sat) ceremonies", "11/14（土）挙式タイムテーブル", "11/14（周六）婚礼时间表")
            static let sub = BizText("11:00 · 13:00 · 15:00 · 17:00")
        }
        enum ChatScheduleCard {
            static let title = BizText("일정표가 도착했어요", "Your schedule is here", "スケジュール表が届きました", "日程表已送达")
            static let sub = BizText("11월 14일 토요일 · 예식 4타임", "Sat, Nov 14 · 4 ceremonies", "11月14日（土）・挙式4回", "11月14日 周六 · 4场仪式")
            static let slots: [String] = ["11:00", "13:00", "15:00", "17:00"]
            static let hosts: [String] = ["A", "B", "A", "B"]
            static let host = BizText("전속 사회자", "Resident MC", "専属司会者", "专属主持")
            static let done = BizText("전속 사회자 2명 배정 완료", "2 resident MCs assigned", "専属司会者2名の配置完了", "已安排 2 位专属主持")
        }
        enum ChatProgram {
            static let title = BizText("12/18(금) 송년회 순서", "Dec 18 (Fri) year-end program", "12/18（金）忘年会の進行表", "12/18（周五）年会流程")
            static let sub = BizText("18:00 개회 · 18:30 시상식 · 19:20 레크리에이션", "18:00 Opening · 18:30 Awards · 19:20 Recreation", "18:00 開会・18:30 授賞式・19:20 レクリエーション", "18:00 开幕 · 18:30 颁奖 · 19:20 团建游戏")
        }
        enum ChatQuoteCard {
            static let title = BizText("견적서가 도착했어요", "Your quote has arrived", "見積書が届きました", "报价单已送达")
            static let sub = BizText("송년회 진행 · 1부 시상식 · 2부 레크리에이션", "Year-end party · Awards · Recreation", "忘年会進行・授賞式・レクリエーション", "年会主持 · 颁奖 · 团建游戏")
        }
        static let chatInputPlaceholder = BizText("메시지 보내기", "Send a message", "メッセージを送る", "发送消息")
        static let listTitle: [BizText] = [BizText("진행자를 고르는 일도", "Choosing a host,", "司会者選びも", "挑选主持人"), BizText("이제는 간단하게", "now made simple", "もっとシンプルに", "也变得简单")]
        static let listItems: [(key: String, screen: String?, title: BizText, desc: BizText, cta: BizText, href: String, piece: String?)] = [
            ("pros", "biz-screen-pros-tall", BizText("오직 검증된 진행자만", "Only verified hosts", "検証済みの司会者だけ", "只有经过认证的主持人"), BizText("방송사 출신이거나 실제 진행 경력이 확인된 진행자만 프로필을 열 수 있어요.", "Only hosts with a broadcasting background or confirmed event experience can open a profile.", "放送局出身、または実際の司会経歴が確認された司会者だけがプロフィールを公開できます。", "只有广播电视台出身或经核实拥有实际主持经验的主持人才能开设资料。"), BizText("진행자 보기", "See hosts", "司会者を見る", "查看主持人"), "/pros", nil),
            ("profile", "biz-screen-profile-tall", BizText("프로필로 꼼꼼하게 비교", "Compare profiles in detail", "プロフィールでじっくり比較", "通过资料仔细比较"), BizText("진행 영상과 사진, 경력과 진행 분야를 한 화면에서 보고 골라요.", "See hosting videos, photos, career and specialties on a single screen.", "司会動画や写真、経歴や得意分野をひとつの画面で確認して選べます。", "在一个页面查看主持视频、照片、经历和擅长领域后再选择。"), BizText("프로필 보기", "View profiles", "プロフィールを見る", "查看资料"), "/pros", nil),
            ("reviews", "biz-screen-ai-review-tall", BizText("AI가 정리한 실제 후기", "Real reviews, summed up by AI", "AIがまとめたリアルな口コミ", "AI 整理的真实评价"), BizText("행사를 마친 고객의 후기를 모아 AI가 진행자 스타일을 한눈에 정리해요.", "AI gathers reviews from clients after their events and sums up each host’s style at a glance.", "イベントを終えたお客様の口コミを集め、AIが司会者のスタイルをひと目でわかるようにまとめます。", "AI 汇总活动结束后客户的评价，让主持人的风格一目了然。"), BizText("후기 보기", "Read reviews", "口コミを見る", "查看评价"), "/pros", "biz-screen-ai-review"),
            ("enterprise", nil, BizText("프리티풀 엔터프라이즈 전담 솔루션", "Freetiful Enterprise, fully managed", "Freetiful Enterprise 専任ソリューション", "Freetiful 企业专属解决方案"), BizText("웨딩홀 · 기업 담당자는 일정만 보내 주세요. 프리티풀 전담팀이 사회자 섭외부터 스케줄 배정 · 변경 대응까지 맡아요.", "Wedding halls and corporate planners just send the schedule. Our dedicated team handles everything from booking MCs to assigning slots and handling changes.", "式場・企業のご担当者様は日程を送るだけ。Freetifulの専任チームが司会者の手配からスケジュールの配置・変更対応まで担当します。", "婚礼堂和企业负责人只需发送日程，Freetiful 专属团队负责从邀约主持人到排期安排、变更应对的全部工作。"), BizText("비즈문의", "Biz inquiry", "ビズお問合せ", "企业咨询"), "/biz/inquiry", nil),
        ]
        enum EnterpriseBoard {
            static let title = BizText("사회자 배정 현황", "MC assignments", "司会者の配置状況", "主持人安排")
            static let month = BizText("2026년 11월", "November 2026", "2026年11月", "2026年11月")
            static let weekdays = BizText("일 월 화 수 목 금 토", "S M T W T F S", "日 月 火 水 木 金 土", "日 一 二 三 四 五 六")
            static let week: [Double] = [8, 9, 10, 11, 12, 13, 14]
            static let pick: Double = 14
            static let filters: [BizText] = [BizText("전체", "All", "すべて", "全部"), BizText("웨딩홀 예식", "Wedding halls", "式場の挙式", "婚礼堂"), BizText("기업행사", "Corporate", "企業イベント", "企业活动")]
            static let team = BizText("프리티풀 전담팀이 맡고 있어요", "Managed by the Freetiful team", "Freetiful専任チームが担当中", "Freetiful 专属团队负责安排")
            static let teamSub = BizText("다가오는 배정 일정", "Upcoming assignments", "今後の配置予定", "即将进行的安排")
            static let rows: [(m: BizText, d: String, title: BizText, sub: BizText, changed: Bool)] = [
                (BizText("11월", "Nov", "11月", "11月"), "14", BizText("웨딩홀 예식 4타임", "4 weddings", "式場の挙式 4回", "婚礼仪式 4 场"), BizText("전속 사회자 A · B", "Resident MCs A · B", "専属司会者 A・B", "专属主持 A · B"), false),
                (BizText("11월", "Nov", "11月", "11月"), "21", BizText("웨딩홀 예식 3타임", "3 weddings", "式場の挙式 3回", "婚礼仪式 3 场"), BizText("전속 사회자 A · B", "Resident MCs A · B", "専属司会者 A・B", "专属主持 A · B"), false),
                (BizText("11월", "Nov", "11月", "11月"), "28", BizText("웨딩홀 예식 2타임", "2 weddings", "式場の挙式 2回", "婚礼仪式 2 场"), BizText("사회자 B → C 변경", "MC changed B → C", "司会者 B → C に変更", "主持人 B → C 已变更"), true),
                (BizText("12월", "Dec", "12月", "12月"), "18", BizText("기업 송년회", "Year-end party", "企業忘年会", "企业年会"), BizText("리허설 17시", "Rehearsal at 5 PM", "リハーサル 17時", "彩排 17点"), false),
            ]
            static let assigned = BizText("배정 완료", "Assigned", "配置完了", "已安排")
            static let changed = BizText("변경 반영", "Updated", "変更反映", "已变更")
            static let note = BizText("변경 · 추가 일정도 보내 주세요", "Changes or new dates? Send them", "変更・追加の日程もお送りください", "变更或新增日程也请发给我们")
            static let noteSub = BizText("전담팀이 사회자 재배정까지 챙겨요", "Our team reassigns MCs for you", "専任チームが司会者の再配置まで対応します", "专属团队负责重新安排主持人")
            static let send = BizText("일정 보내기", "Send a schedule", "日程を送る", "发送日程")
        }
        static let chips: [BizText] = [BizText("방송사 출신", "Broadcast background", "放送局出身", "广播电视台出身"), BizText("★ 4.9 실제 후기", "★ 4.9 real reviews", "★ 4.9 リアルな口コミ", "★ 4.9 真实评价"), BizText("사회자 배정 완료", "MCs assigned", "司会者の配置完了", "主持人已安排")]
    }
    enum Match {
        static let title: [BizText] = [BizText("기업행사도 웨딩홀도", "Corporate events or weddings,", "企業イベントも式場も", "企业活动、婚礼堂"), BizText("딱 맞는 사회자로", "the right MC", "ぴったりの司会者を", "都有合适的主持人")]
        static let subPills: [BizText] = [BizText("기업행사", "Corporate", "企業イベント", "企业活动"), BizText("공식행사", "Ceremonies", "式典", "官方活动"), BizText("웨딩홀 예식", "Wedding halls", "式場の挙式", "婚礼堂仪式")]
        static let subPrefix = BizText("", "From", "", "")
        static let subSuffix = BizText("까지 사회자 고민은 끝", "— no more MC worries", "まで、司会者選びの悩みはおしまい", "——不再为主持人发愁")
        enum Cards {
            enum Match {
                static let key = "match"
                static let demoTitle = BizText("진행자 찾는 중...", "Finding hosts...", "司会者を検索中...", "正在寻找主持人...")
                static let demoLabel = BizText("행사 적합도", "Event fit", "イベント適合度", "活动匹配度")
                static let rows: [BizText] = [BizText("A 진행자", "Host A", "司会者A", "主持人 A"), BizText("B 진행자", "Host B", "司会者B", "主持人 B"), BizText("C 진행자", "Host C", "司会者C", "主持人 C"), BizText("D 진행자", "Host D", "司会者D", "主持人 D"), BizText("E 진행자", "Host E", "司会者E", "主持人 E")]
                static let scores: [Double] = [96, 91, 88, 84, 79]
                static let caption: [BizText] = [BizText("행사 성격에 꼭 맞는 진행자를", "We pick hosts that fit", "イベントにぴったりの司会者を", "为您挑选最适合"), BizText("골라서 보여드려요", "your event", "選んでお見せします", "活动性质的主持人")]
                static let cta = BizText("진행자 찾기", "Find hosts", "司会者を探す", "寻找主持人")
                static let href = "/pros"
            }
            enum Orb {
                static let key = "orb"
                enum Orb {
                    static let titleTop = BizText("리뷰 13건을 모아 보니,", "From 13 reviews,", "口コミ13件をまとめると、", "汇总 13 条评价，")
                    static let titleStrong = BizText("이 사회자의 이런 점", "what clients loved", "この司会者のこんな点", "客户最满意这位主持人的")
                    static let titleRest = BizText("에 만족했어요", " about this MC", "に満足しています", "这些地方")
                    static let orbLines: [BizText] = [BizText("리뷰로 본", "This MC", "口コミで見た", "评价中的"), BizText("이 사회자", "in reviews", "この司会者", "这位主持人")]
                    static let keywords: [BizText] = [BizText("분위기 리드", "Great vibe", "盛り上げ力", "带动气氛"), BizText("꼼꼼한 준비", "Prepared", "入念な準備", "准备周到"), BizText("편안함", "Relaxed", "安心感", "让人放松"), BizText("매끄러운 진행", "Seamless", "スムーズ", "主持流畅"), BizText("안정적인 목소리", "Steady voice", "落ち着いた声", "声音沉稳"), BizText("친절한 소통", "Kind replies", "親切な対応", "沟通亲切"), BizText("감동적인 순간", "Moving moments", "感動の瞬間", "感人瞬间"), BizText("하객 호응", "Guest response", "ゲストの反応", "宾客反响")]
                }
                static let caption: [BizText] = [BizText("후기에 자주 나온 말로", "The words clients use most", "口コミによく出る言葉で", "用评价里最常出现的词"), BizText("사회자 스타일을 한눈에", "show each MC’s style", "司会者のスタイルがひと目で", "一眼看懂主持人风格")]
                static let cta = BizText("프로필 보기", "View profiles", "プロフィールを見る", "查看资料")
                static let href = "/pros"
            }
            enum Report {
                static let key = "report"
                static let demoTitle = BizText("진행자 리포트", "Host report", "司会者レポート", "主持人报告")
                static let analyzing = BizText("후기 분석 중...", "Analyzing reviews...", "口コミを分析中...", "正在分析评价...")
                static let rows: [BizText] = [BizText("경력", "Career", "経歴", "经历"), BizText("만족도", "Overall", "満足度", "满意度"), BizText("구성력", "Structure", "構成力", "组织力"), BizText("위트", "Wit", "ウィット", "幽默感"), BizText("발성", "Voice", "発声", "发声")]
                static let scores: [Double] = [4.9, 5, 4.8, 4.8, 5]
                static let best = BizText("최고", "Top", "最高", "最高")
                static let caption: [BizText] = [BizText("행사를 마친 고객의 후기로", "Reports built from reviews", "イベントを終えたお客様の口コミで", "用活动结束后客户的评价"), BizText("진행자 리포트를 만들어요", "by clients after their events", "司会者レポートを作ります", "生成主持人报告")]
                static let cta = BizText("후기 보기", "Read reviews", "口コミを見る", "查看评价")
                static let href = "/pros"
            }
        }
    }
    enum Career {
        static let terms: [BizText] = [BizText("개회사", "Opening", "開会", "开幕致辞"), BizText("축사", "Speeches", "祝辞", "贺词"), BizText("시상식", "Awards", "授賞式", "颁奖"), BizText("레크리에이션", "Recreation", "レクリエーション", "团建游戏"), BizText("경품 추첨", "Raffle", "景品抽選", "抽奖"), BizText("큐시트", "Script", "進行表", "流程单"), BizText("리허설", "Rehearsal", "リハーサル", "彩排"), BizText("오프닝", "Intro", "オープニング", "开场"), BizText("폐회사", "Closing", "閉会", "闭幕致辞"), BizText("의전", "Protocol", "儀典", "礼宾"), BizText("건배 제의", "Toast", "乾杯", "祝酒"), BizText("팀빌딩", "Team games", "チーム作り", "团建"), BizText("퀴즈", "Quiz", "クイズ", "问答"), BizText("네트워킹", "Mixer", "交流会", "交流"), BizText("기념 촬영", "Photo time", "記念撮影", "合影"), BizText("질의응답", "Q&A", "質疑応答", "问答环节")]
        static let sub: [BizText] = [BizText("처음 맡기는 기업행사도", "Even your first event,", "初めての企業行事も", "第一次筹备企业活动"), BizText("자신 있게", "with confidence", "自信をもって", "也能信心满满")]
        enum Cards {
            enum Translate {
                static let key = "translate"
                static let source = BizText("오늘 송년회에 와 주신 여러분, 환영합니다")
                static let target = BizText("Welcome, everyone, to tonight’s year-end party")
                static let badge = BizText("영어 진행", "English MC", "英語進行", "英语主持")
                static let caption: [BizText] = [BizText("영어 진행이 필요한 행사도", "Events that need English hosting,", "英語進行が必要なイベントも", "需要英语主持的活动"), BizText("외국어 가능한 진행자와 함께", "with bilingual hosts", "外国語ができる司会者と", "交给会外语的主持人")]
            }
            enum Cuesheet {
                static let key = "cuesheet"
                static let title = BizText("오늘의 식순", "Tonight’s program", "本日の式次第", "今日流程")
                static let steps: [(time: String, label: BizText)] = [
                    ("18:00", BizText("개회", "Opening", "開会", "开幕")),
                    ("18:10", BizText("대표 인사", "CEO remarks", "代表挨拶", "代表致辞")),
                    ("18:30", BizText("시상식", "Awards", "授賞式", "颁奖")),
                    ("19:20", BizText("레크리에이션", "Recreation", "レクリエーション", "团建游戏")),
                    ("20:10", BizText("경품 추첨", "Lucky draw", "景品抽選", "抽奖")),
                    ("20:40", BizText("폐회", "Closing", "閉会", "闭幕")),
                ]
                static let now = BizText("진행 중", "Now", "進行中", "进行中")
                static let caption: [BizText] = [BizText("식순에 맞춰", "Following the program", "式次第に沿って", "按照流程"), BizText("처음부터 끝까지 진행해요", "from start to finish", "最初から最後まで進行します", "从头到尾主持")]
            }
            enum Map {
                static let key = "map"
                static let cities: [BizText] = [BizText("서울", "Seoul", "ソウル", "首尔"), BizText("인천", "Incheon", "仁川", "仁川"), BizText("대전", "Daejeon", "大田", "大田"), BizText("대구", "Daegu", "大邱", "大邱"), BizText("광주", "Gwangju", "光州", "光州"), BizText("부산", "Busan", "釜山", "釜山"), BizText("제주", "Jeju", "済州", "济州")]
                static let pill = BizText("전국 진행 가능", "Nationwide", "全国対応", "全国可约")
                static let caption: [BizText] = [BizText("서울부터 제주까지", "From Seoul to Jeju,", "ソウルから済州まで", "从首尔到济州"), BizText("전국 어디서든", "anywhere in Korea", "全国どこでも", "全国各地都可以")]
            }
        }
        static let body: [BizText] = [BizText("외국인 손님이 함께하는 행사도 걱정 없어요. 외국어 진행이 가능한 진행자가 두 언어로 매끄럽게 이어가요.", "Guests from abroad? No problem. Hosts who can run the program in another language keep it flowing in both.", "海外からの|ゲストがいる|イベントも|安心。|外国語で|進行できる|司会者が、|二つの言語で|スムーズに|つなぎます。", "有外国嘉宾的|活动|也不用担心。|会外语的|主持人|用两种语言|流畅串场。"), BizText("개회부터 시상, 레크리에이션, 경품 추첨까지. 미리 맞춘 식순대로 시간을 지키며 행사 흐름을 이끌어요.", "From the opening to awards and the lucky draw, your host keeps every part of the program on time.", "開会から|授賞、|レクリエーション、|景品抽選まで。|事前に決めた|式次第どおり、|時間を守って|進行します。", "从开幕、|颁奖、|团建游戏|到抽奖，|按照事先|确定的流程|准时推进，|把控|整场节奏。"), BizText("서울에서 부산, 제주까지. 전국 어디서 열리는 행사든 맞는 진행자를 찾아 연결해 드려요.", "From Seoul to Busan and Jeju, wherever your event takes place, we find and connect you with the right host.", "ソウルから|釜山、|済州まで。|全国どこで|開かれる|イベントでも、|ぴったりの|司会者を|おつなぎします。", "从首尔|到釜山、|济州，|无论活动|在全国|哪里举办，|我们都为您|找到|合适的|主持人。")]
    }
    enum Door {
        static let line1 = BizText("웨딩홀의 모든 예식을", "Every ceremony in your hall,", "式場のすべての挙式を", "婚礼堂的每一场仪式")
        static let line2 = BizText("전속 사회자가 열어요", "opened by a resident MC", "専属司会者が開きます", "由专属主持人开启")
    }
    enum Book {
        enum Screens {
            static let profile = "biz-screen-profile"
            static let checkout = "biz-screen-checkout"
            static let paid = "biz-screen-paid"
        }
        static let steps: [(title: [BizText], desc: BizText)] = [
            ([BizText("마음에 드는 진행자에게", "Message the host", "気に入った司会者に", "向心仪的主持人"), BizText("바로 문의하고", "you like", "すぐに問い合わせて", "直接咨询")], BizText("프로필을 보고 바로 문의하면 진행자가 일정과 견적을 알려드려요.", "Ask right from the profile and the host replies with availability and a quote.", "プロフィールからすぐに問い合わせると、司会者が日程と見積もりをお知らせします。", "看完资料直接咨询，主持人会告诉您档期和报价。")),
            ([BizText("안전결제로", "Book safely", "安全決済で", "用安全支付"), BizText("예약까지 한 번에", "in one go", "予約まで一度に", "一次完成预订")], BizText("행사가 끝난 뒤 대금이 진행자에게 전달되는 프리티풀 안전결제로 예약하세요.", "With Freetiful Safe Pay, payment reaches the host only after your event.", "イベント終了後に代金が司会者へ渡るFreetiful安全決済で予約できます。", "使用 Freetiful 安全支付，活动结束后款项才会转给主持人。")),
        ]
        static let slideLabel = BizText("밀어서 결제하기", "Slide to pay", "スライドして決済", "滑动支付")
        static let done = BizText("예약이 완료됐어요", "Your booking is confirmed", "予約が完了しました", "预订已完成")
    }
    enum Events {
        static let typing: [BizText] = [BizText("행사 성격에 따라", "Every event is different,", "イベントに合わせて", "活动性质不同"), BizText("진행 스타일도 다르게", "and so is the hosting", "進行も変わります", "主持风格也随之不同")]
        static let cards: [(photo: String, title: BizText, desc: BizText)] = [
            ("biz-event-03", BizText("공식행사 · 기업행사", "Official & corporate", "式典・企業イベント", "官方 · 企业活动"), BizText("격에 맞는 진행으로 품격을 더해요", "Dignified, formal hosting", "格式に合う品格ある進行", "得体的主持提升活动格调")),
            ("biz-event-05", BizText("송년회 · 레크리에이션", "Parties & games", "忘年会・レク", "年会 · 团建游戏"), BizText("모두가 함께 즐기는 시간을 만들어요", "Fun for everyone, together", "みんなで楽しむ時間に", "打造大家一起享受的时光")),
            ("biz-event-10", BizText("체육대회", "Sports days", "運動会", "运动会"), BizText("함께 뛰고 응원하는 역동적인 진행", "Energetic hosting for all", "一緒に盛り上がる熱い進行", "一起奔跑加油的活力主持")),
            ("biz-event-13", BizText("대학 · 지역 축제", "Festivals", "大学・地域フェス", "校园 · 地区庆典"), BizText("대규모 무대도 자신 있게", "At home on big stages", "大舞台も自信をもって", "大型舞台也从容应对")),
            ("biz-event-11", BizText("컨퍼런스 · 기업 PT", "Conferences & PT", "カンファレンス・企業PT", "会议 · 企业演示"), BizText("비전을 전하는 정확한 진행", "Clear hosting for your vision", "ビジョンを伝える正確な進行", "准确传达愿景的主持")),
            ("biz-event-09", BizText("웨딩홀 · 결혼식", "Wedding halls", "式場・結婚式", "婚礼堂 · 婚礼"), BizText("결혼식 사회 13,000회 이상의 경력", "13,000+ weddings hosted", "結婚式司会13,000回以上の実績", "超过 13,000 场婚礼主持经验")),
        ]
        static let tag = BizText("행사 성격", "Event type", "イベントの種類", "活动类型")
        static let secondTitle: [BizText] = [BizText("행사마다 다른 분위기,", "Every room has its mood,", "行事ごとに違う空気、", "每场活动氛围不同，"), BizText("진행도 맞춤으로", "and hosting to match", "進行もオーダーメイド", "主持也量身定制")]
        static let eyebrows: [BizText] = [BizText("격식 있는 자리라면", "For formal occasions", "格式ある場なら", "正式场合"), BizText("다 함께 즐기려면", "For fun together", "みんなで楽しむなら", "一起欢乐"), BizText("뛰고 응원하려면", "For active days", "体を動かすなら", "运动日"), BizText("큰 무대라면", "For big stages", "大舞台なら", "大型舞台"), BizText("비전을 전하려면", "For your message", "ビジョンを伝えるなら", "传达愿景"), BizText("웨딩홀이라면", "For wedding halls", "式場なら", "婚礼堂")]
        static let sub = BizText("공식행사부터 축제까지, 행사에 꼭 맞는 진행자를 찾아보세요.", "From ceremonies to festivals, find the host that fits your event.", "式典からフェスまで、イベントにぴったりの司会者を。", "从典礼到庆典，找到最适合活动的主持人。")
        static let metaHost = BizText("진행자", "Host", "司会者", "主持人")
        static let metaVerified = BizText("검증 완료", "Verified", "検証済み", "已认证")
        static let metaPay = BizText("결제", "Payment", "決済", "支付")
        static let metaSafe = BizText("안전결제", "Safe Pay", "安全決済", "安全支付")
        static let status = BizText("섭외 상태", "Status", "依頼状況", "预约状态")
        static let statuses: [BizText] = [BizText("섭외 가능", "Available", "依頼可能", "可预约"), BizText("일정 조율", "Scheduling", "日程調整", "协调中"), BizText("섭외 마감", "Booked", "受付終了", "已约满")]
    }
    enum Scale {
        static let title: [BizText] = [BizText("전국 1,000여\u{A0}명의 진행자가", "1,000+ hosts nationwide", "全国1,000名以上の司会者が", "全国 1,000 余名主持人"), BizText("행사를 기다리고 있어요", "are ready for your event", "イベントをお待ちしています", "正在等待您的活动")]
        static let leadTitle = BizText("방송사 출신부터 행사 전문 MC까지", "From broadcasters to event specialists", "放送局出身からイベント専門MCまで", "从广播电视台出身到活动专业主持")
        static let leadDesc = BizText("KBS · SBS · MBC 출신 아나운서부터 웨딩 · 레크리에이션 전문 MC까지, 검증을 마친 진행자만 웨딩홀과 기업행사에 연결해요.", "From KBS · SBS · MBC announcers to wedding and recreation specialists — we only connect verified hosts to wedding halls and corporate events.", "KBS・SBS・MBC出身のアナウンサーからウェディング・レクリエーション専門MCまで、検証済みの司会者だけを式場と企業イベントにおつなぎします。", "从 KBS · SBS · MBC 出身的主播到婚礼、团建专业主持，只为婚礼堂和企业活动对接通过认证的主持人。")
        static let stats: [(value: Double, suffix: BizText, label: BizText)] = [
            (1000, BizText("+"), BizText("검증된 진행자", "Verified hosts", "認証済み司会者", "认证主持人")),
            (13000, BizText("+"), BizText("결혼식 사회 경력", "Weddings hosted", "結婚式司会実績", "婚礼主持经验")),
            (3, BizText("사", "", "局", "家"), BizText("지상파 방송사 출신", "Major broadcasters", "地上波放送局出身", "主流电视台出身")),
        ]
    }
    enum Clients {
        static let title: [BizText] = [BizText("프리티풀 진행자와", "Companies that worked", "Freetifulの司会者と", "与 Freetiful 主持人"), BizText("함께한 기업", "with our hosts", "共にした企業", "合作过的企业")]
        static let desc = BizText("방송사와 기업, 공공기관부터 웨딩홀까지 프리티풀 사회자가 함께했어요.", "From broadcasters, companies and public institutions to wedding halls, Freetiful MCs have been there.", "放送局や企業、公共機関から式場まで、Freetifulの司会者が立ってきました。", "从电视台、企业、公共机构到婚礼堂，都有 Freetiful 主持人的身影。")
        static let video = "/images/KakaoTalk_Video_2026-04-08-23-05-28.mp4"
        static let video2 = "/images/KakaoTalk_Video_2026-04-13-10-12-55.mp4"
        static let blocks: [(title: BizText, desc: BizText)] = [
            (BizText("프리티풀 플랫폼 소개", "Platform overview", "プラットフォーム紹介", "平台简介"), BizText("웨딩홀 · 기업행사와 검증된 진행자 1,000여 명을 잇는 플랫폼", "Connecting wedding halls and corporate events with 1,000+ verified hosts", "式場・企業イベントと認証済み司会者1,000名以上をつなぐプラットフォーム", "连接婚礼堂、企业活动与 1,000 余名认证主持人的平台")),
            (BizText("프리티풀 앱 소개", "App overview", "アプリ紹介", "应用简介"), BizText("진행자를 직관적으로 비교하고 채팅으로 바로 섭외해요", "Compare hosts intuitively and book them in chat", "司会者を直感的に比較し、チャットですぐに依頼", "直观比较主持人，通过聊天即刻预约")),
        ]
        static let more = BizText("자세히 보기", "Learn more", "詳しく見る", "了解更多")
    }
    enum Stage {
        static let wordLeft = BizText("웨딩홀 예식", "Wedding halls", "式場の挙式", "婚礼堂仪式")
        static let wordRight = BizText("기업 행사", "Corporate events", "企業イベント", "企业活动")
        static let overlay: [BizText] = [BizText("모든 무대의 진행을", "Every stage,", "すべてのステージの進行を", "每一个舞台"), BizText("프리티풀 진행자에게", "hosted by Freetiful", "Freetifulの司会者に", "交给 Freetiful 主持人")]
        static let blocks: [(label: String, title: BizText, desc: BizText, cta: BizText)] = [
            ("RECEPTION", BizText("2025 송년회", "2025 Year-End Reception", "2025 忘年会", "2025 年会"), BizText("한국여성사회자협회와 프리티풀이 함께한 2025 송년회", "The 2025 year-end reception by the Woman MC Association Korea and Freetiful", "韓国女性司会者協会とFreetifulによる2025年の忘年会", "韩国女性主持人协会与 Freetiful 共同举办的 2025 年会"), BizText("영상 보기", "Watch video", "動画を見る", "观看视频")),
            ("CEREMONY", BizText("시상식과 협약식", "Awards & signing", "授賞式と協約式", "颁奖与签约"), BizText("시상과 협약, 공식 순서도 격에 맞게 진행해요.", "Awards, signings and formal moments, hosted with dignity.", "授賞や協約など、公式な進行も格式に合わせて。", "颁奖、签约等正式环节也得体主持。"), BizText("문의하기", "Contact us", "お問合せ", "联系我们")),
            ("RECREATION", BizText("모두가 함께하는 무대", "A stage for everyone", "みんなで楽しむステージ", "大家一起的舞台"), BizText("레크리에이션과 공연으로 행사장의 분위기를 이끌어요.", "Recreation and performances that lift the whole room.", "レクリエーションと公演で会場の雰囲気を盛り上げます。", "用团建游戏和表演带动全场气氛。"), BizText("문의하기", "Contact us", "お問合せ", "联系我们")),
        ]
        static let fullVideo = "/images/KakaoTalk_Video_2026-04-08-21-53-11-1.mp4"
        static let close = BizText("닫기", "Close", "閉じる", "关闭")
    }
    enum Moments {
        static let heading1 = BizText("프리티풀이 함께한 순간", "Moments with Freetiful", "Freetifulと共にした瞬間", "Freetiful 陪伴的瞬间")
        static let heading2 = BizText("프리티풀이 함께할 순간", "Moments to come", "Freetifulと共にする瞬間", "Freetiful 将陪伴的瞬间")
        static let desc = BizText("기업 컨퍼런스부터 웨딩홀까지, 프리티풀 진행자가 함께한 현장이에요.", "From corporate conferences to wedding halls — scenes our hosts were part of.", "企業カンファレンスから式場まで、Freetifulの司会者が立った現場です。", "从企业会议到婚礼堂，都有 Freetiful 主持人的身影。")
        static let photos: [String] = ["biz-event-01", "biz-event-07", "biz-event-02", "biz-event-12"]
        static let hero = "biz-event-02"
        static let tiles: [BizText] = [BizText("검증 완료", "Verified", "検証済み", "已认证"), BizText("웨딩홀 전속", "Resident MC", "式場専属", "婚礼堂专属"), BizText("견적서 도착", "Quote arrived", "見積書到着", "报价已送达"), BizText("안전결제", "Safe Pay", "安全決済", "安全支付"), BizText("전국 진행", "Anywhere", "全国対応", "全国可约"), BizText("영어 진행", "English MC", "英語進行", "英语主持")]
        static let closing: [BizText] = [BizText("기업행사도, 웨딩홀 예식도", "Corporate events and weddings,", "企業イベントも、式場の挙式も", "企业活动、婚礼堂仪式，"), BizText("프리티풀 사회자에게 맡기세요", "leave them to Freetiful MCs", "Freetifulの司会者にお任せください", "都交给 Freetiful 主持人")]
        static let closingCta = BizText("기업 · 웨딩홀 문의", "Event & hall inquiry", "企業・式場お問合せ", "企业 · 婚礼堂咨询")
        static let desc2 = BizText("행사 기획부터 섭외, 진행, 정산까지\n이제 프리티풀 하나로 가볍게 준비하세요.", "From planning and booking to hosting and settlement,\nget every event ready with Freetiful alone.", "企画から手配、進行、精算まで、\nこれからはFreetifulひとつで気軽に準備できます。", "从活动策划、预约到主持与结算，\n今后只用 Freetiful 就能轻松准备。")
    }
    enum History {
        static let eyebrow = BizText("연혁", "Milestones", "沿革", "发展历程")
        static let title: [BizText] = [BizText("웨딩홀 · 기업행사와", "Our path with", "式場・企業イベントと", "与婚礼堂 · 企业活动"), BizText("함께 걸어온 길", "halls and events", "歩んできた道", "同行的足迹")]
        static let lead = BizText("주식회사 커넥트풀 설립부터 웨딩홀 제휴까지, 프리티풀의 기록이에요.", "From founding Connectful Inc. to our wedding hall partnership — the Freetiful record.", "株式会社 Connectful の設立から式場との提携まで、Freetifulの記録です。", "从 Connectful 株式会社成立到婚礼堂合作，这是 Freetiful 的足迹。")
    }
    static let years: [(year: String, events: [BizText])] = [
        ("2025", [
            BizText("12월 주식회사 커넥트풀 설립", "Dec · Connectful Inc. founded", "12月 株式会社 Connectful 設立", "12月 Connectful 株式会社成立"),
        ]),
        ("2026", [
            BizText("01월 프리티풀 브랜드 공식 론칭", "Jan · Official brand launch", "1月 Freetiful ブランド公式ローンチ", "1月 Freetiful 品牌正式发布"),
            BizText("01월 전문 행사인력 매칭 플랫폼 출시", "Jan · Event talent matching platform launched", "1月 プロイベント人材マッチングプラットフォーム開始", "1月 专业活动人才匹配平台上线"),
            BizText("02월 전문투자기관으로부터 Seed 투자 유치", "Feb · Secured Seed investment from VC", "2月 専門投資機関よりシード投資調達", "2月 从专业投资机构获得种子轮投资"),
            BizText("02월 제휴업체 300여 곳과 전략적 파트너십 체결", "Feb · Strategic partnerships with 300+ affiliates", "2月 提携先 300 社と戦略的パートナーシップ締結", "2月 与 300 余家合作伙伴建立战略合作"),
            BizText("03월 벤처기업 인증 획득", "Mar · Certified as Venture Company", "3月 ベンチャー企業認証取得", "3月 获得风险企业认证"),
            BizText("03월 프리티풀 정식 서비스 운영 개시", "Mar · Official service operation begins", "3月 Freetiful 正式サービス運営開始", "3月 Freetiful 正式运营"),
            BizText("05월 신용보증기금 성장지원 기업 선정", "May · Selected for KODIT growth support program", "5月 信用保証基金の成長支援企業に選定", "5月 入选信用保证基金成长支持企业"),
            BizText("06월 빌라드지디 웨딩홀 & 한국웨딩협회 제휴 체결", "Jun · Partnership with Villa de GD Wedding Hall & Korea Wedding Association", "6月 ヴィラ・ド・ジディ ウェディングホール&韓国ウェディング協会と提携", "6月 与Villa de GD婚礼会馆和韩国婚礼协会签署合作"),
        ]),
    ]
    enum Roadmap {
        static let eyebrow = BizText("로드맵", "Roadmap", "ロードマップ", "发展蓝图")
        static let title = BizText("앞으로의 프리티풀", "What's next for Freetiful", "これからのFreetiful", "Freetiful 的下一步")
        static let steps: [(title: BizText, desc: BizText)] = [
            (BizText("웨딩홀 · 기업행사 매칭 고도화", "Smarter matching for halls & events", "式場・企業イベントのマッチング高度化", "婚礼堂 · 企业活动匹配升级"), BizText("AI 매칭 정확도를 높이고, 행사마다 맞는 사회자 분야를 넓혀요.", "Improve AI matching accuracy and expand MC specialties for every kind of event.", "AIマッチングの精度を高め、イベントごとに合う司会者の分野を広げます。", "提高AI匹配准确度，扩展适合各类活动的主持领域。")),
            (BizText("전국 웨딩홀 · 행사장으로", "Halls and venues nationwide", "全国の式場・会場へ", "覆盖全国婚礼堂与活动场地"), BizText("수도권 중심에서 전국 서비스 커버리지로 넓혀요.", "Expand coverage from the capital region to nationwide.", "首都圏中心から全国サービスへ広げます。", "从首都圈扩展至全国服务覆盖。")),
            (BizText("종합 행사 솔루션", "Total event solution", "総合イベントソリューション", "综合活动解决方案"), BizText("기획 · 공간 · 사회자 · 장비까지 한 번에 준비하는 행사 플랫폼으로.", "A one-stop event platform covering planning, venues, MCs and equipment.", "企画・会場・司会者・機材まで、ワンストップで準備できるイベントプラットフォームへ。", "发展为涵盖策划、场地、主持人、设备的一站式活动平台。")),
        ]
    }
    enum Resources {
        static let eyebrow = BizText("자료실", "Resources", "資料室", "资料库")
        static let title: [BizText] = [BizText("제휴에 필요한 자료를", "Everything you need", "提携に必要な資料を", "合作所需资料"), BizText("한곳에 모았어요", "in one place", "一か所にまとめました", "尽在此处")]
        static let lead = BizText("웨딩홀 · 기업행사 담당자를 위한 프리티풀 CI · BI 가이드와 서비스 안내예요.", "Freetiful CI · BI guidelines and service guide for wedding hall and corporate event teams.", "式場・企業イベントのご担当者向けの Freetiful CI・BI ガイドとサービス案内です。", "为婚礼堂 · 企业活动负责人准备的 Freetiful CI · BI 指南与服务介绍。")
        static let bi = BizText("BI 가이드라인", "BI Guideline", "BI ガイドライン", "BI 指南")
        static let guide = BizText("서비스 이용가이드", "Service Guide", "サービス利用ガイド", "服务使用指南")
        static let guideDesc = BizText("웹 가이드", "Web Guide", "Webガイド", "网页指南")
        static let proposal = BizText("파트너 제안서", "Partner Proposal", "パートナー提案書", "合作伙伴提案")
        static let proposalDesc = BizText("상담으로 요청", "Request in chat", "相談で依頼", "咨询索取")
        static let privacy = BizText("개인정보처리방침", "Privacy Policy", "プライバシーポリシー", "隐私政策")
        static let download = BizText("다운로드", "Download", "ダウンロード", "下载")
        static let close = BizText("닫기", "Close", "閉じる", "关闭")
    }
    enum Location {
        static let eyebrow = BizText("오시는길", "Location", "アクセス", "地址")
        static let title: [BizText] = [BizText("프리티풀을", "How to", "Freetifulへの", "如何"), BizText("찾아오시는 길", "find us", "アクセス", "找到我们")]
        static let name = BizText("프리티풀", "Freetiful", "Freetiful", "Freetiful")
        static let address = BizText("서울시 중구 퇴계로36길 2, 충무로관 본관 130호", "Room 130, Chungmuro-gwan Main Building, 2 Toegye-ro 36-gil, Jung-gu, Seoul", "ソウル特別市中区退渓路36ギル2, 忠武路館本館130号", "首尔市中区退溪路36街2号 忠武路馆本馆130号")
        static let openMap = BizText("지도에서 보기", "Open in map", "地図で見る", "在地图中查看")
        static let hint = BizText("눌러서 지도 움직이기", "Tap to move the map", "タップして地図を操作", "点击后可移动地图")
        static let copy = BizText("복사", "Copy", "コピー", "复制")
        static let addressLabel = BizText("주소", "Address", "住所", "地址")
        static let phoneLabel = BizText("대표전화", "Phone", "代表電話", "代表电话")
        static let emailLabel = BizText("이메일", "Email", "メール", "邮箱")
        static let hoursLabel = BizText("업무시간", "Business Hours", "営業時間", "营业时间")
        static let hours = BizText("평일 09:00 - 18:00 (주말/공휴일 휴무)", "Weekdays 09:00 - 18:00 (Closed weekends/holidays)", "平日 09:00 - 18:00（週末・祝日休み）", "工作日 09:00 - 18:00（周末及节假日休息）")
        static let transit = BizText("교통편 안내", "Getting here", "交通案内", "交通指南")
        static let subway = BizText("지하철", "Subway", "地下鉄", "地铁")
        static let subwayDesc = BizText("1호선·3호선·5호선 종로3가역 도보 5분", "5-min walk from Jongno 3-ga Station (Lines 1·3·5)", "1号線・3号線・5号線 鍾路3街駅 徒歩5分", "1号线·3号线·5号线 钟路3街站步行5分钟")
        static let bus = BizText("버스", "Bus", "バス", "公交")
        static let busDesc = BizText("종로6가 정류장 하차", "Get off at Jongno 6-ga stop", "鍾路6街バス停下車", "钟路6街站下车")
    }
    enum Footer {
        static let news = BizText("뉴스·소식", "News", "ニュース", "新闻资讯")
        static let about = BizText("기업소개", "About", "会社紹介", "公司介绍")
        static let contact = BizText("문의하기", "Contact", "お問合せ", "咨询")
        static let history = BizText("연혁", "Milestones", "沿革", "发展历程")
        static let clients = BizText("고객사", "Clients", "取引先", "客户")
        static let faq = BizText("자주묻는질문", "FAQ", "よくある質問", "常见问题")
        static let careers = BizText("인재채용", "Careers", "採用情報", "人才招聘")
        static let privacy = BizText("개인정보처리방침", "Privacy Policy", "プライバシーポリシー", "隐私政策")
        static let blog = BizText("블로그", "Blog", "ブログ", "博客")
        static let toApp = BizText("프리티풀로", "To Freetiful", "Freetifulへ", "前往 Freetiful")
        static let ceoLabel = BizText("대표", "CEO", "代表", "代表")
        static let ceo = BizText("서나웅", "Naung Seo", "徐ナウン", "徐娜雄")
    }
}
