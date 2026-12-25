'use client';

import Link from 'next/link';
import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react';
import toast from 'react-hot-toast';
import { adminConfirm } from './adminDialog';
import { formatKstDateTime } from './adminEvent';
import { adminFetch } from './adminFetch';
import { DetailSkeleton, Empty, ErrorNote, failText, Field, Foot, Input, Modal, num, PopMenu, ro, Sec, Sk, Stats, Switch, Tag, toastUndo, Who, type Tone } from './ad3/bits';
import { useAdOne } from './ad3/hooks';
import { IcEdit, IcMore } from './ad3/icons';
import { AppPost } from './ad3/post';
import { Detail } from './ad3/split';

/* 커뮤니티(웨딩숲) 관리 — 글 · 댓글 · 신고 · 닉네임이 같이 쓰는 부품.
 * 숨기기 · 닉네임 바꾸기는 그 자리에서 바로 되고 되돌릴 수 있다. 완전히 지우기만 한 번 묻는다. */

export interface CAuthor { id: string | null; isOperator?: boolean; nickname: string; realName: string | null; role: string | null; avatar: string | null }
export interface CGroup { id: string; name: string; children: { id: string; name: string }[] }
interface CSummary { posts: number; postsToday: number; hiddenPosts: number; comments: number; commentsToday: number; reportsPending: number }
interface CComment { id: string; parentId: string | null; content: string; isActive: boolean; createdAt: string; author: CAuthor; likeCount: number; reportCount: number }
interface CReport { id: string; targetType: string; commentId: string | null; reason: string; detail: string | null; status: string; createdAt: string; reporter: string }
interface CPost {
  id: string; title: string; content: string; type: string; isActive: boolean; createdAt: string;
  group: { id: string | null; name: string | null; parentName: string | null };
  author: CAuthor; images: string[]; likeCount: number; viewCount: number;
  poll: { id: string; text: string; votes: number }[]; comments: CComment[]; reports: CReport[];
}

const BASE = '/api/v1/admin/community';
const ROLE: Record<string, string> = { general: '회원', pro: '사회자', business: '업체', admin: '운영자', operator: '운영팀' };
export const roleText = (r?: string | null) => (r ? ROLE[r] || r : '');
export const POST_KIND: Record<string, string> = { poll: '투표', quiz: '퀴즈' };
/** 신고 상태 — 서버 값(접수 · 처리 · 기각) */
export const REPORT_STATUS: Record<string, [string, Tone]> = { 접수: ['처리 대기', 'red'], 처리: ['숨겼어요', 'gray'], 기각: ['그대로 뒀어요', 'gray'] };

/** '방금 · N분 전 · N시간 전 · N일 전' (7일 넘으면 날짜) */
export function ago(iso: string): string {
  const diff = Date.now() - new Date(iso).getTime();
  if (!Number.isFinite(diff)) return '';
  const m = Math.floor(diff / 60000);
  if (m < 1) return '방금';
  if (m < 60) return `${m}분 전`;
  const h = Math.floor(m / 60);
  if (h < 24) return `${h}시간 전`;
  const d = Math.floor(h / 24);
  return d < 7 ? `${d}일 전` : formatKstDateTime(iso).split(' ').slice(0, 2).join(' ');
}

/* ── 소식 — 숨기기 · 지우기 · 닉네임이 바뀌면 목록과 상세 판이 제자리에서 따라 바뀐다 ── */

type News =
  | { kind: 'post'; id: string; on: boolean | null /* null = 지워짐 */ }
  | { kind: 'comment'; id: string; on: boolean }
  | { kind: 'nick'; id: string; nickname: string }
  /** 서버에 닿았다 — 맨 위 숫자를 다시 센다 */
  | { kind: 'saved' };
const NEWS = 'admin:community';
const tell = (d: News) => window.dispatchEvent(new CustomEvent(NEWS, { detail: d }));
export const tellSaved = () => tell({ kind: 'saved' });
export function useCommunityNews(fn: (n: News) => void) {
  const ref = useRef(fn);
  ref.current = fn;
  useEffect(() => {
    const on = (e: Event) => ref.current((e as CustomEvent).detail as News);
    window.addEventListener(NEWS, on);
    return () => window.removeEventListener(NEWS, on);
  }, []);
}
const renamed = <A extends CAuthor | null | undefined>(a: A, id: string, nickname: string): A => (a && a.id === id ? { ...a, nickname } : a);
/** 목록 줄의 작성자 이름만 바꾸기 */
export function renameIn<T extends { author?: CAuthor | null; targetAuthor?: CAuthor | null }>(rows: T[], id: string, nickname: string): T[] {
  return rows.map((r) => ({ ...r, ...(r.author ? { author: renamed(r.author, id, nickname) } : {}), ...(r.targetAuthor ? { targetAuthor: renamed(r.targetAuthor, id, nickname) } : {}) }));
}

