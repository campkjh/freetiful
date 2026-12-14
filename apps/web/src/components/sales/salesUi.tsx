'use client';

/**
 * 플래너 판매 제휴(261214) 링크 화면 3개(플래너 /planner · 고객 결제 /pay · 업체 /partner) 공용 — 토스 톤(흰 바탕 · #191F28 · 파랑 #3182F6 · 버튼 56/r16/17).
 * 글자 굵기 최대 700(프리티풀 규칙).
 */
import type { ReactNode } from 'react';

export const won = (n: number) => `${Math.round(n || 0).toLocaleString('ko-KR')}원`;

const WD = ['일', '월', '화', '수', '목', '금', '토'];
/** '2027-03-14' → '2027년 3월 14일 (일)' */
export function dateLabel(d: string | null | undefined, withYear = true): string {
  if (!d) return '';
  const m = /^(\d{4})-(\d{2})-(\d{2})/.exec(d);
  if (!m) return d;
  const t = new Date(Date.UTC(Number(m[1]), Number(m[2]) - 1, Number(m[3])));
  return `${withYear ? `${m[1]}년 ` : ''}${Number(m[2])}월 ${Number(m[3])}일 (${WD[t.getUTCDay()]})`;
}
/** '13:30' → '오후 1시 30분' */
export function timeLabel(t: string | null | undefined): string {
  if (!t) return '';
  const m = /^(\d{2}):(\d{2})$/.exec(t);
  if (!m) return t;
  const h = Number(m[1]);
  const mi = Number(m[2]);
  return `${h < 12 ? '오전' : '오후'} ${h % 12 === 0 ? 12 : h % 12}시${mi ? ` ${mi}분` : ''}`;
}
/** ISO → 'M월 D일 HH:MM'(KST) */
export function kstShort(iso: string | null | undefined): string {
  if (!iso) return '';
  const t = new Date(new Date(iso).getTime() + 9 * 3600 * 1000);
  return `${t.getUTCMonth() + 1}월 ${t.getUTCDate()}일 ${String(t.getUTCHours()).padStart(2, '0')}:${String(t.getUTCMinutes()).padStart(2, '0')}`;
}
export const monthLabel = (m: string) => { const [y, mo] = m.split('-'); return `${y}년 ${Number(mo)}월`; };
export function shiftMonth(m: string, d: number): string {
  const [y, mo] = m.split('-').map(Number);
  const t = new Date(Date.UTC(y, mo - 1 + d, 1));
  return `${t.getUTCFullYear()}-${String(t.getUTCMonth() + 1).padStart(2, '0')}`;
}

export type SalesStatus = 'sent' | 'waiting_for_deposit' | 'paid' | 'cancelled' | 'refunded';
export function statusView(s: string, refundAmount = 0): { label: string; tone: 'gray' | 'orange' | 'blue' | 'green' | 'red' } {
  if (s === 'paid' && refundAmount > 0) return { label: '부분 환불', tone: 'red' };
  switch (s) {
    case 'sent': return { label: '입금 전', tone: 'orange' };
    case 'waiting_for_deposit': return { label: '입금 대기', tone: 'orange' };
    case 'paid': return { label: '입금 확인', tone: 'green' };
    case 'cancelled': return { label: '취소', tone: 'gray' };
    case 'refunded': return { label: '환불', tone: 'red' };
    default: return { label: s, tone: 'gray' };
  }
}
export const ASSIGN_LABEL: Record<string, string> = { waiting: '사회자 배정 전', assigned: '사회자 배정', confirmed: '사회자 확정', done: '본식 완료' };

export function Badge({ tone, children }: { tone: 'gray' | 'orange' | 'blue' | 'green' | 'red'; children: ReactNode }) {
  return <span className={`sl-badge ${tone}`}>{children}</span>;
}

/** 링크 복사 — 안 되면 직접 고르게 prompt 대신 false */
export async function copyText(text: string): Promise<boolean> {
  try {
    await navigator.clipboard.writeText(text);
    return true;
  } catch {
    try {
      const ta = document.createElement('textarea');
      ta.value = text;
      ta.style.position = 'fixed';
      ta.style.opacity = '0';
      document.body.appendChild(ta);
      ta.select();
      const ok = document.execCommand('copy');
      document.body.removeChild(ta);
      return ok;
    } catch {
      return false;
    }
  }
}

/** 공유 시트(폰) — 없으면 복사 */
export async function shareLink(url: string, title: string, text: string): Promise<'shared' | 'copied' | 'failed'> {
  if (typeof navigator !== 'undefined' && (navigator as any).share) {
    try {
      await (navigator as any).share({ title, text, url });
      return 'shared';
    } catch (e: any) {
      if (e?.name === 'AbortError') return 'failed';
    }
  }
  return (await copyText(url)) ? 'copied' : 'failed';
}

