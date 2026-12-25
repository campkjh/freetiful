// 웹에서 뽑은 글 — 손으로 고치지 말 것(tools/ios/gen-biz-pages.cjs text 가 만든다)

/// 상담 채팅(웹 BizInquiryChat) — {n} · {names} 는 앱이 채운다
enum BizAskCopy {
    static let back = BizText("뒤로", "Back", "戻る", "返回")
    static let head = BizText("비즈문의", "Biz Inquiry", "ビズお問い合わせ", "企业咨询")
    static let title = BizText("프리티풀 비즈", "Freetiful Business", "Freetiful ビジネス", "Freetiful 企业服务")
    static let introSub = BizText("웨딩홀 · 기업행사 사회자 상담", "MCs for wedding halls & corporate events", "式場・企業イベント司会者のご相談", "婚礼堂 · 企业活动主持咨询")
    static let editHint = BizText("보낸 답을 누르면 고칠 수 있어요", "Tap an answer to edit it", "送った回答をタップすると修正できます", "点击已发送的回答即可修改")
    static let editing = BizText("고치는 중", "Editing", "修正中", "修改中")
    static let cancel = BizText("취소", "Cancel", "キャンセル", "取消")
    static let editAria = BizText("눌러서 고치기", "Tap to edit", "タップして修正", "点击修改")
    static let send = BizText("보내기", "Send", "送信", "发送")
    static let attach = BizText("파일 첨부", "Attach a file", "ファイル添付", "添加附件")
    static let skipCompany = BizText("개인 문의예요", "It's a personal inquiry", "個人のお問合せです", "个人咨询")
    static let pickFile = BizText("파일 선택", "Choose a file", "ファイルを選択", "选择文件")
    static let noFile = BizText("없어요", "No file", "ありません", "没有")
    static let retry = BizText("다시 보내기", "Send again", "再送信", "重新发送")
    static let again = BizText("다시 문의하기", "New inquiry", "もう一度お問合せ", "再次咨询")
    static let typingAria = BizText("입력 중", "Typing", "入力中", "正在输入")
    static let logAria = BizText("상담 대화", "Conversation", "相談の会話", "咨询对话")
    static let typeListAria = BizText("문의유형", "Inquiry types", "お問合せの種類", "咨询类型")
    static let home = BizText("비즈 홈으로", "Business home", "ビジネスホームへ", "返回企业首页")
    static let phType = BizText("위 목록에서 골라 주세요", "Pick one from the list above", "上のリストから選んでください", "请从上方列表中选择")
    static let phTypeEdit = BizText("위에서 문의유형을 다시 골라 주세요", "Pick the inquiry type again above", "上で種類を選び直してください", "请在上方重新选择咨询类型")
    static let phCompany = BizText("회사명", "Company name", "会社名", "公司名称")
    static let phHall = BizText("웨딩홀 이름", "Wedding hall name", "式場名", "婚礼堂名称")
    static let phName = BizText("담당자명", "Contact name", "ご担当者名", "联系人姓名")
    static let phMessage = BizText("문의 내용", "Your message", "お問合せ内容", "咨询内容")
    static let phPros = BizText("위에서 사회자를 골라 주세요", "Pick MCs from the cards above", "上で司会者を選んでください", "请在上方选择主持人")
    static let phFile = BizText("파일을 고르거나 '없어요'를 눌러 주세요", "Choose a file or tap 'No file'", "ファイルを選ぶか「ありません」", "请选择文件或点击“没有”")
    static let phSending = BizText("보내는 중…", "Sending…", "送信中…", "发送中…")
    static let phFailed = BizText("'다시 보내기'를 눌러 주세요", "Tap 'Send again'", "「再送信」を押してください", "请点击“重新发送”")
    static let phWait = BizText("메시지 보내기", "Message", "メッセージ", "发送消息")
    static let errCompany = BizText("회사명을 입력해 주세요", "Please enter your company name", "会社名を入力してください", "请输入公司名称")
    static let errHall = BizText("웨딩홀 이름을 입력해 주세요", "Please enter the wedding hall name", "式場名を入力してください", "请输入婚礼堂名称")
    static let errName = BizText("담당자명을 입력해 주세요", "Please enter the contact name", "ご担当者名を入力してください", "请输入联系人姓名")
    static let errPhone = BizText("전화번호를 확인해 주세요 (예: 010-1234-5678)", "Please check the phone number (e.g. 010-1234-5678)", "電話番号をご確認ください（例：010-1234-5678）", "请确认电话号码（例：010-1234-5678）")
    static let errMessage = BizText("문의 내용을 입력해 주세요", "Please enter your message", "お問合せ内容を入力してください", "请输入咨询内容")
    static let fType = BizText("문의유형", "Inquiry type", "お問合せ種類", "咨询类型")
    static let fPros = BizText("희망 사회자", "MC picks", "希望司会者", "心仪主持")
    static let fCompany = BizText("회사명", "Company", "会社名", "公司")
    static let fHall = BizText("웨딩홀", "Wedding hall", "式場", "婚礼堂")
    static let fName = BizText("담당자", "Contact", "ご担当者", "联系人")
    static let fPhone = BizText("연락처", "Phone", "連絡先", "电话")
    static let fMessage = BizText("문의 내용", "Message", "お問合せ内容", "咨询内容")
    static let fFile = BizText("첨부", "File", "添付", "附件")
    static let personal = BizText("개인 문의", "Personal", "個人", "个人")
    static let none = BizText("없음", "None", "なし", "无")
    static let receipt = BizText("접수 완료", "Received", "受付完了", "已受理")
    static let prosUnsure = BizText("아직 모르겠어요", "Not sure yet", "まだ未定", "还没想好")
    static let reprosHead = BizText("희망 사회자 다시 고르기", "Choose your MCs again", "希望の司会者を選び直す", "重新选择心仪主持人")
    static let prosDone = BizText("선택 완료({n}명)", "Done ({n})", "決定（{n}名）", "选好了（{n}位）")
    static let prosAnswer = BizText("희망 사회자: {names}", "Preferred MCs: {names}", "希望の司会者：{names}", "心仪的主持人：{names}")
}

