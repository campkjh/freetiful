'use client';

import { create } from 'zustand';
import { io, Socket } from 'socket.io-client';
import { chatApi, type ChatRoomItem, type MessageItem } from '../api/chat.api';
import { useAuthStore } from './auth.store';
import { ChatGuardError, announceChatGuard, readChatGuard, type ChatGuardInfo } from '@/lib/chat/chat-guard';

const ROOM_CACHE_KEY = 'freetiful-chat-rooms-cache-v2';
const HAS_ROOMS_ONCE_KEY = 'freetiful-chat-has-rooms-once';

function markHasRoomsOnce(userId: string) {
  if (typeof window === 'undefined') return;
  try { localStorage.setItem(HAS_ROOMS_ONCE_KEY, userId); } catch {}
}

function checkHasRoomsOnce(userId: string | null) {
  if (typeof window === 'undefined' || !userId) return false;
  try { return localStorage.getItem(HAS_ROOMS_ONCE_KEY) === userId; } catch { return false; }
}
// 30분 — 채팅 리스트가 단기간 캐시 만료로 사라지는 문제 방지.
// (예: 다른 페이지에 5분 머무르고 돌아오면 빈 화면이 깜빡 → 다시 채워지던 현상)
const ROOM_CACHE_TTL = 30 * 60_000;
const ROOM_REVALIDATE_MS = 5_000;
const DEFAULT_SOCKET_URL = 'https://affectionate-smile-production-6535.up.railway.app';
let roomsFetchInFlight: Promise<void> | null = null;
let roomsFetchInFlightKey = '';

// ── 읽음(2026-09-25 사장 신고: 분명히 읽었는데 목록에 '새 메시지 N') ──
// 원인: 방을 열어 둔 채 받은 메시지는 서버가 안 읽음을 계속 올렸고(읽음 처리는 입장할 때 한 번뿐),
// 목록 API 캐시(10초)가 읽기 전 숫자를 돌려주기도 했다.
//  · 열어 둔 방(화면이 보일 때)에 상대 메시지가 오면 곧바로 읽음을 보낸다(0.6초 묶음).
//  · 방에서 내가 본 마지막 메시지의 **서버 시각**을 기억해, 그 뒤로 새 메시지가 없는 방은
//    서버 목록이 늦게 와도(캐시·경합) '새 메시지'로 되돌리지 않는다. 기기 시계는 쓰지 않는다(시계 어긋남).
const localReadUpTo = new Map<string, number>();
const markReadTimers = new Map<string, ReturnType<typeof setTimeout>>();
let readVisibilityBound = false;
function noteRoomRead(roomId: string, atIso?: string | null) {
  const t = atIso ? new Date(atIso).getTime() : NaN;
  if (!Number.isFinite(t)) return;
  if (t > (localReadUpTo.get(roomId) || 0)) localReadUpTo.set(roomId, t);
}
function isDocVisible() {
  return typeof document === 'undefined' || document.visibilityState !== 'hidden';
}
/** 서버 목록에 읽음 기억을 덮는다 — 본 뒤로 새 메시지가 없는 방은 안 읽음 0 */
function applyLocalReads(rooms: ChatRoomItem[], currentRoomId: string | null): ChatRoomItem[] {
  let changed = false;
  const next = rooms.map((r) => {
    if (!r.unreadCount) return r;
    const seen = localReadUpTo.get(r.id) || 0;
    const last = r.lastMessageAt ? new Date(r.lastMessageAt).getTime() : NaN;
    const read = (r.id === currentRoomId && isDocVisible()) || (seen > 0 && Number.isFinite(last) && last <= seen);
    if (!read) return r;
    changed = true;
    return { ...r, unreadCount: 0 };
  });
  return changed ? next : rooms;
}

type FetchRoomsParams = {
  search?: string;
  dateFrom?: string;
  dateTo?: string;
  page?: number;
  limit?: number;
  withTotal?: boolean;
  force?: boolean;
};

type SendMessagePayload = {
  type: string;
  content?: string;
  metadata?: Record<string, unknown>;
  replyToId?: string;
};

type SendMessageAck = {
  ok: boolean;
  message?: MessageItem;
  error?: string;
  code?: string;
  kind?: string;
  label?: string;
  warnings?: number;
};

function currentUserId() {
  return useAuthStore.getState().user?.id || null;
}

function readRoomsCache(userId = currentUserId()): { rooms: ChatRoomItem[]; ts: number; userId: string } | null {
  if (typeof window === 'undefined') return null;
  if (!userId) return null;
  try {
    const raw = localStorage.getItem(ROOM_CACHE_KEY);
    if (!raw) return null;
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed?.rooms) || !parsed?.ts) return null;
    if (parsed.userId !== userId) return null;
    // 만료돼도 삭제하지 않고 반환 — stale-while-revalidate
    // ts: 0으로 반환하면 호출부에서 만료된 캐시임을 인식해 즉시 API 재조회
    if (Date.now() - parsed.ts > ROOM_CACHE_TTL) {
      return { ...parsed, ts: 0 };
    }
    return parsed;
  } catch {
    return null;
  }
}

function writeRoomsCache(rooms: ChatRoomItem[], userId = currentUserId()) {
  if (typeof window === 'undefined') return;
  if (!userId) return;
  try {
    localStorage.setItem(ROOM_CACHE_KEY, JSON.stringify({ userId, rooms, ts: Date.now() }));
  } catch {}
}

