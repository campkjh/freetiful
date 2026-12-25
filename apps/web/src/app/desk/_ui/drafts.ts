/** 쓰다 만 글 — 방을 닫거나 다른 방으로 옮겨도 남는다(이 컴퓨터에만 · 사람·방마다 · 로그아웃하면 모두 지운다) */
const PRE = 'ft-desk-draft:'
const key = (uid: string, room: string) => `${PRE}${uid}:${room}`

export function readDraft(uid: string, room: string): string {
  try { return window.localStorage.getItem(key(uid, room)) ?? '' } catch { return '' }
}
export function saveDraft(uid: string, room: string, text: string): void {
  try {
    if (text.trim()) window.localStorage.setItem(key(uid, room), text)
    else window.localStorage.removeItem(key(uid, room))
  } catch { /* 저장 못 해도 그만 */ }
}
export function clearDrafts(): void {
  try {
    const ls = window.localStorage
    for (let i = ls.length - 1; i >= 0; i--) { const k = ls.key(i); if (k?.startsWith(PRE)) ls.removeItem(k) }
  } catch { /* 저장소 막힘 */ }
}
