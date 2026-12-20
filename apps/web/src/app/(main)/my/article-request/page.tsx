'use client';

/**
 * 행사 기사 작성 신청 — 사회자 마이 첫 화면 카드(261216 부대표 '마이페이지 메인에') 와 프로필 수정 '언론 기사' 칸 맨 위, 두 곳에서 온다.
 * 261218 최종안(부대표 레퍼런스 그림 — 레이아웃만 따르고 모양은 프리티풀 qd 톤, 아이콘 = 토스 흑백 세트 public/icons/mono):
 *  히어로(그림 hero-tall.webp(GPT · 공지 화풍)이 상태바 뒤까지 가장자리 끝까지 + 위에 제목·300개 매체 글자, 머리줄은 그림 위에 뜨고 내리면 흰색) → 프리티풀 회원가 건당 50,000원 → STEP 1 신청 양식 다운로드(hwp) · STEP 2 메일로 제출
 *  → 프로필 미리보기(기사 링크 카드 = 사회자 상세 '언론 보도'와 같은 부품) → 기사 작성 예시 6건(썸네일 + 바로가기) → 문의.
 *  (261217 이은수 대표 구글폼 [양식 신청] 단추는 이 최종안에서 뺐다 — 양식은 hwp 다운로드, 제출은 메일.)
 * 양식 파일 = public/forms/article-form-<무작위>.hwp — 문서에 '관계자 외 배포 금지'라
 *  ① 주소를 짐작 못 하게 ② 검색 막음(next.config X-Robots-Tag) ③ 받기 단추는 사회자·관리자 계정에만.
 *  받는 파일 이름 = '프리티풀_행사기사 자료양식.hwp'(next.config Content-Disposition 도 같은 이름).
 *  받기: 웹·iOS 앱 = <a download>(앱은 받아서 미리보기·공유 시트) · 안드 앱 = 웹뷰에 받기가 없어 intent:// 로 크롬에 넘긴다(채팅 첨부 선례).
 * 예시 = 홈 사회자 카드(사진 색 카드) 짜임 2열(261218 사장 '사회자 카드처럼') · 사진 = 각 기사 대표 그림을 짧은 변 600 으로 줄여
 *  public/images/article-examples/<번호>.jpg 로 둠(바깥 그림 주소가 깨지거나 무겁고, 같은 출처라야 canvas 로 색을 뽑는다).
 */
import { useEffect, useState } from 'react';
import type { CSSProperties, MouseEvent } from 'react';
import Link from 'next/link';
import { handleAppLinkClick } from '@/components/AppLinkSheet';
import ArticleLinkCard, { type ArticleLink } from '@/components/pros/ArticleLinkCard';
import { useAuthStore } from '@/lib/store/auth.store';
import { useImageTone, type ImageTone } from '@/lib/image-tone';
import { useRouter } from 'next/navigation';
import { MY_CARD } from '../_components/detail-ui';

const ARTICLE_FORM_URL = '/forms/article-form-3945cf8ff972.hwp';
const ARTICLE_FORM_NAME = '프리티풀_행사기사 자료양식.hwp';
const ARTICLE_EMAIL = 'jacobholy67@gmail.com';

/** 기사 작성 예시(261218 부대표가 준 6건) */
const EXAMPLES = [
  { name: '프리티풀 웨딩청음회\u00a0①', site: '네오비즈뉴스', title: '“이런 결혼식 처음이야!” 프리티풀X슈슈몽드 ‘웨딩 청음회’, 예비부부 열광 속 성황리 마무리', url: 'https://www.neobiznews.co.kr/preview/457220', thumb: '/images/article-examples/1.jpg' },
  { name: '프리티풀 웨딩청음회\u00a0②', site: '네오크리에이터포스트', title: '“내 결혼식 미리 듣고 본다”··· 프리티풀, 슈슈몽드와 손잡고 ‘몰입형 웨딩 시뮬레이션’ 선보여', url: 'https://www.influencertimes.co.kr/preview/457222', thumb: '/images/article-examples/2.jpg' },
  { name: '이승진 아나운서', site: '메디컬라이프', title: '결혼식사회, 두 사람의 이야기를 아는 MC가 맡으면…프리티풀 이승진 MC의 맞절 진행법', url: 'https://www.medicallife.co.kr/news/522694', thumb: '/images/article-examples/3.jpg' },
  { name: '나연지 아나운서', site: '투데이타임즈', title: "서울한옥위크 한옥음악회, 200명이 함께 눈 감은 순간…프리티풀 나연지 아나운서의 '한옥 주인' 진행", url: 'https://www.todaytimes.co.kr/news/565167', thumb: '/images/article-examples/4.jpg' },
  { name: '김솔 아나운서', site: '네오크리에이터포스트', title: '고양아람누리 합창 무대 이끈 프리티풀 김솔 아나운서…20대부터 70대까지 잇는 화음의 진행', url: 'https://www.influencertimes.co.kr/news/480513', thumb: '/images/article-examples/5.jpg' },
  { name: '조동호 사회자', site: '네오크리에이터포스트', title: '프리티풀 쇼호스트 겸 MC 조동호, 배우 지프룩 한국 첫 프라이빗 팬미팅…언어 달라도 하나로 묶은 진행', url: 'https://www.influencertimes.co.kr/news/480514', thumb: '/images/article-examples/6.jpg' },
];

