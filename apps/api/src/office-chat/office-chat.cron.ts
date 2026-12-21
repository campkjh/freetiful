import { Injectable } from '@nestjs/common';
import { Cron, CronExpression } from '@nestjs/schedule';
import { isTableMissing, pgCode } from './shims/db';
import { runDueScheduledPush } from './lib/server';
import { runWorkspaceSync } from './workspace-server';
import { officeDeps } from './office-deps';

/**
 * 매분: 사내 채팅 **예약 글이 보이는 때** 폰 알림(멘션·새 글)과 분석을 건다 — 원라인 /api/cron/office-chat-scheduled 와 같은 몸통(runDueScheduledPush).
 * 예약 글은 따로 '보내는' 일이 없다(시각이 지나면 보일 뿐) — 아무도 사내 채팅을 안 열어 둬도 제때 울리게 여기서 집는다('scheduled-claimed' 표지 — 누가 먼저 집든 한 번).
 * 끄기 = env OFFICE_CHAT_SCHEDULED_CRON=off(0·false). 표·칸이 없으면(office 스키마 미적용) 조용히 끝. 알림 키가 없으면 아무것도 안 집는다(그땐 방을 열 때 집힌다).
 */
@Injectable()
export class OfficeChatCron {
  private running = false;
  private wsRunning = false;

  @Cron(CronExpression.EVERY_MINUTE)
  async scheduled(): Promise<void> {
    if (['off', '0', 'false'].includes((process.env.OFFICE_CHAT_SCHEDULED_CRON ?? '').trim().toLowerCase())) return;
    if (this.running) return;
    this.running = true;
    try {
      const deps = officeDeps(null);
      if (!deps.db) return;
      await runDueScheduledPush(deps);
    } catch (e) {
      if (isTableMissing(e) || pgCode(e) === '42703' || pgCode(e) === '3F000') return;
      console.warn('[office-chat-scheduled] 건너뜀', pgCode(e) || (e as Error)?.name);
    } finally {
      this.running = false;
    }
  }

  /**
   * 10분마다: 워크스페이스 구글 시트 — 드라이브 수정 시각이 바뀐 시트만 다시 읽고 캘린더를 맞춘다(workspace-server.ts, 261221).
   * 끄기 = env OFFICE_WS_SYNC_CRON=off. 다리가 연결 안 됐거나 표가 없으면(0004 미적용) 조용히 끝.
   */
  @Cron('0 */10 * * * *')
  async workspace(): Promise<void> {
    if (['off', '0', 'false'].includes((process.env.OFFICE_WS_SYNC_CRON ?? '').trim().toLowerCase())) return;
    if (this.wsRunning) return;
    this.wsRunning = true;
    try {
      const deps = officeDeps(null);
      if (!deps.db) return;
      await runWorkspaceSync(deps.db, false);
    } catch (e) {
      if (isTableMissing(e) || pgCode(e) === '42703' || pgCode(e) === '3F000') return;
      console.warn('[office-ws-sync] 건너뜀', pgCode(e) || (e as Error)?.name);
    } finally {
      this.wsRunning = false;
    }
  }
}
