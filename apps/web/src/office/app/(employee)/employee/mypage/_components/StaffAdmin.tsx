'use client'
/**
 * 사내 계정 관리 — 프리티풀 판(261208). 원라인 StaffAdmin(사내 계정 · 권한) 화면 어법 그대로, 계정 만들기 대신 **프리티풀 회원 찾아서 넣기**.
 * 서버 = POST /api/v1/office-chat 의 staff_* 액션(최종 관리자만 — 화면이 숨겨도 서버가 다시 막는다).
 *  · 목록(사내 멤버) · + 추가(이름·이메일·번호 뒤 4자리로 회원 찾기 → 넣기) · 권한(사내 채팅 · 캘린더 · 어드민) 켜고 끄기 · 빼기(한 번 더 누르기 확인)
 * ⚠ 안드 WebView 는 window.confirm 이 안 먹는다 → 빼기는 '한 번 더 누르기' 확인.
 */
import { useCallback, useEffect, useRef, useState } from 'react'
import { toast } from 'sonner'
import { LoaderCircle } from 'lucide-react'
import { MasterSubShell, MusHeadText } from '@/office/components/employee/master-ui/MasterSubShell'
import { officeCall } from '@/office/lib/office-chat/client'

type Api = Record<string, unknown> & { ok?: boolean; error?: string }
type OfficePerms = { chat: boolean; calendar: boolean; admin: boolean }
type Member = {
  id: string; login_id: string; nickname: string | null; is_root: boolean; is_active: boolean
  perms: OfficePerms; profile_image: string | null; role: string | null; created_at: string | null
  /** 임원 직함(CEO·COO·CTO·CMO·CPO·CFO·본부장) — 서랍 '노션' 판이 이사별로 묶는다(261208) */
  exec_role?: string | null
}
type ListResult = { ok: true; me: { id: string; is_root: boolean }; members: Member[] }
type Found = { id: string; name: string | null; login: string | null; role: string | null; profile_image: string | null; member: boolean }

async function call(employeeId: string, action: string, extra: Record<string, unknown> = {}): Promise<Api> {
  const r = await officeCall<Api>(employeeId, action, extra)
  if (!r.data) return { ok: false, error: '연결이 불안정해요' }
  return r.data.ok ? r.data : { ...r.data, ok: false, error: r.data.error || '요청이 실패했어요' }
}

const ROLE_LABEL: Record<string, string> = { pro: '사회자', business: '업체', general: '일반', admin: '관리자' }
const PERM_ROWS: ReadonlyArray<{ key: keyof OfficePerms; label: string; desc: string }> = [
  { key: 'chat', label: '사내 채팅', desc: '사내 채팅방 · 1:1 · 푸리링 정리' },
  { key: 'calendar', label: '캘린더', desc: '사내 캘린더 보기 · 일정 등록' },
  { key: 'admin', label: '어드민', desc: '회원 · 결제 · 정산 · 결제 링크까지 모두' },
]
/** 어드민만은 켜 준 사람만(나머지는 끄지 않으면 켜짐) */
const permsOf = (p?: Partial<OfficePerms> | null): OfficePerms => ({ chat: p?.chat !== false, calendar: p?.calendar !== false, admin: p?.admin === true })
const sameAs = (a: OfficePerms, b: OfficePerms) => a.chat === b.chat && a.calendar === b.calendar && a.admin === b.admin
const inputCls = 'h-[52px] w-full rounded-[14px] border-[1.5px] border-solid border-[#E5E8EB] bg-[#FFFFFF] px-4 text-[16px] text-[#191F28] outline-none placeholder:text-[#B0B8C1] focus:border-[#3182F6]'
const btnPrimary = 'flex h-[52px] w-full items-center justify-center rounded-[14px] bg-[#3182F6] text-[16px] font-semibold text-[#FFFFFF] transition-transform active:scale-[0.98] disabled:opacity-40'
const btnSub = 'flex h-[40px] items-center justify-center rounded-[10px] bg-[#F2F4F6] px-3 text-[14px] font-semibold text-[#4E5968] active:bg-[#E5E8EB] disabled:opacity-40'

