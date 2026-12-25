'use client';

import type { ReactNode } from 'react';
import { TmGate } from '../_components/tm/gate';
import { TmProvider } from '../_components/tm/store';

/** TM 상담 묶음 — 메뉴를 옮겨 다녀도 로그인 · 접속 표시가 이어진다 */
export default function TmLayout({ children }: { children: ReactNode }) {
  return <TmProvider><TmGate>{children}</TmGate></TmProvider>;
}
