'use client';

import axios from 'axios';
import Link from 'next/link';
import { useEffect, useMemo, useRef, useState } from 'react';
import toast from 'react-hot-toast';
import { matchesGender } from '@/components/pros/ProFeedCard';
import { readImageAsCompressedDataUrl } from '@/lib/image-data-url';
import { useAuthStore } from '@/lib/store/auth.store';
import { adminConfirm } from '../../../_components/adminDialog';
import { adminFetch, clearAdminFetchCache } from '../../../_components/adminFetch';
import { ProDetailLook, ProListLook, youtubeId, type ProLook } from '../../../_components/proPreview';
import { Area, DetailSkeleton, Empty, ErrorNote, failText, Field, Foot, Hb, Input, Modal, num, PopMenu, Select, Sk, Switch, Tag, toastUndo } from '../../../_components/ad3/bits';
import { Ctl, CtlBox, CtlChecks, CtlSearch, CtlSeg, CtlSwitch, CtlWide } from '../../../_components/ad3/controls';
import { RichEditor, type RichEditorHandle } from '../../../_components/ad3/editor';
import { AdminHeadActions, useAdminCrumb, useLeaveGuard, useSaveKey } from '../../../_components/ad3/head';
import { recountBadges, useAdOne } from '../../../_components/ad3/hooks';
import { IcCheck, IcMore, IcX } from '../../../_components/ad3/icons';
import { phoneDigits, typePhone } from '../../../_components/ad3/people';
import { EditSplit, Phone } from '../../../_components/ad3/phone';
import { Photos } from '../../../_components/ad3/photos';
import { Relations, type RelData } from '../../../_components/ad3/relations';

/* 사회자 편집 — 왼쪽에서 고치면 오른쪽 휴대폰(상세 · 목록 카드)이 바로 바뀐다. 본문은 오른쪽 편집기에서 쓴다.
 * 저장은 바뀐 값만 보낸다. 상태는 아래 save() 의 주의를 볼 것. */

const WEDDING = ['결혼식', '돌잔치', '회갑/칠순', '상견례'];
const EVENT = ['기업행사', '컨퍼런스/세미나', '체육대회', '송년회/시무식', '레크리에이션', '팀빌딩', '라이브커머스', '기업PT', '축제/페스티벌', '공식행사'];
const ETC = ['레슨/클래스', '쇼호스트', '축가/연주'];
const FIELDS = [...WEDDING, ...EVENT, ...ETC];
const REGIONS = ['전국가능', '수도권(서울/인천/경기)', '강원도', '충청권', '전라권', '경상권', '제주'];
const LANGS = ['영어', '일본어', '중국어', '스페인어', '프랑스어', '독일어', '러시아어', '아랍어', '베트남어', '태국어'];
const KINDS = ['사회자', '쇼호스트', '축가/연주'];
const STATUS = [{ value: 'draft', label: '임시' }, { value: 'pending', label: '대기' }, { value: 'approved', label: '승인' }, { value: 'rejected', label: '반려' }, { value: 'suspended', label: '중지' }];
const MAX_PHOTO = 30;
const MAX_VIDEO = 100 * 1024 * 1024;

interface Plan { title: string; description: string; price: string }
interface Form {
  name: string; phone: string; gender: string; category: string; intro: string; careerYears: number; career: string; tags: string[]; regions: string[]; languages: string[];
  photos: string[]; main: number; videos: string[]; plans: Plan[]; status: string; featured: boolean; logo: boolean; hidden: boolean;
}
interface ProDetail {
  id: string; userId?: string; user?: { id?: string; name?: string | null; phone?: string | null; profileImageUrl?: string | null } | null;
  gender?: string | null; shortIntro?: string | null; careerYears?: number | null; mainExperience?: string | null; detailHtml?: string | null; youtubeUrl?: string | null; tags?: string[] | null; status?: string;
  isFeatured?: boolean; showPartnersLogo?: boolean; isProfileHidden?: boolean; avgRating?: number | string | null; reviewCount?: number | null;
  images?: { imageUrl: string; isPrimary?: boolean }[]; languages?: { languageCode: string }[]; services?: { title?: string | null; description?: string | null; basePrice?: number | null }[];
  categories?: { category?: { name?: string } | null }[]; regions?: { region?: { name?: string } | null }[]; adminRelations?: RelData | null;
}
type Pane = 'app' | 'list' | 'body' | 'rel';

