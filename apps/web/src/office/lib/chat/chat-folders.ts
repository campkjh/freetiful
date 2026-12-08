/**
 * 채팅방 폴더(261205 사장 "채팅방에 폴더라는 개념을 만들어서 채팅방들을 보관할 수 있게") — 화면·서버 공용 순수 함수.
 * 한 사람의 폴더 = [{ id, name, rooms }] (00420 chat_folders 한 줄). rooms = 목록 줄 열쇠(방 id · 'f:<친구 1:1 방 id>' · 'default' …).
 * 서버가 저장할 때 이 모양으로만 남긴다 — 이름 1~20자 · 폴더 20개 · 폴더당 방 500개 · 열쇠는 짧은 글자만.
 */
export type ChatFolder = { id: string; name: string; rooms: string[] }

export const MAX_FOLDERS = 20
export const MAX_FOLDER_ROOMS = 500
export const MAX_FOLDER_NAME = 20
const KEY = /^[A-Za-z0-9:_-]{1,80}$/

export const folderName = (v: unknown): string | null => {
  if (typeof v !== 'string') return null
  const s = v.replace(/\s+/g, ' ').trim()
  return s ? Array.from(s).slice(0, MAX_FOLDER_NAME).join('') : null
}

export function sanitizeFolders(v: unknown): ChatFolder[] {
  if (!Array.isArray(v)) return []
  const out: ChatFolder[] = []
  const ids = new Set<string>()
  for (const raw of v) {
    if (out.length >= MAX_FOLDERS) break
    if (!raw || typeof raw !== 'object') continue
    const o = raw as Record<string, unknown>
    const id = typeof o.id === 'string' && KEY.test(o.id) ? o.id : null
    const name = folderName(o.name)
    if (!id || !name || ids.has(id)) continue
    ids.add(id)
    const rooms = Array.isArray(o.rooms) ? [...new Set(o.rooms.filter((r): r is string => typeof r === 'string' && KEY.test(r)))].slice(0, MAX_FOLDER_ROOMS) : []
    out.push({ id, name, rooms })
  }
  return out
}

/** 새 폴더 id(화면에서 만든다 — 서버는 모양만 본다) */
export const newFolderId = (): string => `fd${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`

/** 방 하나를 폴더에 넣거나 뺀다(같은 배열이면 그대로) */
export function toggleFolderRoom(folders: readonly ChatFolder[], folderId: string, room: string, on: boolean): ChatFolder[] {
  return folders.map((f) => {
    if (f.id !== folderId) return f
    const has = f.rooms.includes(room)
    if (has === on) return f
    return { ...f, rooms: on ? [...f.rooms, room].slice(0, MAX_FOLDER_ROOMS) : f.rooms.filter((r) => r !== room) }
  })
}