/** '프로필에 이렇게 보여요' 견본 — 누르지 못하는 그림(가짜 기사) */
const PROFILE_SAMPLE: ArticleLink = {
  url: 'https://freetiful.com',
  title: "김프리 사회자, '2026 기업 송년의 밤' 진행 맡아…",
  description: null,
  image: '/images/biz-v2/photos/event-03.webp',
  site: '네오크리에이터포스트',
  host: '네오크리에이터포스트',
};

/** 히어로 그림(GPT · 공지사항 v2 그림 화풍) — 세로형, 위쪽은 비워 둔 바탕이라 글자를 얹는다 */
const HERO_IMG = '/images/article-request/hero-tall.webp';
/** 히어로 높이(상태바 칸 제외) — 폭 375 에서 480 */
const HERO_H = 'min(128vw, 560px)';

/**
 * 뒤로 화살표 — 공용 back.svg 는 24칸 중 오른쪽(x 12~22)에 치우쳐 그려져 동그라미 안에서 5px 오른쪽으로 쏠려 보인다
 *  (261218 사장 '뒤로가기 chevron 얼라인 안 맞아'). 같은 모양을 보는 창만 5칸 옮겨 가운데(7~17)에 둔다.
 */
function BackChevron() {
  return (
    <svg aria-hidden width={26} height={26} viewBox="5 0 24 24" className="block">
      <path
        d="M20.8 20.6996C20.5 20.6996 20.2 20.5996 20 20.2996L12.5 12.7996C12 12.2996 12 11.5996 12.5 11.0996L20 3.59961C20.5 3.09961 21.2 3.09961 21.7 3.59961C22.2 4.09961 22.2 4.79961 21.7 5.29961L14.9 11.9996L21.6 18.6996C22.1 19.1996 22.1 19.8996 21.6 20.3996C21.4 20.5996 21.1 20.6996 20.8 20.6996Z"
        fill="#191F28"
      />
    </svg>
  );
}

/**
 * 머리줄 — 사회자 상세처럼 처음엔 그림 위에 뜬 흰 유리 동그라미 뒤로 단추만, 히어로를 지나 내리면 흰 머리줄 + 제목.
 *  뒤로 단추 동그라미 왼쪽 끝 = 제목 글자 시작(24)에 맞춤(261218 사장 '얼라인이 안 맞음').
 *  iOS 앱(화면 끝까지)은 상태바 칸(--ft-sat)만큼 아래로 — 그림은 상태바 뒤까지 깔린다(261218 사장 '세이프티에어리어까지').
 */
function HeroHeader() {
  const router = useRouter();
  const [solid, setSolid] = useState(false);
  useEffect(() => {
    const on = () => setSolid(window.scrollY > window.innerWidth * 1.1);
    on();
    window.addEventListener('scroll', on, { passive: true });
    return () => window.removeEventListener('scroll', on);
  }, []);
  return (
    <header
      data-native-back-header
      className="fixed inset-x-0 top-0 z-40 mx-auto flex max-w-lg items-center gap-1 pl-6 pr-2 transition-[background-color,box-shadow] duration-300"
      style={{ height: 'calc(56px + var(--ft-sat))', paddingTop: 'var(--ft-sat)', backgroundColor: solid ? '#fff' : 'transparent', boxShadow: solid ? '0 1px 0 #F2F4F6' : 'none' }}
    >
      <button
        type="button"
        onClick={() => router.back()}
        aria-label="뒤로가기"
        data-native-glass="icon"
        className="flex h-10 w-10 shrink-0 items-center justify-center rounded-full transition-[background-color] duration-300 active:scale-90"
        style={solid ? undefined : { backgroundColor: 'rgba(255,255,255,0.72)', WebkitBackdropFilter: 'blur(12px)', backdropFilter: 'blur(12px)', boxShadow: '0 1px 4px rgba(0,0,0,0.06)' }}
      >
        <BackChevron />
      </button>
      <span className="truncate text-[17px] font-bold text-[#191F28] transition-opacity duration-300" style={{ opacity: solid ? 1 : 0 }}>행사 기사 작성 신청</span>
    </header>
  );
}