function dispatchChatEvent(name: string, detail?: Record<string, unknown>) {
  if (typeof window === 'undefined') return;
  try {
    window.dispatchEvent(new CustomEvent(name, { detail }));
  } catch {}
}

function normalizeSocketBaseUrl(value?: string | null) {
  const trimmed = value?.trim().replace(/\/+$/, '');
  if (!trimmed) return '';
  return trimmed
    .replace(/\/api\/v1$/i, '')
    .replace(/\/api$/i, '')
    .replace(/\/chat$/i, '');
}

function isSameBrowserHost(url: string) {
  if (typeof window === 'undefined') return false;
  try {
    return new URL(url, window.location.origin).hostname === window.location.hostname;
  } catch {
    return false;
  }
}

function getRoomFlagsFromMessage(message: MessageItem): Partial<ChatRoomItem> {
  const system = (message.metadata as any)?.system;
  if (system?.kind === 'quote') return { hasQuoteInquiry: true };
  if (system?.kind === 'payment_pending_acceptance') return { hasQuoteInquiry: true };
  if (system?.kind === 'booking_confirmed' || system?.kind === 'payment_paid') {
    return { hasQuoteInquiry: true, hasConfirmedBooking: true };
  }
  const content = message.content || '';
  if (/예약확정|확정|결제 완료|진행/.test(content)) return { hasConfirmedBooking: true };
  if (/견적|문의/.test(content)) return { hasQuoteInquiry: true };
  return {};
}

function getRoomFlagsFromPayload(data: SendMessagePayload): Partial<ChatRoomItem> {
  const system = (data.metadata as Record<string, any> | null)?.system;
  if (system?.kind === 'quote') return { hasQuoteInquiry: true };
  if (system?.kind === 'payment_pending_acceptance') return { hasQuoteInquiry: true };
  if (system?.kind === 'booking_confirmed' || system?.kind === 'payment_paid') {
    return { hasQuoteInquiry: true, hasConfirmedBooking: true };
  }
  const content = data.content || '';
  if (/예약확정|확정|결제 완료|진행/.test(content)) return { hasConfirmedBooking: true };
  if (/견적|문의/.test(content)) return { hasQuoteInquiry: true };
  return {};
}

function getPreviewContent(data: SendMessagePayload) {
  // 미디어 타입은 content(=base64/URL) 대신 항상 사람이 읽을 수 있는 라벨을 노출
  switch (data.type) {
    case 'image':
      return '사진을 보냈습니다';
    case 'video':
      return '동영상을 보냈습니다';
    case 'file': {
      const name = (data as any)?.metadata?.fileName;
      return name ? `파일: ${name}` : '파일을 보냈습니다';
    }
    case 'location':
      return '위치를 공유했습니다';
    // 음성(261012) — 낙관적 목록 미리보기에 /uploads URL 이 그대로 보이지 않게(서버 알림 문구와 같게)
    case 'voice':
    case 'audio':
      return '음성 메시지를 보냈습니다';
  }
  if (typeof data.content === 'string' && data.content.trim()) return data.content;
  if (data.type === 'system') return '안내 메시지를 보냈습니다';
  return '메시지를 보냈습니다';
}

function ensureClientMessageId(data: SendMessagePayload): SendMessagePayload {
  const metadata =
    data.metadata && typeof data.metadata === 'object' && !Array.isArray(data.metadata)
      ? data.metadata
      : {};
  if (typeof metadata.clientMessageId === 'string' && metadata.clientMessageId) {
    return data;
  }
  const clientMessageId = `cm-${Date.now()}-${Math.random().toString(36).slice(2, 10)}`;
  return { ...data, metadata: { ...metadata, clientMessageId } };
}

function messageTime(message: Pick<MessageItem, 'createdAt'>) {
  const time = new Date(message.createdAt).getTime();
  return Number.isFinite(time) ? time : 0;
}

function sortMessagesAsc<T extends Pick<MessageItem, 'createdAt'>>(messages: T[]) {
  return [...messages].sort((a, b) => messageTime(a) - messageTime(b));
}

function sameClientMessageId(a: MessageItem, b: MessageItem) {
  const aId = (a.metadata as Record<string, unknown> | null)?.clientMessageId;
  const bId = (b.metadata as Record<string, unknown> | null)?.clientMessageId;
  return typeof aId === 'string' && aId.length > 0 && aId === bId;
}

function replaceOrAppendMessage(messages: MessageItem[], message: MessageItem) {
  const filtered = messages.filter((item) => item.id !== message.id && !sameClientMessageId(item, message));
  return sortMessagesAsc([...filtered, message]);
}

function mergeFetchedMessageItems(current: MessageItem[], fetched: MessageItem[], requestedAt: number) {
  if (fetched.length === 0 && current.length > 0) return current;

  const fetchedIds = new Set(fetched.map((message) => message.id));
  const preserved = current.filter((message) => {
    if (fetchedIds.has(message.id)) return false;
    if (fetched.some((item) => sameClientMessageId(message, item))) return false;
    return messageTime(message) >= requestedAt - 2_000;
  });

  return sortMessagesAsc([...fetched, ...preserved]);
}

