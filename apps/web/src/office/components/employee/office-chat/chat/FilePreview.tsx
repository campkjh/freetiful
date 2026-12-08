'use client'

/**
 * 파일 미리보기(카톡처럼, 261116 사장: "미리보기 같은거 추가해줘" · "엑셀이나 ppt pdf 같은거 미리보기 추가해줘") — 채팅 파일 말풍선 · 채팅 정리 '파일' ·
 * 서랍 '파일' 모아 보기에서 사진 아닌 파일을 누르면 이 판(KPage — 머리 = 파일 이름 · 유리 뒤로 · 앱이면 네이티브 유리 머리)이 뜬다.
 *
 * 몸통(모두 이 기기 안에서 그린다 — 문서를 바깥 뷰어 서비스로 보내지 않는다):
 *   PDF = pdf.js(PdfView, 처음 50쪽) · 엑셀 = 시트 탭 + 표(머리 줄·줄 번호 고정 · 1000줄×60칸) · CSV = 같은 표 · 파워포인트 = 슬라이드 카드(간단)
 *   · 워드 = 문단·표·그림 · 한글(hwpx) = 글·표 · 글 파일 = 고정폭 글 · 동영상·음성 = 플레이어 · 그 밖(hwp·zip·xls·ppt …) = 파일 카드.
 * 아래 단추: [공유 · 저장](공유 시트 · PC 는 내려받기) · [사파리에서 크게 보기](앱) / [새 창에서 열기](브라우저) — 손잡이는 fileActions(탭 안에서 바로).
 * 문서는 믿지 않는다: 글자만 React 로 그린다(HTML 주입 없음) · zip 폭탄 상한 · 30MB 넘으면 카드만 · 닫으면 받기를 끊고 그림 주소(blob)를 돌려준다 · 실패 = 카드.
 * 그림 blob 의 종류는 바이트 앞머리로 알아낸 래스터 종류만(sniffImageMime) — 적힌 mime·문서 안 확장자를 쓰면 html·svg blob 이 앱 출처에서 돈다(리뷰 고침).
 * ⚠ 글자 굵기 최대 700.
 */
import { lazy, Suspense, useEffect, useMemo, useRef, useState, type CSSProperties, type ReactNode } from 'react'
import { fileSizeLabel, kstTime } from '@/office/lib/office-chat/client'
import type { OfficeMessage } from '@/office/lib/office-chat/contract'
import {
  colName, decodeText, fileTypeLabel, headRowOf, parseCsv, parseDocx, parseHwpx, parsePptx, parseXlsx, prettyText, previewErrorText, previewKindOf,
  PREVIEW_MAX_BYTES, SHEET_MAX_COLS, SHEET_MAX_ROWS, sniffImageMime, TEXT_MAX_BYTES, unsupportedReason,
  type Deck, type DocPreview, type PreviewImage, type PreviewKind, type SheetGrid, type Workbook,
} from '@/office/lib/office-chat/file-preview'
import { monthDay } from '@/office/lib/office-chat/room-logic'
import { FileBadge } from './FileBadge'
import { useFileActions } from './fileActions'
import { KPage, Spinner, TossIcon, useKToast } from './chatKit'

const PdfView = lazy(() => import('./PdfView'))

type Parsed =
  | { k: 'none' }
  | { k: 'busy' }
  | { k: 'error'; text: string }
  | { k: 'sheet'; book: Workbook }
  | { k: 'deck'; deck: Deck }
  | { k: 'doc'; doc: DocPreview }
  | { k: 'text'; text: string; more: boolean }
  | { k: 'pdf'; data: Uint8Array }
  | { k: 'image'; image: PreviewImage[] }