/**
 * 숫자 슬롯 굴림 — 자리마다 0~9 띠가 위로 돌다가 왼쪽 자리부터 차례로 멈춰 목표 숫자가 된다(261218 사장 '300 스피너 애니메이션').
 *  처음 그림은 000(서버 그림과 같음) → 화면에 붙고 0.35초 뒤 굴림. 움직임 줄이기 설정이면 바로 목표 숫자.
 */
const SPIN_ROW = 1.2; // 한 칸 높이(em) — 줄 높이와 같게 둬야 글줄과 바닥이 맞는다
function SpinNumber({ value, className = '' }: { value: string; className?: string }) {
  const [go, setGo] = useState(false);
  const [instant, setInstant] = useState(false);
  useEffect(() => {
    if (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) {
      setInstant(true);
      setGo(true);
      return;
    }
    const t = window.setTimeout(() => setGo(true), 350);
    return () => window.clearTimeout(t);
  }, []);
  return (
    <span className={className} role="text" aria-label={value} style={{ fontVariantNumeric: 'tabular-nums' }}>
      {value.split('').map((ch, i) => {
        const steps = (2 + i) * 10 + Number(ch);
        return (
          <span key={i} aria-hidden className="inline-block overflow-hidden align-top" style={{ height: `${SPIN_ROW}em`, lineHeight: `${SPIN_ROW}em` }}>
            <span
              className="block"
              style={{
                transform: `translateY(${go ? -steps * SPIN_ROW : 0}em)`,
                transition: go && !instant ? `transform ${1.5 + i * 0.4}s cubic-bezier(0.12, 0.9, 0.2, 1)` : 'none',
                willChange: 'transform',
              }}
            >
              {Array.from({ length: steps + 1 }, (_, k) => (
                <span key={k} className="block">{k % 10}</span>
              ))}
            </span>
          </span>
        );
      })}
    </span>
  );
}

/** 기사 작성 가격 — 정가 130,000원 → 프리티풀 회원가 50,000원. 할인율은 부풀리지 않게 내림(61.5% → 61%) */
const ARTICLE_LIST_PRICE = 130000;
const ARTICLE_PRICE = 50000;
const ARTICLE_DISCOUNT = Math.floor((1 - ARTICLE_PRICE / ARTICLE_LIST_PRICE) * 100);
const won = (n: number) => `${n.toLocaleString('ko-KR')}원`;

/** 줄 긋는 글자 — 화면에 붙고 잠깐 뒤 왼쪽→오른쪽으로 줄이 그어진다(움직임 줄이기면 처음부터 그어짐) */
function StrikeText({ children, label }: { children: React.ReactNode; label: string }) {
  const [go, setGo] = useState(false);
  const [instant, setInstant] = useState(false);
  useEffect(() => {
    if (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) {
      setInstant(true);
      setGo(true);
      return;
    }
    const t = window.setTimeout(() => setGo(true), 600);
    return () => window.clearTimeout(t);
  }, []);
  return (
    <span className="relative inline-block" role="text" aria-label={label}>
      <span aria-hidden>{children}</span>
      <span
        aria-hidden
        className="absolute left-[-1px] right-[-1px] top-1/2 h-[1.5px] -translate-y-1/2 rounded-full bg-current"
        style={{ transform: `translateY(-50%) scaleX(${go ? 1 : 0})`, transformOrigin: 'left center', transition: go && !instant ? 'transform 0.45s cubic-bezier(0.3, 0.7, 0.2, 1)' : 'none' }}
      />
    </span>
  );
}

