/**
 * 사내 채팅 '최근에 보낸 파일' — 기기(localStorage) 기록의 열쇠와 청소. 의존 없음(로그아웃 모듈이 부른다 — client.ts 는 logout 을 불러 돌림 고리가 생긴다).
 * 계정마다 따로(`oc-recent-files:<employee_id>`) — 한 기기에서 계정을 바꿔 쓰면 남의 최근 파일(이름·저장 경로)이 보이고 다시 보낼 수 있었다(리뷰 T).
 */
export const LEGACY_RECENT_KEY = 'oc-recent-files'
export const recentFilesKey = (employeeId: string) => `${LEGACY_RECENT_KEY}:${employeeId}`

type KV = Pick<Storage, 'length' | 'key' | 'removeItem'>

/**
 * 로그아웃·이 폰을 다른 사람이 쓰기 시작할 때·계정 빼기 — 남은 기록을 지운다(공용 PC 다음 사람이 경로를 읽지 못하게, 2차 리뷰 1).
 * only 를 주면 그 계정 칸만(손님 로그아웃·빼기), 없으면 이 기기의 사내 채팅 최근 파일 칸 전부 — keep 계정 칸만 남기고(비번으로 들어온 본인, 3차 2). 실패는 삼킨다.
 */
export function forgetOfficeRecentFiles(storage: KV, only?: string | null, keep?: string | null): void {
  try {
    if (only) { storage.removeItem(recentFilesKey(only)); return }
    const kept = keep ? recentFilesKey(keep) : null
    const keys: string[] = []
    for (let i = 0; i < storage.length; i++) {
      const k = storage.key(i)
      if (k && k !== kept && (k === LEGACY_RECENT_KEY || k.startsWith(`${LEGACY_RECENT_KEY}:`))) keys.push(k)
    }
    for (const k of keys) storage.removeItem(k)
  } catch { /* 기록 청소는 덤 */ }
}
