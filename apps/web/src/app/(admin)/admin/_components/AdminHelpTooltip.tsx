'use client';

import { useCallback, useEffect, useId, useRef, useState, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { HelpCircle } from '@/app/(admin)/admin/_components/admin-icons';

export const ADMIN_TERM_TOOLTIPS: Record<string, string> = {
  CTR: 'Click Through Rate. 노출 또는 조회 이후 실제 클릭이나 진입으로 이어진 비율입니다.',
  'CTR · 전환율': '조회, 클릭, 요청, 결제처럼 사용자가 다음 행동으로 넘어가는 비율 지표입니다.',
  '채팅 진입 CTR': '프로필 조회 수 대비 채팅방 진입으로 이어진 비율입니다.',
  '요청 열람률': '사회자에게 전달된 요청 중 사회자가 실제로 열람한 비율입니다.',
  '요청 응답률': '사회자에게 전달된 요청 중 답변이나 견적 응답이 발생한 비율입니다.',
  '견적 결제전환': '사회자가 보낸 견적 중 실제 결제까지 이어진 비율입니다.',
  '결제 성공률': '생성된 결제 시도 중 완료 상태로 처리된 비율입니다.',
  '리뷰 작성률': '완료된 결제나 행사 이후 실제 리뷰 작성으로 이어진 비율입니다.',
  '푸시 발송률': '생성된 알림 중 푸시 메시지로 발송된 비율입니다.',
  '핵심 비율': '서비스 운영에서 중요한 클릭, 요청, 결제, 리뷰 전환율을 모아 본 영역입니다.',
  '전환 퍼널': '프로필 조회부터 요청, 채팅, 견적, 결제까지 이어지는 단계별 흐름입니다.',
  퍼널: '사용자가 목표 행동까지 이동하는 단계를 순서대로 나눈 분석 구조입니다.',
  '역할 분포': '전체 계정을 고객, 사회자, 업체, 관리자 역할별로 나눈 현황입니다.',
  '프로필 조회': '사용자가 사회자 또는 파트너 상세 프로필을 본 횟수입니다.',
  전달: '사용자 요청이 사회자에게 배정되거나 발송된 상태입니다.',
  열람: '사회자가 전달받은 요청 내용을 확인한 상태입니다.',
  응답: '사회자가 요청에 답변하거나 견적을 보낸 상태입니다.',
  에스크로: '결제 금액을 바로 지급하지 않고 거래 완료 전까지 보관하는 결제 보호 상태입니다.',
  정산: '결제 금액에서 수수료와 취소분 등을 반영해 사회자에게 지급 처리하는 과정입니다.',
  '정산 관리': '결제 완료 건을 기준으로 사회자에게 지급할 금액과 상태를 관리합니다.',
  '정산 대기': '아직 사회자에게 지급 완료 처리되지 않은 정산 건입니다.',
  '정산 완료': '사회자 지급 완료로 처리된 정산 건입니다.',
  '정산 대기 건수': '지급 처리가 남아 있는 정산 항목의 개수입니다.',
  '정산 대기 금액': '지급 처리가 남아 있는 정산 항목의 총 금액입니다.',
  '정산 완료 건수': '지급 완료로 처리된 정산 항목의 개수입니다.',
  '정산 완료 금액': '지급 완료로 처리된 정산 항목의 총 금액입니다.',
  정산액: '결제 금액에서 플랫폼 수수료 등을 제외하고 사회자에게 지급될 금액입니다.',
  플랫폼수수료: '서비스 운영사가 결제 금액에서 수취하는 수수료입니다.',
  PG: 'Payment Gateway. 카드, 간편결제 등 결제를 중계하는 결제대행사입니다.',
  PG수수료: '결제대행사 이용으로 발생하는 결제 처리 수수료입니다.',
  공급가액: '부가세를 제외한 거래 기준 금액입니다.',
  부가세: '거래 금액에 포함되거나 별도로 계산되는 세금입니다.',
  '푸시 토큰': '기기별 푸시 알림 발송을 위해 저장되는 식별값입니다.',
  '푸시 발송': '앱 또는 웹 푸시 알림이 실제 발송된 건수입니다.',
  '읽지 않음': '사용자가 아직 확인하지 않은 알림 건수입니다.',
  가입기기: '회원가입 시 감지된 플랫폼입니다. iOS, Android, Web 등을 구분합니다.',
  권한: '유저 역할입니다. general, pro, business, admin 같은 접근 권한을 뜻합니다.',
  프로프로필: '일반 유저 계정과 연결된 사회자 프로필의 생성 및 승인 상태입니다.',
  '프로필상태': '사회자 프로필이 작성중, 승인대기, 승인, 반려, 중지 중 어디에 있는지 나타냅니다.',
  추천: '홈 또는 목록에서 추천 사회자로 우선 노출하는 설정입니다.',
  '추천 노출': '켜면 관리자 지정 추천 영역에 사회자가 노출됩니다.',
  '프라임 사회자': '켜면 프라임 사회자예요 — 퀵매칭 첫 화면에 나오고, 프라임 사회자에게 간 퀵매칭 신청에만 고객 번호가 공개되며, 자동으로 채팅방이 열릴 때 먼저 잡혀요.',
  '퀵매칭 노출': '켜면 퀵매칭 첫 화면(프라임 사회자)에 나와요. 프라임 사회자에게 간 퀵매칭 신청에만 고객 번호가 공개돼요.',
  로고: '파트너스 또는 제휴 로고 노출 여부입니다.',
  '파트너로고 노출': '켜면 사회자 프로필에 파트너 로고를 노출합니다.',
  노출: '켜면 사용자 화면에 보이고, 끄면 관리자에서만 관리됩니다.',
  활성: '켜면 서비스 화면이나 선택지에 사용되고, 끄면 숨김 상태로 둡니다.',
  planKey: '플랜을 코드에서 구분하는 영문 식별자입니다. 예: basic, premium',
  플랜키: '플랜을 코드에서 구분하는 영문 식별자입니다. 예: basic, premium',
  '새 플랜 추가 (planKey)': '새 서비스 플랜의 고유 식별자를 먼저 입력해 템플릿을 생성합니다.',
  '기본 가격': '프로가 해당 플랜을 등록할 때 기본으로 제안되는 가격입니다.',
  '기본 가격 (원)': '프로가 해당 플랜을 등록할 때 기본으로 제안되는 원화 가격입니다.',
  '포함 항목': '플랜 가격에 포함되는 서비스 구성 목록입니다.',
  '노출 순서': '배너나 항목이 먼저 보이는 순서입니다. 숫자가 작을수록 앞에 배치됩니다.',
  '클릭 시 이동 URL': '배너를 눌렀을 때 이동할 앱 내부 경로나 외부 주소입니다.',
  '배경색': '이미지가 비거나 여백이 생길 때 보이는 배너 배경 색상입니다.',
  '배경색 (선택)': '이미지가 비거나 여백이 생길 때 보이는 배너 배경 색상입니다.',
  '이미지 URL': '배너에 표시할 이미지의 경로나 외부 이미지 주소입니다.',
  '비즈 프로필': '웨딩파트너 업체가 사용자에게 노출되는 공개 프로필 정보입니다.',
  '사회자/전달': '예약에 연결된 사회자 또는 요청을 전달받은 사회자 현황입니다.',
  결제상태: '예약과 연결된 결제 건의 현재 처리 상태입니다.',
  문의유형: '비즈 문의가 어떤 목적이나 카테고리로 접수되었는지 나타냅니다.',
  '관리자 메모': '운영자가 문의 처리 상황이나 후속 조치를 내부적으로 기록하는 메모입니다.',
  '관리자메모': '운영자가 문의 처리 상황이나 후속 조치를 내부적으로 기록하는 메모입니다.',
  익명: '켜면 사용자 화면에서 리뷰 작성자 이름을 숨깁니다.',
  구분: '리뷰가 실제 유저 작성인지, 관리자 수동 등록인지 구분합니다.',
  '리뷰 작성일': '리뷰가 사용자 화면에서 작성된 것으로 표시될 날짜와 시간입니다.',
  slug: '공개 URL에 쓰이는 영문 식별자입니다. 예: /terms/privacy',
  버전: '약관 문서의 개정 버전입니다. 변경 이력을 구분할 때 사용합니다.',
  시행일: '약관이나 정책이 실제 효력을 갖기 시작하는 날짜입니다.',
  '표시 순서': '목록에서 먼저 보여줄 순서를 정하는 숫자입니다. 작을수록 위에 표시됩니다.',
  '공개 게시': '켜면 사용자 약관 페이지에 노출되고, 끄면 관리자에서만 보입니다.',
  HTML: '공개 페이지에 렌더링될 마크업 코드입니다. h2, p, table 등을 사용할 수 있습니다.',
  'HTML 에디터': '약관 본문을 HTML 코드로 직접 수정하는 입력 영역입니다.',
  '공개 페이지': '사용자에게 실제로 노출되는 약관 상세 화면입니다.',
  ID: '데이터를 구분하기 위해 시스템이 부여한 고유 식별자입니다.',
  상태: '현재 처리 단계나 운영 상태를 나타냅니다.',
  '요청 상태': '의뢰 요청이 진행, 매칭, 취소, 만료 중 어디에 있는지 나타냅니다.',
  '견적 상태': '사회자 견적이 대기, 수락, 결제, 취소, 환불, 만료 중 어디에 있는지 나타냅니다.',
  '결제 상태': '결제 건이 완료, 대기, 에스크로, 정산, 환불, 실패 중 어디에 있는지 나타냅니다.',
  '정산 상태': '정산 건이 대기, 완료, 취소 중 어디에 있는지 나타냅니다.',
  '사회자 상태': '사회자 프로필이 승인, 대기, 작성중, 반려, 정지 중 어디에 있는지 나타냅니다.',
  '웨딩파트너 상태': '웨딩파트너 프로필이 승인, 대기, 작성중, 반려 중 어디에 있는지 나타냅니다.',
  결제ID: '결제 데이터를 구분하는 고유 식별자입니다.',
  정산ID: '정산 데이터를 구분하는 고유 식별자입니다.',
  조회: '프로필이나 상세 화면이 열린 횟수입니다.',
  매출: '결제 완료를 기준으로 집계한 금액입니다.',
  조회기간: '목록이나 지표를 집계할 날짜 범위입니다. 시작일과 종료일을 기준으로 필터링합니다.',
  '승인 상태 · 랭킹': '사회자 승인 현황과 조회수, 매출 기준 순위를 함께 보는 영역입니다.',
  '견적 · 결제 · 정산': '견적 생성부터 결제, 사회자 지급까지의 거래 흐름입니다.',
  '프로필 · 채팅 · 알림': '사용자 활동을 프로필 조회, 채팅, 알림 기준으로 모아 본 지표입니다.',
};

function findTooltip(term: string) {
  const trimmed = term.trim();
  return ADMIN_TERM_TOOLTIPS[trimmed] || ADMIN_TERM_TOOLTIPS[trimmed.toLowerCase()] || null;
}

const TIP_W = 240;

/** 도움말 '?' — 말풍선은 body 포털에 fixed 로 띄운다(261005 사장 '횡스크롤하면 표가 짤리는 느낌').
 *  예전엔 표 머리 칸 안에 투명한 240px 말풍선을 absolute 로 늘 깔아 둬서, 안 보여도 표 가로 스크롤 칸(overflow-x)을
 *  표보다 넓혔다 → 스크롤하면 표가 왼쪽으로 밀려나고 오른쪽에 빈 띠, 마지막 칸이 끝에 안 닿았다. 펼쳐도 스크롤 칸에 잘렸다.
 *  이제 숨을 땐 DOM 에 없고, 보일 땐 화면 기준으로 떠서 어떤 스크롤 칸에도 안 걸린다. */
export function AdminHelpTooltip({
  label,
  description,
  className = '',
}: {
  label: string;
  description: string;
  className?: string;
}) {
  const tipId = useId();
  const anchorRef = useRef<HTMLSpanElement>(null);
  const [pos, setPos] = useState<{ left: number; top?: number; bottom?: number } | null>(null);
  const [shown, setShown] = useState(false);

  const open = useCallback(() => {
    const el = anchorRef.current;
    if (!el) return;
    const r = el.getBoundingClientRect();
    const vw = window.innerWidth;
    const left = Math.min(Math.max(8, r.left + r.width / 2 - TIP_W / 2), Math.max(8, vw - TIP_W - 8));
    // 아래 자리가 모자라면(화면 아래 120px 안) 위로 띄운다
    if (window.innerHeight - r.bottom < 120 && r.top > 120) setPos({ left, bottom: window.innerHeight - r.top + 8 });
    else setPos({ left, top: r.bottom + 8 });
  }, []);
  const close = useCallback(() => { setShown(false); setPos(null); }, []);

  // 뜬 다음 프레임에 투명도 전환(스르르) · 스크롤·크기 바뀌면 닫는다(fixed 라 따라가지 않으니)
  useEffect(() => {
    if (!pos) return;
    const raf = requestAnimationFrame(() => setShown(true));
    window.addEventListener('scroll', close, true);
    window.addEventListener('resize', close);
    return () => {
      cancelAnimationFrame(raf);
      window.removeEventListener('scroll', close, true);
      window.removeEventListener('resize', close);
    };
  }, [pos, close]);

  return (
    <span
      ref={anchorRef}
      tabIndex={0}
      aria-label={`${label} 도움말`}
      aria-describedby={pos ? tipId : undefined}
      onMouseEnter={open}
      onMouseLeave={close}
      onFocus={open}
      onBlur={close}
      onKeyDown={(e) => { if (e.key === 'Escape') close(); }}
      className={`relative inline-flex h-4 w-4 shrink-0 cursor-help items-center justify-center align-middle text-[#8B95A1] outline-none focus-visible:rounded-full focus-visible:ring-2 focus-visible:ring-[#3182F6]/40 ${className}`}
    >
      <HelpCircle size={14} strokeWidth={2.2} aria-hidden="true" />
      {pos && typeof document !== 'undefined' && createPortal(
        <span
          id={tipId}
          role="tooltip"
          style={{ position: 'fixed', left: pos.left, top: pos.top, bottom: pos.bottom, width: TIP_W, zIndex: 80 }}
          className={`pointer-events-none rounded-xl bg-[#191F28] px-3 py-2 text-left text-[12px] font-normal leading-[1.55] tracking-normal text-white shadow-[0_12px_28px_rgba(15,23,42,0.22)] ring-1 ring-white/10 transition-[opacity,transform] duration-150 ${shown ? 'translate-y-0 opacity-100' : '-translate-y-1 opacity-0'}`}
        >
          {description}
        </span>,
        document.body,
      )}
    </span>
  );
}

export function AdminTerm({
  term,
  children,
  description,
  className = '',
}: {
  term: string;
  children?: ReactNode;
  description?: string;
  className?: string;
}) {
  const tooltip = description || findTooltip(term);

  return (
    <span className={`inline-flex items-center gap-1.5 align-middle ${className}`}>
      <span>{children ?? term}</span>
      {tooltip && <AdminHelpTooltip label={term} description={tooltip} />}
    </span>
  );
}