interface ChatState {
  // Connection
  socket: Socket | null;
  isConnected: boolean;

  // Room list
  rooms: ChatRoomItem[];
  roomsUserId: string | null;
  roomsLoading: boolean;
  lastRoomsFetchAt: number;

  // Current room
  currentRoomId: string | null;
  messages: MessageItem[];
  messagesLoading: boolean;
  hasMoreMessages: boolean;
  messageCursor: string | null;

  // Per-room message cache
  messageCache: Map<string, MessageItem[]>;

  // Typing indicator
  typingUsers: Map<string, boolean>;
  /** 채팅 목록용 '입력 중' — roomId → 만료 시각(ms). 신호가 끊겨도 8초 뒤엔 저절로 사라진다. */
  typingRooms: Record<string, number>;

  // Actions
  connect: () => void;
  disconnect: () => void;
  fetchRooms: (params?: FetchRoomsParams) => Promise<void>;
  joinRoom: (roomId: string) => void;
  leaveRoom: () => void;
  /** 지금 열린 방을 읽음으로(화면에 다시 보일 때 등) */
  markCurrentRoomRead: () => void;
  fetchMessages: (roomId: string, loadMore?: boolean) => Promise<void>;
  sendMessage: (data: SendMessagePayload) => Promise<MessageItem | null>;
  editMessage: (messageId: string, content: string) => void;
  deleteMessage: (messageId: string) => Promise<void>;
  addReaction: (messageId: string, emoji: string) => void;
  setTyping: (isTyping: boolean) => void;
  toggleFavorite: (roomId: string) => Promise<void>;
  deleteRoom: (roomId: string) => Promise<void>;
}

// 모듈 로드 즉시 localStorage 캐시를 동기로 읽어 초기 rooms 를 채운다.
// 이러면 페이지가 마운트되기 전에 이미 store.rooms 가 있어 컴포넌트의 초기 render 부터
// 채팅 리스트가 보인다 — auth.hasHydrated / 첫 fetchRooms 까지 기다리지 않음.
// 잘못된 user 의 캐시가 보일 위험은 freetiful-auth-user-id 와 대조해 차단.
function readInitialRoomsCache(): { rooms: ChatRoomItem[]; userId: string | null; ts: number } {
  if (typeof window === 'undefined') return { rooms: [], userId: null, ts: 0 };
  try {
    const lastUserId = localStorage.getItem('freetiful-auth-user-id');
    const raw = localStorage.getItem(ROOM_CACHE_KEY);
    if (!raw) return { rooms: [], userId: null, ts: 0 };
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed?.rooms) || !parsed?.ts || !parsed?.userId) {
      return { rooms: [], userId: null, ts: 0 };
    }
    // 만료돼도 즉시 삭제하지 않고 스켈레톤 없이 보여준다 — stale-while-revalidate
    // ts: 0을 반환하면 fetchRooms에서 만료 캐시임을 인식해 즉시 API 재조회
    const isExpired = Date.now() - parsed.ts > ROOM_CACHE_TTL;
    // 마지막 로그인 user 와 캐시의 userId 가 다르면 다른 사람의 채팅을 보여주지 않는다.
    if (lastUserId && parsed.userId !== lastUserId) {
      return { rooms: [], userId: null, ts: 0 };
    }
    return {
      rooms: parsed.rooms as ChatRoomItem[],
      userId: parsed.userId,
      ts: isExpired ? 0 : parsed.ts,
    };
  } catch {
    return { rooms: [], userId: null, ts: 0 };
  }
}

const __initialRoomsCache = readInitialRoomsCache();

