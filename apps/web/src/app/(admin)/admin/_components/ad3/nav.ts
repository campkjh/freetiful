/* 어드민 메뉴 — 메뉴 하나 = 컬러 아이콘 한 줄, 그 안의 화면은 판 머리의 탭(261226 사장 '메뉴가 너무 많아 · 겹치는 건 한곳에').
 *  · TM 상담은 따로 묶지 않고 같은 일을 하는 메뉴 안에 탭으로 넣는다(결제 = 프리티풀 | TM). 자료는 TM 서비스와 함께 쓴다.
 *  · 앱 · 맥은 AdShell.swift 의 AdMenu 가 같은 구성이다. 한쪽을 바꾸면 다른 쪽도.
 *  · 안 쓰는 화면은 파일째 지웠다(되살리려면 git 기록에서). */

export type NavTab = {
  href: string;
  label: string;
  /** 제목 옆 ⓘ 설명 */
  desc?: string;
  /** 전체 찾기에서 함께 찾는 말(옛 이름 등) */
  keys?: string;
};
export type NavItem = Omit<NavTab, 'href'> & {
  href: string;
  /** public/images/admin-menu/<icon>.svg 와 그 뒤의 옅은 바탕 */
  icon: string;
  tint: string;
  /** 한 메뉴 안의 화면들 — 첫 칸이 메뉴의 주소다 */
  tabs?: NavTab[];
};