const flying = new Set<string>();
/** 글 · 댓글 보이기/숨기기 — 화면 먼저 바꾸고 저장, 안 되면 제자리로. 6초 동안 되돌릴 수 있다 */
export async function showIt(kind: 'post' | 'comment', id: string, on: boolean, { back = false, reports = 0 } = {}) {
  if (flying.has(id)) return;
  flying.add(id);
  tell({ kind, id, on });
  try {
    await adminFetch('PATCH', `${BASE}/${kind === 'post' ? 'posts' : 'comments'}/${id}`, { isActive: on });
    const what = kind === 'post' ? '글' : '댓글';
    // 숨기면 걸려 있던 신고가 함께 닫힌다 — 되돌려도 신고는 닫힌 채다
    if (back) toast.success(on ? `${what}을 다시 보이게 했어요${reports ? '. 신고는 처리한 걸로 남아요' : ''}` : '다시 숨겼어요');
    else toastUndo(on ? `${what}을 다시 보이게 했어요` : `${what}을 숨겼어요`, () => showIt(kind, id, !on, { back: true, reports }));
    tell({ kind: 'saved' });
  } catch (e) {
    tell({ kind, id, on: !on });
    toast.error(failText(e, '바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요'));
  } finally {
    flying.delete(id);
  }
}

/* ── 맨 위 숫자 ── */
export function CommunityStats() {
  const [s, setS] = useState<CSummary | null>(null);
  const load = useCallback(() => { adminFetch('GET', `${BASE}/summary`, undefined, { cache: false }).then(setS).catch(() => undefined); }, []);
  useEffect(load, [load]);
  useCommunityNews((n) => { if (n.kind === 'saved' || (n.kind === 'post' && n.on === null)) load(); });
  return (
    <Stats
      loading={!s}
      items={[
        { label: '보이는 글', value: s?.posts || 0, unit: '개', sub: s && `숨긴 글 ${num(s.hiddenPosts)}개` },
        { label: '오늘 새 글', value: s?.postsToday || 0, unit: '개', sub: s && `오늘 댓글 ${num(s.commentsToday)}개` },
        { label: '보이는 댓글', value: s?.comments || 0, unit: '개' },
        { label: '처리할 신고', value: s?.reportsPending || 0, unit: '건', tone: s?.reportsPending ? 'red' : undefined, sub: s && (s.reportsPending ? <Link className="ad3-link" href="/admin/community/reports">신고 보러 가기</Link> : '모두 처리했어요') },
      ]}
    />
  );
}

/* ── 작성자 칸 ── */
const canRename = (a: CAuthor) => !!a.id && !a.isOperator && a.role !== 'operator';
/** 프사 · 웨딩숲 이름 / 실제 이름 · 역할 — onRename 을 주면 이름 옆 연필(운영 프로필은 운영 콘텐츠에서 바꾼다) */
export function Author({ a, size, onRename, sub }: { a: CAuthor; size?: 'sm'; onRename?: (userId: string) => void; sub?: ReactNode }) {
  return (
    <Who
      src={a.avatar}
      name={a.nickname}
      size={size}
      sub={sub ?? [a.realName && a.realName !== a.nickname ? a.realName : '', roleText(a.role)].filter(Boolean).join(' · ')}
      right={onRename && canRename(a) && (
        <button type="button" className="ad3-ib ad3-pen" aria-label={`${a.nickname} 닉네임 바꾸기`} title="닉네임 바꾸기" onClick={(e) => { e.stopPropagation(); onRename(a.id as string); }}><IcEdit size={15} /></button>
      )}
    />
  );
}

/* ── 닉네임 바꾸기(261004 사장 '부적절한 닉네임일 수 있으니') — 창과 닉네임 탭 상세 판이 같은 칸을 쓴다 ── */
export type NickSource = 'auto' | 'custom' | 'admin' | 'name';
type NickInfo = { userId: string; nickname: string; autoNickname: string; source: NickSource; realName: string | null; role: string; avatar: string | null };
export const NICK_SOURCE: Record<NickSource, [string, Tone]> = { auto: ['자동 닉네임', 'gray'], custom: ['직접 정함', 'blue'], admin: ['관리자가 바꿈', 'orange'], name: ['실명 표시', 'gray'] };