export const useChatStore = create<ChatState>((set, get) => ({
  socket: null,
  isConnected: false,
  rooms: __initialRoomsCache.rooms,
  roomsUserId: __initialRoomsCache.userId,
  roomsLoading: false,
  lastRoomsFetchAt: __initialRoomsCache.ts,
  currentRoomId: null,
  messages: [],
  messagesLoading: false,
  hasMoreMessages: false,
  messageCursor: null,
  messageCache: new Map(),
  typingUsers: new Map(),
  typingRooms: {},

  connect: () => {
    const token = useAuthStore.getState().accessToken;
    if (!token || get().socket) return;

    // Vercel 의 NEXT_PUBLIC_API_URL/SOCKET_URL 미설정 시 그대로 freetiful.com 으로 붙으면
    // Vercel rewrites 가 socket.io 를 프록시 안 해서 연결 자체가 실패함.
    // → 운영 도메인(freetiful.com) 에서는 Railway 직접 URL 폴백.
    const isProdHost =
      typeof window !== 'undefined' &&
      /freetiful\.com$/i.test(window.location.hostname);
    const isHttpLocalDev =
      typeof window !== 'undefined' &&
      window.location.hostname === 'localhost' &&
      /^https?:$/i.test(window.location.protocol);
    const fallbackUrl =
      isHttpLocalDev
        ? 'http://localhost:4000'
        : DEFAULT_SOCKET_URL;
    const socketEnvUrl = normalizeSocketBaseUrl(process.env.NEXT_PUBLIC_SOCKET_URL);
    const apiEnvUrl = normalizeSocketBaseUrl(process.env.NEXT_PUBLIC_API_URL);
    const safeApiEnvUrl = isProdHost && isSameBrowserHost(apiEnvUrl) ? '' : apiEnvUrl;
    const baseUrl = socketEnvUrl || safeApiEnvUrl || normalizeSocketBaseUrl(fallbackUrl);

    const socket = io(baseUrl + '/chat', {
      auth: { token },
      transports: ['websocket', 'polling'],
      reconnection: true,
      reconnectionDelay: 300,
      reconnectionDelayMax: 2000,
      timeout: 2500,
      rememberUpgrade: true,
    });

    socket.on('connect', () => {
      set({ isConnected: true });
      dispatchChatEvent('freetiful:chat-socket-connected');
      // 입장 후 소켓이 (재)연결되면 현재 방을 재조인 — 라이브 수신 누락/지연 방지 (A3)
      const activeRoomId = get().currentRoomId;
      if (activeRoomId) socket.emit('joinRoom', { roomId: activeRoomId });
    });
    socket.on('disconnect', () => {
      set({ isConnected: false });
      dispatchChatEvent('freetiful:chat-socket-disconnected');
    });

    // 새 매칭요청(다수요청 포함)/응답 실시간 수신 → 새요청 목록·배지 즉시 갱신 (기존엔 30초 폴링뿐이라 실시간 X였음)
    socket.on('matchUpdated', () => {
      try {
        window.dispatchEvent(new Event('freetiful:match-requests-changed'));
        window.dispatchEvent(new Event('freetiful:dashboard-updated'));
      } catch {}
    });

    socket.on('newMessage', (message: MessageItem) => {
      const { currentRoomId, messageCache } = get();
      const myId = currentUserId();
      const isMine = !!myId && message.senderId === myId;
      const cachedForRoom = messageCache.get(message.roomId) || [];
      messageCache.set(message.roomId, replaceOrAppendMessage(cachedForRoom, message).slice(-80));
      const hasRoomInList = get().rooms.some((room) => room.id === message.roomId);
      // 열어 둔 방에 상대 메시지가 왔고 화면이 보이면 — 바로 읽음(서버 안 읽음 수가 쌓이지 않게)
      if (message.roomId === currentRoomId && !isMine && isDocVisible()) {
        noteRoomRead(message.roomId, message.createdAt);
        const roomId = message.roomId;
        const prevTimer = markReadTimers.get(roomId);
        if (prevTimer) clearTimeout(prevTimer);
        markReadTimers.set(roomId, setTimeout(() => {
          markReadTimers.delete(roomId);
          const sock = get().socket;
          if (sock?.connected) sock.emit('markRead', { roomId });
          else chatApi.markAsRead(roomId).catch(() => {});
        }, 600));
      }
      if (message.roomId === currentRoomId) {
        set((s) => ({
          messages: replaceOrAppendMessage(s.messages, message),
        }));
      }
      // Update room list
      set((s) => {
        const nextRooms = s.rooms.map((r) =>
          r.id === message.roomId
            ? {
                ...r,
                ...getRoomFlagsFromMessage(message),
                lastMessage: { id: message.id, type: message.type, content: message.content, createdAt: message.createdAt },
                ...(message.type === 'system'
                  ? {}
                  : isMine
                    ? { myLastMessage: { type: message.type, content: message.content, createdAt: message.createdAt } }
                    : { otherLastMessage: { type: message.type, content: message.content, createdAt: message.createdAt } }),
                lastMessageAt: message.createdAt,
                unreadCount:
                  message.roomId === currentRoomId || isMine
                    ? 0
                    : r.unreadCount + 1,
              }
            : r,
        ).sort((a, b) => {
          const da = a.lastMessageAt ? new Date(a.lastMessageAt).getTime() : 0;
          const db = b.lastMessageAt ? new Date(b.lastMessageAt).getTime() : 0;
          return db - da;
        });
        writeRoomsCache(nextRooms);
        // 상대가 메시지를 보냈으면 그 방의 '입력 중'은 끝.
        if (!isMine && s.typingRooms[message.roomId]) {
          const typingRooms = { ...s.typingRooms };
          delete typingRooms[message.roomId];
          return { rooms: nextRooms, typingRooms };
        }
        return { rooms: nextRooms };
      });
      dispatchChatEvent('freetiful:chat-room-activity', {
        roomId: message.roomId,
        messageId: message.id,
        type: message.type,
        systemKind: (message.metadata as any)?.system?.kind || null,
      });
      if (!hasRoomInList) {
        get().fetchRooms({ limit: 50, force: true }).catch(() => {});
      }
    });

    socket.on('profileUpdated', (data: { userId: string; name?: string | null; profileImageUrl?: string | null }) => {
      if (!data?.userId) return;
      set((s) => {
        const nextRooms = s.rooms.map((room) => {
          if (room.otherUser.id !== data.userId) return room;
          return {
            ...room,
            otherUser: {
              ...room.otherUser,
              ...(data.name !== undefined ? { name: data.name || room.otherUser.name } : {}),
              ...(data.profileImageUrl !== undefined ? { profileImageUrl: data.profileImageUrl } : {}),
            },
          };
        });
        const nextMessages = s.messages.map((message) => {
          if (message.senderId !== data.userId) return message;
          return {
            ...message,
            sender: {
              ...message.sender,
              ...(data.name !== undefined ? { name: data.name || message.sender.name } : {}),
              ...(data.profileImageUrl !== undefined ? { profileImageUrl: data.profileImageUrl } : {}),
            },
          };
        });
        for (const [roomId, cached] of s.messageCache.entries()) {
          s.messageCache.set(roomId, cached.map((message) => (
            message.senderId === data.userId
              ? {
                  ...message,
                  sender: {
                    ...message.sender,
                    ...(data.name !== undefined ? { name: data.name || message.sender.name } : {}),
                    ...(data.profileImageUrl !== undefined ? { profileImageUrl: data.profileImageUrl } : {}),
                  },
                }
              : message
          )));
        }
        writeRoomsCache(nextRooms);
        return { rooms: nextRooms, messages: nextMessages };
      });
      dispatchChatEvent('freetiful:chat-profile-updated', data);
    });

    let refreshTimer: number | null = null;
    const refreshRooms = () => {
      if (refreshTimer) window.clearTimeout(refreshTimer);
      refreshTimer = window.setTimeout(() => {
        get().fetchRooms({ limit: 50, force: true }).catch(() => {});
        dispatchChatEvent('freetiful:chat-rooms-changed');
        refreshTimer = null;
      }, 120);
    };
    socket.on('roomUpdated', refreshRooms);
    socket.on('unreadUpdate', refreshRooms);
    socket.on('dashboardUpdated', (data: Record<string, unknown>) => {
      refreshRooms();
      dispatchChatEvent('freetiful:dashboard-updated', data);
    });
    socket.on('matchUpdated', (data: Record<string, unknown>) => {
      dispatchChatEvent('freetiful:match-requests-changed', data);
      dispatchChatEvent('freetiful:dashboard-updated', data);
    });

    socket.on('messageEdited', (updated: any) => {
      set((s) => ({
        messages: s.messages.map((m) =>
          m.id === updated.id ? { ...m, content: updated.content, isEdited: true } : m,
        ),
      }));
    });

    socket.on('messageDeleted', ({ messageId }: { messageId: string }) => {
      set((s) => ({
        messages: s.messages.map((m) =>
          m.id === messageId ? { ...m, isDeleted: true, content: '삭제된 메시지입니다' } : m,
        ),
      }));
    });

    socket.on('reactionUpdate', (data: { messageId: string; userId: string; action: string; emoji: string }) => {
      set((s) => ({
        messages: s.messages.map((m) => {
          if (m.id !== data.messageId) return m;
          const reactions = [...m.reactions];
          const idx = reactions.findIndex((r) => r.emoji === data.emoji);
          if (data.action === 'added') {
            if (idx >= 0) {
              reactions[idx] = { ...reactions[idx], count: reactions[idx].count + 1, userIds: [...reactions[idx].userIds, data.userId] };
            } else {
              reactions.push({ emoji: data.emoji, count: 1, userIds: [data.userId] });
            }
          } else if (idx >= 0) {
            if (reactions[idx].count <= 1) reactions.splice(idx, 1);
            else reactions[idx] = { ...reactions[idx], count: reactions[idx].count - 1, userIds: reactions[idx].userIds.filter((id) => id !== data.userId) };
          }
          return { ...m, reactions };
        }),
      }));
    });

    socket.on('userRead', ({ roomId, userId }: { roomId: string; userId: string }) => {
      const myId = useAuthStore.getState().user?.id;
      if (userId !== myId) {
        set((s) => ({
          messages: s.messages.map((m) =>
            m.roomId === roomId && m.senderId === myId ? { ...m, isRead: true } : m,
          ),
        }));
      }
    });

    // 채팅 목록에서 '입력 중' 점 3개 — 서버가 방 멤버 개인 소켓으로 보낸다.
    socket.on('roomTyping', ({ roomId, userId, isTyping }: { roomId: string; userId: string; isTyping: boolean }) => {
      if (userId === currentUserId()) return;
      set((s) => {
        const typingRooms = { ...s.typingRooms };
        if (isTyping) typingRooms[roomId] = Date.now() + 8000;
        else delete typingRooms[roomId];
        return { typingRooms };
      });
    });

    socket.on('userTyping', ({ userId, isTyping }: { userId: string; isTyping: boolean }) => {
      set((s) => {
        const typingUsers = new Map(s.typingUsers);
        if (isTyping) typingUsers.set(userId, true);
        else typingUsers.delete(userId);
        return { typingUsers };
      });
    });

    set({ socket });
  },

  disconnect: () => {
    get().socket?.disconnect();
    set({ socket: null, isConnected: false });
    dispatchChatEvent('freetiful:chat-socket-disconnected');
  },

  fetchRooms: async (params) => {
    const userId = currentUserId();
    if (!userId) {
      set({ rooms: [], roomsUserId: null, roomsLoading: false, lastRoomsFetchAt: 0 });
      return;
    }

    const { force = false, ...apiParams } = params || {};
    let { rooms, roomsLoading, lastRoomsFetchAt, roomsUserId } = get();
    if (rooms.length > 0 && roomsUserId !== userId) {
      rooms = [];
      lastRoomsFetchAt = 0;
      set({ rooms: [], roomsUserId: userId, lastRoomsFetchAt: 0, roomsLoading: false });
    }

    const hasFilters = !!(apiParams.search || apiParams.dateFrom || apiParams.dateTo);
    const requestParams = { limit: 30, withTotal: false, ...apiParams };
    const requestKey = JSON.stringify({ userId, ...requestParams });
    if (!force && !hasFilters && roomsLoading) return;
    if (!force && !hasFilters && rooms.length > 0 && Date.now() - lastRoomsFetchAt < ROOM_REVALIDATE_MS) {
      set({ roomsLoading: false });
      return;
    }
    if (!force && roomsFetchInFlight && roomsFetchInFlightKey === requestKey) {
      return roomsFetchInFlight;
    }

    // 빈 응답이 와도 기존 캐시/상태를 절대 비우지 않는다.
    // 백엔드 캐시(60s)가 일시적으로 빈 결과를 반환하거나, 토큰 갱신 중 인증 실패가
    // 일어나면 [] 가 와서 사용자가 채팅 리스트가 통째로 사라지는 현상을 보던 문제.
    // 빈 응답이라면 기존 데이터 유지하고 다음 fetch 때 재시도.
    const applyServerRooms = (nextRooms: ChatRoomItem[]) => {
      const current = get().rooms;
      if (nextRooms.length === 0 && current.length > 0) {
        // 빈 응답인데 우리 손엔 데이터가 있다 — 무시. 기존 캐시도 유지.
        return;
      }
      // 한 번이라도 채팅을 가진 적이 있는 사용자에게 빈 응답이 오면 무시한다.
      // 백엔드 cold response/legacy id 누락 등으로 일시적 0 결과가 와도 "채팅 없음" 이 깜빡 뜨지 않음.
      if (nextRooms.length === 0 && checkHasRoomsOnce(userId)) {
        return;
      }
      nextRooms = applyLocalReads(nextRooms, get().currentRoomId);
      set({ rooms: nextRooms, roomsUserId: userId, lastRoomsFetchAt: Date.now() });
      if (!hasFilters && nextRooms.length > 0) {
        writeRoomsCache(nextRooms, userId);
        markHasRoomsOnce(userId);
      }
    };

    if (!force && !hasFilters && rooms.length === 0) {
      const cached = readRoomsCache(userId);
      if (cached) {
        set({ rooms: cached.rooms, roomsUserId: userId, lastRoomsFetchAt: cached.ts, roomsLoading: false });
        roomsFetchInFlightKey = requestKey;
        roomsFetchInFlight = chatApi.getRooms(requestParams)
          .then((res) => applyServerRooms(res.data.data))
          .catch(() => {})
          .finally(() => {
            if (roomsFetchInFlightKey === requestKey) {
              roomsFetchInFlight = null;
              roomsFetchInFlightKey = '';
            }
          });
        return roomsFetchInFlight;
      }
    }

    if (rooms.length > 0) {
      set({ roomsLoading: false });
      roomsFetchInFlightKey = requestKey;
      roomsFetchInFlight = chatApi.getRooms(requestParams)
        .then((res) => applyServerRooms(res.data.data))
        .catch(() => {})
        .finally(() => {
          if (roomsFetchInFlightKey === requestKey) {
            roomsFetchInFlight = null;
            roomsFetchInFlightKey = '';
          }
        });
      return roomsFetchInFlight;
    }
    set({ roomsLoading: true });
    roomsFetchInFlightKey = requestKey;
    roomsFetchInFlight = chatApi.getRooms(requestParams)
      .then((res) => {
        applyServerRooms(res.data.data || []);
      })
      .catch(() => {
        // 실패 시 재시도 루프를 만들지 않는다. 기존 데이터는 유지하고 로딩만 종료한다.
        if (get().rooms.length === 0) {
          set({ roomsUserId: userId, lastRoomsFetchAt: Date.now() });
        }
      })
      .finally(() => {
        if (roomsFetchInFlightKey === requestKey) {
          roomsFetchInFlight = null;
          roomsFetchInFlightKey = '';
        }
        set({ roomsLoading: false });
      });
    return roomsFetchInFlight;
  },

  joinRoom: (roomId) => {
    const { socket, messageCache } = get();
    const cached = messageCache.get(roomId) || [];
    set({ currentRoomId: roomId, messages: cached, messageCursor: null, hasMoreMessages: false });
    socket?.emit('joinRoom', { roomId });
    chatApi.markAsRead(roomId).catch(() => {});
    noteRoomRead(roomId, get().rooms.find((r) => r.id === roomId)?.lastMessageAt);
    // 방을 연 채 다른 앱/탭에 갔다 오면 그 사이 온 메시지를 읽음으로(한 번만 건다)
    if (!readVisibilityBound && typeof document !== 'undefined') {
      readVisibilityBound = true;
      document.addEventListener('visibilitychange', () => {
        if (document.visibilityState === 'visible') get().markCurrentRoomRead();
      });
    }

    // Reset unread in room list
    set((s) => {
      const nextRooms = s.rooms.map((r) => (r.id === roomId ? { ...r, unreadCount: 0 } : r));
      writeRoomsCache(nextRooms);
      return { rooms: nextRooms };
    });
  },

  markCurrentRoomRead: () => {
    const { currentRoomId, socket, rooms } = get();
    if (!currentRoomId || !isDocVisible()) return;
    const room = rooms.find((r) => r.id === currentRoomId);
    noteRoomRead(currentRoomId, room?.lastMessageAt);
    if (socket?.connected) socket.emit('markRead', { roomId: currentRoomId });
    else chatApi.markAsRead(currentRoomId).catch(() => {});
    if (room?.unreadCount) {
      set((s) => {
        const nextRooms = s.rooms.map((r) => (r.id === currentRoomId ? { ...r, unreadCount: 0 } : r));
        writeRoomsCache(nextRooms);
        return { rooms: nextRooms };
      });
    }
  },

  leaveRoom: () => {
    const { socket, currentRoomId, messages, messageCache } = get();
    if (currentRoomId) {
      if (isDocVisible()) noteRoomRead(currentRoomId, get().rooms.find((r) => r.id === currentRoomId)?.lastMessageAt);
      socket?.emit('leaveRoom', { roomId: currentRoomId });
      if (messages.length > 0) {
        messageCache.set(currentRoomId, messages);
      }
    }
    set({ currentRoomId: null, messages: [], typingUsers: new Map() });
  },

  fetchMessages: async (roomId, loadMore = false) => {
    set({ messagesLoading: true });
    try {
      const cursor = loadMore ? get().messageCursor : undefined;
      const requestedAt = Date.now();
      const res = await chatApi.getMessages(roomId, { cursor: cursor ?? undefined, limit: 50 });
      const newMsgs = res.data.data;
      const nextMessages = loadMore
        ? [...newMsgs, ...get().messages]
        : mergeFetchedMessageItems(get().messages, newMsgs, requestedAt);
      if (nextMessages.length > 0 || newMsgs.length > 0) {
        get().messageCache.set(roomId, nextMessages);
      }
      set((s) => ({
        messages: loadMore ? [...newMsgs, ...s.messages] : mergeFetchedMessageItems(s.messages, newMsgs, requestedAt),
        hasMoreMessages: res.data.hasMore,
        messageCursor: res.data.cursor,
      }));
    } finally {
      set({ messagesLoading: false });
    }
  },

  sendMessage: async (data) => {
    const { socket, currentRoomId } = get();
    if (!currentRoomId) return null;

    const roomId = currentRoomId;
    const payload = ensureClientMessageId(data);
    const previewCreatedAt = new Date().toISOString();
    const previewContent = getPreviewContent(payload);
    const hasRoomInList = get().rooms.some((room) => room.id === roomId);
    const currentUser = useAuthStore.getState().user;
    const optimisticClientMessageId = (payload.metadata as Record<string, unknown> | undefined)?.clientMessageId;
    const optimisticMessage: MessageItem | null = currentUser
      ? {
          id: `pending-${optimisticClientMessageId || Date.now()}`,
          roomId,
          senderId: currentUser.id,
          type: payload.type as MessageItem['type'],
          content: payload.content || null,
          metadata: payload.metadata || null,
          replyToId: payload.replyToId || null,
          replyTo: null,
          isEdited: false,
          isDeleted: false,
          isRead: false,
          createdAt: previewCreatedAt,
          sender: {
            id: currentUser.id,
            name: currentUser.name || '나',
            profileImageUrl: currentUser.profileImageUrl || null,
          },
          reactions: [],
        }
      : null;

    if (optimisticMessage) {
      set((s) => {
        const nextMessages = s.currentRoomId === roomId
          ? replaceOrAppendMessage(s.messages, optimisticMessage)
          : s.messages;
        const cached = s.messageCache.get(roomId) || [];
        s.messageCache.set(roomId, replaceOrAppendMessage(cached, optimisticMessage).slice(-80));
        return { messages: nextMessages };
      });
    }

    if (hasRoomInList) {
      set((s) => {
        const nextRooms = s.rooms.map((r) =>
          r.id === roomId
            ? {
                ...r,
                ...getRoomFlagsFromPayload(payload),
                lastMessage: {
                  id: `pending-${(payload.metadata as Record<string, unknown> | undefined)?.clientMessageId || Date.now()}`,
                  type: payload.type,
                  content: previewContent,
                  createdAt: previewCreatedAt,
                },
                lastMessageAt: previewCreatedAt,
                unreadCount: 0,
              }
            : r,
        ).sort((a, b) => {
          const da = a.lastMessageAt ? new Date(a.lastMessageAt).getTime() : 0;
          const db = b.lastMessageAt ? new Date(b.lastMessageAt).getTime() : 0;
          return db - da;
        });
        writeRoomsCache(nextRooms);
        return { rooms: nextRooms };
      });
      dispatchChatEvent('freetiful:chat-room-activity', {
        roomId,
        type: payload.type,
        optimistic: true,
        systemKind: ((payload.metadata as Record<string, any> | null)?.system?.kind) || null,
      });
      dispatchChatEvent('freetiful:chat-rooms-changed', {
        roomId,
        optimistic: true,
      });
    }

    const applyPersistedMessage = (message: MessageItem) => {
      const { messageCache } = get();
      const cachedForRoom = messageCache.get(message.roomId) || [];
      messageCache.set(message.roomId, replaceOrAppendMessage(cachedForRoom, message).slice(-80));
      const hasRoomInList = get().rooms.some((room) => room.id === message.roomId);
      set((s) => {
        const nextMessages = s.currentRoomId === message.roomId
          ? replaceOrAppendMessage(s.messages, message)
          : s.messages;
        const nextRooms = s.rooms.map((r) =>
          r.id === message.roomId
            ? {
                ...r,
                ...getRoomFlagsFromMessage(message),
                lastMessage: { id: message.id, type: message.type, content: message.content, createdAt: message.createdAt },
                ...(message.type === 'system'
                  ? {}
                  : { myLastMessage: { type: message.type, content: message.content, createdAt: message.createdAt } }),
                lastMessageAt: message.createdAt,
                unreadCount: 0,
              }
            : r,
        ).sort((a, b) => {
          const da = a.lastMessageAt ? new Date(a.lastMessageAt).getTime() : 0;
          const db = b.lastMessageAt ? new Date(b.lastMessageAt).getTime() : 0;
          return db - da;
        });
        writeRoomsCache(nextRooms);
        return { messages: nextMessages, rooms: nextRooms };
      });
      dispatchChatEvent('freetiful:chat-room-activity', {
        roomId: message.roomId,
        messageId: message.id,
        type: message.type,
        systemKind: (message.metadata as any)?.system?.kind || null,
      });
      dispatchChatEvent('freetiful:chat-rooms-changed', {
        roomId: message.roomId,
        messageId: message.id,
      });
      window.setTimeout(() => {
        get().fetchRooms({ limit: 50, force: true }).catch(() => {});
      }, hasRoomInList ? 250 : 0);
    };

    // 서버가 연락처·외부 유도 글이나 거래 정지 방을 막으면(261208) 경고창을 띄우고 ChatGuardError 로 끝낸다 — REST 로 다시 보내지 않는다
    const stopWithGuard = (info: ChatGuardInfo): never => {
      announceChatGuard(info);
      throw new ChatGuardError(info);
    };

    const sendViaRest = async () => {
      try {
        const res = await chatApi.sendMessage(roomId, payload);
        applyPersistedMessage(res.data);
        return res.data;
      } catch (e) {
        const guard = readChatGuard(e);
        if (guard) stopWithGuard(guard);
        throw e;
      }
    };

    if (!socket || !socket.connected) {
      return sendViaRest();
    }

    const ackGuard: { info: ChatGuardInfo | null } = { info: null };
    const ackMessage = await new Promise<MessageItem | null>((resolve) => {
      let settled = false;
      const timer = window.setTimeout(() => {
        if (settled) return;
        settled = true;
        resolve(null);
      }, 1200);

      socket.emit('sendMessage', { roomId, ...payload }, (ack?: SendMessageAck) => {
        if (settled) return;
        settled = true;
        window.clearTimeout(timer);
        if (ack && !ack.ok) ackGuard.info = readChatGuard(ack);
        resolve(ack?.ok && ack.message ? ack.message : null);
      });
    });
    if (ackGuard.info) stopWithGuard(ackGuard.info);

    if (ackMessage) {
      applyPersistedMessage(ackMessage);
      return ackMessage;
    }

    const myId = currentUserId();
    const clientMessageId = (payload.metadata as Record<string, unknown> | undefined)?.clientMessageId;
    const alreadyBroadcast = [...(get().messageCache.get(roomId) || []), ...get().messages]
      .find((m) => (
        m.roomId === roomId &&
        m.senderId === myId &&
        typeof clientMessageId === 'string' &&
        (m.metadata as Record<string, unknown> | null)?.clientMessageId === clientMessageId
      ));
    if (alreadyBroadcast) return alreadyBroadcast;

    return sendViaRest();
  },

  editMessage: (messageId, content) => {
    const { socket, currentRoomId } = get();
    if (!socket || !currentRoomId) return;
    socket.emit('editMessage', { messageId, roomId: currentRoomId, content });
  },

  deleteMessage: async (messageId) => {
    const { socket, currentRoomId } = get();
    if (!currentRoomId) return;

    set((s) => {
      const nextMessages = s.messages.map((m) =>
        m.id === messageId ? { ...m, isDeleted: true, content: '삭제된 메시지입니다' } : m,
      );
      const cached = s.messageCache.get(currentRoomId) || [];
      s.messageCache.set(
        currentRoomId,
        cached.map((m) => (m.id === messageId ? { ...m, isDeleted: true, content: '삭제된 메시지입니다' } : m)),
      );
      return { messages: nextMessages };
    });

    await chatApi.deleteMessage(messageId);
    if (socket?.connected) {
      socket.emit('deleteMessage', { messageId, roomId: currentRoomId });
    }
  },

  addReaction: (messageId, emoji) => {
    const { socket, currentRoomId } = get();
    if (!socket || !currentRoomId) return;
    socket.emit('addReaction', { messageId, roomId: currentRoomId, emoji });
  },

  setTyping: (isTyping) => {
    const { socket, currentRoomId } = get();
    if (!socket || !currentRoomId) return;
    socket.emit('typing', { roomId: currentRoomId, isTyping });
  },

  toggleFavorite: async (roomId) => {
    const res = await chatApi.toggleFavorite(roomId);
    set((s) => ({
      rooms: s.rooms.map((r) => (r.id === roomId ? { ...r, isFavorited: res.data.isFavorited } : r)),
    }));
  },

  deleteRoom: async (roomId) => {
    await chatApi.deleteRoom(roomId);
    set((s) => {
      const nextRooms = s.rooms.filter((r) => r.id !== roomId);
      writeRoomsCache(nextRooms);
      return { rooms: nextRooms };
    });
  },
}));