export const NAV: Array<{ label: string; items: NavItem[] }> = [
  { label: '', items: [{ href: '/admin', label: '홈', icon: 'home', tint: '#E8F1FF' }] },
  {
    label: '회원 · 상담',
    items: [
      {
        href: '/admin/users', label: '회원 관리', icon: 'members', tint: '#E1F6F5',
        tabs: [
          { href: '/admin/users', label: '유저', desc: '가입한 고객과 사회자를 한곳에서 관리해요.' },
          { href: '/admin/pros', label: '사회자' },
          { href: '/admin/pro-ranking', label: '사회자 랭킹' },
          { href: '/admin/tm/customers', label: 'TM 고객', desc: '가입 없이 TM 신청서를 낸 고객이에요(연락처 기준).' },
          { href: '/admin/tm/mcs?t=people', label: 'TM 사회자', desc: 'TM 서비스에 등록된 사회자의 지원·선정·정산이에요.' },
        ],
      },
      {
        href: '/admin/chat-connections', label: '채팅', icon: 'chat', tint: '#E3F2FF',
        tabs: [
          { href: '/admin/chat-connections', label: '채팅 매칭', desc: '고객과 사회자가 이어진 채팅방이에요. 줄을 누르면 대화를 볼 수 있어요.' },
          { href: '/admin/tm/chat', label: 'TM 상담', keys: '상담 채팅', desc: '상담원이 고객과 대화하는 곳이에요. 보낸 말은 고객에게 바로 가요.' },
        ],
      },
      {
        href: '/admin/tm', label: 'TM 운영', icon: 'tm', tint: '#FFEDE4',
        tabs: [
          { href: '/admin/tm', label: '현황', keys: 'TM 홈 TM 상담', desc: '웨딩MC 광고로 들어온 신청을 상담원이 직접 응대하는 TM 서비스의 오늘이에요.' },
          { href: '/admin/tm/mcs', label: '사회자 배정', keys: '응대 관리', desc: '사회자가 지원하고, 배정은 프리티풀이 해요(포인트 없음).' },
          { href: '/admin/tm/staff', label: '직원', desc: '이메일을 넣으면 그 이메일로 로그인할 수 있어요. 근무시간에 신규 고객이 들어오면 근무 중인 사람에게 알림톡·이메일 알림이 가요.' },
          { href: '/admin/tm/bot', label: '챗봇', desc: '신청 고객에게 자동답변을 어디까지 할지 정해요.' },
        ],
      },
    ],
  },
  {
    label: '거래',
    items: [
      {
        href: '/admin/payments', label: '결제', icon: 'pay', tint: '#F6E9FC',
        tabs: [
          { href: '/admin/payments', label: '프리티풀', keys: '결제 조회', desc: '결제·환불 내역이에요. 달력에서 날짜를 누르면 그날 결제만 봐요.' },
          { href: '/admin/payments/links', label: '결제 링크', keys: '외부결제 수강료 결제 페이지', desc: '금액을 정해 링크를 보내면 고객이 카드나 계좌로 결제해요.' },
          { href: '/admin/tm/payments', label: 'TM 상담', desc: 'TM 상담으로 들어온 결제·환불 내역이에요.' },
        ],
      },
      {
        href: '/admin/settlements', label: '정산', icon: 'settle', tint: '#DFF6EA',
        tabs: [
          { href: '/admin/settlements', label: '프리티풀', keys: '정산 내역', desc: '사회자에게 보낼 정산과 그 행사 정보예요.' },
          { href: '/admin/tm/settlements', label: 'TM 사회자별', desc: 'TM 상담으로 맡은 사회자에게 보낼 정산이에요. 월 1회, 예식이 끝난 달 기준으로 모아서 보내요.' },
          { href: '/admin/tm/settlements?t=deal', label: 'TM 계약별' },
        ],
      },
      {
        href: '/admin/planner-sales', label: '플래너', icon: 'planner', tint: '#FFF0D6',
        tabs: [
          // (261214 조앤힐컨설팅 제휴) 플래너가 보낸 결제 링크(토스) — 플래너별 판매·업체 수수료
          { href: '/admin/planner-sales', label: '판매', desc: '제휴 웨딩플래너가 판 사회자예요. 플래너별 판매와 업체 수수료를 봐요. 모든 숫자는 결제한 달 기준이에요.' },
          { href: '/admin/planner-partners', label: '업체', desc: '제휴 웨딩플래너 업체와 소속 플래너예요. 회원 관리에서 권한을 플래너로 고르면 업체를 골라 배정할 수 있어요.' },
        ],
      },
    ],
  },
  {
    label: '운영',
    items: [
      {
        href: '/admin/alimtalk', label: '알림톡', icon: 'alimtalk', tint: '#FFF5D9',
        tabs: [
          // (261207 사장 '알림톡이 제대로 발송이 되었는지 어드민에서 확인') — NCP·Solapi 대행사 기록 그대로
          { href: '/admin/alimtalk', label: '프리티풀', keys: '알림톡 발송', desc: '카카오 알림톡이 누구에게 언제 갔는지, 실제로 카카오톡에 도착했는지 발송 대행사 기록으로 확인해요.' },
          { href: '/admin/tm/alimtalk', label: 'TM 발송', desc: 'TM 상담에서 나간 카카오 알림톡이 누구에게 언제 갔는지, 실제로 도착했는지 대행사 기록으로 확인해요.' },
          { href: '/admin/tm/alimtalk?t=tpl', label: 'TM 템플릿' },
        ],
      },
      {
        // (261110 사장) 신규 가입 5,000원 미션
        href: '/admin/welcome-mission', label: '신규 가입 미션', icon: 'mission', tint: '#FFE8EA',
        tabs: [
          { href: '/admin/welcome-mission', label: '5,000원 신청', desc: '미션을 마친 신규 가입자의 5,000원 신청을 보고, 보낸 뒤 표시해요.' },
          { href: '/admin/welcome-mission/secret', label: '시크릿 미션' },
        ],
      },
    ],
  },
  {
    label: '분석 · 콘텐츠',
    items: [
      {
        href: '/admin/landing-analytics', label: '유입 분석', icon: 'inflow', tint: '#E8F1FF',
        // (261007 사장) 제목 자리 탭 — 인사이트가 첫 번째
        tabs: [
          { href: '/admin/landing-analytics', label: '페이지별 인사이트', keys: '페이지별 유입 분석', desc: '모든 화면의 방문자·체류시간과 광고 유입, 견적 전환을 봐요.' },
          { href: '/admin/landing-analytics?p=quick-match', label: '퀵매칭' },
          { href: '/admin/landing-analytics?p=wedding-mc', label: '웨딩MC' },
          { href: '/admin/landing-analytics?p=corporate-mc', label: '비즈MC' },
          { href: '/admin/tm?t=traffic', label: 'TM 상담', keys: '페이지별 유입', desc: 'TM 서비스의 어느 화면으로 사람이 오고 신청으로 이어지는지 봐요.' },
        ],
      },
      { href: '/admin/reviews', label: '리뷰 관리', icon: 'reviews', tint: '#FFF5D9', desc: '고객 리뷰를 살피고 고쳐요.' },
      {
        href: '/admin/community', label: '커뮤니티', icon: 'community', tint: '#E2F5E8',
        tabs: [
          { href: '/admin/community', label: '글', keys: '커뮤니티 관리 웨딩숲', desc: '웨딩숲 글·댓글·신고·닉네임을 살피고 고쳐요.' },
          { href: '/admin/community/comments', label: '댓글' },
          { href: '/admin/community/reports', label: '신고' },
          { href: '/admin/community/members', label: '닉네임' },
          { href: '/admin/operator', label: '운영팀 글', keys: '운영 콘텐츠 운영 글', desc: "운영팀 이름으로 웨딩숲 글을 쓰고 반응을 봐요. 앱에는 늘 '운영팀' 표시가 붙어요." },
          { href: '/admin/operator/profiles', label: '운영 프로필' },
          { href: '/admin/operator/metrics', label: '반응 수치' },
          { href: '/admin/operator/history', label: '변경 이력' },
        ],
      },
      // (261011 검증 E5) 자동 보류된 웨딩런 판(완주 3번 이상 등)을 운영자가 확인·반영
      { href: '/admin/wedding-run', label: '웨딩런 기록', icon: 'run', tint: '#FFE8EA', desc: '자동 보류된 판을 확인하고 랭킹에 반영하거나 보류를 유지해요.' },
    ],
  },
];

