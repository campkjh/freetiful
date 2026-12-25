'use client';

/* ─────────────────────────────────────────────────────────────
 * 이어진 기록 — 채팅방 · 견적 · 결제 · 매칭 · 리뷰 · 알림 · 정산(회원 상세와 사회자 편집이 같이 쓴다)
 *  위 칩으로 하나씩 보고, 상태는 그 자리에서 바꾼다(되돌리기 토스트). 지우기는 꼭 물어본다.
 * ──────────────────────────────────────────────────────────── */
import { useState, type ReactNode } from 'react';
import Link from 'next/link';
import toast from 'react-hot-toast';
import { adminConfirm } from '../adminDialog';
import { formatKstDateTime } from '../adminEvent';
import { adminFetch } from '../adminFetch';
import { Empty, failText, Hb, num, Select, Tag, toastUndo, won } from './bits';

type Named = { name?: string | null; email?: string | null } | null | undefined;
/** 서버(getUserDetail · getProDetail)가 주는 그대로 — 화면이 쓰는 칸만 적는다 */
export type RelItem = {
  id: string;
  status?: string;
  title?: string | null;
  type?: string;
  body?: string | null;
  comment?: string | null;
  amount?: number | null;
  netAmount?: number | null;
  avgRating?: number | string | null;
  method?: string | null;
  isRead?: boolean;
  createdAt?: string;
  deliveredAt?: string;
  lastMessageAt?: string | null;
  eventLocation?: string | null;
  user?: Named;
  reviewer?: Named;
  proProfile?: { id?: string; user?: Named } | null;
  category?: { name?: string } | null;
  deliveries?: unknown[];
  matchRequest?: { user?: Named; category?: { name?: string } | null; eventLocation?: string | null } | null;
  _count?: { messages?: number; quotations?: number };
};
export type RelData = Partial<Record<RelKey, RelItem[]>>;
export type RelKey = 'chatRooms' | 'quotations' | 'payments' | 'matchRequests' | 'matchDeliveries' | 'reviews' | 'notifications' | 'settlementLogs';

const QUOTE = { pending: '대기', accepted: '수락', paid: '결제됨', cancelled: '취소', refunded: '환불', expired: '기한 지남' };
const PAY = { pending: '대기', completed: '완료', failed: '실패', refunded: '환불', escrowed: '보관', settled: '정산됨' };
const MATCH = { open: '찾는 중', matched: '매칭됨', cancelled: '취소', expired: '기한 지남' };
const DELIVERY = { pending: '안 봄', viewed: '봤어요', replied: '답장함', declined: '거절', expired: '기한 지남' };
const SETTLE: Record<string, string> = { pending: '정산 대기', settled: '정산 완료', cancelled: '정산 취소' };

type Side = 'user' | 'pro';
/** 회원 상세에서는 사회자를, 사회자 화면에서는 고객을 적는다 */
const other = (it: RelItem, side: Side) => (side === 'user' ? it.proProfile?.user?.name || '사회자' : it.user?.name || it.user?.email || '고객');
const when = (v?: string | null) => (v ? formatKstDateTime(v) : '');
const dots = (...a: Array<string | null | undefined | false>) => a.filter(Boolean).join(' · ');

type Kind = {
  key: RelKey;
  label: string;
  path?: string;
  options?: Record<string, string>;
  title: (it: RelItem, side: Side) => ReactNode;
  sub: (it: RelItem, side: Side) => string;
  /** 지우기 물음 [제목, 설명, 단추] */
  del?: [string, string, string];
  done?: string;
};

