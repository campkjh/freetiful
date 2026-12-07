import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import axios from 'axios';
import { createHmac, randomUUID } from 'crypto';
import { PrismaService } from '../prisma/prisma.service';
import { ncpAlimtalkConfig, ncpSensHeaders } from '../biztalk/ncp-alimtalk';
import { MatchAlimtalkProvider } from '../biztalk/match-alimtalk-provider';
import { SOLAPI_MATCH_CHANNEL, SOLAPI_MATCH_TEMPLATES, isMatchAlimtalkKind, type MatchAlimtalkKind } from '../biztalk/match-alimtalk-policy';

/**
 * 어드민 '알림톡 발송'(261207 사장 "알림톡이 제대로 발송이 되었는지 어드민에서 확인할 수 있게").
 *
 * 우리 서버는 대행사에 '접수'까지만 안다 — 실제로 카카오톡에 도착했는지는 대행사만 안다. 그래서 이 화면은 **대행사 발송 기록을 그대로 읽는다**:
 *  · NCP SENS(일반 알림 BizTalkService + 사회자 '새 고객 채팅 시작' A00081) — GET /alimtalk/v2/services/{id}/messages (하루씩, 100건 쪽, 약 40~90일 보관)
 *  · Solapi(매칭 알림 6종, MATCH_ALIMTALK_PROVIDER=solapi) — GET /messages/v4/list (하루씩, 500건 쪽). 같은 Solapi 계정의 다른 문자(LMS 등)는
 *    프리티풀 알림톡 채널(SOLAPI_MATCH_CHANNEL)의 ATA 만 남기고 버린다.
 *  · 대행사까지 못 간 실패(템플릿 없음·설정 꺼짐·시간 초과)는 대행사 기록에 없으니 match_alimtalk_deliveries status=failed 를 덧붙인다.
 * 받는 번호 → 회원은 users.phone 으로 잇는다(번호 하나에 계정이 여럿이면 템플릿 대상(고객/사회자)에 맞는 쪽).
 * 쓰기 없음 — 읽기 전용 조회.
 */

type Audience = 'customer' | 'pro' | 'admin' | 'unknown';
type Result = 'success' | 'fail' | 'pending';
type Provider = 'ncp' | 'solapi' | 'none';

type Row = {
  id: string;
  provider: Provider;
  templateCode: string;
  to: string;
  requestedAt: string;
  completedAt: string | null;
  result: Result;
  code: string | null;
  reason: string | null;
  content: string;
  title: string | null;
  /** 대행사 전 실패(DB) 의 받는 회원 — 대행사 기록은 번호로 잇는다 */
  userId?: string;
};

type UserLite = { id: string; name: string; role: string; phone: string | null; live: boolean };

const KST_MS = 9 * 3600_000;
const MAX_DAYS = 31;
const DAY_RE = /^\d{4}-\d{2}-\d{2}$/;

/** NCP 템플릿 코드 → 이름·대상 (biztalk.service DEFAULT_TEMPLATE_CODES · match-alimtalk-policy NCP_MATCH_TEMPLATES 와 같은 코드) */
const NCP_TEMPLATES: Record<string, { label: string; audience: Audience }> = {
  A0001: { label: '가입 환영', audience: 'customer' },
  A0011: { label: '인증번호', audience: 'customer' },
  A0010: { label: '예약·결제 완료', audience: 'customer' },
  A0009: { label: '새 메시지·견적서 도착', audience: 'customer' },
  // 261203까지 매칭 '새 견적 요청'(사회자)이 NCP 로 이 코드였다(261205부터 Solapi) · 비즈 문의 운영자 알림도 같은 코드
  A0003: { label: '새 견적 요청·문의', audience: 'pro' },
  A0002: { label: '파트너 승인', audience: 'pro' },
  A00051: { label: '새 메시지 도착', audience: 'pro' },
  A00081: { label: '새 고객 채팅 시작', audience: 'pro' },
  A0007: { label: '행사 완료', audience: 'pro' },
  A0006: { label: '다가오는 행사', audience: 'pro' },
  A0004: { label: '견적 확인 리마인드', audience: 'pro' },
};

