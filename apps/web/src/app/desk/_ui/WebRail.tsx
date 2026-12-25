'use client'
/** 브라우저로 /desk 를 열었을 때만 보이는 세로 메뉴 — 프로그램 안에서는 프로그램이 직접 그린다(이 부품은 안 쓴다) */
import { useEffect } from 'react'
import Link from 'next/link'
import { useRouter } from 'next/navigation'
import type { OfficeMe } from '@/office/freetiful/useOfficeMe'
import { sendCmd, type DeskSection } from '../bridge'

const ITEMS: Array<{ key: DeskSection; label: string; href: string; icon: string }> = [
  { key: 'talk', label: '톡방', href: '/desk', icon: 'chat' },
  { key: 'calendar', label: '캘린더', href: '/desk/calendar', icon: 'calendar' },
  { key: 'workspace', label: '워크스페이스', href: '/desk/workspace', icon: 'file-text' },
  { key: 'admin', label: '어드민', href: '/admin', icon: 'graph' },
]

export default function WebRail({ me, page, admin }: { me: OfficeMe; page: string; admin: boolean }) {
  const router = useRouter()
  const items = ITEMS.filter((it) => it.key === 'talk' ? me.is_root || me.perms.chat : it.key === 'calendar' ? me.is_root || me.perms.calendar : it.key === 'workspace' ? me.is_root || !!me.exec_role : admin)
  useEffect(() => {
    const key = (e: KeyboardEvent) => {
      if (!(e.metaKey || e.ctrlKey) || e.altKey || e.shiftKey) return
      if (e.key.toLowerCase() === 'k') { e.preventDefault(); if (page === 'talk') sendCmd(window, { type: 'cmd', name: 'find' }); else router.push('/desk'); return }
      const n = Number(e.key)
      if (n >= 1 && n <= items.length) { e.preventDefault(); router.push(items[n - 1].href) }
    }
    window.addEventListener('keydown', key)
    return () => window.removeEventListener('keydown', key)
  })
  return (
    <nav className="desk-rail" aria-label="메뉴">
      {items.map((it) => (
        <Link key={it.key} href={it.href} className={`desk-rail-item${page === it.key ? ' on' : ''}`} aria-current={page === it.key ? 'page' : undefined}>
          <i aria-hidden style={{ WebkitMaskImage: `url(/admin-icons/${it.icon}.svg)`, maskImage: `url(/admin-icons/${it.icon}.svg)` }} />
          <span>{it.label}</span>
        </Link>
      ))}
    </nav>
  )
}