const KINDS: Kind[] = [
  {
    key: 'chatRooms', label: '채팅방', path: 'chat-rooms',
    title: (r, side) => other(r, side),
    sub: (r) => dots(`메시지 ${num(r._count?.messages)}`, `견적 ${num(r._count?.quotations)}`, when(r.lastMessageAt || r.createdAt) || '대화 없음'),
    del: ['이 채팅방을 숨길까요?', '고객과 사회자 양쪽 채팅 목록에서 사라져요.', '숨기기'], done: '채팅방을 숨겼어요',
  },
  {
    key: 'quotations', label: '견적', path: 'quotations', options: QUOTE,
    title: (q, side) => <>{other(q, side)} <span className="ad3-num">{won(q.amount)}</span></>,
    sub: (q) => dots(q.title || '제목 없음', when(q.createdAt)),
    del: ['이 견적을 지울까요?', '되돌릴 수 없어요.', '지우기'], done: '견적을 지웠어요',
  },
  {
    key: 'payments', label: '결제', path: 'payments', options: PAY,
    title: (p, side) => <>{other(p, side)} <span className="ad3-num">{won(p.amount)}</span></>,
    sub: (p) => dots(p.method || '결제 수단 모름', when(p.createdAt)),
    del: ['이 결제를 지울까요?', '이 결제에 달린 리뷰도 함께 지워지고 되돌릴 수 없어요.', '지우기'], done: '결제를 지웠어요',
  },
  {
    key: 'matchRequests', label: '매칭 요청', path: 'match-requests', options: MATCH,
    title: (m) => dots(m.category?.name || '행사', m.eventLocation || '장소 없음'),
    sub: (m) => dots(`사회자 ${num(m.deliveries?.length)}명에게 전달`, when(m.createdAt)),
    del: ['이 매칭 요청을 지울까요?', '사회자에게 전달된 기록도 함께 지워지고 되돌릴 수 없어요.', '지우기'], done: '매칭 요청을 지웠어요',
  },
  {
    key: 'matchDeliveries', label: '받은 매칭', path: 'match-deliveries', options: DELIVERY,
    title: (d) => d.matchRequest?.user?.name || '고객',
    sub: (d) => dots(d.matchRequest?.category?.name, d.matchRequest?.eventLocation || '장소 없음', when(d.deliveredAt || d.createdAt)),
    del: ['이 매칭 전달을 지울까요?', '이 사회자에게 전달된 기록만 지워지고 되돌릴 수 없어요.', '지우기'], done: '매칭 전달을 지웠어요',
  },
  {
    key: 'reviews', label: '리뷰', path: 'reviews',
    title: (r, side) => <>{side === 'user' ? r.proProfile?.user?.name || '사회자' : r.reviewer?.name || '고객'} <span className="ad3-num">{Number(r.avgRating || 0).toFixed(1)}점</span></>,
    sub: (r) => dots(r.comment || '글 없음', when(r.createdAt)),
    del: ['이 리뷰를 지울까요?', '되돌릴 수 없어요.', '지우기'], done: '리뷰를 지웠어요',
  },
  {
    key: 'notifications', label: '알림', path: 'notifications',
    title: (n) => n.title || n.type || '알림',
    sub: (n) => dots(n.body, when(n.createdAt)),
    del: ['이 알림을 지울까요?', '회원의 알림 목록에서도 사라져요.', '지우기'], done: '알림을 지웠어요',
  },
  {
    key: 'settlementLogs', label: '정산',
    title: (s) => <span className="ad3-num">{won(s.netAmount)}</span>,
    sub: (s) => when(s.createdAt),
  },
];