/** 매칭 알림 종류 → 이름·대상 */
const MATCH_KINDS: Record<MatchAlimtalkKind, { label: string; audience: Audience }> = {
  request_received: { label: '섭외 신청 접수', audience: 'customer' },
  pro_message: { label: '사회자 메시지 도착', audience: 'customer' },
  unread_reminder: { label: '안 읽은 메시지 알림', audience: 'customer' },
  no_reply_reminder: { label: '답장 기다림 알림', audience: 'customer' },
  new_quote_request: { label: '새 견적 요청', audience: 'pro' },
  customer_reply: { label: '고객 답장 도착', audience: 'pro' },
  chat_started: { label: '새 고객 채팅 시작', audience: 'pro' },
};

const SOLAPI_KIND_BY_TEMPLATE = new Map<string, MatchAlimtalkKind>(
  Object.entries(SOLAPI_MATCH_TEMPLATES).map(([kind, id]) => [id, kind as MatchAlimtalkKind]),
);

export function alimtalkTemplateInfo(code: string): { label: string; audience: Audience } {
  if (NCP_TEMPLATES[code]) return NCP_TEMPLATES[code];
  const kind = SOLAPI_KIND_BY_TEMPLATE.get(code);
  if (kind) return MATCH_KINDS[kind];
  if (isMatchAlimtalkKind(code)) return MATCH_KINDS[code];
  return { label: code || '알 수 없는 템플릿', audience: 'unknown' };
}

/** 우리 쪽(대행사 전) 실패 사유 */
const LOCAL_REASONS: Record<string, string> = {
  disabled: '알림톡 설정이 꺼져 있어요',
  template_unavailable: '승인된 템플릿을 찾지 못했어요',
  template_not_configured: '템플릿이 정해지지 않았어요',
  unmapped_template_variable: '템플릿 변수를 채우지 못했어요',
  provider_error_or_timeout: '대행사가 응답하지 않았어요(시간 초과)',
  processing_error: '보내는 중 오류가 났어요',
  not_accepted: '대행사가 접수하지 않았어요',
};

export function localFailReason(reason: string | null | undefined) {
  const r = String(reason || '');
  if (LOCAL_REASONS[r]) return LOCAL_REASONS[r];
  const m = r.match(/^(ncp|solapi)_([A-Za-z0-9]+)$/);
  if (m) return `대행사가 접수를 거절했어요(${m[2]})`;
  return r || '보내지 못했어요';
}

const digits = (v: unknown) => String(v ?? '').replace(/\D/g, '').replace(/^82(?=1\d)/, '0');

/** NCP 시각 '2026-12-07T11:35:38.109'(한국 시각, 시간대 없음) → ISO */
function ncpTime(v: unknown): string | null {
  const s = typeof v === 'string' ? v.trim() : '';
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(s)) return null;
  const d = new Date(/[zZ]|[+-]\d{2}:?\d{2}$/.test(s) ? s : `${s}+09:00`);
  return Number.isNaN(d.getTime()) ? null : d.toISOString();
}

function isoOrNull(v: unknown): string | null {
  if (typeof v !== 'string' || !v) return null;
  const d = new Date(v);
  return Number.isNaN(d.getTime()) ? null : d.toISOString();
}

export function fromNcp(m: any): Row {
  const requestFailed = m?.requestStatusName && m.requestStatusName !== 'success';
  const name = String(m?.messageStatusName || '').toLowerCase();
  const result: Result = requestFailed ? 'fail' : name === 'success' ? 'success' : name === 'fail' ? 'fail' : 'pending';
  const code = requestFailed ? m?.requestStatusCode : m?.messageStatusCode;
  let reason: string | null = null;
  if (result === 'fail') {
    const desc = String((requestFailed ? m?.requestStatusDesc : m?.messageStatusDesc) || '').trim();
    reason = code === 'B003' || /invalid phone number/i.test(desc) ? '전화번호 형식이 맞지 않아요' : desc || '보내지 못했어요';
  }
  return {
    id: `ncp:${m?.messageId || m?.requestId}`,
    provider: 'ncp',
    templateCode: String(m?.templateCode || ''),
    to: digits(m?.to),
    requestedAt: ncpTime(m?.requestTime) || new Date(0).toISOString(),
    completedAt: result === 'pending' ? null : ncpTime(m?.completeTime),
    result,
    code: code ? String(code) : null,
    reason,
    content: String(m?.content || '').slice(0, 1500),
    title: null,
  };
}

