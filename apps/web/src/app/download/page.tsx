import type { Metadata } from 'next'
import { headers } from 'next/headers'
import version from '../../../public/download/version.json'
import DownloadView, { type Computer, type Releases } from './DownloadView'
import './download.css'

/** 프리티풀 어드민(PC 프로그램) 내려받기 — 사내용이라 검색에는 안 나오게 한다. 파일과 version.json 은 public/download 에 같이 배포된다. */
export const metadata: Metadata = {
  title: '프리티풀 어드민 내려받기',
  description: '사내 톡방 · 캘린더 · 워크스페이스 · 어드민을 컴퓨터에서',
  robots: { index: false, follow: false },
}

function computerOf(ua: string): Computer {
  if (/iPhone|iPad|iPod|Android/i.test(ua)) return 'phone'
  if (/Windows/i.test(ua)) return 'windows'
  if (/Macintosh|Mac OS X/i.test(ua)) return 'mac'
  return null
}

export default function DownloadPage() {
  return <DownloadView computer={computerOf(headers().get('user-agent') ?? '')} releases={version as Releases} />
}