const digits = (v: string) => v.replace(/\D/g, '').slice(0, 9);
const same = (a: unknown, b: unknown) => JSON.stringify(a) === JSON.stringify(b);
const uiRegion = (r: string) => (r === '전국' ? '전국가능' : r);
const apiRegion = (r: string) => (r === '전국가능' ? '전국' : r);
const formOf = (d: ProDetail): Form => {
  const photos = (d.images || []).map((i) => i.imageUrl).filter(Boolean);
  const g = d.gender || '';
  return {
    name: d.user?.name || '', phone: typePhone(d.user?.phone || ''), gender: matchesGender(g, 'male') ? 'male' : matchesGender(g, 'female') ? 'female' : '',
    category: d.categories?.map((c) => c.category?.name).filter(Boolean)[0] || '', intro: d.shortIntro || '', careerYears: d.careerYears || 1, career: d.mainExperience || '',
    tags: (d.tags || []).filter(Boolean), regions: (d.regions || []).map((r) => uiRegion(r.region?.name || '')).filter(Boolean), languages: (d.languages || []).map((l) => l.languageCode).filter(Boolean),
    photos, main: Math.max(0, (d.images || []).findIndex((i) => i.isPrimary)), videos: String(d.youtubeUrl || '').split(/\n+/).map((s) => s.trim()).filter(Boolean),
    plans: (d.services || []).map((s) => ({ title: s.title || '', description: s.description || '', price: s.basePrice ? String(s.basePrice) : '' })),
    status: d.status || 'pending', featured: !!d.isFeatured, logo: !!d.showPartnersLogo, hidden: !!d.isProfileHidden,
  };
};
/** 바뀐 값만 서버 이름으로 */
function changes(f: Form, s: Form): Record<string, unknown> {
  const b: Record<string, unknown> = {};
  if (f.name.trim() !== s.name) b.name = f.name.trim();
  if (f.phone !== s.phone) b.phone = phoneDigits(f.phone);
  if (f.gender !== s.gender) b.gender = f.gender;
  if (f.category !== s.category) b.category = f.category;
  if (f.intro !== s.intro) b.shortIntro = f.intro;
  if (f.careerYears !== s.careerYears) b.careerYears = f.careerYears;
  if (f.career !== s.career) b.mainExperience = f.career;
  if (!same(f.tags, s.tags)) b.tags = f.tags;
  if (!same(f.regions, s.regions)) b.regions = f.regions.map(apiRegion);
  if (!same(f.languages, s.languages)) b.languages = f.languages;
  if (!same(f.photos, s.photos) || f.main !== s.main) { b.photos = f.photos; b.mainPhotoIndex = f.main; }
  if (!same(f.videos, s.videos)) b.youtubeUrl = f.videos.join('\n');
  if (!same(f.plans, s.plans)) b.services = f.plans.filter((p) => p.title.trim()).map((p) => ({ title: p.title.trim(), description: p.description.trim() || undefined, basePrice: Number(p.price || 0) }));
  if (f.status !== s.status) b.status = f.status;
  if (f.featured !== s.featured) b.isFeatured = f.featured;
  if (f.logo !== s.logo) b.showPartnersLogo = f.logo;
  if (f.hidden !== s.hidden) b.isProfileHidden = f.hidden;
  return b;
}

/** 두 줄로 놓는 체크 목록 — 목록에 없는 값(예전에 적은 것)도 뒤에 붙여 뺄 수 있게 */
function Checks({ label, all, values, onChange }: { label: string; all: string[]; values: string[]; onChange: (v: string[]) => void }) {
  const opts = [...all, ...values.filter((v) => !all.includes(v))].map((v) => ({ value: v, label: v.replace('(서울/인천/경기)', '') }));
  return <div className="ad3-two"><CtlChecks label={label} values={values} options={opts} onChange={onChange} /></div>;
}

