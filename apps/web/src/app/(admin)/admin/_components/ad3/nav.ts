/* 어드민 메뉴 — 글자 메뉴(261225 토스 견본). 안 쓰는 화면은 파일째 지웠다(되살리려면 git 기록에서). */

export type NavItem = {
  href: string;
  label: string;
  exact?: boolean;
  /** 이 메뉴로 칠 다른 주소들(통합 메뉴) */
  paths?: string[];
  /** 제목 옆 ⓘ 설명 */
  desc?: string;
};

export const NAV: Array<{ label: string; items: NavItem[] }> = [
  { label: '', items: [{ href: '/admin', label: '홈', exact: true }] },
  {
    label: '회원',
    items: [
      { href: '/admin/users', label: '회원 관리', paths: ['/admin/users', '/admin/pros', '/admin/pro-ranking'], desc: '가입한 고객과 사회자를 한곳에서 관리해요.' },
    ],
  },
  {
    label: '거래',
    items: [
      { href: '/admin/chat-connections', label: '채팅 매칭', desc: '고객과 사회자가 이어진 채팅방이에요. 줄을 누르면 대화를 볼 수 있어요.' },
      { href: '/admin/payments', label: '결제 조회', desc: '결제·환불 내역이에요. 달력에서 날짜를 누르면 그날 결제만 봐요.' },
      { href: '/admin/settlements', label: '정산 내역', desc: '사회자에게 보낼 정산과 그 행사 정보예요.' },
      // (261214 조앤힐컨설팅 제휴) 플래너가 보낸 결제 링크(토스) — 플래너별 판매·업체 수수료
      { href: '/admin/planner-sales', label: '플래너 판매', desc: '제휴 웨딩플래너가 판 사회자예요. 플래너별 판매와 업체 수수료를 봐요. 모든 숫자는 결제한 달 기준이에요.' },
      // (261215 사장 '플래너 업체 관리 같은거 어드민에 하나')
      { href: '/admin/planner-partners', label: '플래너 업체', desc: '제휴 웨딩플래너 업체와 소속 플래너예요. 회원 관리에서 권한을 플래너로 고르면 업체를 골라 배정할 수 있어요.' },
    ],
  },
  // (261226 사장 'freetiful-creator 어드민도 싹 연결') 따로 떠 있는 TM 서비스를 여기서 그대로 — 자료는 그쪽과 함께 쓴다
  {
    label: 'TM 상담',
    items: [
      { href: '/admin/tm', label: 'TM 홈', exact: true, desc: '웨딩MC 광고로 들어온 신청을 상담원이 직접 응대하는 TM 서비스의 오늘이에요.' },
      { href: '/admin/tm/chat', label: '상담 채팅', desc: '상담원이 고객과 대화하는 곳이에요. 보낸 말은 고객에게 바로 가요.' },
      { href: '/admin/tm/customers', label: '고객', desc: '가입 없이 신청서를 낸 고객(연락처 기준)과 등록 사회자예요.' },
      { href: '/admin/tm/payments', label: '결제', desc: 'TM 상담으로 들어온 결제·환불 내역이에요.' },
      { href: '/admin/tm/settlements', label: '정산', desc: '사회자에게 보낼 정산이에요. 월 1회, 예식이 끝난 달 기준으로 모아서 보내요.' },
      { href: '/admin/tm/staff', label: '직원', desc: '이메일을 넣으면 그 이메일로 로그인할 수 있어요. 근무시간에 신규 고객이 들어오면 근무 중인 사람에게 알림톡·이메일 알림이 가요.' },
      { href: '/admin/tm/alimtalk', label: '알림톡', desc: 'TM 상담에서 나간 카카오 알림톡이 누구에게 언제 갔는지, 실제로 도착했는지 대행사 기록으로 확인해요.' },
      { href: '/admin/tm/bot', label: '챗봇', desc: '신청 고객에게 자동답변을 어디까지 할지 정해요.' },
      { href: '/admin/tm/mcs', label: '사회자', desc: '사회자가 지원하고, 배정은 프리티풀이 해요(포인트 없음). 등록 사회자의 지원·선정·정산도 봐요.' },
    ],
  },
  {
    label: '운영',
    items: [
      // (261207 사장 '알림톡이 제대로 발송이 되었는지 어드민에서 확인') — NCP·Solapi 대행사 기록 그대로
      { href: '/admin/alimtalk', label: '알림톡 발송', desc: '카카오 알림톡이 누구에게 언제 갔는지, 실제로 카카오톡에 도착했는지 발송 대행사 기록으로 확인해요.' },
      // (261110 사장) 신규 가입 5,000원 미션
      { href: '/admin/welcome-mission', label: '신규 가입 미션', desc: '미션을 마친 신규 가입자의 5,000원 신청을 보고, 보낸 뒤 표시해요.' },
    ],
  },
  {
    label: '분석 · 콘텐츠',
    items: [
      { href: '/admin/landing-analytics', label: '페이지별 유입 분석', desc: '모든 화면의 방문자·체류시간과 퀵매칭·웨딩MC·비즈MC 광고 유입, 견적 전환을 봐요.' },
      { href: '/admin/reviews', label: '리뷰 관리', desc: '고객 리뷰를 살피고 고쳐요.' },
      { href: '/admin/community', label: '커뮤니티 관리', desc: '웨딩숲 글·댓글·신고·닉네임을 살피고 고쳐요.' },
      { href: '/admin/operator', label: '운영 콘텐츠', desc: "운영팀 이름으로 웨딩숲 글을 쓰고 반응을 봐요. 앱에는 늘 '운영팀' 표시가 붙어요." },
      // (261011 검증 E5) 자동 보류된 웨딩런 판(완주 3번 이상 등)을 운영자가 확인·반영
      { href: '/admin/wedding-run', label: '웨딩런 기록', desc: '자동 보류된 판을 확인하고 랭킹에 반영하거나 보류를 유지해요.' },
    ],
  },
];

