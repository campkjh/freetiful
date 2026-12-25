// 웹에서 뽑은 글 — 손으로 고치지 말 것(tools/ios/gen-biz-pages.cjs text 가 만든다)

/// 뉴스(웹 biz/news · BizNewsFeed) — 기사 글은 데이터 에셋 bizp-news
enum BizNewsCopy {
    static let title = BizText("뉴스", "News", "ニュース", "新闻")
    static let filter = BizText("소식 거르기", "Filter news", "ニュースの絞り込み", "筛选资讯")
    static let close = BizText("닫기", "Close", "閉じる", "关闭")
    static let sources = BizText("자료 및 관련 보도", "Sources and related coverage", "資料・関連報道", "资料与相关报道")
    static let photos = BizText("행사 현장 사진", "Event photos", "イベント写真", "活动现场照片")
    static let videos = BizText("행사 현장 영상", "Event videos", "イベント動画", "活动现场视频")
    static let journey = BizText("프리티풀이 걸어온 길", "Our journey so far", "Freetifulの歩み", "Freetiful 的足迹")
}
