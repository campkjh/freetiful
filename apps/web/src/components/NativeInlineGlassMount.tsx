'use client';

// iOS 앱 제자리 네이티브 유리(InlineGlass)를 앱 전체 화면에 붙인다(261219 사장 "ios는 네이티브 리퀴드 글래스로 전부 다 · 인풋이나 버튼 등등을 전부").
//  · 예전엔 채팅 탭 사내 칸(OfficeTabView)에만 붙어 있었다. 이제 루트 layout 하나 — 화면의 button[data-native-glass]·검색/글칸 input 을 앱이 진짜 유리로 그린다.
//  · 다리(webkit.messageHandlers.onelineInlineGlass)가 있는 iOS 앱(2.2.3+)에서만 모듈을 불러온다 — 사파리·안드·옛 앱은 아무것도 안 받는다.
import dynamic from 'next/dynamic';
import { useEffect, useState } from 'react';

const InlineGlass = dynamic(() => import('@/office/freetiful/InlineGlass').then((m) => m.InlineGlass), { ssr: false });

export default function NativeInlineGlassMount() {
  const [on, setOn] = useState(false);
  useEffect(() => {
    try {
      const w = window as unknown as { webkit?: { messageHandlers?: { onelineInlineGlass?: unknown } } };
      if (w.webkit?.messageHandlers?.onelineInlineGlass) setOn(true);
    } catch {
      /* 다리 없음 */
    }
  }, []);
  return on ? <InlineGlass /> : null;
}

/**
 * 검은 바탕 전체 화면(사진 크게 보기 등)이 열려 있는 동안 iOS 앱 유리를 어둡게 — 밝은 유리·검은 아이콘이 검정 위에 뜨던 것.
 * html[data-native-glass-theme] 을 잠깐 'dark' 로 두고 닫히면 되돌린다(InlineGlass 가 이 표지를 보고 다시 그린다).
 */
export function useNativeGlassDark(active: boolean) {
  useEffect(() => {
    if (!active) return;
    const root = document.documentElement;
    const prev = root.getAttribute('data-native-glass-theme');
    root.setAttribute('data-native-glass-theme', 'dark');
    return () => {
      if (prev === null) root.removeAttribute('data-native-glass-theme');
      else root.setAttribute('data-native-glass-theme', prev);
    };
  }, [active]);
}