/**
 * 회원가 칸 — 사장이 준 참고 사진(쇼핑 상품 상세 가격 칸) 짜임 그대로(261218 '이런 느낌으로 · 완전 똑같이'):
 *  연파랑 칸 · 왼쪽 위 파란 배지 · 오른쪽 위 밑줄 글자 링크(기사 예시로 이동) · 할인율 + 줄 그은 정가 · 큰 가격 + '회원가 ⌄'(누르면 가격 내역) · 칸 아래 아이콘 한 줄.
 */
function PriceBox() {
  const [open, setOpen] = useState(false);
  const toExamples = () => document.getElementById('article-examples')?.scrollIntoView({ behavior: 'smooth', block: 'start' });
  return (
    <div>
      <section className="rounded-[10px] bg-[#EDF4FF] px-[11px] pb-[15px] pt-[10px]">
        <div className="flex items-center justify-between gap-2">
          <span className="rounded-[4px] bg-[#3182F6] px-[7px] py-[4px] text-[13px] font-bold leading-[1.15] text-white">프리티풀 회원가 적용중</span>
          <button type="button" onClick={toExamples} className="shrink-0 text-[13.5px] font-medium text-[#8B95A1] underline decoration-[#B0B8C1] underline-offset-[3px]">
            기사 예시 보기
          </button>
        </div>
        <p className="mt-[11px] flex items-center gap-[5px] text-[16px] font-bold leading-none">
          <span className="text-[#1957C2]">{ARTICLE_DISCOUNT}%</span>
          <span className="font-medium text-[#A4ACB6]">
            <StrikeText label={`정가 ${won(ARTICLE_LIST_PRICE)}`}>{won(ARTICLE_LIST_PRICE)}</StrikeText>
          </span>
        </p>
        <button type="button" onClick={() => setOpen((v) => !v)} aria-expanded={open} className="mt-[8px] flex items-baseline gap-[7px] text-left">
          <b className="text-[26px] font-bold leading-none tracking-[-0.5px] text-[#173E8F]">{won(ARTICLE_PRICE)}</b>
          <span className="flex items-center gap-[1px] text-[16px] font-bold text-[#173E8F]">
            회원가
            <Mono name="chevron-down" color="#173E8F" size={18} style={{ transform: open ? 'rotate(180deg)' : undefined, transition: 'transform 0.2s' }} />
          </span>
        </button>
        {open && (
          <dl className="mt-3 space-y-1.5 border-t border-[#D6E4FB] pt-3 text-[13.5px]">
            <div className="flex justify-between"><dt className="text-[#6B7684]">정가</dt><dd className="text-[#4E5968]">{won(ARTICLE_LIST_PRICE)}</dd></div>
            <div className="flex justify-between"><dt className="text-[#6B7684]">프리티풀 지원</dt><dd className="font-semibold text-[#1957C2]">−{won(ARTICLE_LIST_PRICE - ARTICLE_PRICE)}</dd></div>
            <div className="flex justify-between"><dt className="font-semibold text-[#333D4B]">회원가 (기사 1건)</dt><dd className="font-bold text-[#191F28]">{won(ARTICLE_PRICE)}</dd></div>
          </dl>
        )}
      </section>
      <p className="mt-[9px] flex items-start gap-[6px] px-[2px] text-[14px] leading-[1.5] text-[#4E5968]">
        <Mono name="diamond" color="#7C83F2" size={14} style={{ marginTop: 4 }} />
        <span>프리티풀이 기사 작성 비용의 일부를 지원해 적용한 회원가입니다.</span>
      </p>
    </div>
  );
}

/** 그림 아래로 덧대는 높이 — '300개 매체' 큰 글자가 그림 아래쪽 바닥 반사 위에 겹쳐 앉는다 */
const HERO_TAIL = 24;

