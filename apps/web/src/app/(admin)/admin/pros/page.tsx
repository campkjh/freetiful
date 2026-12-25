'use client';

import { useRef, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import toast from 'react-hot-toast';
import { adminFetch } from '../_components/adminFetch';
import { adminConfirm } from '../_components/adminDialog';
import { Area, DetailSkeleton, ErrorNote, failText, Field, Foot, Hb, Info, Modal, num, Sec, Switch, Tag, Tel, toastUndo, Who, won } from '../_components/ad3/bits';
import { Ctl, CtlExcel, CtlRange, CtlRows, CtlSearch, CtlSwitch, rangeText } from '../_components/ad3/controls';
import { exportRowsToXls, fetchAllAdminRows } from '../_components/ad3/excel';
import { recountBadges, useAdList, useAdOne, useOpenRow, useUrlState } from '../_components/ad3/hooks';
import { IcStar } from '../_components/ad3/icons';
import { proStatus } from '../_components/ad3/people';
import type { RelData } from '../_components/ad3/relations';
import { Detail, Split } from '../_components/ad3/split';
import { More, Table, useCols, type Col } from '../_components/ad3/table';
import { FaceZoom, PhotoZoom } from '../_components/ad3/viewer';

/* 회원 관리 · 사회자 — 왼쪽(상태 · 프라임 · 등록한 날)을 바꾸면 표가 바로 따라온다. 줄을 누르면 프로필 요약과 보이기 스위치.
 * 프라임 사회자 = 퀵매칭 지정(261005 사장 '퀵매칭에 노출시킬 사회자 토글' · 261204 '프라임 사회자로 분류'). */

type ProItem = {
  id: string;
  name: string;
  email: string;
  status: string;
  showPartnersLogo: boolean;
  image: string;
  avgRating: number;
  reviewCount: number;
  isFeatured: boolean;
  isProfileHidden: boolean;
  /** 퀵매칭 첫 화면 노출(지정 사회자) — 옛 서버면 값이 없다 */
  quickMatchDesignated?: boolean;
};
type ProDetail = {
  user?: { id?: string; name?: string; phone?: string | null; email?: string | null };
  gender?: string | null;
  shortIntro?: string | null;
  careerYears?: number | null;
  images?: Array<{ imageUrl: string; isPrimary?: boolean }>;
  services?: Array<{ title: string; basePrice?: number | null }>;
  regions?: Array<{ region?: { name?: string } | null }>;
  languages?: Array<{ languageCode: string }>;
  categories?: Array<{ category?: { name?: string } | null }>;
  adminRelations?: RelData | null;
};

const STATUS = ['approved', 'pending', 'draft', 'rejected', 'suspended'];
const FILTERS = [{ value: 'all', label: '전체' }, ...STATUS.map((v) => ({ value: v, label: proStatus(v)[0] }))];
const HELP = {
  prime: '퀵매칭 첫 화면에 나오고 고객에게 전화번호도 보여 주는 사회자예요.\n승인되고 숨기지 않은 프로필만 고객에게 보여요.',
  featured: '홈과 사회자 목록에서 추천 사회자로 먼저 보여요.',
  logo: '프로필에 파트너 로고를 달아요.',
  hidden: '켜면 홈, 베스트 사회자, 사회자 목록과 찾기에서 바로 빠져요.',
};
const getId = (p: ProItem) => p.id;
const DEFAULTS = { status: 'all', q: '', prime: '', from: '', to: '', open: '' };

export default function AdminProsPage() {
  const router = useRouter();
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { status, q, from, to } = url;
  const prime = url.prime === '1';
  const range = { from, to };

  /* ── 프라임 스위치 — 저장이 끝나기 전에 목록이 다시 와도 누른 값을 지킨다 ── */
  const [primeCount, setPrimeCount] = useState<number | null>(null);
  /** 서버가 명단 표가 있다고 할 때만 바꿀 수 있다(없으면 보기만) */
  const [primeEditable, setPrimeEditable] = useState(false);
  const [saving, setSaving] = useState<Set<string>>(new Set());
  const savingRef = useRef<Set<string>>(new Set());
  const pendingRef = useRef<Map<string, boolean>>(new Map());
  const savedRef = useRef<Map<string, { v: boolean; at: number }>>(new Map());
  /** '프라임만' 보는 중에 끈 줄 — 다음에 목록을 받을 때까지는 그 자리에 옅게 둔다 */
  const [keep, setKeep] = useState<Set<string>>(new Set());

  const params = (page: number, limit: number) => {
    const sp = new URLSearchParams({ page: String(page), limit: String(limit) });
    if (q) sp.set('search', q);
    if (status !== 'all') sp.set('status', status);
    if (from) sp.set('startDate', from);
    if (to) sp.set('endDate', to);
    if (prime) sp.set('quickMatch', '1');
    return sp.toString();
  };
  const key = [status, q, from, to, prime].join('|');
  const list = useAdList<ProItem>({
    key,
    getId,
    load: async (page, limit) => {
      const startedAt = Date.now();
      const d = await adminFetch('GET', `/api/v1/admin/pros?${params(page, limit)}`, undefined, { cache: false });
      let raced = savingRef.current.size > 0 || Array.from(savedRef.current.values()).some((r) => r.at >= startedAt);
      const rows: ProItem[] = (d.data || []).map((x: ProItem) => {
        if (savingRef.current.has(x.id)) return { ...x, quickMatchDesignated: pendingRef.current.get(x.id) ?? x.quickMatchDesignated };
        const r = savedRef.current.get(x.id);
        if (r && r.at >= startedAt) { raced = true; return { ...x, quickMatchDesignated: r.v }; }
        return x;
      });
      if (page === 1) setKeep(new Set());
      // 지정 인원 — 스위치 저장과 엇갈린 응답이면 저장 응답의 값을 그대로 둔다
      if (typeof d.quickMatchCount === 'number') { if (!raced) setPrimeCount(d.quickMatchCount); }
      else if (page === 1 && !prime && !q && status === 'all' && !from && !to && rows.length >= (d.total || 0)) setPrimeCount(rows.filter((x) => x.quickMatchDesignated).length);
      setPrimeEditable(d.quickMatchEditable === true);
      return { rows, total: d.total || 0 };
    },
  });
  const view = useOpenRow(list, getId, link, true);
  const one = useAdOne<ProDetail>(view.id || null, (id) => adminFetch('GET', `/api/v1/admin/pros/${id}`, undefined, { cache: false }));

  const setPrime = async (p: ProItem, next: boolean) => {
    if (savingRef.current.has(p.id)) return;
    const mark = (on: boolean) => {
      const n = new Set(savingRef.current);
      if (on) { n.add(p.id); pendingRef.current.set(p.id, next); } else { n.delete(p.id); pendingRef.current.delete(p.id); }
      savingRef.current = n;
      setSaving(n);
    };
    const bump = (d: number) => setPrimeCount((c) => (c == null ? c : Math.max(0, c + d)));
    mark(true);
    if (prime) setKeep((s) => new Set(s).add(p.id));
    list.patch(p.id, { quickMatchDesignated: next });
    bump(next ? 1 : -1);
    try {
      const r = await adminFetch('PATCH', `/api/v1/admin/pros/${p.id}/quick-match`, { designated: next });
      const got = typeof r?.quickMatchDesignated === 'boolean' ? r.quickMatchDesignated : next;
      savedRef.current.set(p.id, { v: got, at: Date.now() });
      list.patch(p.id, { quickMatchDesignated: got });
      if (typeof r?.quickMatchCount === 'number') setPrimeCount(r.quickMatchCount);
      else if (got !== next) bump(got ? 1 : -1);
      toast.success(got ? `${p.name}님을 프라임 사회자로 넣었어요` : `${p.name}님을 프라임 사회자에서 뺐어요`);
    } catch (e: any) {
      list.patch(p.id, { quickMatchDesignated: !next });
      bump(next ? -1 : 1);
      if (e?.response?.data?.code === 'QUICK_MATCH_GENDER_REQUIRED') {
        // 프로필 성별이 비어 첫 화면 남/여 묶음을 정할 수 없다
        mark(false);
        const go = await adminConfirm({ title: '성별을 먼저 정해 주세요', description: `프라임 사회자는 퀵매칭 첫 화면에 남녀로 나눠 보여 줘요. ${p.name}님 프로필에 성별이 비어 있어요.`, confirmText: '정하러 가기', cancelText: '닫기' });
        if (go) router.push(`/admin/pros/${p.id}/edit`);
        return;
      }
      toast.error(failText(e, '프라임 사회자를 바꾸지 못했어요'));
    } finally {
      mark(false);
    }
  };

  /* ── 추천 · 로고 · 숨김 — 바로 뒤집어 보이고, 안 되면 되돌린다 ── */
  const flying = useRef<Set<string>>(new Set());
  const flip = async (p: ProItem, field: 'isFeatured' | 'showPartnersLogo' | 'isProfileHidden', next: boolean, quiet = false) => {
    const tag = `${p.id}:${field}`;
    if (flying.current.has(tag)) return;
    flying.current.add(tag);
    list.patch(p.id, { [field]: next });
    try {
      if (field === 'isProfileHidden') await adminFetch('PATCH', `/api/v1/admin/pros/${p.id}`, { isProfileHidden: next });
      else await adminFetch('PATCH', `/api/v1/admin/pros/${p.id}/${field === 'isFeatured' ? 'featured' : 'toggle-logo'}`);
      if (quiet) toast.success('되돌렸어요');
      else {
        const text = { isFeatured: next ? '추천 사회자로 올렸어요' : '추천에서 내렸어요', showPartnersLogo: next ? '파트너 로고를 달았어요' : '파트너 로고를 뗐어요', isProfileHidden: next ? '프로필을 숨겼어요' : '프로필을 다시 보여요' }[field];
        toastUndo(`${p.name}님 ${text}`, () => flip(p, field, !next, true));
      }
    } catch (e) {
      list.patch(p.id, { [field]: !next });
      toast.error(failText(e, '바꾸지 못했어요'));
    } finally {
      flying.current.delete(tag);
    }
  };

  /* ── 승인 · 반려 ── */
  const [reject, setReject] = useState<ProItem | null>(null);
  const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const approve = async (p: ProItem) => {
    setBusy(true);
    try {
      await adminFetch('PATCH', `/api/v1/admin/pros/${p.id}/approve`);
      list.patch(p.id, { status: 'approved' });
      recountBadges();
      toast.success(`${p.name}님을 승인했어요`);
    } catch (e) { toast.error(failText(e, '승인하지 못했어요')); } finally { setBusy(false); }
  };
  const doReject = async () => {
    if (!reject) return;
    setBusy(true);
    try {
      await adminFetch('PATCH', `/api/v1/admin/pros/${reject.id}/reject`, { reason: reason.trim() || undefined });
      list.patch(reject.id, { status: 'rejected' });
      recountBadges();
      toast.success(`${reject.name}님을 반려했어요`);
      setReject(null);
    } catch (e) { toast.error(failText(e, '반려하지 못했어요')); } finally { setBusy(false); }
  };
  const askReject = (p: ProItem) => { setReason(''); setReject(p); };

  const primeSwitch = (p: ProItem) => (typeof p.quickMatchDesignated !== 'boolean'
    ? <span className="ad3-c2" style={{ margin: 0 }} title="아직 값을 받지 못했어요">—</span>
    : <Switch on={p.quickMatchDesignated} label={`${p.name} 프라임 사회자`} disabled={!primeEditable} busy={saving.has(p.id)} onChange={(v) => void setPrime(p, v)} />);
  /** 켜 두어도 첫 화면은 승인·노출 중인 사회자만 보여 준다 */
  const primeNote = (p: ProItem) => (p.quickMatchDesignated && (p.status !== 'approved' || p.isProfileHidden) ? (p.isProfileHidden ? '숨겨서 안 보여요' : '승인 전이라 안 보여요') : '');

  const { cols, control: colControl } = useCols<ProItem>('pros', [
    { key: 'who', head: '사회자', sk: 'who', cell: (p) => <Who src={p.image} name={p.name} sub={p.email} /> },
    { key: 'status', head: '상태', w: 88, sk: 'tag', help: '승인된 프로필만 고객에게 보여요.', cell: (p) => <Tag tone={proStatus(p.status)[1]}>{proStatus(p.status)[0]}</Tag> },
    { key: 'rating', head: '평점', w: 100, p: 3, cell: (p) => <span className="ad3-inline ad3-num"><IcStar size={14} on={p.avgRating > 0} />{p.avgRating ? p.avgRating.toFixed(1) : '—'}<span className="ad3-c2" style={{ margin: 0 }}>{num(p.reviewCount)}</span></span> },
    { key: 'prime', head: '프라임', w: 96, p: 2, sk: 'tag', help: HELP.prime, cell: (p) => <>{primeSwitch(p)}{primeNote(p) && <span className="ad3-c2" title={primeNote(p)}>{primeNote(p)}</span>}</> },
    { key: 'featured', head: '추천', w: 74, p: 4, sk: 'tag', help: HELP.featured, cell: (p) => <Switch on={p.isFeatured} label={`${p.name} 추천`} onChange={(v) => void flip(p, 'isFeatured', v)} /> },
    { key: 'logo', head: '로고', w: 74, p: 5, sk: 'tag', help: HELP.logo, cell: (p) => <Switch on={p.showPartnersLogo} label={`${p.name} 파트너 로고`} onChange={(v) => void flip(p, 'showPartnersLogo', v)} /> },
    { key: 'hidden', head: '숨김', w: 74, p: 4, sk: 'tag', help: HELP.hidden, cell: (p) => <Switch on={p.isProfileHidden} label={`${p.name} 숨김`} onChange={(v) => void flip(p, 'isProfileHidden', v)} /> },
    {
      key: 'act', name: '승인 단추', w: 112, p: 2, align: 'r', sk: 'tag',
      cell: (p) => (p.status === 'pending' ? <span className="ad3-acts r"><Hb size="sm" tone="blue" disabled={busy} onClick={() => void approve(p)}>승인</Hb><Hb size="sm" tone="line" disabled={busy} onClick={() => askReject(p)}>반려</Hb></span> : null),
    },
  ] satisfies Col<ProItem>[]);

  const excel = async () => {
    const rows = await fetchAllAdminRows<ProItem>({ fetchPage: async (page, limit) => { const d = await adminFetch('GET', `/api/v1/admin/pros?${params(page, limit)}`, undefined, { cache: false }); return { rows: d.data || [], total: d.total }; } });
    if (!rows.length) return 0;
    exportRowsToXls('admin-pros', '사회자 관리', rows, [
      { header: '순번', value: (_, i) => i + 1 },
      { header: '사회자ID', value: (r) => r.id },
      { header: '이름', value: (r) => r.name },
      { header: '이메일', value: (r) => r.email },
      { header: '상태', value: (r) => proStatus(r.status)[0] },
      { header: '평점', value: (r) => r.avgRating ?? '' },
      { header: '리뷰수', value: (r) => r.reviewCount },
      { header: '파트너로고 노출', value: (r) => r.showPartnersLogo },
      { header: '추천 노출', value: (r) => r.isFeatured },
      { header: '프로필 숨김', value: (r) => r.isProfileHidden },
      { header: '프라임 사회자', value: (r) => !!r.quickMatchDesignated },
    ]);
    return rows.length;
  };

  // 프라임만 보기 — 서버가 이 거르기를 모르는 옛 판이어도 화면에선 지정 줄만
  const rows = prime ? list.rows.filter((p) => p.quickMatchDesignated || keep.has(p.id)) : list.rows;
  const total = prime && primeCount != null ? Math.min(list.total, primeCount) : list.total;
  const p = view.row;
  const d = one.data;
  const rel = d?.adminRelations;
  const name = p?.name || d?.user?.name || '사회자';

  return (
    <>
      <Split
        viewKey={key}
        count={total}
        unit="명"
        onReset={() => setUrl({ ...DEFAULTS, open: url.open })}
        chips={[
          status !== 'all' && { key: 'status', label: proStatus(status)[0], onClear: () => setUrl({ status: 'all' }) },
          prime && { key: 'prime', label: '프라임만', onClear: () => setUrl({ prime: '' }) },
          q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
          rangeText(range) && { key: 'range', label: rangeText(range), onClear: () => setUrl({ from: '', to: '' }) },
        ]}
        controls={
          <>
            <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="이름 · 이메일 · 연락처" /></Ctl>
            <Ctl title="상태"><CtlRows label="사회자 상태" value={status} options={FILTERS} onChange={(v) => setUrl({ status: v })} /></Ctl>
            <Ctl title="프라임 사회자" help={HELP.prime}>
              <CtlSwitch label={primeCount == null ? '프라임만 보기' : `프라임만 보기 (${num(primeCount)}명)`}><Switch on={prime} label="프라임만 보기" onChange={(v) => setUrl({ prime: v ? '1' : '' })} /></CtlSwitch>
            </Ctl>
            <Ctl title="등록한 날"><CtlRange value={range} onChange={(r) => setUrl(r)} /></Ctl>
            {colControl}
            <Ctl title="내려받기" help="지금 거르기 그대로 모두 받아요."><CtlExcel run={excel} /></Ctl>
          </>
        }
        detail={view.id && (
          <Detail
            id={view.id}
            title="사회자"
            onClose={view.close}
            onPrev={view.onPrev}
            onNext={view.onNext}
            foot={<Foot><a href={`/pros/${view.id}`} target="_blank" rel="noreferrer">공개 페이지</a><Link className="main" href={`/admin/pros/${view.id}/edit`}>프로필 고치기</Link></Foot>}
          >
            <ErrorNote error={one.error} what="사회자를" onRetry={one.reload} />
            {!p && !d ? (one.error ? null : <DetailSkeleton />) : (
              <>
                <div className="ad3-hero">
                  <FaceZoom src={p?.image || d?.images?.find((i) => i.isPrimary)?.imageUrl || d?.images?.[0]?.imageUrl} name={name} />
                  <div>
                    <p className="ad3-hero-t">{name}</p>
                    <p className="ad3-hero-s">{p?.email || d?.user?.email || '이메일 없음'}</p>
                  </div>
                  {p && <Tag tone={proStatus(p.status)[1]}>{proStatus(p.status)[0]}</Tag>}
                </div>
                {p && (
                  <Sec title="심사">
                    <div className="ad3-acts">
                      {p.status !== 'approved' && <Hb tone="blue" busy={busy} onClick={() => void approve(p)}>승인하기</Hb>}
                      {p.status !== 'rejected' && <Hb disabled={busy} onClick={() => askReject(p)}>반려하기</Hb>}
                    </div>
                  </Sec>
                )}
                {p && (
                  <Sec title="보이기">
                    <CtlSwitch label="프라임 사회자" help={HELP.prime}>{primeSwitch(p)}</CtlSwitch>
                    {primeNote(p) && <p className="ad3-note warn" style={{ margin: '4px 0 6px' }}>{primeNote(p)}</p>}
                    <CtlSwitch label="추천" help={HELP.featured}><Switch on={p.isFeatured} label="추천" onChange={(v) => void flip(p, 'isFeatured', v)} /></CtlSwitch>
                    <CtlSwitch label="파트너 로고" help={HELP.logo}><Switch on={p.showPartnersLogo} label="파트너 로고" onChange={(v) => void flip(p, 'showPartnersLogo', v)} /></CtlSwitch>
                    <CtlSwitch label="프로필 숨김" help={HELP.hidden}><Switch on={p.isProfileHidden} label="프로필 숨김" onChange={(v) => void flip(p, 'isProfileHidden', v)} /></CtlSwitch>
                  </Sec>
                )}
                {d ? (
                  <>
                    <Sec title="프로필">
                      <Info rows={[
                        ['연락처', d.user?.phone && <Tel phone={d.user.phone} />],
                        ['성별', d.gender === 'male' ? '남성' : d.gender === 'female' ? '여성' : '비어 있어요'],
                        ['경력', d.careerYears ? `${d.careerYears}년` : null],
                        ['한 줄 소개', d.shortIntro],
                        ['분야', d.categories?.map((c) => c.category?.name).filter(Boolean).join(' · ')],
                        ['지역', d.regions?.map((r) => r.region?.name).filter(Boolean).join(' · ')],
                        ['가격', d.services?.filter((s) => s.title).map((s) => `${s.title} ${s.basePrice ? won(s.basePrice) : '가격 없음'}`).join(' · ')],
                        ['평점', p && `${p.avgRating ? p.avgRating.toFixed(1) : '아직 없음'} · 리뷰 ${num(p.reviewCount)}`],
                      ]}
                      />
                    </Sec>
                    {!!d.images?.length && (
                      <Sec title="사진" n={d.images.length}>
                        <div className="ad3-pics">
                          {d.images.slice(0, 6).map((im, i) => (
                            // eslint-disable-next-line @next/next/no-img-element
                            <PhotoZoom key={i} photos={d.images!.map((x) => x.imageUrl)} at={i} name={name}><img src={im.imageUrl} alt="" loading="lazy" /></PhotoZoom>
                          ))}
                        </div>
                      </Sec>
                    )}
                    {rel && (
                      <Sec title="기록">
                        <Info rows={[
                          ['채팅', `${num(rel.chatRooms?.length)}개`],
                          ['견적', `${num(rel.quotations?.length)}건`],
                          ['결제', `${num(rel.payments?.length)}건`],
                          ['받은 매칭', `${num(rel.matchDeliveries?.length)}번`],
                          ['정산', `${num(rel.settlementLogs?.length)}건`],
                        ]}
                        />
                      </Sec>
                    )}
                  </>
                ) : !one.error && <DetailSkeleton />}
              </>
            )}
          </Detail>
        )}
      >
        <ErrorNote error={list.error} what="사회자를" onRetry={list.reload} />
        <div className="ad3-listtop"><p className="n"><b>{num(total)}</b>명</p></div>
        <Table
          list={{ ...list, rows }}
          cols={cols}
          getId={getId}
          openId={view.id}
          onOpen={view.open}
          isOff={(x) => prime && !x.quickMatchDesignated}
          rowLabel={(r) => `${r.name} ${proStatus(r.status)[0]}`}
          empty={q
            ? { title: `‘${q}’에 맞는 사회자가 없어요`, desc: key !== `all|${q}|||false` ? '거르기를 풀고 다시 찾아볼까요?' : '이름이나 이메일을 다시 확인해 주세요', ...(key !== `all|${q}|||false` ? { action: '전체에서 다시 찾기', onAction: () => setUrl({ status: 'all', prime: '', from: '', to: '' }) } : {}) }
            : { title: prime ? '프라임 사회자가 없어요' : status === 'pending' ? '승인을 기다리는 사회자가 없어요' : '여기에 맞는 사회자가 없어요', action: '모두 보기', onAction: () => setUrl({ status: 'all', prime: '', from: '', to: '' }) }}
        />
        <More list={{ ...list, rows, total }} unit="명" />
      </Split>
      <Modal
        open={!!reject}
        onClose={() => setReject(null)}
        busy={busy}
        title={`${reject?.name || ''}님을 반려할까요?`}
        sub="적은 까닭이 사회자에게 알림으로 가요"
        foot={<Foot><button type="button" disabled={busy} onClick={() => setReject(null)}>닫기</button><button type="button" className="main" disabled={busy} onClick={() => void doReject()}>{busy ? '반려하는 중' : '반려하기'}</button></Foot>}
      >
        <Field label="반려하는 까닭" help="비워 두면 ‘신청 조건을 재확인 후 다시 신청해 주세요’로 가요."><Area value={reason} maxLength={300} placeholder="예) 프로필 사진이 흐려요" onChange={(e) => setReason(e.target.value)} /></Field>
      </Modal>
    </>
  );
}
