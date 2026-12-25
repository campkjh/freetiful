'use client';

import { useEffect, useState } from 'react';
import Link from 'next/link';
import toast from 'react-hot-toast';
import { adminFetch, clearAdminFetchCache } from '../_components/adminFetch';
import { AdminDatePop } from '../_components/AdminDatePop';
import { adminConfirm } from '../_components/adminDialog';
import { formatYmd, kstToday, kstYmd } from '../_components/adminEvent';
import { Area, Cell, ErrorNote, failText, Field, Hb, Info, Input, num, PopMenu, Sec, Select, Switch, Tag, toastUndo, won } from '../_components/ad3/bits';
import { Ctl, CtlBox, CtlExcel, CtlRange, CtlSwitch, rangeText } from '../_components/ad3/controls';
import { exportRowsToXls, fetchAllAdminRows, formatExportDate } from '../_components/ad3/excel';
import { AdminHeadActions, useAdminCrumb, useLeaveGuard, useSaveKey } from '../_components/ad3/head';
import { useAdList, useAdOne, useOpenRow, useUrlState } from '../_components/ad3/hooks';
import { IcMore, IcPlus, IcStar } from '../_components/ad3/icons';
import { EditSplit, Phone } from '../_components/ad3/phone';
import { Detail, Split } from '../_components/ad3/split';
import { More, Table, useCols, type Col } from '../_components/ad3/table';

/* 리뷰 — 줄을 누르면 오른쪽에서 앱에 보이는 모양을 보며 이름·내용·날짜를 고친다(칸을 벗어나면 저절로 저장 · 되돌리기).
 * [리뷰 올리기](?new=1) = 따로 받은 후기를 대신 올리는 화면. 왼쪽에 적으면 오른쪽 휴대폰에 바로 비친다. 평점은 하나(261004 사장). */

type ReviewItem = {
  id: string;
  reviewerName: string;
  proName: string;
  proProfileId?: string;
  avgRating: number;
  comment: string;
  createdAt: string;
  isAnonymous: boolean;
  isVisible?: boolean;
  adminCreated?: boolean;
  eventDate?: string | null;
  eventTime?: string | null;
  eventLocation?: string | null;
  eventTitle?: string | null;
  amount?: number;
};

const DEFAULTS = { from: '', to: '', open: '', new: '' };
const getId = (r: ReviewItem) => r.id;
const HELP = {
  from: '관리자 = 어드민에서 대신 올린 리뷰, 회원 = 고객이 앱에서 직접 쓴 리뷰예요.',
  hidden: '끄면 이 목록에만 남고 앱에는 안 보여요.',
  anon: '앱에서 이름을 가리고 보여 줘요.',
};
const hhmm = (v?: string | null) => {
  if (!v) return '';
  if (/^\d{1,2}:\d{2}/.test(v)) return v.slice(0, 5);
  const d = new Date(v);
  return Number.isNaN(d.getTime()) ? '' : d.toLocaleTimeString('ko-KR', { hour: '2-digit', minute: '2-digit', hour12: false });
};
const eventText = (r: Pick<ReviewItem, 'eventDate' | 'eventTime'>) => [r.eventDate && formatYmd(kstYmd(r.eventDate)), hhmm(r.eventTime)].filter(Boolean).join(' ');

export default function AdminReviewsPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl, shut] = link;
  if (url.new === '1') return <NewReview onExit={() => shut({ new: '' })} />;
  return <ReviewList link={link} onNew={() => setUrl({ new: '1', open: '' }, 'push')} />;
}