export function Relations({ relations, side, onChanged }: { relations: RelData | null | undefined; side: Side; onChanged: () => void | Promise<void> }) {
  const kinds = KINDS.filter((k) => relations?.[k.key]);
  const [tab, setTab] = useState<RelKey | null>(null);
  const [busy, setBusy] = useState('');
  const [showAll, setShowAll] = useState(false);
  const kind = kinds.find((k) => k.key === tab) || kinds.find((k) => relations?.[k.key]?.length) || kinds[0];
  if (!kind) return <Empty mini title="이어진 기록이 없어요" />;
  const items = relations?.[kind.key] || [];
  const shown = showAll ? items : items.slice(0, 12);

  const send = async (id: string, method: string, body: unknown, done: () => void, fail: string) => {
    setBusy(id);
    try {
      await adminFetch(method, `/api/v1/admin/${kind.path}/${id}`, body);
      await onChanged();
      done();
    } catch (e) {
      toast.error(failText(e, fail));
    } finally {
      setBusy('');
    }
  };
  const setStatus = (it: RelItem, status: string) => {
    const was = it.status || '';
    void send(it.id, 'PATCH', { status }, () => toastUndo(`${kind.label} 상태를 ‘${kind.options?.[status] || status}’로 바꿨어요`, () => send(it.id, 'PATCH', { status: was }, () => toast.success('되돌렸어요'), '되돌리지 못했어요')), '상태를 바꾸지 못했어요');
  };
  const remove = async (it: RelItem) => {
    if (!kind.del) return;
    const [title, description, confirmText] = kind.del;
    if (await adminConfirm({ title, description, confirmText })) void send(it.id, 'DELETE', undefined, () => toast.success(kind.done || '지웠어요'), '지우지 못했어요');
  };

  return (
    <div className="ad3-rel">
      <div className="ad3-pres" role="tablist" aria-label="이어진 기록">
        {kinds.map((k) => (
          <button key={k.key} type="button" role="tab" aria-selected={k.key === kind.key} className={`ad3-pre ${k.key === kind.key ? 'on' : ''}`} onClick={() => { setTab(k.key); setShowAll(false); }}>
            {k.label} <span className="ad3-num">{num(relations?.[k.key]?.length)}</span>
          </button>
        ))}
      </div>
      <div key={kind.key} className="ad3-lines ad3-rise">
        {!items.length && <Empty mini title={`${kind.label} 기록이 없어요`} />}
        {shown.map((it) => (
          <div key={it.id} className="ad3-line">
            <div>
              <span className="ad3-c1">{kind.title(it, side)}{kind.key === 'notifications' && !it.isRead && <Tag sm tone="blue">안 읽음</Tag>}</span>
              <span className="ad3-c2" title={kind.sub(it, side)}>{kind.sub(it, side)}</span>
            </div>
            {kind.key === 'chatRooms' && <Link className="ad3-hb sm line" href={`/admin/chat-connections?q=${encodeURIComponent(other(it, side))}&open=${it.id}`}>대화</Link>}
            {kind.key === 'settlementLogs' && <Tag tone={it.status === 'settled' ? 'green' : it.status === 'pending' ? 'orange' : 'gray'}>{SETTLE[it.status || ''] || it.status}</Tag>}
            {kind.key === 'notifications' && <Hb size="sm" tone="line" disabled={busy === it.id} onClick={() => void send(it.id, 'PATCH', { isRead: !it.isRead }, () => toast.success(it.isRead ? '안 읽음으로 바꿨어요' : '읽음으로 바꿨어요'), '바꾸지 못했어요')}>{it.isRead ? '안 읽음으로' : '읽음으로'}</Hb>}
            {kind.options && (
              <span className="ad3-mini">
                <Select
                  value={it.status || ''}
                  ariaLabel={`${kind.label} 상태`}
                  disabled={busy === it.id}
                  // 모르는 옛 값이면 그대로 보이게 끼워 넣는다
                  options={[...(it.status && !(it.status in kind.options) ? [{ value: it.status, label: it.status }] : []), ...Object.entries(kind.options).map(([value, label]) => ({ value, label }))]}
                  onChange={(v) => setStatus(it, v)}
                />
              </span>
            )}
            {kind.del && <Hb size="sm" tone="line" disabled={busy === it.id} onClick={() => void remove(it)}>{kind.del[2]}</Hb>}
          </div>
        ))}
        {items.length > shown.length && <button type="button" className="ad3-wide" onClick={() => setShowAll(true)}>{num(items.length - shown.length)}개 더 보기</button>}
      </div>
    </div>
  );
}