/// 문의유형 이름
enum BizAskKindCopy {
    static let hall = BizText("웨딩홀 전속 사회자 제휴", "Resident MC partnership for wedding halls", "式場専属司会者の提携", "婚礼堂专属主持合作")
    static let enterprise = BizText("기업행사 사회자 섭외", "MC for a corporate event", "企業イベントの司会者手配", "企业活动主持人预约")
    static let festival = BizText("축제 · 체육대회", "Festival / Sports day", "フェスティバル / 体育大会", "节庆 / 体育赛事")
    static let wedding = BizText("결혼식 사회자 섭외", "Wedding MC booking", "結婚式司会者の依頼", "婚礼主持人预约")
    static let partnership = BizText("제휴 · 파트너십", "Partnership", "提携 / パートナーシップ", "合作 / 合作伙伴")
    static let other = BizText("기타", "Other", "その他", "其他")
}

/// 상대(프리티풀 비즈) 말
enum BizAskSayCopy {
    static let greet = BizText("안녕하세요, 프리티풀 비즈예요.\n웨딩홀 전속 사회자 제휴부터 기업행사 사회자 섭외까지 편하게 물어보세요.", "Hi, this is Freetiful Business.\nFrom resident MCs for wedding halls to MCs for corporate events — feel free to ask.", "こんにちは、Freetiful ビジネスです。\n式場の専属司会者の提携から企業イベントの司会者手配まで、お気軽にご相談ください。", "您好，这里是 Freetiful 企业服务。\n从婚礼堂专属主持合作到企业活动主持人预约，欢迎随时咨询。")
    static let type = BizText("문의유형을 알려주세요", "What would you like to ask about?", "お問合せの種類を教えてください", "请告诉我们咨询类型")
    static let pros = BizText("이런 사회자들이 함께해요\n원하는 분을 골라 주세요 (여러\u{A0}명\u{A0}가능)", "Meet some of our MCs.\nPick any you like (several\u{A0}is\u{A0}fine).", "こんな\u{2060}司\u{2060}会\u{2060}者\u{2060}が在\u{2060}籍\u{2060}中\u{2060}で\u{2060}す\n好\u{2060}き\u{2060}な\u{2060}方\u{2060}を選\u{2060}ん\u{2060}で\u{2060}く\u{2060}だ\u{2060}さ\u{2060}い（\u{2060}複\u{2060}数\u{2060}選\u{2060}択\u{2060}可\u{2060}）", "这些\u{2060}主\u{2060}持\u{2060}人\u{2060}与\u{2060}我\u{2060}们\u{2060}合\u{2060}作\n请选择您喜欢的\u{2060}主\u{2060}持\u{2060}人（\u{2060}可\u{2060}多\u{2060}选\u{2060}）")
    static let companyHall = BizText("웨딩홀 이름을 알려주세요", "What is the name of your wedding hall?", "式場名を教えてください", "请告诉我们婚礼堂名称")
    static let companyMust = BizText("회사명을 알려주세요", "What is your company name?", "会社名を教えてください", "请告诉我们公司名称")
    static let company = BizText("회사명을 알려주세요\n개인 문의라면 건너뛰셔도 돼요.", "What is your company name?\nIf it's a personal inquiry, you can skip this.", "会社名を教えてください\n個人のお問合せならスキップしても大丈夫です。", "请告诉我们公司名称\n如果是个人咨询，可以跳过。")
    static let name = BizText("담당자명을 알려주세요", "What is the contact person's name?", "ご担当者名を教えてください", "请告诉我们联系人姓名")
    static let phone = BizText("연락처는 어떻게 되시나요?", "What phone number can we reach you at?", "ご連絡先の電話番号を教えてください", "请问您的联系电话是？")
    static let messageHall = BizText("문의 내용을 입력해 주세요\n웨딩홀 위치와 원하시는 운영 방식을 함께 적어 주시면 좋아요.", "Please tell us about your inquiry.\nIt helps to include the hall's location and how you'd like it to run.", "お問合せ内容を入力してください\n式場の所在地とご希望の運営方法も書いていただけると助かります。", "请输入咨询内容\n如能一并写上婚礼堂位置和希望的合作方式就更好了。")
    static let messageEvent = BizText("문의 내용을 입력해 주세요\n행사 날짜 · 장소 · 규모를 함께 적어 주시면 좋아요.", "Please tell us about your inquiry.\nIt helps to include the event date, venue and size.", "お問合せ内容を入力してください\nイベントの日程・会場・規模も書いていただけると助かります。", "请输入咨询内容\n如能一并写上活动日期、地点和规模就更好了。")
    static let messageWedding = BizText("문의 내용을 입력해 주세요\n예식 날짜와 웨딩홀을 함께 적어 주시면 좋아요.", "Please tell us about your inquiry.\nIt helps to include the wedding date and venue.", "お問合せ内容を入力してください\n挙式日と式場も書いていただけると助かります。", "请输入咨询内容\n如能一并写上婚礼日期和婚礼堂就更好了。")
    static let message = BizText("문의 내용을 입력해 주세요", "Please tell us about your inquiry.", "お問合せ内容を入力してください", "请输入咨询内容")
    static let file = BizText("첨부하실 파일이 있으신가요?\n행사 기획안 · 큐시트 등 4MB 이하 파일 1개를 보낼 수 있어요.", "Do you have a file to attach?\nYou can send one file up to 4MB, such as an event plan or cue sheet.", "添付するファイルはありますか？\n企画書・キューシートなど 4MB 以下のファイルを1つ送れます。", "有需要附上的文件吗？\n可发送 1 个 4MB 以下的文件，如活动策划案、流程表等。")
    static let fileTooBig = BizText("4MB가 넘는 파일은 보낼 수 없어요.\n더 작은 파일을 고르시거나 '없어요'를 눌러 주세요.", "Files over 4MB can't be sent.\nPlease choose a smaller file or tap 'No file'.", "4MB を超えるファイルは送れません。\n小さいファイルを選ぶか「ありません」を押してください。", "超过 4MB 的文件无法发送。\n请选择更小的文件或点击“没有”。")
    static let failedNet = BizText("인터넷 연결이 불안정해 접수하지 못했어요.\n연결을 확인하고 다시 보내 주세요.", "We couldn't receive it because the connection is unstable.\nPlease check your connection and send again.", "接続が不安定なため受付できませんでした。\n接続をご確認のうえ再送信してください。", "网络连接不稳定，未能受理。\n请检查网络后重新发送。")
    static let failed = BizText("앗, 지금은 접수하지 못했어요.\n잠시 후 다시 보내 주세요.", "Sorry, we couldn't receive it just now.\nPlease try again in a moment.", "申し訳ありません、ただいま受付できませんでした。\nしばらくしてから再送信してください。", "抱歉，暂时未能受理。\n请稍后重新发送。")
    static let unsure = BizText("보내던 문의가 이미 접수됐을 수도 있어요.\n같은 문의가 두 번 들어가지 않게, 영업일 1~2일 안에 연락이 없을 때 다시 보내 주세요.", "Your inquiry may already have been received.\nTo avoid a duplicate, please send it again only if we haven’t contacted you within 1–2 business days.", "送信中だったお問合せは、すでに受け付けられている可能性があります。\n重複を避けるため、営業日1~2日以内にご連絡がない場合に再送信してください。", "您刚才发送的咨询可能已被受理。\n为避免重复，如 1~2 个工作日内未收到联系，再重新发送即可。")
    static let done = BizText("접수가 완료되었습니다.\n영업일 기준 1~2일 내 담당자가 연락드릴게요.", "Your inquiry has been received.\nWe will get back to you within 1–2 business days.", "受付が完了しました。\n営業日1~2日以内に担当者よりご連絡いたします。", "已完成受理。\n我们将在 1~2 个工作日内与您联系。")
}