type Channel = { id: string; title: string; description: string; thumbnail: string };
type Clip = { id: string; title: string; thumbnail: string };
/** 유튜브에서 찾기 — 채널을 고르고, 영상을 눌러 넣거나 뺀다 */
function YoutubeFinder({ open, onClose, videos, onToggle }: { open: boolean; onClose: () => void; videos: string[]; onToggle: (id: string) => void }) {
  const [channels, setChannels] = useState<Channel[] | null>(null);
  const [channel, setChannel] = useState<Channel | null>(null);
  const [clips, setClips] = useState<Clip[] | null>(null);
  const [busy, setBusy] = useState(false);
  const [bad, setBad] = useState(false);
  const picked = videos.map(youtubeId);
  const ask = async <T,>(query: string, key: string): Promise<T[]> => {
    setBusy(true);
    setBad(false);
    try { const r = await fetch(`/api/youtube?${query}`); if (!r.ok) throw new Error(); return (await r.json())[key] || []; } catch { setBad(true); return []; } finally { setBusy(false); }
  };
  const find = async (q: string) => { setChannel(null); setClips(null); setChannels(q ? await ask<Channel>(`action=searchChannels&q=${encodeURIComponent(q)}`, 'channels') : null); };
  const enter = async (c: Channel) => { setChannel(c); setClips(null); setClips(await ask<Clip>(`action=channelVideos&channelId=${encodeURIComponent(c.id)}`, 'videos')); };
  return (
    <Modal open={open} onClose={onClose} size="lg" title="유튜브에서 찾기" foot={<Foot><button type="button" className="main" onClick={onClose}>다 골랐어요</button></Foot>}>
      <CtlSearch value="" onSearch={(q) => void find(q)} placeholder="채널 이름" />
      <div style={{ minHeight: 300, marginTop: 14 }}>
        {busy ? <div style={{ display: 'grid', gap: 8 }}>{[0, 1, 2, 3].map((i) => <Sk key={i} h={56} style={{ borderRadius: 12 }} />)}</div>
          : bad ? <Empty mini plain title="유튜브에서 답을 받지 못했어요" desc="잠시 뒤 다시 찾아 주세요" />
            : channel ? (
              <>
                <div className="ad3-listtop"><p className="n"><b>{channel.title}</b></p><button type="button" className="ad3-link" onClick={() => { setChannel(null); setClips(null); }}>채널 다시 고르기</button></div>
                {clips?.length ? (
                  <div className="ad3-clips">
                    {clips.map((c, i) => {
                      const on = picked.includes(c.id);
                      return (
                        <button key={c.id} type="button" aria-pressed={on} className={on ? 'on' : ''} style={{ animationDelay: `${Math.min(i, 8) * 0.03}s` }} onClick={() => onToggle(c.id)}>
                          {/* eslint-disable-next-line @next/next/no-img-element */}
                          <span className="pic"><img src={c.thumbnail} alt="" loading="lazy" />{on && <em><IcCheck size={14} /></em>}</span>
                          <span className="t">{c.title}</span>
                        </button>
                      );
                    })}
                  </div>
                ) : clips && <Empty mini title="이 채널에는 영상이 없어요" />}
              </>
            ) : channels?.length ? (
              <div className="ad3-lines">
                {channels.map((c) => (
                  <button key={c.id} type="button" className="ad3-line" onClick={() => void enter(c)}>
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img src={c.thumbnail} alt="" style={{ flex: 'none', width: 36, height: 36, borderRadius: 18, objectFit: 'cover' }} /><div><p className="ad3-c1">{c.title}</p><p className="ad3-c2">{c.description}</p></div>
                  </button>
                ))}
              </div>
            ) : <Empty mini plain={!channels} title={channels ? '그런 이름의 채널이 없어요' : '채널 이름으로 찾아보세요'} desc={channels ? undefined : '채널을 고르면 올린 영상이 나와요'} />}
      </div>
    </Modal>
  );
}

