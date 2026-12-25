'use client';

import { useUrlState } from '../_components/ad3/hooks';
import { Landing, PAGES, type LandingKey } from './Landing';
import PageInsights from './PageInsights';

/* 페이지별 유입 분석 — 제목 자리 탭 넷(261007 사장 '첫 번째는 페이지별 인사이트') · 고른 탭은 주소 ?p= 로 남는다 */
const DEFAULTS = { p: 'pages' };

export default function LandingAnalyticsPage() {
  const [{ p }] = useUrlState(DEFAULTS);
  return p in PAGES ? <Landing key={p} page={p as LandingKey} /> : <PageInsights />;
}
