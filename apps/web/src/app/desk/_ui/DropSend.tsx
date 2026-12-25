'use client'
/**
 * 끌어 놓기·붙여넣기로 보내기(PC) — 놓거나 붙이면 가운데 작은 창에서 한 번 보여 주고 [보내기](Enter). 올리는 일은 사내 톡방의 기존 길(sendFiles) 그대로.
 *  · 글과 그림이 같이 복사된 것(엑셀 칸 등)은 글로 붙인다 — 입력칸의 보통 붙여넣기에 맡긴다
 *  · 폴더는 못 보낸다(브라우저가 빈 파일로 준다) · 한 번에 10개까지
 */
import { useCallback, useEffect, useRef, useState } from 'react'
import { fileSizeLabel } from '@/office/lib/office-chat/client'
import type { ChatRoomDeskApi } from '@/office/components/employee/office-chat/chat/ChatRoom'
import { FileBadge } from '@/office/components/employee/office-chat/chat/FileBadge'
import { TossIcon } from '@/office/components/employee/office-chat/chat/chatKit'
import { toast } from 'sonner'
import DeskDialog from './DeskDialog'

const MAX = 10
type Pick = { files: File[]; from: 'drop' | 'paste' }

export default function DropSend({ api }: { api: React.MutableRefObject<ChatRoomDeskApi | null> }) {
  const [over, setOver] = useState(false)
  const [pick, setPick] = useState<Pick | null>(null)
  const depth = useRef(0)

  const ask = useCallback((files: File[], from: Pick['from']) => {
    const can = api.current?.canSend() ?? 'busy'
    if (can === 'locked') { toast('입력창이 잠겨 있어요 — 풀고 보내 주세요'); return }
    if (can === 'busy') { toast('앞 파일을 올리는 중이에요 — 끝나면 다시 해 주세요'); return }
    const ok = files.filter((f) => f.size > 0)
    if (!ok.length) { toast('보낼 수 있는 파일이 없어요'); return }
    if (ok.length > MAX) toast(`한 번에 ${MAX}개까지 보낼 수 있어요`)
    setPick({ files: ok.slice(0, MAX), from })
  }, [api])

  useEffect(() => {
    const hasFiles = (e: DragEvent) => !!e.dataTransfer && Array.from(e.dataTransfer.types).includes('Files')
    const enter = (e: DragEvent) => { if (!hasFiles(e)) return; e.preventDefault(); depth.current += 1; setOver(true) }
    const leave = (e: DragEvent) => { if (!hasFiles(e)) return; depth.current = Math.max(0, depth.current - 1); if (!depth.current) setOver(false) }
    const move = (e: DragEvent) => { if (!hasFiles(e)) return; e.preventDefault(); if (e.dataTransfer) e.dataTransfer.dropEffect = 'copy' }
    const drop = (e: DragEvent) => {
      if (!hasFiles(e)) return
      e.preventDefault()
      depth.current = 0
      setOver(false)
      // 폴더는 빼고 — 브라우저는 폴더도 '파일'로 준다
      const items = Array.from(e.dataTransfer?.items ?? [])
      const dirs = new Set(items.map((it) => it.webkitGetAsEntry?.()).filter((x) => x?.isDirectory).map((x) => x!.name))
      const files = Array.from(e.dataTransfer?.files ?? []).filter((f) => !dirs.has(f.name))
      if (dirs.size && !files.length) { toast('폴더는 보낼 수 없어요 — 안에 있는 파일을 골라 주세요'); return }
      ask(files, 'drop')
    }
    const paste = (e: ClipboardEvent) => {
      const files = Array.from(e.clipboardData?.files ?? [])
      if (!files.length || e.clipboardData?.getData('text/plain').trim()) return
      const t = e.target as HTMLElement | null
      // 검색칸·시트 안 글칸에 붙이는 것은 건드리지 않는다
      if (t && t.closest('input, textarea') && !t.closest('[data-oc-composer-row]')) return
      e.preventDefault()
      ask(files.map(named), 'paste')
    }
    window.addEventListener('dragenter', enter)
    window.addEventListener('dragleave', leave)
    window.addEventListener('dragover', move)
    window.addEventListener('drop', drop)
    window.addEventListener('paste', paste)
    return () => {
      window.removeEventListener('dragenter', enter)
      window.removeEventListener('dragleave', leave)
      window.removeEventListener('dragover', move)
      window.removeEventListener('drop', drop)
      window.removeEventListener('paste', paste)
    }
  }, [ask])

  return (
    <>
      <div className={`desk-drop${over ? ' on' : ''}`} aria-hidden={!over}>
        <div><TossIcon name="clip" size={26} /><span>여기에 놓으면 이 방에 보내요</span></div>
      </div>
      {pick && (
        <DeskDialog title={pick.files.length > 1 ? `파일 ${pick.files.length}개를 보낼까요?` : pick.files[0].type.startsWith('image/') ? '사진을 보낼까요?' : '파일을 보낼까요?'}
          ok="보내기" onClose={() => { setPick(null); window.setTimeout(() => api.current?.focus(), 0) }} onOk={() => api.current?.sendFiles(pick.files)}>
          <Preview files={pick.files} />
        </DeskDialog>
      )}
    </>
  )
}

/** 붙여 넣은 그림은 이름이 다 image.png — 받는 쪽에서 구분되게 때를 붙인다 */
function named(f: File, i: number): File {
  if (!/^image\.(png|jpe?g|gif|webp|tiff?)$/i.test(f.name)) return f
  const d = new Date()
  const p = (n: number) => String(n).padStart(2, '0')
  const at = `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}.${p(d.getMinutes())}.${p(d.getSeconds())}`
  return new File([f], `스크린샷 ${at}${i ? ` (${i + 1})` : ''}.${f.name.split('.').pop()}`, { type: f.type, lastModified: f.lastModified })
}

function Preview({ files }: { files: File[] }) {
  const one = files.length === 1 && files[0].type.startsWith('image/') ? files[0] : null
  const [url, setUrl] = useState<string | null>(null)
  useEffect(() => {
    if (!one) return
    const u = URL.createObjectURL(one)
    setUrl(u)
    return () => URL.revokeObjectURL(u)
  }, [one])
  if (one) {
    return (
      <div className="desk-send-one">
        {/* eslint-disable-next-line @next/next/no-img-element -- 이 컴퓨터에 있는 그림(blob) */}
        {url && <img src={url} alt="" />}
        <span className="cap">{one.name} · {fileSizeLabel(one.size)}</span>
      </div>
    )
  }
  return (
    <div className="desk-send-list">
      {files.map((f, i) => (
        <div key={`${f.name}:${i}`}><FileBadge name={f.name} mime={f.type} size={34} radius={10} /><span className="nm">{f.name}</span><span className="sz">{fileSizeLabel(f.size)}</span></div>
      ))}
    </div>
  )
}