/** 히어로 — 그림이 화면 맨 위(상태바 뒤)부터 가장자리 끝까지, 위쪽 빈 바탕에 제목, 아래 끝(그림 위)에 '약 300개 매체로 송출'(261218 사장 '히어로 위에 텍스트 얹고 헤더 부분도 전부 이미지로' · '300개 매체 크게 하단에, 알약 풀고') */
function ArticleHero() {
  return (
    <div className="relative w-full overflow-hidden bg-white" style={{ height: `calc(var(--ft-sat) + ${HERO_H} + ${HERO_TAIL}px)` }}>
      <div className="absolute inset-x-0 top-0 bg-[#EEF1FB]" style={{ height: `calc(var(--ft-sat) + ${HERO_H})` }}>
        <img src={HERO_IMG} alt="" decoding="async" draggable={false} className="absolute inset-0 h-full w-full object-cover" style={{ objectPosition: 'center bottom' }} />
      </div>
      {/* 그림 아래 끝을 흰 바탕으로 녹여 큰 글자가 또렷하게 */}
      <div
        className="absolute inset-x-0 bottom-0"
        style={{ height: `${HERO_TAIL + 96}px`, background: 'linear-gradient(to bottom, rgba(255,255,255,0) 0%, rgba(255,255,255,0.55) 45%, #fff 92%)' }}
        aria-hidden
      />
      <div className="absolute inset-x-0 px-6" style={{ top: 'calc(var(--ft-sat) + 64px)' }}>
        <h1 className="text-[28px] font-bold leading-[1.3] tracking-[-0.6px] text-[#191F28]">행사 기사 작성 신청</h1>
        <p className="mt-1.5 text-[15.5px] font-medium leading-[1.5] text-[#4E5968]">나의 행사 경력을 언론 기사로 남겨보세요.</p>
      </div>
      <div className="absolute inset-x-0 bottom-0 px-6 pb-3">
        <p className="text-[16px] font-semibold leading-[1.4] text-[#4E5968]">기사 1건 신청 시</p>
        <p className="mt-0.5 text-[30px] font-bold tracking-[-0.6px] text-[#191F28]" style={{ lineHeight: SPIN_ROW }}>
          약 <SpinNumber value="300" className="text-[#3182F6]" />개 매체로 송출
        </p>
      </div>
    </div>
  );
}

/** 사회자 상세(모바일) 섹션 머리 — pros/[id] SectionHead(아이콘 칸 26 · 19px) 그대로 */
function PeekHead({ icon, title, className = '' }: { icon: string; title: string; className?: string }) {
  return (
    <div className={`flex items-center gap-1.5 ${className}`}>
      <span className="flex h-[26px] w-[26px] shrink-0 items-center justify-center"><img src={icon} alt="" width={24} height={24} /></span>
      <h3 className="text-[19px] font-bold leading-tight text-[#191F28]">{title}</h3>
    </div>
  );
}

/** 위·아래를 흐리게 지우는 마스크 — 가운데(언론 보도)만 또렷 */
const PEEK_FADE = 'linear-gradient(to bottom, transparent 0%, #000 20%, #000 76%, transparent 100%)';

/**
 * '프로필에 이렇게 보여요' — 사회자 상세(모바일) 화면 한 조각(261218 사장 '실제 사회자 프로필 섹션처럼, 위아래 살짝 보이고 그라데이션으로 사라지게').
 *  견본 사진 sample-mc.webp = 히어로 그림(GPT) 속 사회자 얼굴을 자른 것(실존 인물 아님).
 *  흰 칸 + 10px 회색 띠(SECTION_GAP) 짜임 그대로: 위 = 서비스 설명 끝자락 · 가운데 = 언론 보도(ArticleLinkCard 같은 부품) · 아래 = 사회자 정보 첫머리.
 *  누르지 못하는 그림(aria-hidden).
 */
function ProfilePeek() {
  return (
    <div
      aria-hidden
      className="pointer-events-none mt-4 select-none overflow-hidden bg-[#F2F4F6]"
      style={{ WebkitMaskImage: PEEK_FADE, maskImage: PEEK_FADE }}
    >
      <div className="bg-white px-5 pb-6 pt-3">
        <p className="text-[14px] leading-[1.75] text-[#4E5968]">격식 있는 기업 행사부터 따뜻한 결혼식까지, 두 분의 이야기를 담아 진행합니다. 사전 미팅으로 순서와 멘트를 함께 맞춰 드려요.</p>
      </div>
      <div className="mt-[10px] bg-white px-5 py-6">
        <PeekHead icon="/icons/pro-detail/notice.svg" title="언론 보도" className="mb-4" />
        <ArticleLinkCard link={PROFILE_SAMPLE} />
      </div>
      <div className="mt-[10px] bg-white px-5 pb-5 pt-6">
        <PeekHead icon="/icons/pro-detail/mic.svg" title="사회자 정보" className="mb-5" />
        <div className="flex items-center gap-4">
          <img src="/images/article-request/sample-mc.webp" alt="" className="h-[60px] w-[60px] rounded-[14px] bg-[#F2F4F6] object-cover" />
          <div className="min-w-0 flex-1">
            <p className="text-[15px] font-bold text-[#191F28]">김프리</p>
            <p className="mt-0.5 flex items-center gap-1 text-[12px]">
              <svg width="12" height="12" viewBox="0 0 24 24" aria-hidden><path d="M12 2.8l2.7 5.6 6.1.8-4.5 4.2 1.1 6.1L12 16.6l-5.4 2.9 1.1-6.1-4.5-4.2 6.1-.8z" fill="#FFC342" /></svg>
              <b className="font-bold text-[#191F28]">5.0</b>
              <span className="text-[#8B95A1]">(128)</span>
            </p>
          </div>
        </div>
      </div>
    </div>
  );
}