export function useNickForm(userId: string | null, onDone?: () => void) {
  const [value, setValue] = useState('');
  const [reason, setReason] = useState('');
  const [suggest, setSuggest] = useState<string[]>([]);
  const [busy, setBusy] = useState(false);
  const one = useAdOne<NickInfo>(userId, (id) => adminFetch('GET', `${BASE}/members/${id}/nickname`, undefined, { cache: false }));
  const info = one.data;
  const more = useCallback(() => { adminFetch('GET', `${BASE}/nickname-suggestions`, undefined, { cache: false }).then((d) => setSuggest(d.items || [])).catch(() => setSuggest([])); }, []);
  useEffect(() => { setValue(''); setReason(''); if (userId) more(); }, [userId, more]);

  const nick = value.replace(/\s+/g, ' ').trim();
  const ok = nick.length >= 2 && nick !== info?.nickname;
  const put = (id: string, nickname: string, why?: string) => adminFetch('PUT', `${BASE}/members/${id}/nickname`, { nickname, reason: why || undefined });
  const reset = (id: string, why?: string) => adminFetch('DELETE', `${BASE}/members/${id}/nickname${why ? `?reason=${encodeURIComponent(why)}` : ''}`);
  const own = info?.source === 'custom' || info?.source === 'admin';

  /** 바꾼 뒤 앞 이름으로 — 자동 · 실명이던 사람은 정한 닉네임을 지워야 제자리다 */
  const undoTo = (was: NickInfo) => async () => {
    try {
      const r = was.source === 'custom' || was.source === 'admin' ? await put(was.userId, was.nickname, '되돌리기') : await reset(was.userId, '되돌리기');
      tell({ kind: 'nick', id: was.userId, nickname: r.nickname || was.nickname });
      toast.success(`‘${was.nickname}’ 이름으로 되돌렸어요`);
    } catch (e) { toast.error(failText(e, '되돌리지 못했어요')); }
  };
  const run = async (job: () => Promise<{ changed?: boolean; nickname?: string }>, done: (name: string) => string, same: string, name: string) => {
    if (!info || busy) return;
    setBusy(true);
    try {
      const r = await job();
      if (!r.changed) toast(same);
      else {
        const now = r.nickname || name;
        toastUndo(done(now), undoTo(info));
        tell({ kind: 'nick', id: info.userId, nickname: now });
      }
      setValue('');
      setReason('');
      onDone?.();
    } catch (e) {
      toast.error(failText(e, '바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요'), { duration: 6000 });
    } finally {
      setBusy(false);
    }
  };
  const save = () => { if (ok && info) void run(() => put(info.userId, nick, reason.trim()), (n) => `‘${n}’ 이름으로 바꿨어요`, '지금 닉네임과 같아요', nick); };
  const restore = () => { if (info) void run(() => reset(info.userId, reason.trim()), (n) => `원래 이름 ‘${n}’${ro(n)} 돌렸어요`, '이미 원래 닉네임이에요', info.autoNickname); };
  useCommunityNews((n) => { if (n.kind === 'nick' && n.id === userId) void one.reload(); });

  const body = one.error ? <ErrorNote error={one.error} what="회원 정보를" onRetry={one.reload} /> : !info ? <Sk h={210} style={{ borderRadius: 16 }} /> : (
    <>
      <div className="ad3-app-box">
        <AppPost p={{ name: nick || info.nickname, avatar: info.avatar, role: info.role === 'pro' ? '사회자' : null, group: '웨딩숲 글', likes: 0, comments: 0 }} blank side={<Tag tone={NICK_SOURCE[info.source][1]}>{NICK_SOURCE[info.source][0]}</Tag>} />
      </div>
      <Field label="새 닉네임" count={`${value.length}/12`} help="한글 · 영문 · 숫자로 2~12자. 운영진이나 사회자처럼 보이는 말은 쓸 수 없어요. 바꾸면 예전 글과 댓글까지 새 이름으로 보여요.">
        <Input data-autofocus="" value={value} maxLength={12} placeholder={info.autoNickname} onChange={(e) => setValue(e.target.value)} onKeyDown={(e) => { if (e.key === 'Enter' && !e.nativeEvent.isComposing) save(); }} />
      </Field>
      <div className="ad3-picks" style={{ margin: '8px 0 18px' }}>
        {suggest.map((x) => <button key={x} type="button" className={value === x ? 'on' : ''} onClick={() => setValue(x)}>{x}</button>)}
        <button type="button" onClick={more}><small>다른 추천</small></button>
      </div>
      <Field label="까닭" help="변경 이력에만 남아요. 회원에게는 보이지 않아요.">
        <Input value={reason} maxLength={200} placeholder="예: 욕설이 들어간 닉네임" onChange={(e) => setReason(e.target.value)} />
      </Field>
    </>
  );
  const foot = (
    <Foot>
      {own && <button type="button" disabled={busy} onClick={restore} title={`원래 이름: ${info?.autoNickname}`}>원래 이름으로</button>}
      <button type="button" className="main" disabled={busy || !ok} onClick={save}>{busy ? '바꾸는 중' : '바꾸기'}</button>
    </Foot>
  );
  return { info, body, foot, busy, loading: one.loading };
}