function ReviewList({ link, onNew }: { link: ReturnType<typeof useUrlState<typeof DEFAULTS>>; onNew: () => void }) {
  const [url, setUrl] = link;
  const { from, to } = url;
  const range = { from, to };
  const params = (page: number, limit: number) => {
    const sp = new URLSearchParams({ page: String(page), limit: String(limit) });
    if (from) sp.set('startDate', from);
    if (to) sp.set('endDate', to);
    return sp.toString();
  };
  const fetchPage = async (page: number, limit: number) => { const d = await adminFetch('GET', `/api/v1/admin/reviews?${params(page, limit)}`, undefined, { cache: false }); return { rows: (d.data || []) as ReviewItem[], total: Number(d.total || 0) }; };
  const key = `${from}|${to}`;
  const list = useAdList<ReviewItem>({ key, getId, limit: 20, load: fetchPage });
  const view = useOpenRow(list, getId, link);
  const r = view.row;

  const drop = async (x: ReviewItem) => {
    if (!(await adminConfirm({ title: '이 리뷰를 지울까요?', description: `${x.reviewerName || '익명'}님이 ${x.proName}님에게 쓴 리뷰예요. 지우면 되돌릴 수 없어요.`, confirmText: '지우기' }))) return;
    try {
      await adminFetch('DELETE', `/api/v1/admin/reviews/${x.id}`);
      view.close();
      list.remove(x.id);
      toast.success('지웠어요');
    } catch (e) { toast.error(failText(e, '지우지 못했어요')); }
  };
  /** 칸을 벗어나면 저장 — 그 자리에서 되돌릴 수 있다 */
  const save = async (x: ReviewItem, field: 'reviewerName' | 'comment' | 'createdAt', value: string, quiet = false) => {
    const was = field === 'createdAt' ? kstYmd(x.createdAt) : x[field] || '';
    if (value === was) return;
    list.patch(x.id, { [field]: value });
    try {
      await adminFetch('PATCH', `/api/v1/admin/reviews/${x.id}`, { [field]: value });
      if (quiet) toast.success('되돌렸어요');
      else toastUndo({ reviewerName: '이름을 고쳤어요', comment: '내용을 고쳤어요', createdAt: '날짜를 고쳤어요' }[field], () => save({ ...x, [field]: value }, field, was, true));
    } catch (e) {
      list.patch(x.id, { [field]: x[field] });
      toast.error(failText(e, '저장하지 못했어요'));
    }
  };

  const { cols, control: colControl } = useCols<ReviewItem>('reviews', [
    { key: 'who', head: '리뷰', sk: 'two', cell: (x) => <Cell main={<><span className="ad3-star"><IcStar size={13} on />{Number(x.avgRating).toFixed(1)}</span> {x.reviewerName || '익명'}</>} sub={x.comment || '내용이 없어요'} bold /> },
    { key: 'pro', head: '사회자', w: 92, p: 2, cell: (x) => <span className="ad3-c1">{x.proName || '—'}</span> },
    { key: 'event', head: '행사', w: 176, p: 4, sk: 'two', cell: (x) => (x.eventTitle || x.eventDate ? <Cell main={x.eventTitle || '행사'} sub={[eventText(x), x.eventLocation].filter(Boolean).join(' · ')} /> : '—') },
    { key: 'from', head: '구분', w: 92, p: 3, sk: 'tag', help: HELP.from, cell: (x) => <><Tag tone={x.adminCreated ? 'blue' : 'gray'}>{x.adminCreated ? '관리자' : '회원'}</Tag>{x.isVisible === false && <Tag tone="orange">숨김</Tag>}</> },
    { key: 'at', head: '작성한 날', w: 104, align: 'r', cell: (x) => <span className="ad3-num">{formatYmd(kstYmd(x.createdAt))}</span> },
  ] satisfies Col<ReviewItem>[]);

  const excel = async () => {
    const rows = await fetchAllAdminRows<ReviewItem>({ fetchPage });
    if (!rows.length) return 0;
    exportRowsToXls('admin-reviews', '리뷰 관리', rows, [
      { header: '순번', value: (_, i) => i + 1 },
      { header: '리뷰ID', value: (x) => x.id },
      { header: '작성자', value: (x) => (x.isAnonymous ? '익명' : x.reviewerName || '') },
      { header: '사회자', value: (x) => x.proName || '' },
      { header: '평점', value: (x) => Number(x.avgRating).toFixed(1) },
      { header: '내용', value: (x) => x.comment || '' },
      { header: '행사명', value: (x) => x.eventTitle || '' },
      { header: '행사일', value: (x) => formatExportDate(x.eventDate) },
      { header: '행사시간', value: (x) => hhmm(x.eventTime) },
      { header: '행사장소', value: (x) => x.eventLocation || '' },
      { header: '금액', value: (x) => x.amount ?? '' },
      { header: '리뷰일', value: (x) => formatExportDate(x.createdAt, true) },
      { header: '관리자등록', value: (x) => !!x.adminCreated },
      { header: '익명', value: (x) => x.isAnonymous },
      { header: '노출', value: (x) => x.isVisible !== false },
    ]);
    return rows.length;
  };

  return (
    <>
      <AdminHeadActions><Hb tone="dark" onClick={onNew}><IcPlus size={15} />리뷰 올리기</Hb></AdminHeadActions>
      <Split
        viewKey={key}
        count={list.total}
        unit="개"
        onReset={() => setUrl({ from: '', to: '' })}
        chips={[rangeText(range) && { key: 'range', label: rangeText(range), onClear: () => setUrl({ from: '', to: '' }) }]}
        controls={
          <>
            <Ctl title="작성한 날"><CtlRange value={range} onChange={(v) => setUrl(v)} /></Ctl>
            {colControl}
            <Ctl title="내려받기" help="지금 거르기 그대로 모두 받아요."><CtlExcel run={excel} /></Ctl>
          </>
        }
        detail={r && (
          <Detail
            id={r.id}
            title="리뷰"
            onClose={view.close}
            onPrev={view.onPrev}
            onNext={view.onNext}
            actions={<PopMenu label="더 보기" items={[{ key: 'drop', label: '리뷰 지우기', onClick: () => void drop(r) }]}><IcMore size={18} /></PopMenu>}
          >
            <EditReview key={r.id} r={r} onSave={(f, v) => void save(r, f, v)} />
          </Detail>
        )}
      >
        <ErrorNote error={list.error} what="리뷰를" onRetry={list.reload} />
        <div className="ad3-listtop"><p className="n"><b>{num(list.total)}</b>개</p></div>
        <Table
          list={list}
          cols={cols}
          getId={getId}
          openId={view.id}
          onOpen={view.open}
          isOff={(x) => x.isVisible === false}
          rowLabel={(x) => `${x.reviewerName || '익명'} ${x.proName} 리뷰`}
          empty={from || to ? { title: '이 기간에 쓴 리뷰가 없어요', action: '모두 보기', onAction: () => setUrl({ from: '', to: '' }) } : { title: '아직 리뷰가 없어요', desc: '따로 받은 후기가 있으면 대신 올려 주세요', action: '리뷰 올리기', onAction: onNew }}
        />
        <More list={list} unit="개" />
      </Split>
    </>
  );
}