export function FilePreview({ employeeId, m, onClose, z = 160 }: { employeeId: string; m: OfficeMessage; onClose: () => void; z?: number }) {
  const att = m.attachment
  const name = att?.name ?? '파일'
  const mime = att?.mime ?? ''
  const size = att?.size ?? 0
  const kind: PreviewKind = previewKindOf(name, mime)
  const [toastNode, toast] = useKToast()
  const fa = useFileActions(employeeId, m, { toast })
  const [parsed, setParsed] = useState<Parsed>({ k: 'none' })

  // 받은 바이트 → 해석(그리기 전에 한 박자 쉬어 '만드는 중'이 먼저 보이게)
  const blob = fa.bytes.blob
  useEffect(() => {
    if (!blob) return
    let alive = true
    void (async () => {
      await new Promise((r) => setTimeout(r, 30))
      if (!alive) return
      setParsed({ k: 'busy' })
      await new Promise((r) => setTimeout(r, 30))
      let data: Uint8Array | null = null
      try {
        data = new Uint8Array(await blob.arrayBuffer())
        if (!alive) return
        let next: Parsed = { k: 'none' }
        if (kind === 'image') {
          // 래스터 그림(PNG·JPEG·GIF·WebP·BMP·ICO·HEIC·AVIF)만 — 종류도 앞머리로 정한 것(적힌 mime 아님)
          const type = sniffImageMime(data.subarray(0, 32))
          next = type ? { k: 'image', image: [{ path: name, mime: type, bytes: data }] } : { k: 'error', text: '그림 파일이 아니거나 미리보기를 지원하지 않는 그림이에요' }
        } else if (kind === 'pdf') next = { k: 'pdf', data }
        else if (kind === 'xlsx') next = { k: 'sheet', book: parseXlsx(data) }
        else if (kind === 'csv') next = { k: 'sheet', book: { sheets: [parseCsv(decodeText(data), SHEET_MAX_ROWS, SHEET_MAX_COLS, name.replace(/\.[^.]+$/, '') || 'CSV')], moreSheets: false } }
        else if (kind === 'pptx') next = { k: 'deck', deck: parsePptx(data) }
        else if (kind === 'docx') next = { k: 'doc', doc: parseDocx(data) }
        else if (kind === 'hwpx') next = { k: 'doc', doc: parseHwpx(data) }
        else if (kind === 'text') {
          const more = data.length > TEXT_MAX_BYTES
          next = { k: 'text', text: prettyText(name, decodeText(more ? data.subarray(0, TEXT_MAX_BYTES) : data)), more }
        }
        if (alive) setParsed(next)
      } catch (e) {
        if (alive) setParsed({ k: 'error', text: previewErrorText(e, name, data) })
      }
    })()
    return () => { alive = false }
  }, [blob, kind, name])

  // 슬라이드·문서 그림 · 사진 꼴 파일(bmp·ico 등) → blob 주소(닫을 때 돌려준다). 종류는 해석기가 앞머리로 정한 래스터 종류
  const images: PreviewImage[] | null = parsed.k === 'deck' ? parsed.deck.images : parsed.k === 'doc' ? parsed.doc.images : parsed.k === 'image' ? parsed.image : null
  const imageUrls = useBlobUrls(images)
  const blobUrl = parsed.k === 'image' ? imageUrls[0] ?? null : null

  const st = fa.bytes.state
  const tooBig = st === 'skipped' || size > PREVIEW_MAX_BYTES
  const meta = [fileTypeLabel(name, mime), size ? fileSizeLabel(size) : '', m.sender_name, m.created_at ? `${monthDay(m.created_at)} ${kstTime(m.created_at)}` : ''].filter(Boolean).join(' · ')
  const note = fa.shell === 'ios-app' ? '간단 미리보기 — 원본 모양은 사파리에서 크게 보기' : '간단 미리보기 — 원본 모양은 파일을 받아서 확인해 주세요'

  const body = (pad: { top: number | string }): ReactNode => {
    const top = typeof pad.top === 'number' ? `${pad.top}px` : pad.top
    if (fa.linkError && !fa.links) return <FileCard name={name} mime={mime} meta={meta} top={top} reason={fa.linkError} tone="error" />
    if (kind === 'card') return <FileCard name={name} mime={mime} meta={meta} top={top} reason={unsupportedReason(name)} hint={fa.openLabel} />
    if (kind === 'video' || kind === 'audio') {
      if (!fa.links?.inline) return <LoadingCard name={name} mime={mime} meta={meta} top={top} />
      return <MediaView kind={kind} url={fa.links.inline} name={name} mime={mime} meta={meta} top={top} />
    }
    if (tooBig) return <FileCard name={name} mime={mime} meta={meta} top={top} reason={`파일이 커서(${fileSizeLabel(Math.max(size, fa.bytes.total))}) 미리보기는 건너뛰었어요`} hint={fa.openLabel} />
    if (st === 'error') return <FileCard name={name} mime={mime} meta={meta} top={top} reason="미리보기를 만들 수 없어요" hint={fa.openLabel} tone="error" />
    if (parsed.k === 'image') return blobUrl ? <ImageView url={blobUrl} name={name} top={top} /> : <LoadingCard name={name} mime={mime} meta={meta} top={top} building />
    if (parsed.k === 'error') return <FileCard name={name} mime={mime} meta={meta} top={top} reason={parsed.text} hint={fa.openLabel} tone="error" />
    if (parsed.k === 'none' || parsed.k === 'busy') {
      return <LoadingCard name={name} mime={mime} meta={meta} top={top} loaded={fa.bytes.loaded} total={fa.bytes.total || size} building={parsed.k === 'busy' || st === 'done'} />
    }
    if (parsed.k === 'pdf') {
      return (
        <Suspense fallback={<LoadingCard name={name} mime={mime} meta={meta} top={top} building />}>
          <PdfView data={parsed.data} top={top} onFail={(text) => setParsed({ k: 'error', text })} />
        </Suspense>
      )
    }
    if (parsed.k === 'sheet') return <SheetView book={parsed.book} top={top} />
    if (parsed.k === 'deck') return <SlidesView deck={parsed.deck} urls={imageUrls} top={top} note={note} meta={meta} />
    if (parsed.k === 'doc') return <DocView doc={parsed.doc} urls={imageUrls} top={top} meta={meta} note={kind === 'hwpx' ? '간단 미리보기 — 글과 표만 보여요' : null} />
    if (parsed.k === 'text') return <TextView text={parsed.text} more={parsed.more} top={top} meta={meta} />
    return null
  }

  // iOS 앱만 공유 시트에 바이트가 필요하다(안드 앱은 받기 주소를 크롬으로 · 브라우저는 받기 주소로)
  const saveBusy = st === 'loading' && fa.shell === 'ios-app'
  return (
    <KPage title={name} onClose={onClose} z={z} bg="var(--k-page)"
      footer={(
        <div data-file-preview-footer style={{ flexShrink: 0, display: 'flex', justifyContent: 'center', padding: '10px 16px calc(10px + var(--k-sb))', background: 'var(--k-page)', boxShadow: '0 -0.5px 0 var(--k-line)', position: 'relative', zIndex: 6 }}>
          <div style={{ display: 'flex', gap: 8, width: '100%', maxWidth: 560 }}>
            <button type="button" className="k-press" onClick={fa.save} aria-label={fa.saveLabel}
              style={{ ...btn, flex: '0 0 auto', padding: '0 18px', background: 'var(--k-card)', color: 'var(--k-t1)', boxShadow: 'inset 0 0 0 .5px var(--k-line)' }}>
              {saveBusy && !fa.file ? <Spinner size={15} color="var(--k-t2)" /> : <TossIcon name={fa.saveLabel === '저장' ? 'download' : 'share'} size={19} />}
              {fa.saveLabel}
            </button>
            <button type="button" className="k-press" onClick={fa.openExternal} aria-label={fa.openLabel}
              style={{ ...btn, flex: 1, minWidth: 0, background: 'var(--k-mine)', color: 'var(--k-on-mine)' }}>
              <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{fa.openLabel}</span>
            </button>
          </div>
        </div>
      )}>
      {(_close, pad) => (
        <div data-file-preview={kind} style={{ height: '100%', minHeight: '100%', position: 'relative' }}>
          {body(pad)}
          {toastNode}
        </div>
      )}
    </KPage>
  )
}

