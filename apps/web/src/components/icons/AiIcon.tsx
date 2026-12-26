'use client';

// 푸리링 아이콘 — 프리티풀 AI 의 이름이 '푸리링'(261226 사장). 여러 빛이 안에서 섞이는 유리 구슬에 흰 물결 한 줄.
//  · 시리의 빛깔 · 결만 참고해 직접 그린 것 — 애플 아이콘은 쓰지 않는다(심사 5.2.5).
//  · tile=false 면 구슬만 꽉 차게(글자 사이 작은 자리), 기본은 둘레에 옅은 빛무리. spin 은 생각 중일 때 안의 빛이 돈다.
//  · 그라데이션 id 는 인스턴스마다 달라야 한다(같은 id 가 숨은 SVG 에 먼저 있으면 사파리·크롬에서 칠이 빠진다).
import { useId } from 'react';

/** 네 갈래 별 — 웨딩 파트너 소개의 장식만 쓴다 */
export const AI_STAR_PATH =
  'M12 2.5C12.8 8.4 15.4 11.1 21.5 12C15.4 12.9 12.8 15.6 12 21.5C11.2 15.6 8.6 12.9 2.5 12C8.6 11.1 11.2 8.4 12 2.5Z';

/** 빛 다섯 — [색, x, y, 반지름] (24 기준). 큰 구슬(AdminAiOrb)·창 테두리와 같은 색 */
const LIGHTS: [string, number, number, number][] = [
  ['#3D7BFF', 7, 17.5, 10],
  ['#38D6F5', 18.5, 16.5, 9],
  ['#FF9A5A', 18, 6, 7.5],
  ['#FF5FA8', 7, 6, 9],
  ['#8B5CFF', 12.5, 12, 6.5],
];

export default function AiIcon({
  size = 24,
  tile = true,
  spin = false,
  className = '',
  title,
}: {
  size?: number;
  tile?: boolean;
  spin?: boolean;
  className?: string;
  title?: string;
}) {
  const uid = useId().replace(/[^a-zA-Z0-9_-]/g, '');
  const id = (name: string | number) => `pr-${uid}-${name}`;
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      className={`inline-block shrink-0 ${className}`}
      role={title ? 'img' : undefined}
      aria-hidden={title ? undefined : true}
      aria-label={title}
    >
      <defs>
        {LIGHTS.map(([color], i) => (
          <radialGradient key={color} id={id(i)}>
            <stop offset="0" stopColor={color} />
            <stop offset="0.45" stopColor={color} stopOpacity="0.72" />
            <stop offset="1" stopColor={color} stopOpacity="0" />
          </radialGradient>
        ))}
        <linearGradient id={id('wave')} x1="2" y1="12" x2="22" y2="12" gradientUnits="userSpaceOnUse">
          <stop offset="0" stopColor="#fff" stopOpacity="0" />
          <stop offset="0.5" stopColor="#fff" />
          <stop offset="1" stopColor="#fff" stopOpacity="0" />
        </linearGradient>
        <linearGradient id={id('gloss')} x1="12" y1="2" x2="12" y2="12" gradientUnits="userSpaceOnUse">
          <stop offset="0" stopColor="#fff" stopOpacity="0.6" />
          <stop offset="1" stopColor="#fff" stopOpacity="0" />
        </linearGradient>
        {tile && (
          <radialGradient id={id('aura')}>
            <stop offset="0.72" stopColor="#8B7CFF" stopOpacity="0.42" />
            <stop offset="1" stopColor="#8B7CFF" stopOpacity="0" />
          </radialGradient>
        )}
        <clipPath id={id('ball')}><circle cx="12" cy="12" r="11" /></clipPath>
      </defs>
      {tile && <circle cx="12" cy="12" r="12" fill={`url(#${id('aura')})`} />}
      <g transform={tile ? 'translate(1.75 1.75) scale(0.854)' : undefined}>
        <g clipPath={`url(#${id('ball')})`}>
          <rect width="24" height="24" fill="#C9D4FF" />
          <g className={spin ? 'ai-icon-spin' : undefined}>
            <circle cx="12" cy="12" r="12" fill="none" />
            {LIGHTS.map(([color, x, y, r], i) => <circle key={color} cx={x} cy={y} r={r} fill={`url(#${id(i)})`} />)}
          </g>
          <path d="M1 12.4C5 12.4 6 8.6 9 8.6S13 15.6 16 15.6S19.6 12 23 12" fill="none" stroke={`url(#${id('wave')})`} strokeWidth="1.7" strokeLinecap="round" />
          <path d="M1 12C5 12 6.6 14.6 9.4 14.6S13.4 9.8 16.2 9.8S20 12.2 23 12.2" fill="none" stroke={`url(#${id('wave')})`} strokeWidth="0.9" strokeLinecap="round" opacity="0.7" />
          <ellipse cx="12" cy="6" rx="8" ry="4.6" fill={`url(#${id('gloss')})`} />
        </g>
        <circle cx="12" cy="12" r="10.6" fill="none" stroke="#fff" strokeOpacity="0.55" strokeWidth="0.8" />
      </g>
    </svg>
  );
}