/** 토스 흑백 아이콘(public/icons/mono) — 모양만 따서 원하는 색으로 칠한다 */
function Mono({ name, color = 'currentColor', size = 20, style }: { name: string; color?: string; size?: number; style?: CSSProperties }) {
  const url = `url(/icons/mono/${name}.svg)`;
  return (
    <span
      aria-hidden
      className="inline-block shrink-0"
      style={{
        width: size, height: size, backgroundColor: color,
        WebkitMaskImage: url, maskImage: url,
        WebkitMaskSize: 'contain', maskSize: 'contain',
        WebkitMaskRepeat: 'no-repeat', maskRepeat: 'no-repeat',
        WebkitMaskPosition: 'center', maskPosition: 'center',
        ...style,
      }}
    />
  );
}

/** 사진 아래를 카드 색으로 녹이는 마스크(홈 사회자 카드 PRO_CARD_FADE 와 같은 값) */
const CARD_FADE = 'linear-gradient(to bottom, #000 0%, #000 58%, rgba(0,0,0,.4) 82%, transparent 100%)';
const GLASS: CSSProperties = { backgroundColor: 'rgba(0, 0, 0, 0.36)', WebkitBackdropFilter: 'blur(10px) saturate(140%)', backdropFilter: 'blur(10px) saturate(140%)', boxShadow: 'inset 0 0 0 0.5px rgba(255, 255, 255, 0.18)' };

/** '기사 보기' 칩 색 — 카드 색상 그대로(261218 사장 '기사보기 버튼도 각 카드에 색상 맞춰서'):
 *  바탕 = 카드 테두리 색(바탕보다 한 단계 진함) · 글씨·아이콘 = 같은 색상의 진한 색. 회색 카드는 슬레이트. */
function chipColors(tone: ImageTone | null): { bg: string; fg: string } {
  const m = tone && /hsl\((\d+(?:\.\d+)?),\s*(\d+(?:\.\d+)?)%,\s*(\d+(?:\.\d+)?)%\)/.exec(tone.line);
  if (!tone || !m) return { bg: 'rgba(255,255,255,0.6)', fg: '#333D4B' };
  const h = Number(m[1]);
  const sat = Number(m[2]) / 100;
  const fgSat = sat < 0.16 ? 0.12 : Math.min(0.62, sat + 0.22);
  return { bg: tone.line, fg: `hsl(${Math.round(h)}, ${Math.round(fgSat * 100)}%, 30%)` };
}