export function fromSolapi(m: any): Row {
  const code = m?.statusCode ? String(m.statusCode) : null;
  const status = String(m?.status || '').toUpperCase();
  const result: Result = code === '4000' ? 'success' : status === 'COMPLETE' || status === 'FAILED' ? 'fail' : 'pending';
  let reason: string | null = null;
  if (result === 'fail') {
    // 로그 마지막 '연동처 결과: 3052 - 알림톡 수신 차단' 이 Solapi 사유('72시간 이내 카카오톡 미사용자, 알림톡 차단한 사용자')보다 정확하다
    const logs: string[] = Array.isArray(m?.log) ? m.log.map((l: any) => String(l?.message || '')) : [];
    const detail = logs.map((s) => s.match(/연동처 결과:\s*\d+\s*-\s*(.+)$/)?.[1]?.trim()).filter(Boolean).pop();
    reason = detail || String(m?.reason || '').trim() || '보내지 못했어요';
  }
  return {
    id: `solapi:${m?.messageId || m?._id}`,
    provider: 'solapi',
    templateCode: String(m?.kakaoOptions?.templateId || ''),
    to: digits(m?.to),
    requestedAt: isoOrNull(m?.dateCreated) || new Date(0).toISOString(),
    completedAt: result === 'pending' ? null : isoOrNull(m?.dateReceived) || isoOrNull(m?.dateUpdated),
    result,
    code,
    reason,
    content: String(m?.text || '').slice(0, 1500),
    title: m?.kakaoOptions?.title ? String(m.kakaoOptions.title) : null,
  };
}

const kstDay = (d: Date) => new Date(d.getTime() + KST_MS).toISOString().slice(0, 10);
const shiftDay = (day: string, n: number) => new Date(Date.parse(`${day}T00:00:00Z`) + n * 86400_000).toISOString().slice(0, 10);

/** 조회 날짜(한국 날짜, 끝 포함) — 비우면 최근 31일 · 31일 넘으면 끝 날짜 기준으로 자른다 · 오늘 뒤는 오늘까지 */
export function alimtalkRange(startDate?: string, endDate?: string, today = kstDay(new Date())) {
  let end = endDate && DAY_RE.test(endDate) ? endDate : today;
  if (end > today) end = today;
  let start = startDate && DAY_RE.test(startDate) ? startDate : shiftDay(end, -(MAX_DAYS - 1));
  if (start > end) [start, end] = [end, start];
  let clamped = false;
  if (shiftDay(start, MAX_DAYS - 1) < end) { start = shiftDay(end, -(MAX_DAYS - 1)); clamped = true; }
  const days: string[] = [];
  for (let d = start; d <= end; d = shiftDay(d, 1)) days.push(d);
  return { startDate: start, endDate: end, days, clamped };
}

async function mapLimit<T, R>(items: T[], limit: number, fn: (item: T) => Promise<R>): Promise<R[]> {
  const out: R[] = new Array(items.length);
  let next = 0;
  await Promise.all(Array.from({ length: Math.min(limit, items.length) }, async () => {
    while (next < items.length) {
      const i = next++;
      out[i] = await fn(items[i]);
    }
  }));
  return out;
}

@Injectable()
export class AdminAlimtalkService {
  private readonly logger = new Logger(AdminAlimtalkService.name);
  /** (대행사, 날짜) → 그날 기록. 오늘 30초 · 어제 5분 · 그 전 30분 */
  private readonly cache = new Map<string, { at: number; pending: Promise<Row[]> }>();

  constructor(
    private readonly prisma: PrismaService,
    private readonly config: ConfigService,
    private readonly matchProvider: MatchAlimtalkProvider,
  ) {}

  private solapiKeys() {
    const key = this.config.get<string>('SOLAPI_API_KEY')?.trim();
    const secret = this.config.get<string>('SOLAPI_API_SECRET')?.trim();
    return key && secret ? { key, secret } : null;
  }

