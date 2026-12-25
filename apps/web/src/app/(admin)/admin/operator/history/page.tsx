'use client';

import Link from 'next/link';
import { adminFetch } from '../../_components/adminFetch';
import { formatKstDateTime } from '../../_components/adminEvent';
import { ACTION_LABEL, FIELD_LABEL, STATUS_LABEL } from '../../_components/operatorAdmin';
import { Cell, copyText, ErrorNote, Foot, Hb, Info, num, Sec } from '../../_components/ad3/bits';
import { Ctl, CtlRows, CtlSearch } from '../../_components/ad3/controls';
import { useAdList, useOpenRow, useUrlState } from '../../_components/ad3/hooks';
import { Detail, Split } from '../../_components/ad3/split';
import { More, Table, useCols, type Col } from '../../_components/ad3/table';

/** 운영 콘텐츠 · 변경 이력 — 누가 · 무엇을 · 어떻게 · 왜 바꿨는지(261004) */
type State = Record<string, unknown> | null;
interface AuditRow { id: string; adminId: string; adminName: string | null; adminEmail: string | null; action: string; targetType: string | null; targetId: string | null; before: State; after: State; reason: string | null; createdAt: string }

const GROUPS: Array<[string, string]> = [['', '전체'], ['operator', '운영 프로필 · 글'], ['metric', '조회수 고치기'], ['test', '테스트 수치'], ['community', '커뮤니티 관리'], ['pro', '사회자 설정']];
const TARGET: Record<string, string> = { operator_profile: '운영 프로필', community_post: '글', community_comment: '댓글', community_test_metric: '글', user: '회원', pro: '사회자', pro_profile: '사회자' };
const DEFAULTS = { group: '', q: '', open: '' };
const getId = (r: AuditRow) => r.id;
const whoOf = (r: AuditRow) => r.adminName || r.adminEmail || (r.adminId === 'admin-key' ? '관리자 키' : r.adminId);
const actionOf = (r: AuditRow) => ACTION_LABEL[r.action] || '그 밖의 변경';

/** 값 한 줄로 */
function show(key: string, v: unknown, long = false): string {
  if (v === null || v === undefined || v === '') return '없음';
  if (key === 'status' && typeof v === 'string') return STATUS_LABEL[v] || v;
  if (key === 'quickMatchGender' && typeof v === 'string') return v === 'male' ? '남' : v === 'female' ? '여' : v;
  if (typeof v === 'boolean') return v ? '켜짐' : '꺼짐';
  if (/At$/.test(key) && typeof v === 'string') return formatKstDateTime(v);
  if (Array.isArray(v)) return key === 'imageUrls' ? `사진 ${v.length}장` : v.join(', ');
  if (typeof v === 'object') return Object.entries(v as Record<string, unknown>).map(([k, x]) => `${FIELD_LABEL[k] || k} ${show(k, x)}`).join(' · ');
  if (typeof v === 'number') return num(v);
  const s = String(v);
  return !long && s.length > 60 ? `${s.slice(0, 60)}…` : s;
}
const keysOf = (r: AuditRow) => Array.from(new Set([...Object.keys(r.before || {}), ...Object.keys(r.after || {})])).filter((k) => k !== 'source');
/** 앞뒤가 정말 달라진 칸이 먼저 */
const changesOf = (r: AuditRow) => keysOf(r).map((k) => ({ k, b: r.before && k in r.before ? r.before[k] : undefined, a: r.after && k in r.after ? r.after[k] : undefined, both: !!r.before && !!r.after && k in r.before && k in r.after }))
  .sort((x, y) => Number(JSON.stringify(y.b) !== JSON.stringify(y.a) && y.both) - Number(JSON.stringify(x.b) !== JSON.stringify(x.a) && x.both));
const summary = (r: AuditRow) => {
  const c = changesOf(r)[0];
  if (!c) return '';
  return `${FIELD_LABEL[c.k] || c.k} ${c.both ? `${show(c.k, c.b)} → ${show(c.k, c.a)}` : show(c.k, c.a !== undefined ? c.a : c.b)}`;
};
/** 바뀐 것을 볼 수 있는 화면 */
function linkOf(r: AuditRow): string | null {
  if (!r.targetId || r.action.endsWith('_delete') || r.action.endsWith('.delete')) return null;
  if (r.action.startsWith('operator_post.')) return `/admin/operator/posts/${r.targetId}`;
  if (r.targetType === 'operator_profile') return `/admin/operator/profiles?open=${r.targetId}`;
  if (r.targetType === 'community_post' || r.targetType === 'community_test_metric') return `/admin/community?open=${r.targetId}`;
  if (r.targetType === 'community_comment' && typeof r.before?.postId === 'string') return `/admin/community?open=${r.before.postId}`;
  if (r.targetType === 'user') return `/admin/users?open=${r.targetId}`;
  if (r.action.startsWith('pro.')) return `/admin/pros?open=${r.targetId}`;
  return null;
}