export const SALES_CSS = `
.sl-root { min-height: 100dvh; background: #F4F6FA; color: #191F28; letter-spacing: -0.02em; font-family: 'Pretendard Variable', Pretendard, -apple-system, BlinkMacSystemFont, system-ui, sans-serif; }
.sl-root.white { background: #FFFFFF; }
.sl-page { max-width: 560px; margin: 0 auto; padding: calc(env(safe-area-inset-top, 0px) + 20px) 20px calc(env(safe-area-inset-bottom, 0px) + 40px); }
.sl-root b, .sl-root strong { font-weight: 700; }
.sl-eyebrow { font-size: 14px; font-weight: 600; color: #3182F6; }
.sl-h1 { margin-top: 6px; font-size: 24px; line-height: 1.35; font-weight: 700; color: #191F28; }
.sl-sub { margin-top: 6px; font-size: 15px; line-height: 1.55; color: #6B7684; }
.sl-card { background: #FFFFFF; border-radius: 20px; padding: 20px; }
.sl-card + .sl-card { margin-top: 12px; }
.sl-sec { margin-top: 22px; }
.sl-sec-title { font-size: 17px; font-weight: 700; color: #191F28; margin: 0 4px 10px; display: flex; align-items: center; justify-content: space-between; gap: 8px; }
.sl-row { display: flex; align-items: flex-start; justify-content: space-between; gap: 12px; padding: 7px 0; font-size: 15px; line-height: 1.5; }
.sl-row > span:first-child { color: #8B95A1; flex-shrink: 0; }
.sl-row > span:last-child { color: #333D4B; font-weight: 500; text-align: right; word-break: keep-all; }
.sl-line { height: 1px; background: #F2F4F6; margin: 10px 0; }
.sl-total { display: flex; align-items: baseline; justify-content: space-between; padding-top: 4px; }
.sl-total > span:first-child { font-size: 15px; color: #4E5968; font-weight: 600; }
.sl-total > span:last-child { font-size: 24px; font-weight: 700; color: #191F28; }
.sl-btn { height: 56px; border-radius: 16px; border: 0; width: 100%; font-size: 17px; font-weight: 600; background: #3182F6; color: #FFFFFF; cursor: pointer; display: flex; align-items: center; justify-content: center; gap: 6px; transition: transform .12s ease, background .12s ease; -webkit-tap-highlight-color: transparent; }
.sl-btn:active { transform: scale(.98); background: #1B64DA; }
.sl-btn:disabled { background: #B0D0FA; cursor: default; transform: none; }
.sl-btn.weak { background: #E8F3FF; color: #1B64DA; }
.sl-btn.weak:active { background: #D6E9FF; }
.sl-btn.gray { background: #F2F4F6; color: #4E5968; }
.sl-btn.gray:active { background: #E5E8EB; }
.sl-btn.sm { height: 38px; border-radius: 12px; font-size: 14px; width: auto; padding: 0 14px; }
.sl-btns { display: flex; gap: 8px; }
.sl-btns > .sl-btn { flex: 1; }
.sl-field { margin-top: 18px; }
.sl-label { display: block; font-size: 14px; font-weight: 600; color: #4E5968; margin-bottom: 8px; }
.sl-label i { font-style: normal; color: #B0B8C1; font-weight: 500; margin-left: 4px; }
.sl-input { width: 100%; height: 54px; border-radius: 14px; border: 1.5px solid #E5E8EB; background: #FFFFFF; padding: 0 16px; font-size: 17px; color: #191F28; outline: none; transition: border-color .15s; -webkit-appearance: none; appearance: none; }
.sl-input:focus { border-color: #3182F6; }
textarea.sl-input { height: 96px; padding: 14px 16px; resize: none; line-height: 1.5; }
.sl-2col { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; }
.sl-badge { display: inline-flex; align-items: center; height: 24px; padding: 0 8px; border-radius: 8px; font-size: 12.5px; font-weight: 600; white-space: nowrap; }
.sl-badge.gray { background: #F2F4F6; color: #6B7684; }
.sl-badge.orange { background: #FFF3E0; color: #E8710A; }
.sl-badge.blue { background: #E8F3FF; color: #1B64DA; }
.sl-badge.green { background: #E5F8EE; color: #0E9F5A; }
.sl-badge.red { background: #FFEEEE; color: #E42939; }
.sl-stats { display: grid; grid-template-columns: repeat(3, 1fr); gap: 8px; }
.sl-stat { background: #FFFFFF; border-radius: 18px; padding: 14px 14px 16px; }
.sl-stat p:first-child { font-size: 13px; color: #8B95A1; font-weight: 500; }
.sl-stat p:last-child { margin-top: 6px; font-size: 19px; font-weight: 700; color: #191F28; font-variant-numeric: tabular-nums; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.sl-stat p:last-child small { font-size: 13px; font-weight: 600; color: #6B7684; margin-left: 1px; }
.sl-empty { padding: 36px 12px; text-align: center; font-size: 15px; color: #8B95A1; line-height: 1.6; white-space: pre-line; }
.sl-item { background: #FFFFFF; border-radius: 20px; padding: 18px; }
.sl-item + .sl-item { margin-top: 10px; }
.sl-item-top { display: flex; align-items: center; justify-content: space-between; gap: 8px; }
.sl-item-name { font-size: 17px; font-weight: 700; color: #191F28; }
.sl-item-meta { margin-top: 6px; font-size: 14px; line-height: 1.55; color: #6B7684; }
.sl-item-amount { margin-top: 10px; font-size: 16px; font-weight: 700; color: #333D4B; font-variant-numeric: tabular-nums; }
.sl-item-actions { margin-top: 12px; display: flex; gap: 6px; flex-wrap: wrap; }
.sl-chip { height: 34px; padding: 0 12px; border-radius: 10px; border: 0; background: #F2F4F6; color: #4E5968; font-size: 13.5px; font-weight: 600; cursor: pointer; display: inline-flex; align-items: center; gap: 4px; }
.sl-chip:active { background: #E5E8EB; }
.sl-chip.blue { background: #E8F3FF; color: #1B64DA; }
.sl-chip.red { background: #FFF0F0; color: #E42939; }
.sl-month { display: inline-flex; align-items: center; gap: 2px; }
.sl-month button { width: 32px; height: 32px; border-radius: 10px; border: 0; background: transparent; color: #4E5968; font-size: 18px; cursor: pointer; }
.sl-month button:disabled { color: #D1D6DB; cursor: default; }
.sl-month span { font-size: 15px; font-weight: 600; color: #333D4B; min-width: 86px; text-align: center; }
.sl-note { margin-top: 12px; border-radius: 16px; background: #F9FAFB; padding: 14px 16px; font-size: 13.5px; line-height: 1.6; color: #6B7684; }
.sl-note b { color: #4E5968; }
.sl-steps { margin: 4px 0 0; padding: 0; list-style: none; counter-reset: st; }
.sl-steps li { position: relative; padding: 9px 0 9px 34px; font-size: 15px; line-height: 1.5; color: #333D4B; counter-increment: st; }
.sl-steps li::before { content: counter(st); position: absolute; left: 0; top: 9px; width: 22px; height: 22px; border-radius: 11px; background: #E8F3FF; color: #1B64DA; font-size: 12.5px; font-weight: 700; display: flex; align-items: center; justify-content: center; }
.sl-toast { position: fixed; left: 50%; bottom: calc(env(safe-area-inset-bottom, 0px) + 28px); transform: translateX(-50%); background: rgba(25,31,40,.92); color: #fff; font-size: 15px; font-weight: 500; padding: 12px 18px; border-radius: 14px; z-index: 50; animation: slToast .22s ease both; max-width: calc(100vw - 40px); text-align: center; }
@keyframes slToast { from { opacity: 0; transform: translate(-50%, 8px); } to { opacity: 1; transform: translate(-50%, 0); } }
.sl-rise { animation: slRise .42s cubic-bezier(.22,.61,.36,1) both; }
@keyframes slRise { from { opacity: 0; transform: translateY(12px); } to { opacity: 1; transform: translateY(0); } }
.sl-done-ic { width: 64px; height: 64px; border-radius: 32px; background: #E8F3FF; display: flex; align-items: center; justify-content: center; margin: 8px auto 0; }
.sl-center { text-align: center; }
.sl-table { width: 100%; border-collapse: collapse; font-size: 14px; }
.sl-table th { text-align: left; font-weight: 600; color: #8B95A1; padding: 8px 6px; border-bottom: 1px solid #F2F4F6; white-space: nowrap; }
.sl-table td { padding: 11px 6px; border-bottom: 1px solid #F2F4F6; color: #333D4B; font-variant-numeric: tabular-nums; white-space: nowrap; }
.sl-table td.r, .sl-table th.r { text-align: right; }
.sl-table tr:last-child td { border-bottom: 0; }
@media (prefers-reduced-motion: reduce) { .sl-rise, .sl-toast { animation: none; } }
`;

export function SalesStyles() {
  return <style dangerouslySetInnerHTML={{ __html: SALES_CSS }} />;
}

export function CheckIcon({ size = 30, color = '#3182F6' }: { size?: number; color?: string }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden>
      <path d="M5 12.5l4.5 4.5L19 7.5" stroke={color} strokeWidth="2.6" strokeLinecap="round" strokeLinejoin="round" />
    </svg>
  );
}
