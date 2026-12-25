import * as bcrypt from 'bcrypt';
import { randomUUID } from 'crypto';

/**
 * 갱신 토큰 = `<세션 번호>.<비밀>` — 번호로 세션을 바로 찾고, 비밀이 맞는지만 한 번 맞춰 본다.
 * 번호가 없던 옛 토큰은 어느 세션 것인지 알 수 없어 살아 있는 세션을 전부 bcrypt 로 맞춰 봐야 했다
 * (600개면 수십 초 → 앱 · 웹의 제한 시간 15초를 넘겨 로그인이 '인터넷 오류'에 갇힌다 · 261225).
 */
export async function newRefreshToken(): Promise<{ id: string; refreshToken: string; refreshTokenHash: string }> {
  const id = randomUUID();
  const secret = randomUUID();
  // 비밀이 무작위 122비트라 cost 는 낮아도 된다(응답 단축)
  return { id, refreshToken: `${id}.${secret}`, refreshTokenHash: await bcrypt.hash(secret, 8) };
}

const UUID = '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';
const NEW = new RegExp(`^(${UUID})\\.(${UUID})$`, 'i');
const OLD = new RegExp(`^${UUID}$`, 'i');

/** 새 모양이면 { id, secret } · 옛 모양이면 'old' · 우리가 만든 토큰이 아니면 null(맞춰 볼 것도 없다) */
export function readRefreshToken(token: string): { id: string; secret: string } | 'old' | null {
  const hit = NEW.exec(token);
  return hit ? { id: hit[1], secret: hit[2] } : OLD.test(token) ? 'old' : null;
}