/// 사회자 고르기 줄(웹 BizInquiryPros) — {n} · {name} 은 앱이 채운다
enum BizAskProsCopy {
    static let group = BizText("사회자 목록", "MC list", "司会者一覧", "主持人列表")
    static let profile = BizText("프로필", "Profile", "プロフィール", "资料")
    static let newPro = BizText("새로 온 사회자", "New MC", "新しい司会者", "新加入主持人")
    static let more = BizText("사회자 더 보기", "See more MCs", "司会者をもっと見る", "查看更多主持人")
    static let failed = BizText("사회자 목록을 불러오지 못했어요", "Couldn't load the MC list", "司会者一覧を読み込めませんでした", "未能加载主持人列表")
    static let retry = BizText("다시 불러오기", "Try again", "再読み込み", "重新加载")
    static let partner = BizText("프리티풀 파트너", "Freetiful partner", "Freetiful パートナー", "Freetiful 合作伙伴")
    static let career = BizText("경력 {n}년", "{n} yrs", "経歴{n}年", "从业{n}年")
    static let total = BizText("전체 {n}명", "{n} MCs in all", "全{n}名", "共 {n} 位")
    static let profileOf = BizText("{name} 프로필 보기", "View {name}'s profile", "{name}のプロフィールを見る", "查看{name}的资料")
    static let tags: [(key: String, label: BizText)] = [
        ("결혼식", BizText("결혼식", "Wedding", "結婚式", "婚礼")),
        ("돌잔치", BizText("돌잔치", "1st birthday", "トルチャンチ", "周岁宴")),
        ("상견례", BizText("상견례", "Family meeting", "顔合わせ", "见家长")),
        ("회갑/칠순", BizText("회갑·칠순", "Milestone birthday", "還暦・古希", "寿宴")),
        ("기업행사", BizText("기업행사", "Corporate", "企業イベント", "企业活动")),
        ("컨퍼런스/세미나", BizText("컨퍼런스", "Conference", "カンファレンス", "会议")),
        ("공식행사", BizText("공식행사", "Ceremony", "公式行事", "官方活动")),
        ("송년회/시무식", BizText("송년회", "Year-end party", "忘年会", "年会")),
        ("기업PT", BizText("기업PT", "Pitch", "企業PT", "企业路演")),
        ("쇼호스트", BizText("쇼호스트", "Show host", "ショーホスト", "购物主持")),
        ("라이브커머스", BizText("라이브커머스", "Live commerce", "ライブコマース", "直播带货")),
        ("체육대회", BizText("체육대회", "Sports day", "体育大会", "运动会")),
        ("축제/페스티벌", BizText("축제", "Festival", "フェス", "节庆")),
        ("레크리에이션", BizText("레크리에이션", "Recreation", "レク", "娱乐活动")),
        ("팀빌딩", BizText("팀빌딩", "Team building", "チームビルディング", "团建")),
    ]
    static let enterprise: [String] = ["기업행사", "컨퍼런스/세미나", "공식행사", "송년회/시무식", "기업PT", "쇼호스트", "라이브커머스", "팀빌딩", "레크리에이션"]
    static let wedding: [String] = ["결혼식", "돌잔치", "상견례", "회갑/칠순", "공식행사"]
    static let festival: [String] = ["체육대회", "축제/페스티벌", "레크리에이션", "팀빌딩", "기업행사", "공식행사"]
}