/** 기사 작성 예시 카드 — 홈 사회자 카드(main/page ProCard) 짜임: 4:5 사진 · 사진에서 뽑은 색 바탕 · 유리 배지(매체) · 이름 17 · 제목 두 줄 · 흰 반투명 칩(기사 보기 + 바로가기) */
function ArticleExampleCard({ ex, index }: { ex: (typeof EXAMPLES)[number]; index: number }) {
  const tone = useImageTone(ex.thumb);
  const sub = tone?.sub || '#6B7684';
  const chip = chipColors(tone);
  return (
    <a
      href={ex.url}
      target="_blank"
      rel="noopener noreferrer"
      data-article-example
      aria-label={`${ex.name} — ${ex.site} 기사 열기`}
      className="card-press block h-full overflow-hidden rounded-[20px] border no-underline opacity-0 animate-fade-in"
      style={{
        backgroundColor: tone?.bg || '#F2F4F6',
        borderColor: tone?.line || '#EAEDF0',
        transition: 'background-color .5s ease, border-color .5s ease',
        animationDelay: `${index * 60}ms`,
        animationFillMode: 'forwards',
        WebkitTapHighlightColor: 'transparent',
      }}
    >
      <div className="relative" style={{ aspectRatio: '4 / 5' }}>
        <img
          src={ex.thumb}
          alt=""
          loading="lazy"
          decoding="async"
          draggable={false}
          className="h-full w-full object-cover"
          style={{ objectPosition: 'center 30%', WebkitMaskImage: CARD_FADE, maskImage: CARD_FADE }}
        />
        <span className="absolute left-2 top-2 block h-[26px] max-w-[calc(100%-16px)] truncate rounded-[8px] px-2 text-[12px] font-bold leading-[26px] tracking-[-0.2px] text-white" style={GLASS}>
          {ex.site}
        </span>
      </div>
      <div className="relative -mt-3 px-3 pb-3.5">
        <p className="break-keep text-[17px] font-bold leading-[1.4] tracking-[-0.4px] text-[#191F28]">{ex.name}</p>
        <p className="mt-1 line-clamp-2 break-all text-[13px] leading-[1.55] tracking-[-0.2px]" style={{ color: sub }}>{ex.title}</p>
        <div className="mt-2.5 flex">
          <span className="flex h-[26px] items-center gap-1 whitespace-nowrap rounded-[8px] px-2 text-[12.5px] font-semibold tracking-[-0.2px]" style={{ backgroundColor: chip.bg, color: chip.fg, transition: 'background-color .5s ease, color .5s ease' }}>
            기사 보기
            <Mono name="open" color={chip.fg} size={13} />
          </span>
        </div>
      </div>
    </a>
  );
}

/** 안드 앱(웹뷰)은 파일 받기가 없다 — intent:// 로 기본 브라우저(크롬)에 넘긴다. 그 밖(웹·iOS 앱)은 <a download> 그대로 */
function openOnAndroidApp(e: MouseEvent<HTMLAnchorElement>) {
  if (typeof window === 'undefined' || !(window as unknown as { Android?: unknown }).Android) return;
  e.preventDefault();
  const u = new URL(e.currentTarget.getAttribute('href') || '/', window.location.origin);
  window.location.href = `intent://${u.host}${u.pathname}${u.search}#Intent;scheme=https;action=android.intent.action.VIEW;end`;
}

/** 글 복사 — 앱 웹뷰에서 clipboard 가 막히면 옛 방식(execCommand)으로 */
async function copyText(text: string) {
  try {
    if (navigator.clipboard?.writeText) { await navigator.clipboard.writeText(text); return true; }
  } catch { /* 아래 옛 방식 */ }
  try {
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.setAttribute('readonly', '');
    ta.style.cssText = 'position:fixed;top:-1000px;opacity:0';
    document.body.appendChild(ta);
    ta.select();
    ta.setSelectionRange(0, text.length);
    const ok = document.execCommand('copy');
    document.body.removeChild(ta);
    return ok;
  } catch { return false; }
}

