/**
 * 채팅 막힘 알림(261208) — 서버가 연락처·외부 유도 글(CHAT_CONTACT_BLOCKED)이나 거래 정지 방(PRO_SUSPENDED)을 막으면
 * 보낸 사람 화면에 경고창을 띄운다. 소켓 ack · REST 400 어느 쪽으로 와도 같은 모양으로 바꿔 'freetiful:chat-guard' 를 쏜다.
 */
export const CHAT_GUARD_EVENT = 'freetiful:chat-guard';

export type ChatGuardInfo = {
  code: 'CHAT_CONTACT_BLOCKED' | 'PRO_SUSPENDED';
  message: string;
  kind?: string;
  label?: string;
  warnings?: number;
};

const CODES = new Set(['CHAT_CONTACT_BLOCKED', 'PRO_SUSPENDED']);

/** 소켓 ack({ ok:false, code, … }) 또는 axios 오류(response.data) 에서 막힘 정보를 꺼낸다 */
export function readChatGuard(source: unknown): ChatGuardInfo | null {
  const anySrc = source as any;
  const body = anySrc?.response?.data ?? anySrc;
  const code = body?.code;
  if (typeof code !== 'string' || !CODES.has(code)) return null;
  const rawMessage = body?.message ?? body?.error;
  const message = Array.isArray(rawMessage) ? rawMessage.join(' ') : String(rawMessage || '');
  return {
    code: code as ChatGuardInfo['code'],
    message,
    kind: typeof body?.kind === 'string' ? body.kind : undefined,
    label: typeof body?.label === 'string' ? body.label : undefined,
    warnings: Number.isFinite(Number(body?.warnings)) ? Number(body.warnings) : undefined,
  };
}

/** 막힘을 알리고 던질 오류 — 부르는 쪽은 isChatGuardError 로 보고 말풍선을 지우고 글을 입력칸에 되돌린다 */
export class ChatGuardError extends Error {
  info: ChatGuardInfo;
  constructor(info: ChatGuardInfo) {
    super(info.message);
    this.name = 'ChatGuardError';
    this.info = info;
  }
}

export function isChatGuardError(e: unknown): e is ChatGuardError {
  return !!e && (e as any).name === 'ChatGuardError' && !!(e as any).info;
}

export function announceChatGuard(info: ChatGuardInfo) {
  if (typeof window === 'undefined') return;
  window.dispatchEvent(new CustomEvent<ChatGuardInfo>(CHAT_GUARD_EVENT, { detail: info }));
}
