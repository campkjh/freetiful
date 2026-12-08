/**
 * 사내 채팅 주입 묶음 — 원라인 app/api/office-chat/route.ts · cron 라우트가 handleOffice/runDueScheduledPush 에 넘기던 것과 같은 꼴.
 *  · db = 전용 pg 풀(shims/db) · storage = DB 파일(shims/storage) · push = 프리티풀 OneSignal(shims/push — 키 없으면 null)
 *  · schedule = 응답 뒤 실행(원라인 next/server after 자리) — setImmediate · 오류는 로그만(코드만 — 글 내용·값은 안 찍는다)
 */
import { getOfficeDb, pgCode } from './shims/db'
import { getOfficeStorage } from './shims/storage'
import { mentionPushPortFromEnv, messagePushPortFromEnv } from './lib/mention-server'
import type { OfficeDeps } from './lib/server'

export function officeSchedule(fn: () => Promise<unknown>): void {
  setImmediate(() => {
    Promise.resolve()
      .then(fn)
      .catch((e) => console.warn('[office-chat] 응답 뒤 작업 실패', pgCode(e) || (e as Error)?.name))
  })
}

export function officeDeps(authUserId: string | null): OfficeDeps {
  const db = getOfficeDb()
  return {
    db,
    storage: getOfficeStorage(db),
    schedule: officeSchedule,
    // 폰 알림 — 멘션 · 새 글(방 알림 끔 존중). OneSignal 키가 없으면 null = 안 보냄
    mentionPush: mentionPushPortFromEnv(),
    messagePush: messagePushPortFromEnv(),
    authUserId,
  }
}
