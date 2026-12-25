import type { Metadata } from 'next'
import './_ui/desk.css'

export const metadata: Metadata = {
  title: '프리티풀 어드민',
  robots: { index: false, follow: false },
}

export default function DeskLayout({ children }: { children: React.ReactNode }) {
  return <div data-no-natural-reveal>{children}</div>
}