  private cached(provider: Provider, day: string, load: () => Promise<Row[]>) {
    const today = kstDay(new Date());
    const ttl = day === today ? 30_000 : day === shiftDay(today, -1) ? 5 * 60_000 : 30 * 60_000;
    const k = `${provider}:${day}`;
    const hit = this.cache.get(k);
    if (hit && Date.now() - hit.at < ttl) return hit.pending;
    const pending = load();
    this.cache.set(k, { at: Date.now(), pending });
    pending.catch(() => { if (this.cache.get(k)?.pending === pending) this.cache.delete(k); });
    if (this.cache.size > 400) {
      for (const [key, v] of this.cache) if (Date.now() - v.at > 30 * 60_000) this.cache.delete(key);
    }
    return pending;
  }

  private async ncpDay(day: string): Promise<Row[]> {
    const cfg = ncpAlimtalkConfig(this.config);
    if (!cfg.enabled) return [];
    const root = `/alimtalk/v2/services/${encodeURIComponent(cfg.serviceId!)}`;
    const rows: Row[] = [];
    for (let page = 0; page < 80; page++) {
      const q = new URLSearchParams({
        requestStartTime: `${day}T00:00:00`,
        requestEndTime: `${day}T23:59:59`,
        plusFriendId: cfg.channelId!,
        pageSize: '100',
        pageIndex: String(page),
      });
      const path = `${root}/messages?${q.toString()}`;
      const { data } = await axios.get(cfg.host + path, {
        headers: ncpSensHeaders('GET', path, cfg.accessKey!, cfg.secretKey!), timeout: 15000, maxRedirects: 0,
        // 보관 기간이 지난 날은 404 — 빈 날로 친다
        validateStatus: (s) => (s >= 200 && s < 300) || s === 404,
      });
      const list: any[] = Array.isArray(data?.messages) ? data.messages : [];
      for (const m of list) rows.push(fromNcp(m));
      if (!data?.hasMore || !list.length) break;
    }
    return rows;
  }

  private async solapiDay(day: string): Promise<Row[]> {
    const keys = this.solapiKeys();
    if (!keys) return [];
    const rows: Row[] = [];
    let startKey: string | undefined;
    for (let page = 0; page < 60; page++) {
      const date = new Date().toISOString();
      const salt = randomUUID();
      const signature = createHmac('sha256', keys.secret).update(date + salt).digest('hex');
      const { data } = await axios.get('https://api.solapi.com/messages/v4/list', {
        params: { startDate: `${day}T00:00:00+09:00`, endDate: `${shiftDay(day, 1)}T00:00:00+09:00`, limit: 500, ...(startKey ? { startKey } : {}) },
        headers: { Authorization: `HMAC-SHA256 apiKey=${keys.key}, date=${date}, salt=${salt}, signature=${signature}` },
        timeout: 20000, maxRedirects: 0,
      });
      for (const m of Object.values<any>(data?.messageList || {})) {
        if (m?.type === 'ATA' && m?.kakaoOptions?.pfId === SOLAPI_MATCH_CHANNEL) rows.push(fromSolapi(m));
      }
      if (!data?.nextKey || data.nextKey === startKey) break;
      startKey = String(data.nextKey);
    }
    return rows;
  }

  /** 대행사까지 못 간 매칭 알림 실패(설정·템플릿·시간 초과) */
  private async localFailures(startDate: string, endDate: string): Promise<Row[]> {
    const from = new Date(Date.parse(`${startDate}T00:00:00+09:00`));
    const to = new Date(Date.parse(`${shiftDay(endDate, 1)}T00:00:00+09:00`));
    const jobs = await this.prisma.matchAlimtalkDelivery.findMany({
      where: { status: 'failed', updatedAt: { gte: from, lt: to } },
      select: { id: true, kind: true, userId: true, updatedAt: true, reason: true },
      orderBy: { updatedAt: 'desc' },
      take: 3000,
    });
    return jobs.map((j) => ({
      id: `local:${j.id}`,
      provider: 'none' as const,
      templateCode: (isMatchAlimtalkKind(j.kind) && this.matchProvider.templateCode(j.kind)) || j.kind,
      to: '',
      requestedAt: j.updatedAt.toISOString(),
      completedAt: null,
      result: 'fail' as const,
      code: j.reason,
      reason: localFailReason(j.reason),
      content: '',
      title: isMatchAlimtalkKind(j.kind) ? MATCH_KINDS[j.kind].label : null,
      userId: j.userId,
    }));
  }

