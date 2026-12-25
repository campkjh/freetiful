'use client';

/* 거래 화면(결제 · 정산 · 채팅 · 리뷰 · 홈)이 같이 쓰는 칸 — 누가 · 어떤 행사를 언제 어디서
 * (261004 사장 '정산내역에 어디서 어떤 고객과 행사' · '결제조회도 정산내역이랑 동일하게') */
import type { ReactNode } from 'react';
import { daysBetween, formatEventWhen, formatPhone, kstToday, type AdminEvent } from '../adminEvent';
import { Info, Tag, Tel } from './bits';

export function Dday({ date }: { date?: string | null }) {
  if (!date) return null;
  const left = daysBetween(kstToday(), date);
  return <span className={`ad3-dday ${left < 0 ? 'past' : left === 0 ? 'today' : ''}`}>{left < 0 ? '끝남' : left === 0 ? '오늘' : `D-${left}`}</span>;
}

/** 사회자(굵게) / 고객 · 전화 */
export function PartyCell({ pro, customer, phone, sm }: { pro?: string | null; customer?: string | null; phone?: string | null; sm?: ReactNode }) {
  return (
    <>
      <span className="ad3-c1 b">{pro || '—'}</span>
      <span className="ad3-c2">고객 {customer || '—'}{phone && <> · <Tel phone={phone} /></>}</span>
      {sm != null && <span className="ad3-only"><span className="ad3-c2">{sm}</span></span>}
    </>
  );
}

/** 종류 · 행사 이름 / 일시 · D-day · 장소 */
export function EventCell({ ev }: { ev?: AdminEvent | null }) {
  const when = formatEventWhen(ev?.date, ev?.time);
  if (!ev?.title && !when && !ev?.location) return <span className="ad3-c2" style={{ margin: 0 }}>행사 정보 없음</span>;
  return (
    <>
      <span className="ad3-inline" title={ev?.title || undefined}>
        {ev?.kind && <Tag sm tone="blue">{ev.kind}</Tag>}
        <span className="ad3-c1">{ev?.title || '이름 없는 행사'}</span>
      </span>
      <span className="ad3-c2" title={[when, ev?.location].filter(Boolean).join(' · ')}>
        {when}{ev?.date && <Dday date={ev.date} />}{ev?.location && <>{when && ' · '}{ev.location}</>}
      </span>
    </>
  );
}

/** 상세 판의 행사 줄들 */
export function EventInfo({ ev }: { ev?: AdminEvent | null }) {
  const when = formatEventWhen(ev?.date, ev?.time);
  if (!ev?.title && !ev?.kind && !when && !ev?.location) return <p className="ad3-c2" style={{ margin: 0 }}>아직 행사 정보가 없어요</p>;
  return (
    <Info
      rows={[
        ['행사', ev?.title || '이름 없는 행사'],
        ['종류', ev?.kind],
        ['일시', when && <>{when}<Dday date={ev?.date} /></>],
        ['장소', ev?.location],
      ]}
    />
  );
}

/** 상세 판의 사람 줄들 */
export function PartyInfo({ pro, customer, phone, more }: { pro?: string | null; customer?: string | null; phone?: string | null; more?: Array<[ReactNode, ReactNode] | null | false | undefined> }) {
  return (
    <Info
      rows={[
        ['사회자', pro || '—'],
        ['고객', customer || '—'],
        ['고객 연락처', phone ? <Tel phone={phone}>{formatPhone(phone)}</Tel> : null],
        ...(more || []),
      ]}
    />
  );
}
