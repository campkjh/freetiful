/**
 * 사내 채팅 폰 알림 — 원라인 src/lib/utils/send-push(sendPush company_id 'platform-master') 자리. 프리티풀 OneSignal 로 보낸다.
 *
 * 받는 쪽: 프리티풀 앱은 로그인 때 OneSignal external_id = public.users.id 를 심는다(notification.service sendOneSignalPush 와 같은 길)
 *   → 사내 계정 id(office.office_members.id = users.id)를 include_aliases.external_id 로 그대로.
 * 누르면: data.url = '/chat?office=chat&room=…&m=…'(웹 sw.js·iOS clickTarget 이 url 을 먼저 본다) · web_url = https://freetiful.com/… · app_url = freetiful://…
 * 보낸 기기 빼기(exclude_onesignal_ids): external_id 길은 OneSignal 이 '이 구독만 빼기'를 못 한다 — 프리티풀은 한 기기 = 마지막 로그인 계정 하나라
 *   보낸 사람(늘 받는 사람에서 빠짐)의 기기가 남의 external_id 로 잡히는 일이 없어 건너뛴다.
 * 중복: 같은 dedupe_tag + 같은 받는 사람이면 10초 안 두 번째는 보내지 않는다(인스턴스 기억 — 원라인 sendPush 10초 거르기 자리).
 * 키가 없으면(ONESIGNAL_APP_ID · ONESIGNAL_REST_API_KEY) 포트 자체가 null = 안 보낸다. 실패는 던진다(mention-server 가 코드만 로그).
 */
import type { MentionPushMsg, MentionPushPort } from '../lib/mention-server'

const ONESIGNAL_URL = 'https://onesignal.com/api/v1/notifications'
const WEB_ORIGIN = 'https://freetiful.com'
const DEDUPE_MS = 10_000
const CHUNK = 2000
const recent = new Map<string, number>()

function keysOf(env: Record<string, string | undefined>): { appId: string; apiKey: string } {
  const clean = (v: string | undefined) => String(v ?? '').replace(/\\n/g, '').trim()
  return {
    appId: clean(env.ONESIGNAL_APP_ID),
    apiKey: clean(env.ONESIGNAL_REST_API_KEY) || clean(env.ONESIGNAL_API_KEY) || clean(env.ONESIGNAL_REST_KEY),
  }
}

/** '/chat?…' → { url(경로), web_url, app_url } — notification.service oneSignalLaunchUrls 와 같은 꼴 */
function launchUrls(href: string): { path: string; web_url: string; app_url: string } {
  const path = href.startsWith('/') ? href : `/${href}`
  return { path, web_url: `${WEB_ORIGIN}${path}`, app_url: `freetiful://${path.replace(/^\/+/, '')}` }
}

function seenRecently(key: string): boolean {
  const now = Date.now()
  for (const [k, at] of recent) if (now - at > DEDUPE_MS) recent.delete(k)
  if (recent.has(key)) return true
  recent.set(key, now)
  return false
}

export function officePushPortFromEnv(event: string, env: Record<string, string | undefined> = process.env): MentionPushPort | null {
  const { appId, apiKey } = keysOf(env)
  if (!appId || !apiKey) return null
  return {
    async send(m: MentionPushMsg) {
      const ids = [...new Set(m.employee_ids.filter(Boolean))]
      if (!ids.length) return
      if (seenRecently(`${event}|${m.dedupe_tag}|${ids.slice().sort().join(',')}`)) return
      const { path, web_url, app_url } = launchUrls(m.data.href || '/chat')
      const data: Record<string, string> = {
        ...m.data,
        type: event,
        office: 'chat',
        url: path,
        link: path,
        deepLink: path,
        deeplink: path,
        launchURL: path,
      }
      for (let i = 0; i < ids.length; i += CHUNK) {
        const ctrl = new AbortController()
        const timer = setTimeout(() => ctrl.abort(), 5000)
        try {
          const res = await fetch(ONESIGNAL_URL, {
            method: 'POST',
            headers: { Authorization: `Key ${apiKey}`, 'Content-Type': 'application/json' },
            body: JSON.stringify({
              app_id: appId,
              target_channel: 'push',
              include_aliases: { external_id: ids.slice(i, i + CHUNK) },
              headings: { en: m.title, ko: m.title },
              contents: { en: m.body, ko: m.body },
              data,
              web_url,
              app_url,
            }),
            signal: ctrl.signal,
          })
          if (!res.ok) {
            const err = new Error(`onesignal ${res.status}`) as Error & { code?: string }
            err.code = `onesignal_${res.status}`
            throw err
          }
        } finally {
          clearTimeout(timer)
        }
      }
    },
  }
}