function Face({ name, photo }: { name: string; photo: string | null }) {
  // eslint-disable-next-line @next/next/no-img-element -- 회원 프로필 사진(외부 주소)
  if (photo && /^https:\/\//.test(photo)) return <img src={photo} alt="" className="h-[40px] w-[40px] shrink-0 rounded-full bg-[#F2F4F6] object-cover" />
  return <span className="flex h-[40px] w-[40px] shrink-0 items-center justify-center rounded-full bg-[#E8F3FF] text-[16px] font-bold text-[#3182F6]">{(name || '?').slice(0, 1)}</span>
}

const EXEC_ROLES = ['CEO', 'COO', 'CSO', 'CTO', 'CMO', 'CPO', 'CFO', '본부장'] as const

/** 임원 직함 고르기(최종 관리자만) — 고른 것을 다시 누르면 뺀다 */
function RolePicker({ value, onPick, disabled }: { value: string | null | undefined; onPick: (v: string | null) => void; disabled?: boolean }) {
  return (
    <div className="mt-3">
      <div className="pb-1.5 text-[13px] font-semibold text-[#8B95A1]">임원 직함</div>
      <div className="flex flex-wrap gap-1.5">
        {EXEC_ROLES.map((r) => (
          <button key={r} type="button" disabled={disabled} aria-pressed={value === r} onClick={() => onPick(value === r ? null : r)}
            className={`ft-seg-chip !h-[34px] !px-[14px] !text-[14.5px] disabled:opacity-45${value === r ? ' on' : ''}`}>{r}</button>
        ))}
      </div>
    </div>
  )
}

function PermPicker({ value, onChange, disabled }: { value: OfficePerms; onChange: (v: OfficePerms) => void; disabled?: boolean }) {
  return (
    <div>
      <div className="pb-1.5 text-[13px] font-semibold text-[#8B95A1]">사내</div>
      <div className="flex flex-col overflow-hidden rounded-[14px] border-[1.5px] border-solid border-[#E5E8EB]">
        {PERM_ROWS.map((p) => {
          const on = value[p.key]
          return (
            <button key={p.key} type="button" disabled={disabled} data-staff-perm={p.key}
              onClick={() => onChange({ ...value, [p.key]: !on })}
              className="flex min-h-[54px] items-center gap-3 border-b border-solid border-[#F2F4F6] bg-[#FFFFFF] px-4 py-2.5 text-left last:border-b-0 disabled:opacity-45">
              <span className="min-w-0 flex-1">
                <span className="block text-[15px] font-semibold text-[#191F28]">{p.label}</span>
                <span className="block truncate text-[12.5px] text-[#8B95A1]">{p.desc}</span>
              </span>
              <span aria-hidden="true" className={`relative h-[28px] w-[46px] shrink-0 rounded-full transition-colors ${on ? 'bg-[#3182F6]' : 'bg-[#E5E8EB]'}`}>
                <span className={`absolute top-[3px] h-[22px] w-[22px] rounded-full bg-[#FFFFFF] shadow transition-[left] ${on ? 'left-[21px]' : 'left-[3px]'}`} />
              </span>
            </button>
          )
        })}
      </div>
    </div>
  )
}

export default function StaffAdmin({ employeeId, onClose }: { employeeId: string; onClose: () => void }) {
  const [data, setData] = useState<ListResult | null>(null)
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const [mode, setMode] = useState<'list' | 'add'>('list')
  const [openId, setOpenId] = useState<string | null>(null)
  const [draftPerms, setDraftPerms] = useState<OfficePerms>(permsOf(null))
  const [confirmRemove, setConfirmRemove] = useState<string | null>(null)
  const [q, setQ] = useState('')
  const [found, setFound] = useState<Found[] | null>(null)
  const [searching, setSearching] = useState(false)
  const seq = useRef(0)

  const apply = useCallback((r: Api) => {
    if (!r.ok) { setError(r.error || '불러오지 못했어요'); return }
    setError('')
    setData(r as unknown as ListResult)
  }, [])
  const load = useCallback(async () => { apply(await call(employeeId, 'staff_list')) }, [apply, employeeId])
  useEffect(() => {
    let alive = true
    call(employeeId, 'staff_list').then((r) => { if (alive) apply(r) })
    return () => { alive = false }
  }, [apply, employeeId])

  // 찾기 — 두 글자부터 · 마지막 입력만 반영
  useEffect(() => {
    if (mode !== 'add') return
    const term = q.trim()
    if (term.length < 2) { setFound(null); setSearching(false); return }
    const my = ++seq.current
    setSearching(true)
    const t = window.setTimeout(async () => {
      const r = await call(employeeId, 'staff_search', { q: term })
      if (my !== seq.current) return
      setSearching(false)
      if (!r.ok) { toast.error(r.error || '찾지 못했어요'); return }
      setFound(Array.isArray(r.users) ? (r.users as Found[]) : [])
    }, 280)
    return () => window.clearTimeout(t)
  }, [q, mode, employeeId])

  const isRoot = data?.me.is_root === true
  const open = data?.members.find((a) => a.id === openId) ?? null

  const openMember = (a: Member) => {
    setOpenId(openId === a.id ? null : a.id)
    setDraftPerms(permsOf(a.perms))
    setConfirmRemove(null)
  }
  const run = async (action: string, extra: Record<string, unknown>, done: string) => {
    setBusy(true)
    const r = await call(employeeId, action, extra)
    setBusy(false)
    if (!r.ok) { toast.error(r.error || '실패했어요'); return false }
    toast.success(done)
    await load()
    return true
  }
  const add = async (u: Found) => {
    const ok = await run('staff_add', { user_id: u.id }, `${u.name || '회원'}님을 사내에 넣었어요`)
    if (ok) setFound((list) => list?.map((x) => (x.id === u.id ? { ...x, member: true } : x)) ?? null)
  }

  return (
    <MasterSubShell screen="staffAdmin" title={mode === 'add' ? '사내 멤버 추가' : '사내 계정'}
      sub={mode === 'add' ? '프리티풀 회원을 찾아 사내에 넣어요' : '사내 채팅 · 스케줄을 쓰는 멤버 · 권한'}
      onBack={() => { if (mode === 'add') { setMode('list'); setQ(''); setFound(null) } else onClose() }}
      right={mode === 'list' && data && isRoot ? <MusHeadText onClick={() => setMode('add')}>+ 추가</MusHeadText> : undefined}
      glassRight={mode === 'list' && data && isRoot ? [{ id: 'staff.add', label: '사내 멤버 추가', icon: 'plus', enabled: true }] : undefined}
      onGlassTap={() => { if (isRoot) setMode('add') }}>
      <div className="min-h-0 flex-1 overflow-y-auto overscroll-contain px-4 pb-10 pt-2">
        {error && <div className="mus-a-item rounded-[14px] bg-[#FFF0F0] px-4 py-3 text-[14px] text-[#F04452]">{error}</div>}
        {!data && !error && <div className="flex justify-center py-16 text-[#8B95A1]"><LoaderCircle className="h-6 w-6 animate-spin" /></div>}
        {data && !isRoot && (
          <div className="mus-a-item mb-3 rounded-[14px] bg-[#FFF8E6] px-4 py-3 text-[13.5px] leading-[20px] text-[#8A5A00]">
            최종 관리자만 멤버를 넣고 뺄 수 있어요. 지금은 보기만 할 수 있어요.
          </div>
        )}

        {data && mode === 'add' && (
          <div className="flex flex-col gap-3">
            <input className={inputCls} placeholder="이름 · 이메일 · 전화번호" autoCapitalize="none" autoCorrect="off" spellCheck={false} autoFocus
              value={q} onChange={(e) => setQ(e.target.value)} />
            {searching && <div className="flex justify-center py-6 text-[#8B95A1]"><LoaderCircle className="h-5 w-5 animate-spin" /></div>}
            {!searching && found && found.length === 0 && <div className="py-8 text-center text-[14px] text-[#8B95A1]">찾는 회원이 없어요</div>}
            {!searching && found && found.length > 0 && (
              <ul className="flex flex-col gap-2.5">
                {found.map((u) => (
                  <li key={u.id} className="mus-a-item flex items-center gap-3 rounded-[16px] border-[1.5px] border-solid border-[#E5E8EB] bg-[#FFFFFF] px-4 py-3.5">
                    <Face name={u.name || '?'} photo={u.profile_image} />
                    <span className="min-w-0 flex-1">
                      <span className="flex items-center gap-1.5">
                        <span className="truncate text-[16px] font-bold text-[#191F28]">{u.name || '이름 없음'}</span>
                        {u.role && ROLE_LABEL[u.role] && <span className="shrink-0 rounded-[6px] bg-[#F2F4F6] px-1.5 py-0.5 text-[11px] font-bold text-[#4E5968]">{ROLE_LABEL[u.role]}</span>}
                      </span>
                      <span className="block truncate text-[13px] text-[#8B95A1]">{u.login || ' '}</span>
                    </span>
                    {u.member
                      ? <span className="shrink-0 text-[13px] font-semibold text-[#8B95A1]">사내 멤버</span>
                      : <button type="button" className={btnSub} disabled={busy} onClick={() => void add(u)}>넣기</button>}
                  </li>
                ))}
              </ul>
            )}
          </div>
        )}

        {data && mode === 'list' && (
          <ul className="flex flex-col gap-2.5">
            {data.members.map((a) => {
              const name = a.nickname || a.login_id
              const has = permsOf(a.perms)
              const permCount = PERM_ROWS.filter((p) => has[p.key]).length
              const manageable = isRoot && !a.is_root && a.id !== data.me.id
              return (
                <li key={a.id} data-staff-account={a.id} className="mus-a-item overflow-hidden rounded-[16px] border-[1.5px] border-solid border-[#E5E8EB] bg-[#FFFFFF]">
                  <button type="button" onClick={() => openMember(a)} className="flex w-full items-center gap-3 px-4 py-3.5 text-left active:bg-[#F8F9FA]">
                    <Face name={name} photo={a.profile_image} />
                    <span className="min-w-0 flex-1">
                      <span className="flex items-center gap-1.5">
                        <span className="truncate text-[16px] font-bold text-[#191F28]">{name}</span>
                        {a.exec_role && <span className="shrink-0 rounded-[6px] bg-[#191F28] px-1.5 py-0.5 text-[11px] font-bold text-[#FFFFFF]">{a.exec_role}</span>}
                        {a.is_root && <span className="shrink-0 rounded-[6px] bg-[#E8F3FF] px-1.5 py-0.5 text-[11px] font-bold text-[#3182F6]">최종 관리자</span>}
                        {!a.is_root && has.admin && <span className="shrink-0 rounded-[6px] bg-[#E8F3FF] px-1.5 py-0.5 text-[11px] font-bold text-[#3182F6]">어드민</span>}
                        {a.role && ROLE_LABEL[a.role] && <span className="shrink-0 rounded-[6px] bg-[#F2F4F6] px-1.5 py-0.5 text-[11px] font-bold text-[#4E5968]">{ROLE_LABEL[a.role]}</span>}
                        {a.id === data.me.id && <span className="shrink-0 rounded-[6px] bg-[#F2F4F6] px-1.5 py-0.5 text-[11px] font-bold text-[#4E5968]">나</span>}
                      </span>
                      <span className="block truncate text-[13px] text-[#8B95A1]">{a.login_id} · 권한 {a.is_root ? '전부' : `${permCount}개`}</span>
                    </span>
                  </button>
                  {openId === a.id && open && (
                    <div className="border-t border-solid border-[#F2F4F6] px-4 pb-4 pt-3">
                      {!manageable && (
                        <p className="pb-3 text-[13px] text-[#8B95A1]">
                          {a.is_root ? '최종 관리자는 늘 모든 권한이고 바꿀 수 없어요.' : a.id === data.me.id ? '내 계정 권한은 최종 관리자가 바꿔요.' : '최종 관리자만 바꿀 수 있어요.'}
                        </p>
                      )}
                      <PermPicker value={a.is_root ? { chat: true, calendar: true, admin: true } : draftPerms} onChange={setDraftPerms} disabled={!manageable} />
                      {isRoot && <RolePicker value={a.exec_role} disabled={busy} onPick={(r) => void run('staff_set_role', { id: a.id, exec_role: r ?? '' }, r ? `${r}(으)로 정했어요` : '직함을 뺐어요')} />}
                      {manageable && (
                        <div className="mt-3 flex flex-col gap-2">
                          <button type="button" className={btnPrimary}
                            disabled={busy || sameAs(draftPerms, has)}
                            onClick={() => void run('staff_set_perms', { id: a.id, perms: draftPerms }, '권한을 저장했어요')}>권한 저장</button>
                          <button type="button" className={`${btnSub} ${confirmRemove === a.id ? 'bg-[#F04452] text-[#FFFFFF] active:bg-[#D9303E]' : 'text-[#F04452]'}`} disabled={busy}
                            onClick={() => { if (confirmRemove !== a.id) { setConfirmRemove(a.id); return } setConfirmRemove(null); void run('staff_remove', { id: a.id }, '사내에서 뺐어요') }}>
                            {confirmRemove === a.id ? '한 번 더 누르면 빼요' : '사내에서 빼기'}
                          </button>
                        </div>
                      )}
                    </div>
                  )}
                </li>
              )
            })}
          </ul>
        )}
      </div>
    </MasterSubShell>
  )
}