/** 한 메뉴 안의 탭(통합 메뉴) — 판 머리 경로 끝에 나란히 */
export const TAB_GROUPS: { href: string; label: string; desc?: string }[][] = [
  [
    { href: '/admin/users', label: '유저' },
    { href: '/admin/pros', label: '사회자' },
    { href: '/admin/pro-ranking', label: '사회자 랭킹' },
  ],
  [
    { href: '/admin/community', label: '글' },
    { href: '/admin/community/comments', label: '댓글' },
    { href: '/admin/community/reports', label: '신고' },
    { href: '/admin/community/members', label: '닉네임' },
  ],
  [
    { href: '/admin/operator', label: '운영 글' },
    { href: '/admin/operator/profiles', label: '운영 프로필' },
    { href: '/admin/operator/metrics', label: '반응 수치' },
    { href: '/admin/operator/history', label: '변경 이력' },
  ],
  [
    { href: '/admin/tm', label: '운영 현황' },
    { href: '/admin/tm?t=traffic', label: '페이지별 유입' },
  ],
  [
    { href: '/admin/tm/customers', label: '고객' },
    { href: '/admin/tm/customers?t=mc', label: '사회자' },
  ],
  [
    { href: '/admin/tm/settlements', label: '사회자별' },
    { href: '/admin/tm/settlements?t=deal', label: '계약별' },
  ],
  [
    { href: '/admin/tm/alimtalk', label: '발송' },
    { href: '/admin/tm/alimtalk?t=tpl', label: '템플릿' },
  ],
  [
    { href: '/admin/tm/mcs', label: '응대 관리' },
    { href: '/admin/tm/mcs?t=people', label: '현황' },
  ],
  [
    { href: '/admin/welcome-mission', label: '5,000원 신청' },
    { href: '/admin/welcome-mission/secret', label: '시크릿 미션' },
  ],
  // (261007 사장) 제목 자리 탭 — 인사이트가 첫 번째
  [
    { href: '/admin/landing-analytics', label: '페이지별 인사이트' },
    { href: '/admin/landing-analytics?p=quick-match', label: '퀵매칭' },
    { href: '/admin/landing-analytics?p=wedding-mc', label: '웨딩MC' },
    { href: '/admin/landing-analytics?p=corporate-mc', label: '비즈MC' },
  ],
];
const pathOf = (href: string) => href.split('?')[0];
/** 지금 켜진 탭 — 한 화면을 ?p= 로 나눈 탭(유입 분석)도 알아본다 */
export function activeTab(tabs: { href: string }[], pathname: string, search: URLSearchParams | null) {
  const here = tabs.filter((t) => pathOf(t.href) === pathname);
  const deep = here.find((t) => { const q = t.href.split('?')[1]; return !!q && Array.from(new URLSearchParams(q)).every(([k, v]) => search?.get(k) === v); });
  return (deep || here.find((t) => !t.href.includes('?')))?.href;
}

export const ALL_ITEMS = NAV.flatMap((s) => s.items);

export function matchItem(item: NavItem, pathname: string) {
  if (item.exact) return pathname === item.href;
  return (item.paths || [item.href]).some((p) => pathname === p || pathname.startsWith(`${p}/`));
}

/** 지금 주소 → 경로(묶음 › 메뉴 › 탭) */
export function whereAmI(pathname: string) {
  const section = NAV.find((s) => s.items.some((it) => matchItem(it, pathname)));
  const item = section?.items.find((it) => matchItem(it, pathname)) || null;
  const tabs = TAB_GROUPS.find((g) => g.some((t) => pathname === pathOf(t.href))) || null;
  // 상세 화면(/admin/pros/123/edit)이면 어느 탭 밑인지
  const under = TAB_GROUPS.flat().filter((t) => !t.href.includes('?') && pathname.startsWith(`${t.href}/`) && !!item && matchItem(item, t.href)).sort((a, b) => b.href.length - a.href.length)[0] || null;
  return { section: section?.label || '', item, tabs, under: tabs ? null : under };
}

/** ⌘K 에서 찾는 화면들 */
export const SCREENS: { href: string; label: string; path: string; keys: string }[] = [
  ...NAV.flatMap((s) => s.items.map((it) => ({ href: it.href, label: it.label, path: s.label, keys: `${s.label} ${it.label}` }))),
  ...TAB_GROUPS.flatMap((g) => {
    const parent = ALL_ITEMS.find((it) => matchItem(it, g[0].href));
    return g.map((t) => ({ href: t.href, label: t.label, path: parent?.label || '', keys: `${parent?.label || ''} ${t.label}` }));
  }),
];