function NickModal({ userId, onClose }: { userId: string | null; onClose: () => void }) {
  const f = useNickForm(userId, onClose);
  return <Modal open={!!userId} onClose={onClose} title="웨딩숲 닉네임 바꾸기" foot={f.foot} busy={f.busy}>{f.body}</Modal>;
}
/** 화면마다 — const nick = useNickModal(); <Author onRename={nick.open} /> … {nick.modal} */
export function useNickModal() {
  const [id, setId] = useState<string | null>(null);
  const close = useCallback(() => setId(null), []);
  return { open: setId, modal: <NickModal userId={id} onClose={close} /> };
}

/* ── 글 상세 판 ── */
export function PostDetail({ rowId, postId, focus, title = '글', onClose, onPrev, onNext, onRename, top, foot }: {
  /** 목록 줄 — 바뀌면 내용이 갈아 끼워진다 */
  rowId: string;
  /** 비면 '지워진 글' */
  postId: string | null | undefined;
  /** 짚어 줄 댓글 */
  focus?: string | null;
  title?: string;
  onClose: () => void;
  onPrev?: (() => void) | null;
  onNext?: (() => void) | null;
  onRename: (userId: string) => void;
  /** 글 위에 먼저 보일 것(신고 내용) */
  top?: ReactNode;
  foot?: ReactNode;
}) {
  const one = useAdOne<CPost>(postId, (id) => adminFetch('GET', `${BASE}/posts/${id}`, undefined, { cache: false }));
  const p = one.data;
  const box = useRef<HTMLDivElement>(null);
  const [busy, setBusy] = useState(false);

  useCommunityNews((n) => {
    if (!p) return;
    if (n.kind === 'post' && n.id === p.id && n.on !== null) one.put({ ...p, isActive: n.on });
    if (n.kind === 'comment') one.put({ ...p, comments: p.comments.map((c) => (c.id === n.id ? { ...c, isActive: n.on } : c)) });
    if (n.kind === 'nick') one.put({ ...p, author: renamed(p.author, n.id, n.nickname), comments: p.comments.map((c) => ({ ...c, author: renamed(c.author, n.id, n.nickname) })) });
  });
  // 댓글 · 신고에서 열었으면 그 댓글까지 데려간다
  const ready = !!p;
  useEffect(() => {
    if (!ready || !focus) return;
    const t = window.setTimeout(() => box.current?.querySelector(`[data-c="${CSS.escape(focus)}"]`)?.scrollIntoView({ block: 'center', behavior: 'smooth' }), 420);
    return () => window.clearTimeout(t);
  }, [ready, focus, rowId]);

  const remove = async () => {
    if (!p) return;
    if (!(await adminConfirm({ title: '이 글을 완전히 지울까요?', description: '댓글 · 좋아요 · 투표까지 모두 사라지고 되돌릴 수 없어요. 잠깐 안 보이게만 하려면 글 숨기기를 쓰세요.', confirmText: '완전히 지우기' }))) return;
    setBusy(true);
    try {
      await adminFetch('DELETE', `${BASE}/posts/${p.id}`);
      toast.success('글을 지웠어요');
      onClose();
      tell({ kind: 'post', id: p.id, on: null });
    } catch (e) {
      toast.error(failText(e, '지우지 못했어요'));
    } finally {
      setBusy(false);
    }
  };

  const votes = p?.poll.reduce((a, o) => a + o.votes, 0) || 0;
  const reports = p?.reports.filter((r) => r.targetType !== 'comment') || [];
  const waiting = reports.filter((r) => r.status === '접수').length;
  return (
    <Detail
      id={rowId}
      title={title}
      onClose={onClose}
      onPrev={onPrev}
      onNext={onNext}
      actions={p && <PopMenu label="더 보기" items={[{ key: 'del', label: '글 완전히 지우기', disabled: busy, onClick: () => void remove() }]}><IcMore size={18} /></PopMenu>}
      foot={foot ?? (p && (
        <Foot>
          {p.isActive && <a href={`/community/${p.id}`} target="_blank" rel="noreferrer">앱 화면으로 보기</a>}
          <button type="button" className="main" onClick={() => void showIt('post', p.id, !p.isActive, { reports: waiting })}>{p.isActive ? '글 숨기기' : '다시 보이기'}</button>
        </Foot>
      ))}
    >
      {top}
      {!postId ? <Empty mini title="지워진 글이에요" /> : one.error ? <ErrorNote error={one.error} what="글을" onRetry={one.reload} /> : !p ? <DetailSkeleton /> : (
        <div ref={box}>
          {!p.isActive && <p className="ad3-note" style={{ marginBottom: 14 }}>숨긴 글이에요. 앱에서는 보이지 않아요</p>}
          <div className="ad3-app-box">
            <AppPost
              linkImages
              p={{
                name: p.author.nickname, avatar: p.author.avatar, role: p.author.isOperator ? '운영팀' : p.author.role === 'pro' ? '사회자' : null,
                when: <span title={formatKstDateTime(p.createdAt)}>{ago(p.createdAt)}{p.author.realName && p.author.realName !== p.author.nickname ? ` · ${p.author.realName}` : ''}</span>,
                title: p.title, content: p.content, images: p.images, group: [p.group.parentName, p.group.name].filter(Boolean).join(' · ') || null,
                likes: p.likeCount, comments: p.comments.filter((c) => c.isActive).length, views: p.viewCount,
              }}
              side={canRename(p.author) && <button type="button" className="ad3-ib" aria-label={`${p.author.nickname} 닉네임 바꾸기`} title="닉네임 바꾸기" onClick={() => onRename(p.author.id as string)}><IcEdit size={16} /></button>}
            />
          </div>
          {p.poll.length > 0 && (
            <Sec title={POST_KIND[p.type] || '투표'} n={`${num(votes)}표`}>
              <div className="ad3-poll">
                {p.poll.map((o) => {
                  const pct = votes ? Math.round((o.votes / votes) * 100) : 0;
                  return <div key={o.id}><i style={{ width: `${pct}%` }} aria-hidden="true" /><span>{o.text}</span><b>{pct}%</b><small>{num(o.votes)}표</small></div>;
                })}
              </div>
            </Sec>
          )}
          {reports.length > 0 && !top && (
            <Sec title="이 글에 온 신고" n={reports.length}>
              {reports.map((r) => <ReportLine key={r.id} r={r} />)}
            </Sec>
          )}
          <Sec title="댓글" n={p.comments.length} help={p.comments.length ? '스위치를 끄면 앱에서 그 댓글만 사라져요.' : undefined}>
            {!p.comments.length ? <Empty mini title="아직 댓글이 없어요" /> : (
              <div className="ad3-cmts">
                {p.comments.map((c) => (
                  <div key={c.id} data-c={c.id} className={c.parentId ? 're' : ''} data-on={c.id === focus ? '' : undefined} data-off={c.isActive ? undefined : ''}>
                    <div className="h">
                      <Author a={c.author} size="sm" onRename={onRename} />
                      <time title={formatKstDateTime(c.createdAt)}>{ago(c.createdAt)}</time>
                      <Switch on={c.isActive} label="댓글 보이기" onChange={(v) => void showIt('comment', c.id, v, { reports: c.reportCount })} />
                    </div>
                    <p>{c.content}</p>
                    {(c.likeCount > 0 || c.reportCount > 0) && <span className="m">{c.likeCount > 0 && `좋아요 ${num(c.likeCount)}`}{c.reportCount > 0 && <Tag sm tone="red">신고 {c.reportCount}</Tag>}</span>}
                  </div>
                ))}
              </div>
            )}
          </Sec>
        </div>
      )}
    </Detail>
  );
}

/** 신고 한 줄 — 까닭 · 자세한 말 / 누가 · 언제 */
export function ReportLine({ r }: { r: Pick<CReport, 'reason' | 'detail' | 'status' | 'reporter' | 'createdAt'> }) {
  return (
    <div className="ad3-report">
      <Tag tone={r.status === '접수' ? 'red' : 'gray'}>{r.reason}</Tag>
      <div><p>{r.detail || '자세한 말은 없어요'}</p><small>{r.reporter} · {ago(r.createdAt)}{r.status !== '접수' && ` · ${REPORT_STATUS[r.status]?.[0] || r.status}`}</small></div>
    </div>
  );
}
