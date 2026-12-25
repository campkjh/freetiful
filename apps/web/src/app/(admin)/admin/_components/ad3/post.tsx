'use client';

import type { ReactNode } from 'react';
import { num } from './bits';
import { IcImage } from './icons';

/* ─────────────────────────────────────────────────────────────
 * 앱 웨딩숲 글과 같은 모양(읽기만) — 커뮤니티 상세 판 · 닉네임 바꾸기 · 운영 글 쓰기 미리보기가 같이 쓴다.
 * 앱처럼 제목이 본문 첫머리에 없으면 위에 붙여 보인다. 앱 화면이 바뀌면 여기 치수도 같이 본다(app/(main)/community/community.css).
 * ──────────────────────────────────────────────────────────── */

export const appBody = (title: string, content: string) => {
  const c = content.trim();
  return !c ? '' : content.startsWith(title) ? content : `${title}\n\n${content}`;
};

export type PostLook = {
  name: string;
  avatar?: string | null;
  /** 사진 아래 파란 글자(운영팀 · 사회자) */
  role?: string | null;
  bio?: string | null;
  when?: ReactNode;
  group?: string | null;
  title?: string;
  content?: string;
  images?: string[];
  likes?: number;
  comments?: number;
  views?: number;
};

const Icon = ({ d }: { d: string }) => <svg width="20" height="20" viewBox="0 0 24 24" fill="none" aria-hidden="true"><path d={d} stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" /></svg>;
const HEART = 'M12 20.2s-7.6-4.4-7.6-10.1A4.3 4.3 0 0 1 12 7.4a4.3 4.3 0 0 1 7.6 2.7c0 5.7-7.6 10.1-7.6 10.1Z';
const BUBBLE = 'M20 11.5a7.5 7.5 0 0 1-11 6.6L4 19.5l1.4-4.6A7.5 7.5 0 1 1 20 11.5Z';

/**
 * feed = 피드 카드(본문 5줄까지 · 사진은 바둑판) / 기본 = 글 상세.
 * blank = 본문 자리에 회색 막대(이름만 보여 줄 때) · hint = 아직 안 쓴 칸에 옅은 안내 글.
 */
export function AppPost({ p, feed, blank, hint, side, linkImages }: { p: PostLook; feed?: boolean; blank?: boolean; hint?: boolean; side?: ReactNode; linkImages?: boolean }) {
  const body = appBody(p.title || '', p.content || '');
  const pics = p.images || [];
  const shown = feed ? pics.slice(0, 4) : pics;
  return (
    <article className={`ad3-wp ${feed ? 'feed' : ''}`}>
      <div className="top">
        <div className="face">
          {/* eslint-disable-next-line @next/next/no-img-element */}
          {p.avatar ? <img src={p.avatar} alt="" /> : <span>{(p.name || '?').slice(0, 1)}</span>}
          {p.role && <em>{p.role}</em>}
        </div>
        <div className="who">
          <p key={p.name} className="name">{p.name}</p>
          <p className="meta">{p.when || '방금'}</p>
          {!feed && p.bio && <p className="bio">{p.bio}</p>}
        </div>
        {side}
      </div>
      {blank ? (
        <div className="blank" aria-hidden="true"><i style={{ width: '82%' }} /><i style={{ width: '94%' }} /><i style={{ width: '56%' }} /></div>
      ) : body ? <p className="body">{body}</p> : hint && !pics.length ? <p className="body ph">{p.title ? `${p.title}\n\n본문을 쓰면 여기에 보여요` : '제목과 본문을 쓰면 여기에 보여요'}</p> : null}
      {shown.length > 0 && (
        <div className={`pics ${feed && shown.length > 1 ? 'grid' : ''}`}>
          {shown.map((src, i) => {
            const img = (
              <>
                {/* eslint-disable-next-line @next/next/no-img-element */}
                <img src={src} alt={`사진 ${i + 1}`} loading="lazy" />
                {feed && i === 3 && pics.length > 4 && <b>+{pics.length - 4}</b>}
              </>
            );
            return linkImages ? <a key={src + i} href={src} target="_blank" rel="noreferrer" title="큰 사진으로 보기">{img}</a> : <span key={src + i}>{img}</span>;
          })}
        </div>
      )}
      {p.group && <span className="cat">{p.group}</span>}
      {!feed && p.views != null && <p className="views">조회 {num(p.views)}</p>}
      <p className="acts"><span><Icon d={HEART} />{num(p.likes)}</span><span><Icon d={BUBBLE} />{num(p.comments)}</span></p>
    </article>
  );
}

/** 사진 한 장 자리 — 없으면 옅은 그림 */
export function PostThumb({ src, n }: { src?: string | null; n?: number }) {
  return (
    <span className="ad3-pt">
      {/* eslint-disable-next-line @next/next/no-img-element */}
      {src ? <img src={src} alt="" loading="lazy" /> : <IcImage size={18} />}
      {!!n && n > 1 && <b>{n}</b>}
    </span>
  );
}
