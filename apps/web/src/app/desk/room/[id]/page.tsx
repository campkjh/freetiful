'use client'
/** 방 창(PC) — 목록에서 두 번 누르면 새 창으로 뜨는 화면 · 넓은 화면의 오른쪽 칸. 번호 자리에 'none' 이면 빈 칸 */
import DeskRoot from '../../_ui/DeskRoot'
import DeskRoom from '../../_ui/DeskRoom'

export default function DeskRoomPage({ params }: { params: { id: string } }) {
  return <DeskRoot page="room">{(s) => <DeskRoom key={s.employee_id} session={s} first={params.id} />}</DeskRoot>
}
