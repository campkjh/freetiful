'use client';

/* 대화 내역 = 앱 채팅방(chat/[id]) 그대로(261004 사장 '채팅창 UI 앱 채팅이랑 완전 동일하게') —
 *  사회자 말 = 오른쪽 파랑(#3180F7), 고객 말 = 왼쪽 회색(#F2F3F5) + 묶음 첫 줄에 사진,
 *  같은 사람이 3분 안에 이어 보내면 한 묶음(꼬리는 묶음 마지막에만), 시간은 같은 분의 마지막 줄에만, 하루 바뀌면 날짜 줄 */
import { Fragment } from 'react';
import BubbleTail, { TAIL_CORNER_CLASS } from '@/components/chat/BubbleTail';
import { Empty, Sk } from './bits';
import { PhotoZoom } from './viewer';

export type ChatMsg = { id: string; fromPro: boolean; type: string; content: string | null; fileName: string | null; createdAt: string };

const TZ = 'Asia/Seoul';
const dayKey = (d: string) => new Date(d).toLocaleDateString('en-CA', { timeZone: TZ });
const clock = (d: string) => new Date(d).toLocaleTimeString('ko-KR', { hour: 'numeric', minute: '2-digit', hour12: true, timeZone: TZ });
const minute = (d: string) => `${dayKey(d)} ${clock(d)}`;
const dayText = (d: string) => { const [y, m, dd] = dayKey(d).split('-'); return `${Number(y)}년 ${Number(m)}월 ${Number(dd)}일`; };
const gap = (a: string, b: string) => new Date(b).getTime() - new Date(a).getTime();
const GROUP_MS = 3 * 60 * 1000;
const KIND: Record<string, string> = { image: '사진', video: '동영상', file: '파일', audio: '음성', voice: '음성', location: '위치' };

export function ChatLog({ msgs, customer, pro }: { msgs: ChatMsg[] | null; customer: string; pro: string }) {
  if (!msgs) {
    return (
      <div className="ad3-chat" aria-label="대화를 불러오는 중">
        {[58, 44, 66, 38, 52].map((w, i) => <div key={i} className={`b ${i % 2 ? 'mine' : ''}`} style={{ marginTop: 14, animation: 'ad3In .4s both', animationDelay: `${i * 70}ms` }}><Sk w={`${w}%`} h={42} style={{ borderRadius: 20 }} /></div>)}
      </div>
    );
  }
  if (!msgs.length) return <Empty mini title="아직 오간 대화가 없어요" />;
  return (
    <div className="ad3-chat">
      {msgs.map((m, i) => {
        const prev = msgs[i - 1] || null;
        const next = msgs[i + 1] || null;
        const newDay = !prev || dayKey(prev.createdAt) !== dayKey(m.createdAt);
        const day = newDay && <p className="day">{dayText(m.createdAt)}</p>;
        if (m.type === 'system') return <Fragment key={m.id}>{day}<p className="sys">{m.content}</p></Fragment>;
        const mine = m.fromPro;
        const same = (x: ChatMsg | null): x is ChatMsg => !!x && x.type !== 'system' && x.fromPro === mine;
        const start = newDay || !same(prev) || gap(prev.createdAt, m.createdAt) > GROUP_MS;
        const end = !same(next) || dayKey(next.createdAt) !== dayKey(m.createdAt) || gap(m.createdAt, next.createdAt) > GROUP_MS;
        const time = !same(next) || minute(next.createdAt) !== minute(m.createdAt);
        const photo = m.type === 'image' && !!m.content && /^(https?:)?\/\/|^\//.test(m.content);
        const tail = end && !photo && m.type !== 'video';
        return (
          <Fragment key={m.id}>
            {day}
            {/* 관리자는 두 사람을 다 보므로 묶음 첫 줄 위에 보낸 사람 이름 */}
            {start && <p className={`from ${mine ? 'mine' : ''}`}>{mine ? pro : customer}</p>}
            <div className={`b ${mine ? 'mine' : ''}`}>
              {!mine && (start
                // eslint-disable-next-line @next/next/no-img-element
                ? <img className="face" src="/images/default-profile.svg" alt="" />
                : <span className="face" aria-hidden="true" />)}
              <div className="w">
                {photo ? (
                  <PhotoZoom className="photo" photos={[m.content || '']} name={mine ? pro : customer}>
                    {/* eslint-disable-next-line @next/next/no-img-element */}
                    <img src={m.content || ''} alt="보낸 사진" loading="lazy" />
                  </PhotoZoom>
                ) : (
                  <div className={`t ${tail ? (mine ? TAIL_CORNER_CLASS.mine : TAIL_CORNER_CLASS.other) : ''}`}>
                    {m.type === 'text' ? m.content : <b>{KIND[m.type] || m.type}{m.fileName ? ` ${m.fileName}` : ''}</b>}
                  </div>
                )}
                {tail && <BubbleTail mine={mine} color={mine ? '#3180F7' : '#F2F3F5'} />}
              </div>
              {time && <span className="at">{clock(m.createdAt)}</span>}
            </div>
          </Fragment>
        );
      })}
    </div>
  );
}