type Query = { get: (key: string) => string | null } | null;
type Spot = { section: string; item: NavItem; tab: NavTab | null; href: string; path: string; query: [string, string][] };
const SPOTS: Spot[] = NAV.flatMap((s) => s.items.flatMap((item) => (item.tabs || [null]).map((tab): Spot => {
  const href = tab?.href || item.href;
  const [path, query] = href.split('?');
  return { section: s.label, item, tab, href, path, query: Array.from(new URLSearchParams(query || '')) };
})));

/** 지금 주소 → 묶음 › 메뉴 › 탭. 한 화면을 ?p= · ?t= 로 나눈 탭도 알아본다. under = 그 탭 밑의 상세 화면(/admin/pros/123/edit) */
export function whereAmI(pathname: string, search: Query): (Spot & { under: boolean }) | null {
  const here = SPOTS.filter((s) => s.path === pathname);
  const spot = here.find((s) => s.query.length > 0 && s.query.every(([k, v]) => search?.get(k) === v)) || here.find((s) => !s.query.length);
  if (spot) return { ...spot, under: false };
  const up = SPOTS.filter((s) => s.path !== '/admin' && !s.query.length && pathname.startsWith(`${s.path}/`)).sort((a, b) => b.path.length - a.path.length)[0];
  return up ? { ...up, under: true } : null;
}

/** ⌘K 에서 찾는 화면들 */
export const SCREENS: { href: string; label: string; path: string; keys: string }[] = SPOTS.map(({ section, item, tab, href }) => ({
  href,
  label: tab?.label || item.label,
  path: tab ? item.label : section,
  keys: [section, item.label, tab?.label, item.keys, tab?.keys].filter(Boolean).join(' '),
}));