/** 상세 판 — 위는 앱에 보이는 모양, 아래 칸을 고치면 바로 비친다 */
function EditReview({ r, onSave }: { r: ReviewItem; onSave: (field: 'reviewerName' | 'comment' | 'createdAt', value: string) => void }) {
  const [name, setName] = useState(r.reviewerName || '');
  const [comment, setComment] = useState(r.comment || '');
  useEffect(() => { setName(r.reviewerName || ''); }, [r.reviewerName]);
  useEffect(() => { setComment(r.comment || ''); }, [r.comment]);
  const day = kstYmd(r.createdAt);
  return (
    <>
      <div className="ad3-tags" style={{ marginBottom: 14 }}>
        <Tag tone={r.adminCreated ? 'blue' : 'gray'}>{r.adminCreated ? '관리자가 올렸어요' : '회원이 썼어요'}</Tag>
        {r.isVisible === false && <Tag tone="orange">앱에 안 보여요</Tag>}
        {r.isAnonymous && <Tag>익명</Tag>}
      </div>
      <div className="ad3-rv-box"><ReviewCard name={name} anonymous={r.isAnonymous} rating={Number(r.avgRating)} date={day} comment={comment} /></div>
      <Sec title="고치기" help="칸을 벗어나면 저절로 저장돼요.">
        <div style={{ display: 'grid', gap: 14 }}>
          <Field label="작성자"><Input value={name} maxLength={30} placeholder={r.isAnonymous ? '익명' : '이름'} onChange={(e) => setName(e.target.value)} onBlur={() => onSave('reviewerName', name.trim())} /></Field>
          <Field label="내용" count={`${comment.length}자`}><Area minRows={4} value={comment} onChange={(e) => setComment(e.target.value)} onBlur={() => onSave('comment', comment)} /></Field>
          <Field label="작성한 날" as="div"><AdminDatePop value={day} onChange={(v) => { if (v) onSave('createdAt', v); }} ariaLabel="작성한 날" placeholder="날짜" /></Field>
        </div>
      </Sec>
      <Sec title="행사">
        <Info rows={[
          ['사회자', r.proProfileId ? <Link className="ad3-link" href={`/admin/pros?open=${r.proProfileId}`}>{r.proName}</Link> : r.proName],
          ['행사', r.eventTitle],
          ['날짜', eventText(r)],
          ['장소', r.eventLocation],
          ['금액', !!r.amount && won(r.amount)],
        ]}
        />
      </Sec>
    </>
  );
}

