'use client'
/** 워크스페이스(PC) — 사내 구글 시트·미디어 화면 그대로(이사 직함·사장만 · 서버가 다시 막는다) */
import WorkspaceScreen from '@/office/components/employee/workspace/WorkspaceScreen'
import DeskRoot from '../_ui/DeskRoot'

export default function DeskWorkspacePage() {
  return (
    <DeskRoot page="workspace">
      {(s, me) => me.is_root || me.exec_role
        ? <div className="desk-screen"><WorkspaceScreen key={s.employee_id} session={s} /></div>
        : <div className="desk-wait"><div className="desk-card"><div className="desk-card-title">워크스페이스는 이사만 볼 수 있어요</div></div></div>}
    </DeskRoot>
  )
}