export default function ArticleRequestPage() {
  useEffect(() => { window.scrollTo(0, 0); }, []);
  // 양식은 '관계자 외 배포 금지' — 사회자·관리자 계정에만 받기 단추
  const role = useAuthStore((s) => s.user?.role);
  const canDownload = role === 'pro' || role === 'admin';
  const [copied, setCopied] = useState(false);

  const copyEmail = async () => {
    if (!(await copyText(ARTICLE_EMAIL))) return;
    setCopied(true);
    window.setTimeout(() => setCopied(false), 1600);
  };

  return (
    <div className="mx-auto min-h-screen max-w-lg bg-white pb-12" style={{ letterSpacing: '-0.02em' }}>
      <HeroHeader />
      <ArticleHero />

      {/* 좌우 여백 16(261218 사장 '좌우 마진 줄여줘') — 카드는 16, 글줄은 px-2 로 큰 제목(24)과 줄 맞춤 */}
      <div className="qd-body space-y-3 px-4 pt-1" onClickCapture={handleAppLinkClick}>
        <PriceBox />

        {/* STEP 1 · STEP 2 */}
        <section className={`${MY_CARD} p-5`}>
          <p className="text-[14px] font-bold text-[#3182F6]">STEP 1</p>
          <h2 className="mt-0.5 text-[18px] font-bold text-[#191F28]">신청 양식 다운로드</h2>
          <p className="mt-1 text-[14.5px] leading-[1.55] text-[#4E5968]">안내사항에 따라 신청 양식을 작성해 주세요.</p>
          {canDownload ? (
            <a href={ARTICLE_FORM_URL} download={ARTICLE_FORM_NAME} onClick={openOnAndroidApp} data-article-form className="qd-cta mt-4 no-underline" style={{ height: 52 }}>
              <Mono name="download" color="#fff" size={20} />
              신청 양식 다운로드
            </a>
          ) : (
            <span className="qd-cta mt-4" style={{ height: 52, background: '#F2F4F6', color: '#8B95A1', cursor: 'default' }}>사회자 계정으로 받을 수 있어요</span>
          )}

          <div className="my-5 h-px bg-[#F2F4F6]" />

          <p className="text-[14px] font-bold text-[#3182F6]">STEP 2</p>
          <h2 className="mt-0.5 text-[18px] font-bold text-[#191F28]">자료 제출</h2>
          <p className="mt-1 text-[14.5px] leading-[1.55] text-[#4E5968]">작성한 양식을 담당자에게 이메일로 보내면<br />신청 완료!</p>
          <div className="mt-3 flex items-center gap-2 rounded-[14px] bg-[#F9FAFB] py-2 pl-3.5 pr-2">
            <a href={`mailto:${ARTICLE_EMAIL}`} className="min-w-0 flex-1 truncate text-[15px] font-semibold text-[#333D4B] no-underline">{ARTICLE_EMAIL}</a>
            <button
              type="button"
              onClick={copyEmail}
              className="flex shrink-0 items-center gap-1 rounded-[10px] bg-white px-2.5 py-1.5 text-[13px] font-semibold text-[#4E5968] shadow-[0_0_0_1px_#E5E8EB] active:bg-[#F2F4F6]"
            >
              <Mono name="copy" color={copied ? '#3182F6' : '#8B95A1'} size={14} />
              <span className={copied ? 'text-[#3182F6]' : undefined}>{copied ? '복사됨' : '복사'}</span>
            </button>
          </div>
        </section>

        {/* 프로필 미리보기 — 사회자 상세 '언론 보도'와 같은 카드 */}
        <section className="rounded-[16px] bg-[#F2F7FF] p-5">
          <div className="flex items-start gap-2.5">
            <Mono name="bulb" color="#3182F6" size={24} style={{ marginTop: 1 }} />
            <div className="min-w-0">
              <h2 className="text-[17px] font-bold text-[#191F28]">내 프로필을 더 돋보이게!</h2>
              <p className="mt-0.5 text-[14px] leading-[1.5] text-[#4E5968]">기사 링크를 등록하면 프로필에 이렇게 보여요.</p>
            </div>
          </div>
          <ProfilePeek />
          <Link href="/my/pro-edit#pe-press" className="mt-3 flex items-center gap-1 rounded-[12px] px-1 py-1.5 text-[15px] font-semibold text-[#3182F6] no-underline active:opacity-70">
            프로필 수정 → 언론 기사 → 링크 추가
            <svg width="16" height="16" viewBox="0 0 24 24" fill="none" aria-hidden className="ml-auto shrink-0"><path d="M9 5l7 7-7 7" stroke="#3182F6" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" /></svg>
          </Link>
        </section>

        {/* 기사 작성 예시 — 홈 사회자 카드(사진 색 카드)와 같은 짜임, 2열 · 누르면 기사(새 창) */}
        <section id="article-examples" className="pt-4" style={{ scrollMarginTop: 'calc(var(--ft-sat) + 64px)' }}>
          <div className="flex items-center gap-2 px-2">
            <Mono name="news" color="#3182F6" size={22} />
            <h2 className="text-[18px] font-bold text-[#191F28]">기사 작성 예시</h2>
          </div>
          <div className="mt-3 grid grid-cols-2 gap-2">
            {EXAMPLES.map((ex, i) => <ArticleExampleCard key={ex.url} ex={ex} index={i} />)}
          </div>
        </section>

        {/* 문의 */}
        <div className="px-2 pt-2 text-[13px] leading-[1.6] text-[#8B95A1]">
          <p>기사 작성 문의 · 네오크리에이터포스트 언론국</p>
          <a href={`mailto:${ARTICLE_EMAIL}`} className="text-[#6B7684] no-underline">{ARTICLE_EMAIL}</a>
        </div>
      </div>
    </div>
  );
}