  /** 번호 → 회원 후보(번호 하나에 계정 여럿 가능) */
  private async usersByPhone(phones: string[]) {
    const byPhone = new Map<string, UserLite[]>();
    const uniq = [...new Set(phones.filter((p) => p.length >= 9))];
    for (let i = 0; i < uniq.length; i += 1500) {
      const chunk = uniq.slice(i, i + 1500);
      const variants = chunk.flatMap((p) => [p, p.length === 11 ? `${p.slice(0, 3)}-${p.slice(3, 7)}-${p.slice(7)}` : p, `+82${p.slice(1)}`, `82${p.slice(1)}`]);
      const users = await this.prisma.user.findMany({
        where: { phone: { in: [...new Set(variants)] } },
        select: { id: true, name: true, role: true, phone: true, isActive: true, isBanned: true, deletedAt: true, mergedToUserId: true },
      });
      for (const u of users) {
        const p = digits(u.phone);
        const list = byPhone.get(p) || [];
        list.push({ id: u.id, name: u.name, role: String(u.role), phone: u.phone, live: !!u.isActive && !u.isBanned && !u.deletedAt && !u.mergedToUserId });
        byPhone.set(p, list);
      }
    }
    return byPhone;
  }

  private pickUser(list: UserLite[] | undefined, audience: Audience) {
    if (!list?.length) return null;
    const wantPro = audience === 'pro';
    const score = (u: UserLite) => (u.live ? 4 : 0) + (audience === 'unknown' || audience === 'admin' ? 0 : ((u.role === 'pro' || u.role === 'business') === wantPro ? 2 : 0));
    return [...list].sort((a, b) => score(b) - score(a))[0];
  }

