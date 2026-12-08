'use client'

import { create } from 'zustand'

interface EmployeeUiState {
  modalCount: number
  pushModal: () => void
  popModal: () => void
  resetModals: () => void
  // 네비만 숨기고 페이지 스크롤은 유지해야 하는 모드(진행룸 다중선택 등) — modalCount(스크롤 잠금)와 분리
  navHideCount: number
  pushNavHide: () => void
  popNavHide: () => void
  // 연합 홈(/employee/rooms) 내부 탭 — 네비 '홈'/'정산' 하이라이트 + 네비 클릭 → 탭 전환 요청
  unionHomeTab: 'active' | 'settle' | 'dispatch'
  setUnionHomeTab: (t: 'active' | 'settle' | 'dispatch') => void
  unionHomeTabRequest: 'active' | 'settle' | 'dispatch' | null
  requestUnionHomeTab: (t: 'active' | 'settle' | 'dispatch') => void
  clearUnionHomeTabRequest: () => void
  // 안드로이드 하드웨어 뒤로가기 가드 — 화면들이 '뒤로가기 시 할 일'(모달 닫기·서브화면 복귀)을 등록.
  // AndroidBackGuard(popstate)가 스택 최상단부터 호출: true 반환 = 소비됨. 없으면 앱 종료 대신 무시.
  backHandlers: Array<() => boolean>
  pushBackHandler: (fn: () => boolean) => void
  removeBackHandler: (fn: () => boolean) => void
}

export const useEmployeeUiStore = create<EmployeeUiState>((set) => ({
  modalCount: 0,
  pushModal: () => set((s) => ({ modalCount: s.modalCount + 1 })),
  popModal: () => set((s) => ({ modalCount: Math.max(0, s.modalCount - 1) })),
  resetModals: () => set({ modalCount: 0, navHideCount: 0 }),
  navHideCount: 0,
  pushNavHide: () => set((s) => ({ navHideCount: s.navHideCount + 1 })),
  popNavHide: () => set((s) => ({ navHideCount: Math.max(0, s.navHideCount - 1) })),
  unionHomeTab: 'active',
  setUnionHomeTab: (t) => set({ unionHomeTab: t }),
  unionHomeTabRequest: null,
  requestUnionHomeTab: (t) => set({ unionHomeTabRequest: t }),
  clearUnionHomeTabRequest: () => set({ unionHomeTabRequest: null }),
  backHandlers: [],
  pushBackHandler: (fn) => set((s) => ({ backHandlers: [...s.backHandlers, fn] })),
  removeBackHandler: (fn) => set((s) => ({ backHandlers: s.backHandlers.filter((h) => h !== fn) })),
}))
