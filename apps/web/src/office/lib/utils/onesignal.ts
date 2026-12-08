/**
 * 프리티풀 이식(261208) — 원라인 OneSignal 구독 도우미 대신.
 * 사내 채팅은 '보낸 기기 빼기'(device_onesignal_id)에만 쓴다. 프리티풀 웹은 이 기기 id 를 따로 보관하지 않는다 → null(서버가 빼기를 건너뛴다).
 */
export function getStoredPlayerId(): string | null {
  return null
}