export default function AdminOperatorHistoryPage() {
  const link = useUrlState(DEFAULTS);
  const [url, setUrl] = link;
  const { group, q } = url;
  const key = `${group}|${q}`;
  const list = useAdList<AuditRow>({
    key,
    getId,
    load: async (page, limit) => {
      const sp = new URLSearchParams({ page: String(page), limit: String(limit) });
      if (group) sp.set('group', group);
      if (q) sp.set('q', q);
      const d = await adminFetch('GET', `/api/v1/admin/audit-logs?${sp}`, undefined, { cache: false });
      return { rows: d.data || [], total: d.total || 0 };
    },
  });
  const view = useOpenRow(list, getId, link);
  const r = view.row;
  const go = r && linkOf(r);

  const { cols, control: colControl } = useCols<AuditRow>('operator-history', [
    { key: 'what', head: '바꾼 것', sk: 'two', cell: (x) => <Cell bold main={actionOf(x)} sub={summary(x)} sm={`${whoOf(x)} · ${formatKstDateTime(x.createdAt)}`} /> },
    { key: 'why', head: '까닭', w: 220, p: 4, cell: (x) => <span className="ad3-c2 wrap2" title={x.reason || undefined}>{x.reason || '—'}</span> },
    { key: 'who', head: '관리자', w: 150, p: 2, sk: 'two', cell: (x) => <Cell main={whoOf(x)} sub={x.adminName ? x.adminEmail : undefined} /> },
    { key: 'at', head: '때', w: 134, p: 3, align: 'r', cell: (x) => <span className="ad3-num">{formatKstDateTime(x.createdAt)}</span> },
  ] satisfies Col<AuditRow>[]);

  return (
    <Split
      viewKey={key}
      count={list.total}
      onReset={() => setUrl({ group: '', q: '' })}
      chips={[
        group && { key: 'g', label: GROUPS.find((g) => g[0] === group)?.[1], onClear: () => setUrl({ group: '' }) },
        q && { key: 'q', label: `‘${q}’`, onClear: () => setUrl({ q: '' }) },
      ]}
      controls={
        <>
          <Ctl title="찾기"><CtlSearch value={q} onSearch={(v) => setUrl({ q: v })} placeholder="까닭 · 관리자 이메일" /></Ctl>
          <Ctl title="종류"><CtlRows label="변경 종류" value={group} options={GROUPS.map(([value, label]) => ({ value, label }))} onChange={(v) => setUrl({ group: v })} /></Ctl>
          {colControl}
        </>
      }
      detail={r && (
        <Detail id={r.id} title="변경 이력" onClose={view.close} onPrev={view.onPrev} onNext={view.onNext} foot={go && <Foot><Link className="main" href={go}>바뀐 화면 보기</Link></Foot>}>
          <div className="ad3-hero"><div><p className="ad3-hero-t">{actionOf(r)}</p><p className="ad3-hero-s">{whoOf(r)} · {formatKstDateTime(r.createdAt)}</p></div></div>
          {r.reason && <Sec title="까닭"><p className="ad3-note">{r.reason}</p></Sec>}
          <Sec title="바뀐 것">
            {keysOf(r).length === 0 ? <p className="ad3-c2" style={{ margin: 0 }}>남은 값이 없어요</p> : (
              <div className="ad3-diff">
                {changesOf(r).map((c) => (
                  <div key={c.k}>
                    <b>{FIELD_LABEL[c.k] || c.k}</b>
                    {c.both && JSON.stringify(c.b) !== JSON.stringify(c.a) ? <><p className="was">{show(c.k, c.b, true)}</p><p className="now">{show(c.k, c.a, true)}</p></> : <p>{show(c.k, c.a !== undefined ? c.a : c.b, true)}</p>}
                  </div>
                ))}
              </div>
            )}
          </Sec>
          <Sec title="기록">
            <Info rows={[
              ['관리자', whoOf(r)], ['이메일', r.adminName && r.adminEmail], ['대상', r.targetType && (TARGET[r.targetType] || r.targetType)],
              ['대상 번호', r.targetId && <Hb key="id" size="sm" tone="line" title={r.targetId} onClick={() => void copyText(r.targetId as string, '번호를 복사했어요')}>{r.targetId.slice(0, 8)}… 복사</Hb>],
            ]}
            />
          </Sec>
        </Detail>
      )}
    >
      <ErrorNote error={list.error} what="변경 이력을" onRetry={list.reload} />
      <div className="ad3-listtop"><p className="n"><b>{num(list.total)}</b>건</p></div>
      <Table
        list={list}
        cols={cols}
        getId={getId}
        openId={view.id}
        onOpen={view.open}
        rowLabel={(x) => `${actionOf(x)} ${whoOf(x)}`}
        empty={group || q ? { title: '여기에 맞는 기록이 없어요', action: '모두 보기', onAction: () => setUrl({ group: '', q: '' }) } : { title: '아직 바뀐 기록이 없어요' }}
      />
      <More list={list} />
    </Split>
  );
}
