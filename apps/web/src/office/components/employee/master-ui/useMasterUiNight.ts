'use client'

/**
 * 마스터 나이트판이 지금 켜져 있나(2026-10-20 사장 "그리고 master@aa.aa뷰도 나이트 버전도 추가해줘").
 *
 * 읽는 것 = 레이아웃이 **마스터 세션에만** 다는 html[data-mu-theme="night"] 표지(lib/employee/master-ui applyMasterUiTheme).
 * 저장 키를 직접 읽지 않는 이유: 표지는 레이아웃이 세션을 보고 단다 — 마스터가 아닌 세션(계정 전환으로 들어간 회사 계정 등)에선
 * 저장 키가 'night' 여도 표지가 없어 false. 그래서 이 훅을 부르는 조각이 어디서 그려지든 마스터 밖으로 나이트가 번지지 않는다.
 *
 * 첫 그림: 레이아웃이 세션 복구 때(setSession **전**) 표지를 박으므로 마스터 화면 첫 렌더부터 맞는 값을 읽는다(라이트 한 프레임 깜빡임 없음).
 * 서버 렌더 = false(직원앱은 세션 확인 전엔 화면을 안 그린다).
 */
import { useSyncExternalStore } from 'react'
import { MASTER_UI_THEME_APPLIED_EVENT, isMasterUiNightApplied } from '@/office/lib/employee/master-ui'

function subscribe(onChange: () => void): () => void {
  window.addEventListener(MASTER_UI_THEME_APPLIED_EVENT, onChange)
  return () => window.removeEventListener(MASTER_UI_THEME_APPLIED_EVENT, onChange)
}

export function useMasterUiNight(): boolean {
  return useSyncExternalStore(subscribe, isMasterUiNightApplied, () => false)
}