export default function AdminProEditPage({ params }: { params: { id: string } }) {
  const path = `/api/v1/admin/pros/${params.id}`;
  const pro = useAdOne<ProDetail>(params.id, () => adminFetch('GET', path, undefined, { cache: false }));
  const d = pro.data;
  const saved = useMemo(() => (d ? formOf(d) : null), [d]);
  const [form, setForm] = useState<Form | null>(null);
  /** 저장하려고 보낸 순간의 값 — 저장하는 동안 더 고친 칸은 지키려고 */
  const sent = useRef<Form | null>(null);
  useEffect(() => {
    if (!saved) return;
    const at = sent.current;
    sent.current = null;
    setForm((now) => (!now || !at ? saved : { ...saved, ...Object.fromEntries(Object.entries(now).filter(([k, v]) => !same(v, at[k as keyof Form]))) }));
  }, [saved]);
  /** 이어진 기록만 다시 받은 것(고치던 값은 그대로) */
  const [rel, setRel] = useState<RelData | null>(null);
  const relations = rel || d?.adminRelations;

  const editor = useRef<RichEditorHandle>(null);
  /** 고친 본문. null = 안 건드림 */
  const [body, setBody] = useState<string | null>(null);
  const [pane, setPane] = useState<Pane>('app');
  const [part, setPart] = useState('');
  const [busy, setBusy] = useState(false);
  const [adding, setAdding] = useState(false);
  const [pct, setPct] = useState<number | null>(null);
  const [finder, setFinder] = useState(false);
  const [url, setUrl] = useState('');
  const videoFile = useRef<HTMLInputElement>(null);
  const stage = useRef<HTMLDivElement>(null);

  const diff = form && saved ? changes(form, saved) : {};
  const dirty = Object.keys(diff).length > 0 || body != null;
  useLeaveGuard(dirty);
  useAdminCrumb(saved?.name || null);
  const edit = (p: Partial<Form>) => setForm((f) => (f ? { ...f, ...p } : f));
  /** 지금 고치는 것이 보이는 미리보기로 — 목록 카드에만 보이는 값이면 목록으로 */
  const look = (where: Pane, at = '') => { setPane((now) => (now === 'body' && where === 'app' ? now : where)); setPart(at); };

  // 고치는 곳이 휴대폰 안에서 보이게 스르르
  useEffect(() => {
    if (!part) return;
    const t = window.setTimeout(() => {
      const el = stage.current?.querySelector<HTMLElement>(`[data-part='${part}']`);
      const box = el?.closest<HTMLElement>('.ad3-screen-in');
      if (!el || !box) return;
      const b = box.getBoundingClientRect();
      const k = b.height / box.offsetHeight || 1;
      box.scrollTo({ top: Math.max(0, box.scrollTop + (el.getBoundingClientRect().top - b.top) / k - 90), behavior: 'smooth' });
    }, 80);
    return () => window.clearTimeout(t);
  }, [part, pane, form?.videos.length]);

  const addPhotos = async (files: File[]) => {
    setAdding(true);
    try {
      const next = await Promise.all(files.map((f) => readImageAsCompressedDataUrl(f)));
      setForm((f) => (f ? { ...f, photos: [...f.photos, ...next.filter((x) => !f.photos.includes(x))].slice(0, MAX_PHOTO) } : f));
    } catch { toast.error('사진을 읽지 못했어요. 다른 사진으로 해 보세요'); } finally { setAdding(false); }
  };
  const addVideo = (raw: string) => {
    const v = raw.trim();
    if (!v || !form) return;
    if (!/^(https?:\/\/|\/uploads\/)/i.test(v)) { toast.error('https:// 로 시작하는 주소를 넣어 주세요'); return; }
    if (form.videos.includes(v) || (youtubeId(v) && form.videos.some((x) => youtubeId(x) === youtubeId(v)))) { toast('이미 넣은 영상이에요'); setUrl(''); return; }
    edit({ videos: [...form.videos, v] });
    setUrl('');
    look('app', 'videos');
  };
  const toggleYoutube = (id: string) => setForm((f) => (f ? { ...f, videos: f.videos.some((v) => youtubeId(v) === id) ? f.videos.filter((v) => youtubeId(v) !== id) : [...f.videos, `https://www.youtube.com/watch?v=${id}`] } : f));
  /** 영상 파일 — 커서 웹 서버를 거치지 않고 API 서버로 바로 올린다 */
  const uploadVideo = async (f?: File) => {
    if (!f) return;
    if (!f.type.startsWith('video/')) { toast.error('영상 파일만 올릴 수 있어요'); return; }
    if (f.size > MAX_VIDEO) { toast.error('100MB 이하 영상만 올릴 수 있어요'); return; }
    setPct(0);
    try {
      const data = new FormData();
      data.append('file', f, f.name || 'video');
      const token = useAuthStore.getState().accessToken;
      const key = localStorage.getItem('admin-key') || '';
      const direct = process.env.NEXT_PUBLIC_DIRECT_API_URL || 'https://affectionate-smile-production-6535.up.railway.app';
      const res = await axios.post<{ url: string }>(`${direct}/api/v1/admin/upload/video`, data, { headers: { ...(token ? { Authorization: `Bearer ${token}` } : {}), ...(key ? { 'x-admin-key': key } : {}) }, timeout: 300000, onUploadProgress: (e) => { if (e.total) setPct(Math.round((e.loaded / e.total) * 100)); } });
      const src = res.data?.url;
      if (!src) throw new Error('영상 주소를 받지 못했어요');
      setForm((x) => (x && !x.videos.includes(src) ? { ...x, videos: [...x.videos, src] } : x));
      look('app', 'videos');
      toast.success('영상을 올렸어요. 저장하면 앱에 보여요');
    } catch (e) { toast.error(failText(e, '영상을 올리지 못했어요'), { duration: 6000 }); } finally { setPct(null); }
  };

  /** 서버에 보내고, 받은 값으로 화면을 다시 채운다 */
  const send = async (patch: Record<string, unknown>, status: string) => {
    // ⚠ 서버는 상태를 안 보내면 임시 · 반려 사회자를 '대기'로 돌리고, 승인을 보내면 승인한 날을 오늘로 바꾼다
    //   → 승인 · 중지는 바꿀 때만, 그 밖의 상태는 늘 같이 보낸다
    const data = 'status' in patch || status === 'approved' || status === 'suspended' ? patch : { ...patch, status };
    const typed = editor.current?.getHTML();
    sent.current = form;
    const res = await adminFetch('PATCH', `${path}/full`, data).catch((e) => { sent.current = null; throw e; });
    const next: ProDetail = res && typeof res === 'object' && res.id ? res : await adminFetch('GET', path, undefined, { cache: false });
    clearAdminFetchCache();
    try {
      const { invalidateProCache } = await import('@/lib/api/discovery.api');
      invalidateProCache(params.id);
      invalidateProCache();
      localStorage.removeItem('freetiful-pros-cache-v6');
    } catch { /* 손님 화면 캐시는 곧 저절로 바뀐다 */ }
    setRel(null);
    pro.put(next);
    if (editor.current?.getHTML() === typed) { editor.current?.setHTML(next.detailHtml || ''); setBody(null); }
    if ('status' in patch) recountBadges();
  };
  const save = async () => {
    if (!form || !saved || !d || busy || !dirty) return;
    if (!form.name.trim()) { toast.error('이름을 써 주세요'); return; }
    if (form.plans.some((p) => !p.title.trim() && (p.price || p.description.trim()))) { toast.error('플랜 이름을 써 주세요'); return; }
    if (form.status !== saved.status && form.status === 'suspended' && !(await adminConfirm({ title: `${saved.name} 사회자를 중지할까요?`, description: '앱 목록과 검색에서 빠지고, 다시 승인할 때까지 안 보여요.', confirmText: '중지하기' }))) return;
    const patch = { ...diff, ...(body != null ? { detailHtml: editor.current?.getHTML() ?? body } : {}) };
    // 되돌리기 = 같은 칸을 예전 값으로
    const back: Record<string, unknown> = { ...changes(saved, form), ...(body != null ? { detailHtml: d.detailHtml || '' } : {}) };
    const was = saved.status;
    setBusy(true);
    try {
      await send(patch, form.status);
      if ('status' in patch) toast.success('저장했어요');
      else toastUndo('저장했어요', async () => { try { await send(back, was); toast.success('저장하기 전으로 되돌렸어요'); } catch (e) { toast.error(failText(e, '되돌리지 못했어요')); } });
    } catch (e) { toast.error(failText(e, 'phone' in patch ? '저장하지 못했어요. 이 번호를 쓰는 회원이 이미 있는지 봐 주세요' : '저장하지 못했어요'), { duration: 8000 }); } finally { setBusy(false); }
  };
  useSaveKey(() => void save(), dirty);

  const p: ProLook | null = form && {
    name: form.name.trim(), category: form.category, intro: form.intro, careerYears: form.careerYears, career: form.career, tags: form.tags, regions: form.regions, languages: form.languages, gender: form.gender,
    photos: form.photos.length ? [form.photos[form.main] || form.photos[0], ...form.photos.filter((_, i) => i !== form.main)] : [], videos: form.videos, prime: form.featured || form.logo,
    html: body ?? d?.detailHtml ?? '', rating: Number(d?.avgRating || 0), reviews: d?.reviewCount || 0,
  };
  const unseen = !form ? '' : form.hidden ? '숨겨서 앱에는 안 보여요' : form.status !== 'approved' ? '승인 전이라 앱에는 안 보여요' : '';
  const years = Array.from(new Set([...Array.from({ length: 30 }, (_, i) => i + 1), form?.careerYears || 1])).sort((a, b) => a - b);
  const plan = (i: number, x: Partial<Plan>) => edit({ plans: (form?.plans || []).map((s, k) => (k === i ? { ...s, ...x } : s)) });
  const relCount = Object.values(relations || {}).reduce((a, l) => a + (Array.isArray(l) ? l.length : 0), 0);

  return (
    <>
      <AdminHeadActions>
        {d && (
          <PopMenu label="더 보기" items={[
            { key: 'app', label: '앱 화면으로 보기', onClick: () => window.open(`/pros/${d.id}`, '_blank', 'noreferrer') },
            dirty && { key: 'reset', label: '고친 것 모두 되돌리기', onClick: () => { setForm(saved); editor.current?.setHTML(d.detailHtml || ''); setBody(null); } },
          ]}
          ><IcMore size={18} /></PopMenu>
        )}
        <Link className="ad3-hb" href="/admin/pros">나가기</Link>
        <Hb tone="dark" disabled={!dirty || pct != null} busy={busy} title="저장하기 ⌘S" onClick={() => void save()}>{busy ? '저장하는 중' : '저장하기'}</Hb>
      </AdminHeadActions>
      <EditSplit
        controls={!form ? (pro.error ? <ErrorNote error={pro.error} what="사회자 정보를" onRetry={pro.reload} /> : <DetailSkeleton />) : (
          <>
            <Ctl title="앱에 보이기" help="여기서 상태를 바꾸면 사회자에게 알림이 가지 않아요. 알림과 함께 승인 · 반려하려면 사회자 목록에서 해 주세요.">
              <CtlSeg label="상태" value={form.status} options={STATUS} onChange={(status) => edit({ status })} />
              <div style={{ marginTop: 10 }}>
                <CtlSwitch label="추천 노출"><Switch on={form.featured} label="추천 노출" onChange={(featured) => { edit({ featured }); look('app', 'name'); }} /></CtlSwitch>
                <CtlSwitch label="파트너 로고"><Switch on={form.logo} label="파트너 로고" onChange={(logo) => { edit({ logo }); look('app', 'name'); }} /></CtlSwitch>
                <CtlSwitch label="프로필 숨기기" help="켜면 홈, 베스트 사회자, 사회자 목록과 검색에서 바로 빠져요."><Switch on={form.hidden} label="프로필 숨기기" onChange={(hidden) => edit({ hidden })} /></CtlSwitch>
              </div>
            </Ctl>
            <Ctl title="기본 정보">
              <CtlBox>
                <Field label="이름" required><Input value={form.name} maxLength={40} bad={!form.name.trim()} onFocus={() => look('app', 'name')} onChange={(e) => edit({ name: e.target.value })} /></Field>
                <Field label="전화번호"><Input type="tel" inputMode="tel" value={form.phone} placeholder="010-0000-0000" onChange={(e) => edit({ phone: typePhone(e.target.value) })} /></Field>
                <Field label="분류" as="div"><Select value={form.category} ariaLabel="분류" options={[...(form.category ? [] : [{ value: '', label: '고르기' }]), ...Array.from(new Set([...KINDS, form.category])).filter(Boolean).map((v) => ({ value: v, label: v }))]} onChange={(category) => { edit({ category }); look('app', 'name'); }} /></Field>
                <Field label="경력" as="div"><Select value={String(form.careerYears)} ariaLabel="경력" options={years.map((y) => ({ value: String(y), label: `${y}년` }))} onChange={(v) => { edit({ careerYears: Number(v) }); look('list'); }} /></Field>
              </CtlBox>
              <div style={{ marginTop: 10 }}><CtlSeg label="성별" value={form.gender} options={[{ value: 'male', label: '남성' }, { value: 'female', label: '여성' }]} onChange={(gender) => edit({ gender })} /></div>
            </Ctl>
            <Ctl title="소개" help="한 줄 소개는 사회자 목록 카드에, 주요 경력은 상세 화면에 보여요. 경력은 줄마다 하나씩, 여섯 줄까지 보여요.">
              <Field label="한 줄 소개" count={`${form.intro.length}/50`}><Input value={form.intro} maxLength={50} placeholder="예) 하객까지 편안한 예식을 만들어요" onFocus={() => look('list')} onChange={(e) => edit({ intro: e.target.value })} /></Field>
              <Field label="주요 경력"><Area minRows={3} value={form.career} placeholder={'예) 지역 방송 아나운서 5년\n결혼식 사회 300회'} onFocus={() => look('app', 'career')} onChange={(e) => edit({ career: e.target.value })} /></Field>
              <CtlWide onClick={() => setPane('body')}>상세 본문 고치기</CtlWide>
            </Ctl>
            <Ctl title="사진" help="누르면 대표 사진이 되고, 끌면 순서가 바뀌어요. 대표 사진은 프로필과 채팅에도 쓰여요. 파일을 끌어다 놓아도 올라가요.">
              <Photos items={form.photos} max={MAX_PHOTO} busy={adding} main={form.main} onMain={(main) => { edit({ main }); look('app', 'photos'); }} onFiles={(f) => { void addPhotos(f); look('app', 'photos'); }} onChange={(photos) => { edit({ photos }); look('app', 'photos'); }} />
            </Ctl>
            <Ctl title="소개 영상">
              {form.videos.length > 0 && (
                <div className="ad3-vids">
                  {form.videos.map((v) => {
                    const id = youtubeId(v);
                    return (
                      <div key={v} className="ad3-morph">
                        {/* eslint-disable-next-line @next/next/no-img-element */}
                        {id ? <img src={`https://i.ytimg.com/vi/${id}/mqdefault.jpg`} alt="" /> : <video src={`${v}#t=0.1`} muted playsInline preload="metadata" />}
                        <a href={v} target="_blank" rel="noopener noreferrer"><b>{id ? '유튜브' : '올린 영상'}</b><small>{v.replace(/^https?:\/\/(www\.)?/, '')}</small></a>
                        <button type="button" aria-label="이 영상 빼기" title="빼기" onClick={() => edit({ videos: form.videos.filter((x) => x !== v) })}><IcX size={14} /></button>
                      </div>
                    );
                  })}
                </div>
              )}
              <CtlWide onClick={() => setFinder(true)}>유튜브에서 찾기</CtlWide>
              <CtlWide disabled={pct != null} onClick={() => videoFile.current?.click()}>{pct == null ? '영상 파일 올리기' : pct < 100 ? `올리는 중 ${pct}%` : '마무리하는 중'}</CtlWide>
              <div style={{ marginTop: 6 }}><Input type="text" inputMode="url" value={url} aria-label="영상 주소" placeholder="주소를 붙여 넣고 Enter" onFocus={() => look('app', 'videos')} onChange={(e) => setUrl(e.target.value)} onKeyDown={(e) => { if (e.key === 'Enter' && !e.nativeEvent.isComposing) { e.preventDefault(); addVideo(url); } }} onBlur={() => { if (youtubeId(url)) addVideo(url); }} /></div>
              <input ref={videoFile} type="file" accept="video/*" hidden onChange={(e) => { void uploadVideo(e.target.files?.[0]); e.target.value = ''; }} />
            </Ctl>
            <Ctl title="전문 영역" help="상세 화면에는 앞의 다섯 개가 보여요.">
              {([['웨딩 · 가족 행사', WEDDING], ['기업 · 공식 행사', EVENT], ['그 밖에', ETC]] as const).map(([t, all]) => <div key={t} className="ad3-sub"><p>{t}</p><div className="ad3-two"><CtlChecks label={t} values={form.tags} options={all.map((v) => ({ value: v, label: v }))} onChange={(tags) => { edit({ tags }); look('app', 'tags'); }} /></div></div>)}
              {form.tags.some((t) => !FIELDS.includes(t)) && <div className="ad3-sub"><p>사회자가 적은 태그</p><div className="ad3-two"><CtlChecks label="사회자가 적은 태그" values={form.tags} options={(saved?.tags || []).concat(form.tags).filter((t, i, a) => !FIELDS.includes(t) && a.indexOf(t) === i).map((v) => ({ value: v, label: v }))} onChange={(tags) => { edit({ tags }); look('app', 'tags'); }} /></div></div>}
            </Ctl>
            <Ctl title="갈 수 있는 지역"><Checks label="갈 수 있는 지역" all={REGIONS} values={form.regions} onChange={(regions) => { edit({ regions }); look('list'); }} /></Ctl>
            <Ctl title="외국어"><Checks label="외국어" all={LANGS} values={form.languages} onChange={(languages) => { edit({ languages }); look('list'); }} /></Ctl>
            <Ctl title="서비스 · 가격" help="맨 위 플랜의 가격이 이 사회자의 기본 가격이에요.">
              {form.plans.map((s, i) => (
                <div key={i} className="ad3-boxed ad3-plan ad3-morph">
                  <Field label={i ? `플랜 ${i + 1}` : '플랜 1 · 기본 가격'} as="div"><Input value={s.title} maxLength={40} placeholder="예) 1부 예식" aria-label="플랜 이름" onChange={(e) => plan(i, { title: e.target.value })} /></Field>
                  <Input unit="원" inputMode="numeric" value={s.price ? num(Number(s.price)) : ''} placeholder="0" aria-label="가격" onChange={(e) => plan(i, { price: digits(e.target.value) })} />
                  <Area minRows={2} value={s.description} placeholder="무엇을 해 주는지" aria-label="설명" onChange={(e) => plan(i, { description: e.target.value })} />
                  <button type="button" className="x" aria-label={`플랜 ${i + 1} 빼기`} title="빼기" onClick={() => edit({ plans: form.plans.filter((_, k) => k !== i) })}><IcX size={14} /></button>
                </div>
              ))}
              <CtlWide onClick={() => edit({ plans: [...form.plans, { title: form.plans.length ? '' : '기본 플랜', description: '', price: '' }] })}>플랜 더하기</CtlWide>
            </Ctl>
          </>
        )}
        stage={!form || !p ? <Sk w={300} h={620} style={{ borderRadius: 34 }} /> : (
          <div ref={stage} className="ad3-pane" data-pane={pane}>
            <div className="ad3-panebar"><CtlSeg label="오른쪽에 볼 것" value={pane} options={[{ value: 'app', label: '상세 화면' }, { value: 'list', label: '목록 카드' }, { value: 'body', label: '본문 고치기' }, { value: 'rel', label: `기록 ${num(relCount)}` }]} onChange={(v) => { setPane(v as Pane); setPart(v === 'body' ? 'body' : ''); }} /></div>
            <div className="ad3-pane-in">
              <div className="edit" hidden={pane !== 'body'}>
                <RichEditor ref={editor} defaultValue={d?.detailHtml || ''} placeholder="사회자 상세 화면에 보일 글이에요. 제목 · 사진 · 맞춤을 자유롭게 쓸 수 있어요" onChange={(html, changed) => { setBody(changed ? html : null); setPart('body'); }} />
              </div>
              {pane === 'rel' ? <div className="rel"><Relations side="pro" relations={relations} onChanged={async () => setRel((await adminFetch('GET', path, undefined, { cache: false })).adminRelations || {})} /></div> : (
                <div className="view">
                  <Phone topKey={pane} right={unseen ? <Tag sm tone="orange">{unseen}</Tag> : undefined}>
                    <div key={pane === 'list' ? 'list' : 'app'} className="ad3-morph">{pane === 'list' ? <ProListLook p={p} /> : <ProDetailLook p={p} />}</div>
                  </Phone>
                </div>
              )}
            </div>
          </div>
        )}
      />
      <YoutubeFinder open={finder} onClose={() => { setFinder(false); look('app', 'videos'); }} videos={form?.videos || []} onToggle={toggleYoutube} />
    </>
  );
}
