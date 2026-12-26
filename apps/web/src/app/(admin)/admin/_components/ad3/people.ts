/* 회원 · 사회자 화면이 같이 쓰는 이름 — 권한 · 사회자 프로필 상태 · 가입한 곳 */
import type { Tone } from './bits';

export const ROLE_NAME: Record<string, string> = { general: '고객', user: '고객', pro: '사회자', business: '비즈', admin: '관리자', planner: '플래너' };
/** 고를 수 있는 권한 — '관리자'는 없다. 어드민은 사내 계정 관리에서 켠다(261226) */
export const ROLES = ['general', 'pro', 'business', 'planner'].map((value) => ({ value, label: ROLE_NAME[value] }));
/** 지금 값이 목록에 없으면(옛 관리자 역할) 그 값도 보이게 */
export const rolesFor = (now?: string | null) => (now && now !== 'user' && !ROLES.some((r) => r.value === now) ? [{ value: now, label: ROLE_NAME[now] || now }, ...ROLES] : ROLES);
export const roleName = (r?: string | null) => ROLE_NAME[r || ''] || r || '고객';

export const PRO_STATUS: Record<string, [string, Tone]> = {
  approved: ['승인', 'green'],
  pending: ['승인 대기', 'orange'],
  draft: ['작성 중', 'gray'],
  rejected: ['반려', 'red'],
  suspended: ['정지', 'gray'],
};
export const proStatus = (s?: string | null): [string, Tone] => PRO_STATUS[s || ''] || [s || '모름', 'gray'];

const DEVICE: Record<string, [string, Tone]> = { ios: ['아이폰', 'blue'], android: ['안드로이드', 'green'], app: ['앱', 'blue'], web: ['웹', 'gray'] };
export const deviceOf = (p?: string | null): [string, Tone] => DEVICE[p || 'web'] || DEVICE.web;

const PROVIDER: Record<string, string> = { kakao: '카카오', naver: '네이버', apple: '애플', google: '구글', email: '이메일' };
export const providerName = (p?: string | null) => PROVIDER[p || ''] || p || '';

/** 저장하는 모양 — 서비스 전체가 숫자만 쓴다(01012345678). 하이픈이 섞이면 같은 번호 검사와 찾기가 어긋난다 */
export const phoneDigits = (value: string) => value.replace(/\D/g, '').replace(/^82(?=\d{9})0?/, '0').slice(0, 11);
/** 치는 동안 하이픈을 넣어 준다 — 010 은 3-4-4, 서울(02)은 2-4-4, 그 밖의 10자리는 3-3-4 */
export function typePhone(value: string) {
  const n = phoneDigits(value);
  const a = n.startsWith('02') ? 2 : 3;
  if (n.length <= a) return n;
  const b = n.length === a + 7 && !n.startsWith('010') ? 3 : 4;
  if (n.length <= a + b) return `${n.slice(0, a)}-${n.slice(a)}`;
  return `${n.slice(0, a)}-${n.slice(a, a + b)}-${n.slice(a + b)}`;
}