/** 앱이 이름을 가리는 규칙 그대로(lib/pro-reviews) */
const masked = (name: string, anonymous: boolean) => (anonymous ? '익명' : name ? `${name.slice(0, 1)}**` : '고객');

/** 앱 리뷰 목록의 한 줄 모양 */
function ReviewCard({ name, anonymous, rating, date, comment, badge }: { name: string; anonymous: boolean; rating: number; date: string; comment: string; badge?: string }) {
  return (
    <div className="ad3-rv">
      <p className="who"><span aria-hidden="true">🚀</span>{masked(name, anonymous)}</p>
      <p className="stars">{[1, 2, 3, 4, 5].map((n) => <IcStar key={n} size={14} on={n <= Math.round(rating)} />)}<b>{rating.toFixed(1)}</b><span>{date.replace(/-/g, '.')}</span></p>
      <p className={`txt ${comment ? '' : 'ph'}`}>{comment || '여기에 리뷰 내용이 보여요'}</p>
      {badge && <span className="badge">{badge}</span>}
    </div>
  );
}

/* ── 리뷰 올리기 ──────────────────────────────────────────── */

const blank = () => ({ proProfileId: '', reviewerName: '', reviewerEmail: '', rating: 5, comment: '', eventTitle: '결혼식 사회', eventDate: '', eventTime: '', eventLocation: '', reviewCreatedAt: kstToday(), amount: '', isAnonymous: false, isVisible: true });