const btn: CSSProperties = { height: 56, borderRadius: 17, border: 0, fontSize: 17, fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7, letterSpacing: -0.3, cursor: 'pointer' }

/** 그림 바이트 → blob 주소 · 바뀌거나 닫히면 revoke. 종류는 앞머리로 다시 확인한 래스터 종류만(아니면 그 그림은 빈칸) */
function useBlobUrls(list: PreviewImage[] | null): string[] {
  const [urls, setUrls] = useState<string[]>([])
  useEffect(() => {
    if (!list || !list.length) return
    const made = list.map((x) => {
      const type = sniffImageMime(x.bytes.subarray(0, 32))
      return type ? URL.createObjectURL(new Blob([x.bytes as BlobPart], { type })) : ''
    })
    let alive = true
    void Promise.resolve().then(() => { if (alive) setUrls(made) })
    return () => { alive = false; made.forEach((u) => { if (u) URL.revokeObjectURL(u) }); setUrls([]) }
  }, [list])
  return urls
}

// ── 카드(못 보여 줄 때 · 받는 중) ──────────────────────────────────────────────

function Centered({ top, children }: { top: string; children: ReactNode }) {
  return (
    <div style={{ minHeight: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', padding: `calc(${top} + 12px) 20px 28px` }}>
      <div className="k-rise" style={{ width: '100%', maxWidth: 380, background: 'var(--k-card)', borderRadius: 22, padding: '28px 22px 24px', textAlign: 'center', boxShadow: '0 1px 0 var(--k-line2)' }}>{children}</div>
    </div>
  )
}

function FileCard({ name, mime, meta, top, reason, hint, tone }: { name: string; mime: string; meta: string; top: string; reason: string; hint?: string; tone?: 'error' }) {
  return (
    <Centered top={top}>
      <div style={{ display: 'flex', justifyContent: 'center' }}><FileBadge name={name} mime={mime} size={64} /></div>
      <div style={{ marginTop: 16, fontSize: 17, fontWeight: 700, lineHeight: 1.4, wordBreak: 'break-all' }}>{name}</div>
      <div style={{ marginTop: 6, fontSize: 13, color: 'var(--k-t3)', lineHeight: 1.5 }}>{meta}</div>
      <div style={{ margin: '18px auto 0', padding: '11px 14px', borderRadius: 14, background: tone === 'error' ? 'var(--k-red2-bg)' : 'var(--k-card2)', color: tone === 'error' ? 'var(--k-red2-ink)' : 'var(--k-t2)', fontSize: 14, lineHeight: 1.5 }}>
        {reason}
      </div>
      {hint && <div style={{ marginTop: 10, fontSize: 13, color: 'var(--k-t3)', lineHeight: 1.5 }}>아래 [{hint}]로 열 수 있어요</div>}
    </Centered>
  )
}

function LoadingCard({ name, mime, meta, top, loaded = 0, total = 0, building = false }: { name: string; mime: string; meta: string; top: string; loaded?: number; total?: number; building?: boolean }) {
  const pct = total > 0 ? Math.min(100, Math.round((loaded / total) * 100)) : 0
  return (
    <Centered top={top}>
      <div style={{ display: 'flex', justifyContent: 'center' }}><FileBadge name={name} mime={mime} size={64} /></div>
      <div style={{ marginTop: 16, fontSize: 17, fontWeight: 700, lineHeight: 1.4, wordBreak: 'break-all' }}>{name}</div>
      <div style={{ marginTop: 6, fontSize: 13, color: 'var(--k-t3)', lineHeight: 1.5 }}>{meta}</div>
      <div style={{ marginTop: 20, height: 6, borderRadius: 3, background: 'var(--k-card2)', overflow: 'hidden' }}>
        <div className={building || !total ? 'k-skel' : undefined} style={{ height: '100%', width: building ? '100%' : `${Math.max(6, pct)}%`, borderRadius: 3, background: building || !total ? undefined : 'var(--k-mine)', transition: 'width .2s ease' }} />
      </div>
      <div style={{ marginTop: 10, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 7, fontSize: 13.5, color: 'var(--k-t2)' }}>
        <Spinner size={13} />{building ? '미리보기를 만드는 중이에요' : total ? `불러오는 중 ${pct}%` : '불러오는 중이에요'}
      </div>
    </Centered>
  )
}

function MetaLine({ meta, note }: { meta: string; note?: string | null }) {
  return (
    <div style={{ padding: '2px 4px 12px', fontSize: 12.5, color: 'var(--k-t3)', lineHeight: 1.55 }}>
      <div style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{meta}</div>
      {note && <div style={{ marginTop: 6, display: 'inline-flex', alignItems: 'center', gap: 5, padding: '5px 10px', borderRadius: 10, background: 'var(--k-card)', color: 'var(--k-t2)', fontSize: 12.5 }}><TossIcon name="info" size={14} />{note}</div>}
    </div>
  )
}

// ── 사진 · 동영상 · 음성 ────────────────────────────────────────────────────────

function ImageView({ url, name, top }: { url: string; name: string; top: string }) {
  return (
    <div style={{ minHeight: '100%', display: 'flex', alignItems: 'center', justifyContent: 'center', padding: `calc(${top} + 8px) 12px 16px` }}>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img src={url} alt={name} style={{ maxWidth: '100%', maxHeight: '75vh', objectFit: 'contain', borderRadius: 8, background: '#FFFFFF' }} />
    </div>
  )
}

function MediaView({ kind, url, name, mime, meta, top }: { kind: 'video' | 'audio'; url: string; name: string; mime: string; meta: string; top: string }) {
  if (kind === 'video') {
    return (
      <div style={{ minHeight: '100%', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', padding: `calc(${top} + 8px) 12px 16px`, gap: 10 }}>
        <video src={url} controls playsInline preload="metadata" style={{ width: '100%', maxWidth: 900, maxHeight: '70vh', borderRadius: 14, background: '#000000' }} />
        <div style={{ fontSize: 12.5, color: 'var(--k-t3)', textAlign: 'center' }}>{meta}</div>
      </div>
    )
  }
  return (
    <Centered top={top}>
      <div style={{ display: 'flex', justifyContent: 'center' }}><FileBadge name={name} mime={mime} size={64} /></div>
      <div style={{ marginTop: 16, fontSize: 17, fontWeight: 700, lineHeight: 1.4, wordBreak: 'break-all' }}>{name}</div>
      <div style={{ marginTop: 6, fontSize: 13, color: 'var(--k-t3)' }}>{meta}</div>
      <audio src={url} controls preload="metadata" style={{ width: '100%', marginTop: 18 }} />
    </Centered>
  )
}

// ── 글 ────────────────────────────────────────────────────────────────────

function TextView({ text, more, top, meta }: { text: string; more: boolean; top: string; meta: string }) {
  return (
    <div style={{ padding: `calc(${top} + 4px) 12px 20px`, maxWidth: 980, margin: '0 auto' }}>
      <MetaLine meta={meta} note={more ? '처음 1MB 만 보여요' : null} />
      <pre style={{ margin: 0, padding: '14px 15px', borderRadius: 16, background: 'var(--k-card)', color: 'var(--k-t1)', fontSize: 13, lineHeight: 1.6,
        fontFamily: 'ui-monospace, SFMono-Regular, Menlo, Consolas, monospace', whiteSpace: 'pre-wrap', wordBreak: 'break-all', overflowWrap: 'anywhere', letterSpacing: 0 }}>{text || '(빈 파일)'}</pre>
    </div>
  )
}

// ── 엑셀 · CSV ────────────────────────────────────────────────────────────────

function SheetView({ book, top }: { book: Workbook; top: string }) {
  const [idx, setIdx] = useState(0)
  const sheet = book.sheets[Math.min(idx, book.sheets.length - 1)]
  const [sel, setSel] = useState<{ ref: string; text: string } | null>(null)
  return (
    <div style={{ height: '100%', display: 'flex', flexDirection: 'column', paddingTop: top }}>
      {/* 칸 내용 줄(엑셀 수식 줄 자리) — 누른 칸의 전체 글 · 잘림 안내 */}
      <div style={{ flexShrink: 0, minHeight: 38, display: 'flex', alignItems: 'center', gap: 8, padding: '4px 12px 8px', fontSize: 13 }}>
        {sel ? (
          <>
            <span style={{ flexShrink: 0, minWidth: 40, height: 26, padding: '0 8px', borderRadius: 8, background: 'var(--k-card)', color: 'var(--k-t2)', fontWeight: 700, fontSize: 12, display: 'flex', alignItems: 'center', justifyContent: 'center', letterSpacing: 0 }}>{sel.ref}</span>
            <span style={{ flex: 1, minWidth: 0, color: 'var(--k-t1)', maxHeight: 60, overflowY: 'auto', whiteSpace: 'pre-wrap', wordBreak: 'break-all', lineHeight: 1.45 }}>{sel.text}</span>
          </>
        ) : (
          <span style={{ color: 'var(--k-t3)', fontSize: 12.5, lineHeight: 1.45 }}>
            {sheet.moreRows || sheet.moreCols ? `처음 ${sheet.rows.length.toLocaleString()}줄 · ${SHEET_MAX_COLS}칸까지만 보여요 — 전체는 원본에서` : '칸을 누르면 전체 글이 보여요'}
          </span>
        )}
      </div>
      <div style={{ flex: 1, minHeight: 0, position: 'relative', margin: '0 8px', borderRadius: 14, overflow: 'hidden', background: 'var(--k-card)', boxShadow: 'inset 0 0 0 .5px var(--k-line)' }}>
        {sheet.error ? (
          <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 24, textAlign: 'center', fontSize: 14, color: 'var(--k-t3)', lineHeight: 1.6 }}>{sheet.error}</div>
        ) : sheet.rows.length === 0 ? (
          <div style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 14, color: 'var(--k-t3)' }}>빈 시트예요</div>
        ) : <Grid key={`${idx}:${sheet.name}`} sheet={sheet} onPick={setSel} />}
      </div>
      {/* 시트 탭(엑셀처럼 아래) */}
      <div style={{ flexShrink: 0, display: 'flex', gap: 6, overflowX: 'auto', padding: '8px 10px 8px', scrollbarWidth: 'none' }}>
        {book.sheets.map((s, i) => {
          const on = i === idx
          return (
            <button key={`${i}:${s.name}`} type="button" className="k-press" onClick={() => { setIdx(i); setSel(null) }}
              style={{ flexShrink: 0, height: 32, maxWidth: 200, padding: '0 13px', borderRadius: 16, border: 0, fontSize: 13.5, fontWeight: on ? 700 : 500,
                background: on ? 'var(--k-t1)' : 'var(--k-card)', color: on ? 'var(--k-bg)' : 'var(--k-t2)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
              {s.name}
            </button>
          )
        })}
        {book.moreSheets && <span style={{ flexShrink: 0, alignSelf: 'center', fontSize: 12, color: 'var(--k-t3)', padding: '0 6px' }}>시트가 더 있어요</span>}
      </div>
    </div>
  )
}

const CELL_H = 30
const HEAD_BG = 'var(--k-card2)'

function Grid({ sheet, onPick }: { sheet: SheetGrid; onPick: (v: { ref: string; text: string } | null) => void }) {
  // 줄은 나눠 그린다(1000줄 × 60칸을 한 번에 만들지 않게) — 끝 가까이 가면 200줄씩 더
  const [shown, setShown] = useState(120)
  const scRef = useRef<HTMLDivElement | null>(null)
  const total = sheet.rows.length
  const onScroll = () => {
    const el = scRef.current
    if (el && shown < total && el.scrollTop + el.clientHeight > el.scrollHeight - 600) setShown((s) => Math.min(total, s + 200))
  }
  // 병합 칸 — 왼쪽 위 칸에 span, 덮인 칸은 건너뜀(겹치는 병합은 해석기가 이미 버렸다 — 덮인 칸 수 ≤ 줄×칸)
  const { spans, covered } = useMemo(() => {
    const spans = new Map<string, { rs: number; cs: number }>()
    const covered = new Set<string>()
    for (const g of sheet.merges) {
      spans.set(`${g.r0}:${g.c0}`, { rs: g.r1 - g.r0 + 1, cs: g.c1 - g.c0 + 1 })
      for (let r = g.r0; r <= g.r1; r++) for (let c = g.c0; c <= g.c1; c++) if (r !== g.r0 || c !== g.c0) covered.add(`${r}:${c}`)
    }
    return { spans, covered }
  }, [sheet.merges])
  // 고정 — 머리 줄(틀 고정 · 제목 줄 아래 첫 머리 줄 · 없으면 1행)과 첫 열(A, 칸이 3개 넘고 A 에 글이 있을 때)
  const headRow = useMemo(() => headRowOf(sheet), [sheet])
  const stickyA = useMemo(() => sheet.cols >= 3 && sheet.rows.some((r) => (r[0] ?? '') !== ''), [sheet])
  const cols = Math.max(1, sheet.cols)
  const numW = Math.max(34, String(total).length * 8 + 18)
  const head: CSSProperties = { position: 'sticky', top: 0, zIndex: 3, height: 26, background: HEAD_BG, color: 'var(--k-t3)', fontSize: 11.5, fontWeight: 600, textAlign: 'center',
    borderRight: '.5px solid var(--k-line)', borderBottom: '.5px solid var(--k-line)', padding: 0, letterSpacing: 0 }
  const rowHead: CSSProperties = { position: 'sticky', left: 0, zIndex: 1, background: HEAD_BG, color: 'var(--k-t3)', fontSize: 11.5, fontWeight: 600, textAlign: 'center',
    borderRight: '.5px solid var(--k-line)', borderBottom: '.5px solid var(--k-line)', padding: '0 4px', letterSpacing: 0, width: numW, minWidth: numW }
  return (
    <div ref={scRef} onScroll={onScroll} data-k-scroll style={{ position: 'absolute', inset: 0, overflow: 'auto', WebkitOverflowScrolling: 'touch', overscrollBehavior: 'contain' }}>
      {/* 표가 칸보다 좁으면(넓은 화면) 끝에 빈 열 하나가 남은 폭을 채운다 — 흰 판 오른쪽이 휑하지 않게 */}
      <table style={{ borderCollapse: 'separate', borderSpacing: 0, fontSize: 13, color: 'var(--k-t1)', tableLayout: 'auto', minWidth: '100%' }}>
        <thead>
          <tr>
            <th style={{ ...head, left: 0, zIndex: 5, width: numW, minWidth: numW }} />
            {Array.from({ length: cols }, (_, c) => <th key={c} style={{ ...head, minWidth: 56, ...(c === 0 && stickyA ? { left: numW, zIndex: 5 } : null) }}>{colName(c)}</th>)}
            <th aria-hidden style={{ ...head, width: '100%', borderRight: 0 }} />
          </tr>
        </thead>
        <tbody>
          {sheet.rows.slice(0, shown).map((row, r) => {
            // 머리 줄은 열 이름 밑에 붙어 있게(그 위 제목 줄은 굴러 올라간다)
            const isHead = r === headRow
            const stickyRow: CSSProperties | undefined = isHead ? { position: 'sticky', top: 26, zIndex: 2, background: 'var(--k-card)', fontWeight: 600 } : undefined
            return (
              <tr key={r}>
                <th style={{ ...rowHead, ...(isHead ? { top: 26, zIndex: 4 } : null) }}>{r + 1}</th>
                {Array.from({ length: cols }, (_, c) => {
                  const key = `${r}:${c}`
                  if (covered.has(key)) return null
                  const sp = spans.get(key)
                  const v = row[c] ?? ''
                  const num = sheet.numeric.has(key)
                  // 첫 열 고정 — 넓게 합친 칸(제목)은 고정하지 않는다(고정하면 화면을 덮는다) · 폰에선 폭을 줄인다
                  const pinA = c === 0 && stickyA && (!sp || sp.cs === 1)
                  const pin: CSSProperties | undefined = pinA ? { position: 'sticky', left: numW, zIndex: isHead ? 4 : 1, background: 'var(--k-card)', maxWidth: 'min(260px, 34vw)', boxShadow: 'inset -.5px 0 0 var(--k-line)' } : undefined
                  return (
                    <td key={c} rowSpan={sp?.rs} colSpan={sp?.cs} title={v || undefined} onClick={() => onPick(v ? { ref: `${colName(c)}${r + 1}`, text: v } : null)}
                      style={{ height: CELL_H, maxWidth: 260, padding: '0 8px', borderRight: '.5px solid var(--k-line2)', borderBottom: '.5px solid var(--k-line2)', whiteSpace: 'pre', overflow: 'hidden',
                        textOverflow: 'ellipsis', textAlign: num ? 'right' : sp && sp.cs <= 2 ? 'center' : 'left', /* 넓게 합친 칸(제목 줄)은 왼쪽 — 가운데면 폰에서 화면 밖으로 밀린다 */ fontVariantNumeric: num ? 'tabular-nums' : undefined, cursor: v ? 'pointer' : 'default', ...stickyRow, ...pin }}>
                      {v.length > 400 ? `${v.slice(0, 400)}…` : v}
                    </td>
                  )
                })}
                <td aria-hidden style={{ height: CELL_H, borderBottom: '.5px solid var(--k-line2)', ...stickyRow }} />
              </tr>
            )
          })}
        </tbody>
      </table>
      {shown < total && <div style={{ padding: 14, textAlign: 'center', fontSize: 12.5, color: 'var(--k-t3)' }}>내리면 더 보여요</div>}
    </div>
  )
}

// ── 파워포인트 ────────────────────────────────────────────────────────────────

function SlidesView({ deck, urls, top, note, meta }: { deck: Deck; urls: string[]; top: string; note: string; meta: string }) {
  const wrapRef = useRef<HTMLDivElement | null>(null)
  const [w, setW] = useState(360)
  useEffect(() => {
    const el = wrapRef.current
    if (!el) return
    const f = () => setW(Math.max(200, el.clientWidth))
    f()
    const ro = new ResizeObserver(f)
    ro.observe(el)
    return () => ro.disconnect()
  }, [])
  const h = w / deck.ratio
  const title = Math.max(15, Math.round(w * 0.052))
  const text = Math.max(11.5, Math.round(w * 0.032 * 10) / 10)
  return (
    <div style={{ padding: `calc(${top} + 4px) 12px 24px`, maxWidth: 900, margin: '0 auto' }}>
      <MetaLine meta={`${meta} · 슬라이드 ${deck.slides.length}${deck.moreSlides ? '+' : ''}장`} note={note} />
      <div ref={wrapRef} style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
        {deck.slides.map((s, si) => {
          // 파일에 든 표지 그림(docProps/thumbnail — 보통 256px)은 1번 슬라이드에 글·그림이 하나도 없을 때만 대신 쓴다(흐릿해서 글을 덮지 않게, 리뷰 고침)
          const thumb = si === 0 && deck.thumbnail >= 0 && !s.items.length ? urls[deck.thumbnail] || null : null
          const imgs = s.items.filter((x) => x.kind === 'image') as Array<{ kind: 'image'; image: number }>
          const textItems = s.items.filter((x) => x.kind !== 'image')
          const onlyImages = !textItems.length && imgs.length > 0
          return (
            <div key={s.index} className="k-rise" style={{ animationDelay: `${Math.min(si, 8) * 40}ms` }}>
              <div style={{ position: 'relative', width: '100%', minHeight: h, background: '#FFFFFF', color: '#191F28', borderRadius: 10, overflow: 'hidden', boxShadow: '0 1px 3px rgba(0,0,0,.12), 0 0 0 .5px rgba(0,0,0,.06)' }}>
                {thumb ? (
                  // eslint-disable-next-line @next/next/no-img-element
                  <img src={thumb} alt={`슬라이드 ${s.index}`} style={{ position: 'absolute', inset: 0, width: '100%', height: '100%', objectFit: 'contain' }} />
                ) : onlyImages ? (
                  <div style={{ position: 'absolute', inset: 0, display: 'flex', gap: 6, alignItems: 'center', justifyContent: 'center', padding: '4%' }}>
                    {imgs.slice(0, 4).map((x, k) => urls[x.image] ? (
                      // eslint-disable-next-line @next/next/no-img-element
                      <img key={k} src={urls[x.image]} alt="" style={{ minWidth: 0, maxWidth: `${100 / Math.min(4, imgs.length)}%`, maxHeight: '100%', objectFit: 'contain' }} />
                    ) : null)}
                  </div>
                ) : (
                  <div style={{ padding: `${Math.round(h * 0.08)}px ${Math.round(w * 0.06)}px`, display: 'flex', flexDirection: 'column', gap: Math.round(h * 0.035) }}>
                    {textItems.map((it, k) => {
                      if (it.kind === 'table') {
                        return (
                          <table key={k} style={{ borderCollapse: 'collapse', fontSize: text * 0.9, width: '100%' }}>
                            <tbody>{it.rows.map((r, ri) => <tr key={ri}>{r.map((c, ci) => <td key={ci} style={{ border: '1px solid #D1D6DB', padding: '3px 6px', fontWeight: ri === 0 ? 700 : 400, whiteSpace: 'pre-wrap' }}>{c}</td>)}</tr>)}</tbody>
                          </table>
                        )
                      }
                      const isTitle = it.kind === 'title'
                      return (
                        <div key={k} style={{ display: 'flex', flexDirection: 'column', gap: 3, ...(isTitle && s.items.length === 1 ? { minHeight: h * 0.7, justifyContent: 'center', textAlign: 'center' } : null) }}>
                          {it.paras.map((p, pi) => (
                            <div key={pi} style={{ fontSize: isTitle ? title : it.kind === 'subtitle' ? text * 1.15 : text, fontWeight: isTitle || p.bold ? 700 : 400, lineHeight: isTitle ? 1.3 : 1.5,
                              color: it.kind === 'subtitle' ? '#4E5968' : '#191F28', paddingLeft: p.level * text * 1.4, whiteSpace: 'pre-wrap', wordBreak: 'keep-all', overflowWrap: 'anywhere', display: 'flex', gap: 6 }}>
                              {p.bullet && !isTitle && <span style={{ flexShrink: 0, color: '#8B95A1' }}>•</span>}
                              <span style={{ minWidth: 0 }}>{p.text}</span>
                            </div>
                          ))}
                        </div>
                      )
                    })}
                    {imgs.length > 0 && (
                      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6 }}>
                        {imgs.slice(0, 6).map((x, k) => urls[x.image] ? (
                          // eslint-disable-next-line @next/next/no-img-element
                          <img key={k} src={urls[x.image]} alt="" style={{ maxWidth: imgs.length === 1 ? '70%' : '31%', maxHeight: h * 0.42, objectFit: 'contain', borderRadius: 4 }} />
                        ) : null)}
                      </div>
                    )}
                    {!s.items.length && <div style={{ fontSize: text, color: '#8B95A1' }}>글이 없는 슬라이드예요</div>}
                  </div>
                )}
              </div>
              <div style={{ display: 'flex', alignItems: 'center', gap: 6, padding: '6px 4px 0', fontSize: 12, color: 'var(--k-t3)' }}>
                <span style={{ fontWeight: 700, color: 'var(--k-t2)', letterSpacing: 0 }}>{s.index}</span>
                {thumb && <span>표지 그림(파일에 든 미리보기)</span>}
                {s.hidden && <span style={{ padding: '1px 7px', borderRadius: 6, background: 'var(--k-card2)' }}>숨긴 슬라이드</span>}
              </div>
            </div>
          )
        })}
        {deck.moreSlides && <div style={{ textAlign: 'center', fontSize: 12.5, color: 'var(--k-t3)', padding: 6 }}>처음 {deck.slides.length}장만 보여요</div>}
      </div>
    </div>
  )
}

