/* 회원 · 사회자 화면이 같이 쓰는 이름 — 권한 · 사회자 프로필 상태 · 가입한 곳 */
import type { Tone } from './bits';

export const ROLE_NAME: Record<string, string> = { general: '고객', user: '고객', pro: '사회자', business: '비즈', admin: '관리자', planner: '플래너' };
export const ROLES = ['general', 'pro', 'business', 'admin', 'planner'].map((value) => ({ value, label: ROLE_NAME[value] }));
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

/** 저장은 숫자만이거나 하이픈 — 치는 동안 하이픈을 넣어 준다 */
export function typePhone(value: string) {
  const n = value.replace(/[^\d]/g, '').slice(0, 11);
  if (n.length <= 3) return n;
  if (n.length <= 7) return `${n.slice(0, 3)}-${n.slice(3)}`;
  return `${n.slice(0, 3)}-${n.slice(3, 7)}-${n.slice(7)}`;
}