function NewReview({ onExit }: { onExit: () => void }) {
  useAdminCrumb('리뷰 올리기');
  const { data: pros } = useAdOne<Array<{ id: string; name: string; email?: string }>>('pros', async () => { const d = await adminFetch('GET', '/api/v1/admin/pros?limit=200&status=approved'); return (d.data || []).map((p: any) => ({ id: p.id, name: p.name, email: p.email })); });
  const [f, setF] = useState(blank);
  const [start] = useState(() => JSON.stringify(blank()));
  const edit = (p: Partial<typeof f>) => setF((x) => ({ ...x, ...p }));
  const [busy, setBusy] = useState(false);
  const dirty = JSON.stringify({ ...f, proProfileId: '' }) !== start;
  const letGo = useLeaveGuard(dirty);
  const missing = !f.proProfileId ? '사회자를 골라 주세요' : !f.reviewerName.trim() ? '작성자 이름을 적어 주세요' : !f.comment.trim() ? '리뷰 내용을 적어 주세요' : '';
  const pro = pros?.find((p) => p.id === f.proProfileId);

  const save = async () => {
    if (busy) return;
    if (missing) { toast.error(missing); return; }
    setBusy(true);
    try {
      const { rating, amount, ...rest } = f;
      // 평점은 하나 — 서버의 여섯 항목에 같은 값을 넣어 평균이 이 값이 되게 한다
      const now = new Date(Date.now() + 9 * 3600000).toISOString().slice(11, 16);
      await adminFetch('POST', '/api/v1/admin/reviews', { ...rest, reviewCreatedAt: `${f.reviewCreatedAt}T${now}`, amount: Number(amount || 0), ratingSatisfaction: rating, ratingComposition: rating, ratingExperience: rating, ratingAppearance: rating, ratingVoice: rating, ratingWit: rating });
      clearAdminFetchCache('/admin/reviews');
      letGo();
      toast.success(`${pro?.name || '사회자'}님 리뷰를 올렸어요`);
      onExit();
    } catch (e) { toast.error(failText(e, '리뷰를 올리지 못했어요')); } finally { setBusy(false); }
  };
  useSaveKey(() => void save(), true);
  const leave = async () => {
    if (dirty && !(await adminConfirm({ title: '저장하지 않고 나갈까요?', description: '적은 내용이 사라져요.', confirmText: '나가기', cancelText: '계속 쓰기' }))) return;
    letGo();
    onExit();
  };

  return (
    <>
      <AdminHeadActions>
        <Hb onClick={() => void leave()}>나가기</Hb>
        <Hb tone="dark" busy={busy} disabled={!!missing} title={missing || '올리기 ⌘S'} onClick={() => void save()}>올리기</Hb>
      </AdminHeadActions>
      <EditSplit
        controlsLabel="쓰기"
        controls={
          <>
            <Ctl title="누구의 리뷰인가요">
              <Select value={f.proProfileId} ariaLabel="사회자" options={[{ value: '', label: pros ? '사회자를 골라 주세요' : '불러오는 중' }, ...(pros || []).map((p) => ({ value: p.id, label: p.email ? `${p.name} · ${p.email}` : p.name }))]} onChange={(v) => edit({ proProfileId: v })} />
            </Ctl>
            <Ctl title="평점">
              <div className="ad3-stars" role="radiogroup" aria-label="평점">
                {[1, 2, 3, 4, 5].map((n) => <button key={n} type="button" role="radio" aria-checked={f.rating === n} aria-label={`${n}점`} onClick={() => edit({ rating: n })}><IcStar size={28} on={n <= f.rating} /></button>)}
                <b className="ad3-num">{f.rating}.0</b>
              </div>
            </Ctl>
            <Ctl title="리뷰">
              <CtlBox>
                <Field label="작성자" required><Input value={f.reviewerName} maxLength={30} placeholder="예) 김하늘" onChange={(e) => edit({ reviewerName: e.target.value })} /></Field>
                <Field label="내용" required count={`${f.comment.length}자`}><Area minRows={5} value={f.comment} placeholder="받은 후기를 그대로 옮겨 주세요" onChange={(e) => edit({ comment: e.target.value })} /></Field>
                <Field label="작성한 날" as="div"><AdminDatePop value={f.reviewCreatedAt} onChange={(v) => { if (v) edit({ reviewCreatedAt: v }); }} ariaLabel="작성한 날" placeholder="날짜" /></Field>
                <Field label="작성자 이메일"><Input type="email" value={f.reviewerEmail} placeholder="없으면 비워 두세요" onChange={(e) => edit({ reviewerEmail: e.target.value })} /></Field>
              </CtlBox>
            </Ctl>
            <Ctl title="행사">
              <CtlBox>
                <Field label="행사"><Input value={f.eventTitle} onChange={(e) => edit({ eventTitle: e.target.value })} /></Field>
                <Field label="날짜" as="div"><AdminDatePop value={f.eventDate} onChange={(v) => edit({ eventDate: v })} ariaLabel="행사일" placeholder="행사일" /></Field>
                <Field label="시간"><Input type="time" value={f.eventTime} onChange={(e) => edit({ eventTime: e.target.value })} /></Field>
                <Field label="장소"><Input value={f.eventLocation} placeholder="예) 예시웨딩홀 3층" onChange={(e) => edit({ eventLocation: e.target.value })} /></Field>
                <Field label="금액"><Input unit="원" inputMode="numeric" value={f.amount ? Number(f.amount).toLocaleString('ko-KR') : ''} placeholder="0" onChange={(e) => edit({ amount: e.target.value.replace(/[^0-9]/g, '') })} /></Field>
              </CtlBox>
            </Ctl>
            <Ctl title="보이기">
              <CtlSwitch label="앱에 보이기" help={HELP.hidden}><Switch on={f.isVisible} label="앱에 보이기" onChange={(v) => edit({ isVisible: v })} /></CtlSwitch>
              <CtlSwitch label="익명으로" help={HELP.anon}><Switch on={f.isAnonymous} label="익명으로" onChange={(v) => edit({ isAnonymous: v })} /></CtlSwitch>
            </Ctl>
          </>
        }
        stage={
          <Phone right={!f.isVisible && <Tag sm tone="orange">앱에 안 보여요</Tag>}>
            <div style={{ padding: '24px 18px', opacity: f.isVisible ? 1 : 0.4, transition: 'opacity .3s ease' }}>
              <p style={{ margin: 0, fontSize: 18, fontWeight: 700 }}>리뷰 전체보기</p>
              <p style={{ margin: '4px 0 10px', color: '#8B95A1', fontSize: 14 }}>{pro?.name ? `${pro.name} 사회자` : '사회자'}</p>
              <ReviewCard name={f.reviewerName} anonymous={f.isAnonymous} rating={f.rating} date={f.reviewCreatedAt} comment={f.comment} badge={[f.eventTitle, f.eventLocation].filter(Boolean).join(' · ')} />
              {[0, 1].map((i) => (
                <div key={i} className="ad3-rv ghost" aria-hidden="true">
                  <p className="who"><span />&nbsp;</p><i style={{ width: '46%' }} /><i /><i style={{ width: '72%' }} />
                </div>
              ))}
            </div>
          </Phone>
        }
      />
    </>
  );
}