// ── 워드 · 한글 ────────────────────────────────────────────────────────────────

const H_SIZE = [15, 21, 18.5, 16.5, 15.5]

function DocView({ doc, urls, top, meta, note }: { doc: DocPreview; urls: string[]; top: string; meta: string; note: string | null }) {
  return (
    <div style={{ padding: `calc(${top} + 4px) 12px 24px`, maxWidth: 860, margin: '0 auto' }}>
      <MetaLine meta={meta} note={note} />
      <div className="k-rise" style={{ background: '#FFFFFF', color: '#191F28', borderRadius: 12, padding: '26px 22px 30px', boxShadow: '0 1px 3px rgba(0,0,0,.1), 0 0 0 .5px rgba(0,0,0,.05)', fontSize: 15, lineHeight: 1.72, wordBreak: 'keep-all', overflowWrap: 'anywhere' }}>
        {doc.blocks.length === 0 && <div style={{ color: '#8B95A1', textAlign: 'center' }}>글이 없는 문서예요</div>}
        {doc.blocks.map((b, i) => {
          if (b.kind === 'image') {
            const u = urls[b.image]
            // eslint-disable-next-line @next/next/no-img-element
            return u ? <img key={i} src={u} alt="" style={{ display: 'block', maxWidth: '100%', margin: '10px auto', borderRadius: 4 }} /> : null
          }
          if (b.kind === 'table') {
            return (
              <div key={i} style={{ overflowX: 'auto', margin: '12px 0' }}>
                <table style={{ borderCollapse: 'collapse', fontSize: 13.5, lineHeight: 1.5, minWidth: '60%' }}>
                  <tbody>
                    {b.rows.map((r, ri) => (
                      <tr key={ri}>{r.map((c, ci) => <td key={ci} colSpan={c.span > 1 ? c.span : undefined} style={{ border: '1px solid #D1D6DB', padding: '6px 9px', verticalAlign: 'top', whiteSpace: 'pre-wrap', fontWeight: c.bold ? 700 : 400, background: c.bold ? '#F2F4F6' : undefined }}>{c.text}</td>)}</tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )
          }
          const empty = !b.runs.some((r) => r.text.trim())
          if (empty) return <div key={i} style={{ height: 10 }} />
          const size = b.title ? 24 : H_SIZE[b.heading] ?? 15
          return (
            <div key={i} style={{ fontSize: size, fontWeight: b.heading ? 700 : 400, lineHeight: b.heading ? 1.4 : 1.72, margin: b.heading ? '16px 0 6px' : '0 0 4px', textAlign: b.align,
              whiteSpace: 'pre-wrap', paddingLeft: b.list ? (b.list - 1) * 18 + 16 : 0, position: 'relative' }}>
              {b.list > 0 && <span style={{ position: 'absolute', left: (b.list - 1) * 18 + 2, color: '#8B95A1' }}>•</span>}
              {b.runs.map((r, k) => <span key={k} style={{ fontWeight: r.b || b.heading ? 700 : undefined, fontStyle: r.i ? 'italic' : undefined, textDecoration: r.u ? 'underline' : undefined }}>{r.text}</span>)}
            </div>
          )
        })}
        {doc.more && <div style={{ marginTop: 16, textAlign: 'center', fontSize: 12.5, color: '#8B95A1' }}>앞부분만 보여요 — 전체는 원본에서</div>}
      </div>
    </div>
  )
}