  async list(opts: {
    startDate?: string;
    endDate?: string;
    result?: string;
    template?: string;
    reason?: string;
    q?: string;
    page?: number;
    limit?: number;
  }) {
    const range = alimtalkRange(opts.startDate, opts.endDate);
    const warnings: string[] = [];
    const ncpOn = ncpAlimtalkConfig(this.config).enabled;
    const solapiOn = !!this.solapiKeys();

    const tasks: { provider: Provider; day: string }[] = [];
    for (const day of range.days) {
      if (ncpOn) tasks.push({ provider: 'ncp', day });
      if (solapiOn) tasks.push({ provider: 'solapi', day });
    }
    const failed = new Set<string>();
    const chunks = await mapLimit(tasks, 6, async (t) => {
      try {
        return await this.cached(t.provider, t.day, () => (t.provider === 'ncp' ? this.ncpDay(t.day) : this.solapiDay(t.day)));
      } catch (e: any) {
        const status = e?.response?.status;
        this.logger.warn(`[알림톡 조회] ${t.provider} ${t.day} 실패 status=${status ?? '-'} ${String(e?.message || '').slice(0, 120)}`);
        failed.add(`${t.provider === 'ncp' ? 'NCP' : 'Solapi'}${status ? `(${status})` : ''}`);
        return [] as Row[];
      }
    });
    if (failed.size) warnings.push(`${[...failed].join(' · ')} 기록 일부를 불러오지 못했어요 — 잠시 뒤 다시 열어 주세요`);
    const local = await this.localFailures(range.startDate, range.endDate).catch(() => [] as Row[]);

    const seen = new Set<string>();
    const rows = [...chunks.flat(), ...local].filter((r) => (seen.has(r.id) ? false : (seen.add(r.id), true)));

    // 받는 사람 — 대행사 기록은 번호로, 대행사 전 실패는 회원 id 로
    const byPhone = await this.usersByPhone(rows.map((r) => r.to));
    const localIds = [...new Set(rows.flatMap((r) => (r.userId ? [r.userId] : [])))];
    const localUsers = localIds.length
      ? await this.prisma.user.findMany({ where: { id: { in: localIds } }, select: { id: true, name: true, role: true, phone: true } })
      : [];
    const byId = new Map(localUsers.map((u) => [u.id, u]));
    const adminPhones = new Set(
      String(this.config.get<string>('BIZTALK_ADMIN_PHONES') || this.config.get<string>('BIZTALK_OPS_PHONES') || '')
        .split(',').map((p) => digits(p)).filter(Boolean),
    );

    const full = rows.map((r) => {
      const info = alimtalkTemplateInfo(r.templateCode);
      const label = r.title && info.audience === 'unknown' ? r.title : info.label;
      let user: { id: string; name: string; role: string } | null = null;
      let accounts = 0;
      let to = r.to;
      if (r.userId) {
        const u = byId.get(r.userId);
        if (u) { user = { id: u.id, name: u.name, role: String(u.role) }; to = digits(u.phone); accounts = 1; }
      } else {
        const list = byPhone.get(r.to);
        const u = this.pickUser(list, info.audience);
        if (u) user = { id: u.id, name: u.name, role: u.role };
        accounts = list?.length || 0;
      }
      const { userId: _drop, ...rest } = r;
      return { ...rest, to, label, audience: info.audience, user, accounts, adminPhone: adminPhones.has(r.to) };
    });
    full.sort((a, b) => (a.requestedAt < b.requestedAt ? 1 : a.requestedAt > b.requestedAt ? -1 : 0));

    // 위 숫자·종류별·실패 이유 = 기간 전체
    const summary = { total: full.length, success: 0, fail: 0, pending: 0 };
    const kindMap = new Map<string, { code: string; label: string; audience: Audience; provider: Provider; total: number; success: number; fail: number; pending: number }>();
    const reasonMap = new Map<string, number>();
    for (const r of full) {
      summary[r.result]++;
      const k = kindMap.get(r.templateCode) || { code: r.templateCode, label: r.label, audience: r.audience, provider: r.provider, total: 0, success: 0, fail: 0, pending: 0 };
      k.total++; k[r.result]++;
      if (k.provider === 'none' && r.provider !== 'none') k.provider = r.provider;
      kindMap.set(r.templateCode, k);
      if (r.result === 'fail' && r.reason) reasonMap.set(r.reason, (reasonMap.get(r.reason) || 0) + 1);
    }

    // 목록 = 종류·검색 → (라디오 숫자) → 결과·사유
    const q = String(opts.q || '').trim().toLowerCase();
    const qDigits = q.replace(/\D/g, '');
    const byKindQ = full.filter((r) => {
      if (opts.template && r.templateCode !== opts.template) return false;
      if (!q) return true;
      if (qDigits.length >= 3 && qDigits.length === q.replace(/[\s-]/g, '').length) return r.to.includes(qDigits);
      return (r.user?.name || '').toLowerCase().includes(q) || r.label.toLowerCase().includes(q) || r.content.toLowerCase().includes(q);
    });
    const counts = { all: byKindQ.length, success: 0, fail: 0, pending: 0 };
    for (const r of byKindQ) counts[r.result]++;
    const listed = byKindQ.filter((r) =>
      (!opts.result || opts.result === 'all' || r.result === opts.result) && (!opts.reason || r.reason === opts.reason));

    const limit = Math.min(100, Math.max(1, Number(opts.limit) || 50));
    const page = Math.max(1, Number(opts.page) || 1);
    return {
      range: { startDate: range.startDate, endDate: range.endDate, clamped: range.clamped, maxDays: MAX_DAYS },
      providers: { ncp: ncpOn, solapi: solapiOn, matchProvider: this.matchProvider.providerName },
      warnings,
      summary,
      kinds: [...kindMap.values()].sort((a, b) => b.total - a.total),
      reasons: [...reasonMap.entries()].map(([reason, count]) => ({ reason, count })).sort((a, b) => b.count - a.count),
      counts,
      total: listed.length,
      page,
      limit,
      data: listed.slice((page - 1) * limit, page * limit),
      fetchedAt: new Date().toISOString(),
    };
  }
}
