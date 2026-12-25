'use client'
/**
 * 톡방(PC) — 프로그램이 처음 여는 화면. Mac 프로그램은 한 창을 웹뷰 여럿으로 나눠 그려서 주소에 칸 이름을 붙여 연다:
 *   ?pane=list  = 왼쪽 목록만(방은 옆 칸 웹뷰)
 *   ?pane=login = 로그인만(끝나면 프로그램이 이 칸을 걷어 낸다 — 목록을 두 번 읽지 않게 아무것도 안 그린다)
 */
import { useEffect, useState } from 'react'
import DeskRoot from './_ui/DeskRoot'
import DeskTalk from './_ui/DeskTalk'

type Pane = 'full' | 'list' | 'login'

export default function DeskPage() {
  const [pane, setPane] = useState<Pane | null>(null)
  useEffect(() => {
    const v = new URLSearchParams(window.location.search).get('pane')
    setPane(v === 'list' || v === 'login' ? v : 'full')
  }, [])
  if (pane === null) return <div className="desk-app" />
  return (
    <DeskRoot page="talk">
      {(s) => pane === 'login'
        ? <div className="desk-wait"><span className="desk-spin" aria-label="여는 중" /></div>
        : <DeskTalk key={s.employee_id} session={s} listOnly={pane === 'list'} />}
    </DeskRoot>
  )
}
