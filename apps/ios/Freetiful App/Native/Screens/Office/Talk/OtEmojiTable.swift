/// 공감 그림 표 — tools/ios/gen-emoji.cjs 가 웹 lib/ym-talk/ym-emoji.ts 에서 만든다(손으로 고치지 않는다)
enum OtEmojiTable {
    /// 찾기 칩
    static let chips = ["하트", "넵", "체크", "감사", "?", "화이팅", "최고", "굿", "웃음", "슬픔", "놀람", "화남", "축하", "음식", "술", "동물"]
    /// 묶음마다 '열쇠 ⇥ 이름' 다음 줄부터 '글자 ⇥ 그림 ⇥ 이름 ⇥ 찾기 낱말'
    static let rows = """
    basic	기본
    ❤️	red-heart	빨간 하트	하트 사랑 좋아
    👍	thumbs-up	최고	굿 좋아요 최고 넵 엄지
    ✅	ym-check	체크	체크 확인 넵 완료 오케이
    😝	squinting-face-with-tongue	메롱	웃음 장난 메롱
    😮	face-with-open-mouth	놀람	놀람 헉 오
    😢	crying-face	눈물	슬픔 눈물 슬퍼
    😍	smiling-face-with-heart-eyes	하트 눈	하트 사랑 좋아 반함
    😆	grinning-squinting-face	신남	웃음 ㅋㅋ 신나 좋아
    🥺	pleading-face	글썽	부탁 제발 감동 글썽
    🤣	rolling-on-the-floor-laughing	빵 터짐	웃음 ㅋㅋ 빵터짐
    🥳	partying-face	축하	축하 파티 생일
    🤔	thinking-face	생각 중	생각 고민 ?
    😰	anxious-face-with-sweat	식은땀	걱정 당황 식은땀
    😘	face-blowing-a-kiss	뽀뽀	사랑 뽀뽀 하트 감사
    👀	eyes	두 눈	눈 보기 관심
    🤤	drooling-face	침 흘림	맛있다 음식 침
    😭	loudly-crying-face	엉엉	슬픔 눈물 엉엉 슬퍼
    😓	downcast-face-with-sweat	진땀	당황 땀 휴
    😎	smiling-face-with-sunglasses	멋짐	멋짐 최고 굿 쿨
    🤮	face-vomiting	우웩	싫어 우웩
    😡	pouting-face	화남	화남 분노 짜증
    😇	smiling-face-with-halo	천사	천사 감사 착함
    👿	angry-face-with-horns	악마	화남 악마
    👎	thumbs-down	별로	싫어 별로 아니
    👌	ok-hand	오케이	오케이 넵 좋아 굿
    👏	clapping-hands	박수	박수 축하 최고 굿
    🙏	folded-hands	부탁	감사 부탁 제발 기도
    🖐️	hand-with-fingers-splayed	손바닥	안녕 손 하이
    💪	flexed-biceps	힘	화이팅 힘 파이팅
    🫶	heart-hands	손하트	하트 사랑 감사 손하트
    🧡	orange-heart	주황 하트	하트 사랑
    💛	yellow-heart	노란 하트	하트 사랑
    💚	green-heart	초록 하트	하트 사랑
    💙	blue-heart	파란 하트	하트 사랑
    💜	purple-heart	보라 하트	하트 사랑
    💔	broken-heart	깨진 하트	하트 슬픔 이별
    💕	two-hearts	하트 둘	하트 사랑 좋아
    ⭕	ym-ring	동그라미	정답 오케이 넵 맞아 동그라미
    ❌	ym-cross	엑스	아니 틀림 싫어 엑스
    0️⃣	keycap-0	숫자 0	숫자 0
    1️⃣	keycap-1	숫자 1	숫자 1
    2️⃣	keycap-2	숫자 2	숫자 2
    3️⃣	keycap-3	숫자 3	숫자 3
    4️⃣	keycap-4	숫자 4	숫자 4
    5️⃣	keycap-5	숫자 5	숫자 5
    6️⃣	keycap-6	숫자 6	숫자 6
    7️⃣	keycap-7	숫자 7	숫자 7
    8️⃣	keycap-8	숫자 8	숫자 8
    9️⃣	keycap-9	숫자 9	숫자 9
    🔟	keycap-10	숫자 10	숫자 10
    📢	loudspeaker	확성기	공지 알림 확성기
    💡	light-bulb	아이디어	아이디어 생각 전구
    🏠	house	집	집 퇴근
    🍀	four-leaf-clover	네잎클로버	행운 클로버 화이팅
    🎉	party-popper	폭죽	축하 파티 생일 최고
    🎁	wrapped-gift	선물	선물 생일 축하 감사
    💩	pile-of-poo	똥	똥 장난
    🎨	ym-poo-rainbow	무지개 똥	똥 장난 무지개
    🌈	rainbow	무지개	무지개 날씨
    🏆	trophy	트로피	최고 우승 일등 굿
    ☀️	sun	해	날씨 맑음 해
    ⭐	star	별	별 최고 굿
    🌙	crescent-moon	달	달 밤 잘자
    ☂️	umbrella	우산	날씨 비 우산
    🔥	fire	불	화이팅 최고 불 열정
    🎵	musical-note	음표	음악 노래
    💊	pill	약	약 아픔
    💀	skull	해골	해골 망함
    💦	sweat-droplets	물방울	땀 당황 물
    💤	zzz	졸림	잠 졸림 잘자
    💢	anger-symbol	화남 표시	화남 짜증
    💥	ym-burst	반짝	반짝 깜짝 놀람
    ❓	red-question-mark	물음표	? 물음표 질문 궁금
    ❗	red-exclamation-mark	느낌표	! 느낌표 중요
    ⁉️	exclamation-question-mark	느낌표 물음표	? ! 놀람 질문
    📈	chart-increasing	상승	상승 오름 매출
    📉	chart-decreasing	하락	하락 내림
    💯	hundred-points	백점	최고 백점 굿 완벽
    🍚	cooked-rice	밥	음식 밥 식사
    🍞	bread	빵	음식 빵
    ☕	hot-beverage	커피	음식 커피 차
    🧋	bubble-tea	음료	음식 음료 커피
    🍎	red-apple	사과	음식 사과 과일
    🍠	roasted-sweet-potato	고구마	음식 고구마
    🍿	popcorn	팝콘	음식 팝콘 영화
    🍕	pizza	피자	음식 피자
    🍗	poultry-leg	치킨	음식 치킨 닭
    🍺	beer-mug	맥주	술 맥주 건배
    🍶	ym-soju	소주	술 소주 건배
    🍷	wine-glass	와인	술 와인 건배
    🍣	ym-kimbap	김밥	음식 김밥
    🥘	shallow-pan-of-food	요리	음식 요리
    🆔	ym-card-blue	파란 카드	카드 신분증
    🧾	ym-card-green	초록 카드	카드
    🪪	ym-card-yellow	노란 카드	카드 신분증
    💳	credit-card	카드	카드 결제 돈
    🛒	shopping-cart	장바구니	쇼핑 장바구니
    ✈️	airplane	비행기	여행 비행기
    💝	heart-with-ribbon	하트 선물	하트 선물 사랑 감사
    🚨	police-car-light	경광등	긴급 비상 경고
    💰	ym-pouch	복주머니	복 설날 돈 주머니
    🇰🇷	ym-flag-kr	태극기	태극기 한국 대한민국
    🌸	cherry-blossom	벚꽃	꽃 봄 벚꽃
    🍂	ym-ginkgo	은행잎	가을 잎 은행
    🍁	maple-leaf	단풍	가을 단풍 잎
    ⛄	snowman-without-snow	눈사람	겨울 눈사람 눈
    ❄️	snowflake	눈송이	겨울 눈
    🌺	hibiscus	분홍 꽃	꽃 봄
    🐷	pig-face	돼지	동물 돼지
    🐶	dog-face	강아지	동물 강아지 개
    🐱	cat-face	고양이	동물 고양이
    🐹	hamster	햄스터	동물 햄스터
    🐰	rabbit-face	토끼	동물 토끼
    🐣	hatching-chick	병아리	동물 병아리

    animal1	동물 얼굴 1
    😺	grinning-cat	웃는 고양이	동물 고양이 웃음
    😸	grinning-cat-with-smiling-eyes	신난 고양이	동물 고양이 웃음
    😹	cat-with-tears-of-joy	빵 터진 고양이	동물 고양이 웃음 ㅋㅋ
    😻	smiling-cat-with-heart-eyes	반한 고양이	동물 고양이 하트 사랑
    😼	cat-with-wry-smile	씩 웃는 고양이	동물 고양이
    😽	kissing-cat	뽀뽀 고양이	동물 고양이 뽀뽀 사랑
    🙀	weary-cat	깜짝 고양이	동물 고양이 놀람
    😿	crying-cat	우는 고양이	동물 고양이 슬픔 눈물
    😾	pouting-cat	화난 고양이	동물 고양이 화남
    🙈	see-no-evil-monkey	안 봐요 원숭이	동물 원숭이 부끄
    🙉	hear-no-evil-monkey	안 들려요 원숭이	동물 원숭이
    🙊	speak-no-evil-monkey	쉿 원숭이	동물 원숭이 비밀
    🐻	bear	곰	동물 곰
    🐼	panda	판다	동물 판다
    🐨	koala	코알라	동물 코알라
    🐯	tiger-face	호랑이	동물 호랑이
    🦁	lion	사자	동물 사자
    🐮	cow-face	소	동물 소
    🦊	fox	여우	동물 여우
    🐺	wolf	늑대	동물 늑대
    🐸	frog	개구리	동물 개구리
    🐵	monkey-face	원숭이	동물 원숭이
    🐭	mouse-face	쥐	동물 쥐
    🐲	dragon-face	용	동물 용
    🦄	unicorn	유니콘	동물 유니콘
    🐴	horse-face	말	동물 말
    🐗	boar	멧돼지	동물 멧돼지
    🐔	chicken	닭	동물 닭
    🐧	penguin	펭귄	동물 펭귄
    🐤	baby-chick	아기 새	동물 병아리 새
    🦉	owl	부엉이	동물 부엉이 새
    🐥	front-facing-baby-chick	병아리 얼굴	동물 병아리
    🐦	bird	새	동물 새
    🦆	duck	오리	동물 오리
    🐙	octopus	문어	동물 문어
    🐳	spouting-whale	고래	동물 고래
    🐬	dolphin	돌고래	동물 돌고래
    🐟	fish	물고기	동물 물고기
    🐠	tropical-fish	열대어	동물 물고기
    🐡	blowfish	복어	동물 복어
    🦈	shark	상어	동물 상어
    🐢	turtle	거북이	동물 거북이

    animal2	동물 얼굴 2
    🐝	honeybee	꿀벌	동물 벌
    🐛	bug	애벌레	동물 벌레
    🦋	butterfly	나비	동물 나비
    🐌	snail	달팽이	동물 달팽이
    🐞	lady-beetle	무당벌레	동물 벌레
    🐜	ant	개미	동물 개미
    🦀	crab	게	동물 게
    🦞	lobster	랍스터	동물 랍스터
    🦐	shrimp	새우	동물 새우
    🦑	squid	오징어	동물 오징어
    🐊	crocodile	악어	동물 악어
    🐍	snake	뱀	동물 뱀
    🦖	t-rex	공룡	동물 공룡
    🦕	sauropod	목 긴 공룡	동물 공룡
    🦒	giraffe	기린	동물 기린
    🐘	elephant	코끼리	동물 코끼리
    🦛	hippopotamus	하마	동물 하마
    🦏	rhinoceros	코뿔소	동물 코뿔소
    🐪	camel	낙타	동물 낙타
    🦘	kangaroo	캥거루	동물 캥거루
    🦥	sloth	나무늘보	동물 나무늘보
    🦦	otter	수달	동물 수달
    🦔	hedgehog	고슴도치	동물 고슴도치
    🦇	bat	박쥐	동물 박쥐
    🐿️	chipmunk	다람쥐	동물 다람쥐
    🐇	rabbit	토끼 전신	동물 토끼
    🐈	cat	고양이 전신	동물 고양이
    🐕	dog	강아지 전신	동물 강아지 개
    🐩	poodle	푸들	동물 강아지 푸들
    🐎	horse	달리는 말	동물 말
    🐄	cow	젖소	동물 소
    🐖	pig	돼지 전신	동물 돼지
    🐑	ewe	양	동물 양
    🐐	goat	염소	동물 염소
    🦌	deer	사슴	동물 사슴
    🐓	rooster	수탉	동물 닭
    🦃	turkey	칠면조	동물 칠면조
    🦚	peacock	공작	동물 공작 새
    🦜	parrot	앵무새	동물 앵무새 새
    🦢	swan	백조	동물 백조 새
    🦩	flamingo	홍학	동물 홍학 새
    🕊️	dove	비둘기	동물 비둘기 새 평화

    hearthand	하트·손
    💖	sparkling-heart	반짝 하트	하트 사랑
    💗	growing-heart	두근 하트	하트 사랑
    💓	beating-heart	콩닥 하트	하트 사랑
    💞	revolving-hearts	빙글 하트	하트 사랑
    💘	heart-with-arrow	큐피드 하트	하트 사랑
    💟	heart-decoration	하트 장식	하트 사랑
    ❣️	heart-exclamation	하트 느낌표	하트 사랑 !
    💌	love-letter	러브레터	하트 편지 사랑 감사
    🤍	white-heart	하얀 하트	하트 사랑
    🖤	black-heart	검은 하트	하트
    🤎	brown-heart	갈색 하트	하트
    ❤️‍🔥	heart-on-fire	불타는 하트	하트 사랑 화이팅 불
    ✌️	victory-hand	브이	브이 사진 좋아
    🤞	crossed-fingers	행운 손가락	행운 화이팅 제발
    🤟	love-you-gesture	사랑해 손	사랑 하트
    🤘	sign-of-the-horns	락	최고 신남
    🤙	call-me-hand	전화해	전화 연락
    👈	backhand-index-pointing-left	왼쪽	손 가리킴
    👉	backhand-index-pointing-right	오른쪽	손 가리킴
    👆	backhand-index-pointing-up	위쪽	손 가리킴
    👇	backhand-index-pointing-down	아래쪽	손 가리킴
    ☝️	index-pointing-up	하나	손 하나 잠깐
    👊	oncoming-fist	주먹	화이팅 주먹 힘
    ✊	raised-fist	불끈	화이팅 주먹 힘
    🤛	left-facing-fist	왼 주먹	화이팅 주먹
    🤜	right-facing-fist	오른 주먹	화이팅 주먹
    🙌	raising-hands	만세	만세 축하 최고 신남
    👐	open-hands	두 손	손
    🤲	palms-up-together	두 손 모아	부탁 손
    🤝	handshake	악수	악수 감사 협력
    ✍️	writing-hand	글쓰기	글 메모 손
    💅	nail-polish	네일	네일 손
    🤳	selfie	셀카	사진 셀카
    🫰	hand-with-index-finger-and-thumb-crossed	손가락 하트	하트 사랑 손하트
    🫵	index-pointing-at-the-viewer	너	너 손 가리킴
    👋	waving-hand	안녕	안녕 인사 손 하이 바이
    🤚	raised-back-of-hand	손등	손
    ✋	raised-hand	손 들기	손 저요
    🖖	vulcan-salute	반가워	손 인사
    🫱	rightwards-hand	오른손	손
    🫲	leftwards-hand	왼손	손
    🫴	palm-up-hand	손 내밀기	손

    food	음식
    🍓	strawberry	딸기	음식 과일 딸기
    🍇	grapes	포도	음식 과일 포도
    🍉	watermelon	수박	음식 과일 수박 여름
    🍊	tangerine	귤	음식 과일 귤
    🍋	lemon	레몬	음식 과일 레몬
    🍌	banana	바나나	음식 과일 바나나
    🍑	peach	복숭아	음식 과일 복숭아
    🍒	cherries	체리	음식 과일 체리
    🥝	kiwi-fruit	키위	음식 과일 키위
    🍍	pineapple	파인애플	음식 과일 파인애플
    🥭	mango	망고	음식 과일 망고
    🍈	melon	멜론	음식 과일 멜론
    🍔	hamburger	햄버거	음식 햄버거
    🍟	french-fries	감자튀김	음식 감자튀김
    🌭	hot-dog	핫도그	음식 핫도그
    🥪	sandwich	샌드위치	음식 샌드위치
    🌮	taco	타코	음식 타코
    🌯	burrito	부리토	음식 부리토
    🍜	steaming-bowl	라면	음식 라면 국수
    🍝	spaghetti	파스타	음식 파스타
    🍛	curry-rice	카레	음식 카레
    🍲	pot-of-food	찌개	음식 찌개 국
    🥟	dumpling	만두	음식 만두
    🍤	fried-shrimp	새우튀김	음식 튀김
    🍰	shortcake	케이크	음식 케이크 디저트
    🎂	birthday-cake	생일 케이크	축하 생일 케이크
    🧁	cupcake	컵케이크	음식 디저트
    🍩	doughnut	도넛	음식 도넛 디저트
    🍪	cookie	쿠키	음식 쿠키 디저트
    🍦	soft-ice-cream	아이스크림	음식 아이스크림 디저트
    🍫	chocolate-bar	초콜릿	음식 초콜릿
    🍬	candy	사탕	음식 사탕
    🍭	lollipop	막대사탕	음식 사탕
    🍮	custard	푸딩	음식 푸딩
    🍯	honey-pot	꿀	음식 꿀
    🥛	glass-of-milk	우유	음식 우유
    🥤	cup-with-straw	음료수	음식 음료
    🧃	beverage-box	주스	음식 주스 음료
    🍵	teacup-without-handle	녹차	음식 차
    🍹	tropical-drink	칵테일	술 칵테일
    🍸	cocktail-glass	마티니	술 칵테일
    🥂	clinking-glasses	건배	술 건배 축하

    things	사물·놀이
    ☁️	cloud	구름	날씨 구름
    ⛅	sun-behind-cloud	구름 조금	날씨 구름
    🌧️	cloud-with-rain	비	날씨 비
    ⛈️	cloud-with-lightning-and-rain	천둥	날씨 비 천둥
    🌨️	cloud-with-snow	눈 구름	날씨 눈
    🌤️	sun-behind-small-cloud	맑음	날씨 맑음
    🌪️	tornado	회오리	날씨 회오리
    🌊	water-wave	파도	바다 파도
    ⚡	high-voltage	번개	번개 빠름
    🌟	glowing-star	빛나는 별	별 최고 반짝
    ✨	sparkles	반짝반짝	반짝 최고
    🎆	fireworks	불꽃놀이	축하 불꽃
    🎄	christmas-tree	트리	크리스마스 트리
    🎃	jack-o-lantern	호박	할로윈 호박
    🎈	balloon	풍선	축하 생일 풍선
    🎊	confetti-ball	축하 공	축하 파티
    🎀	ribbon	리본	리본 선물
    🎗️	reminder-ribbon	기억 리본	리본
    ⚽	soccer-ball	축구	운동 축구
    ⚾	baseball	야구	운동 야구
    🏀	basketball	농구	운동 농구
    🏐	volleyball	배구	운동 배구
    🎾	tennis	테니스	운동 테니스
    🎳	bowling	볼링	운동 볼링
    🎮	video-game	게임	게임
    🎲	game-die	주사위	게임 주사위
    🎯	bullseye	과녁	명중 목표 정답
    🎤	microphone	마이크	노래 마이크
    🎧	headphone	헤드폰	음악 헤드폰
    🎸	guitar	기타	음악 기타
    📱	mobile-phone	휴대폰	폰 전화 연락
    💻	laptop	노트북	컴퓨터 일
    📷	camera	카메라	사진 카메라
    📺	television	텔레비전	티비
    ⏰	alarm-clock	알람	알람 시간 시계
    🔔	bell	종	알림 종
    🚗	automobile	자동차	차 출발
    🚕	taxi	택시	택시 차
    🚌	bus	버스	버스 차
    🚲	bicycle	자전거	자전거
    🚀	rocket	로켓	출발 빠름 최고
    🏖️	beach-with-umbrella	해변	여행 휴가 바다

    stationery	문방구
    ✏️	pencil	연필	연필 문방구
    🖊️	pen	펜	펜 문방구
    🖍️	crayon	크레용	크레용 문방구
    📏	straight-ruler	자	자 문방구
    📐	triangular-ruler	삼각자	자 문방구
    ✂️	scissors	가위	가위 문방구
    📌	pushpin	압정	고정 압정 문방구
    📍	round-pushpin	핀	위치 핀
    📎	paperclip	클립	클립 문방구
    🖇️	linked-paperclips	두 클립	클립 문방구
    📒	ledger	장부	장부 노트
    📓	notebook	공책	공책 노트
    📔	notebook-with-decorative-cover	다이어리	다이어리 노트
    📕	closed-book	빨간 책	책
    📗	green-book	초록 책	책
    📘	blue-book	파란 책	책
    📙	orange-book	주황 책	책
    📚	books	책 더미	책 공부
    🗒️	spiral-notepad	메모장	메모
    📝	memo	메모	메모 글
    📋	clipboard	클립보드	목록 메모
    🗂️	card-index-dividers	분류함	정리
    📅	calendar	달력	날짜 일정
    🧷	safety-pin	옷핀	핀
    🧸	teddy-bear	곰 인형	인형 곰 선물
    """
}
