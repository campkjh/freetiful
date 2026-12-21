/**
 * 사내 캘린더 CSS — 사장 녹화(iOS 26 메신저 캘린더 · 다크 · 리퀴드 글라스)를 픽셀로 맞춘 값(440pt 화면 실측).
 *   나이트 = 녹화의 단 사이 간격을 원래 나이트 모드 쿨블랙으로(261116 사장 지시): 바탕 #0B0F15 · 머리 #070A0F · 칸 줄 #151A22 · 날 시트 #131922 · 서랍·바퀴 시트 #1B212B · 바퀴 띠 #2A313D · 확인·오늘 = 파랑 #3182F6(261116 사장 지시로 노랑 → 파랑)
 *   라이트 = 같은 뼈대에 토스 흰 무대(#FFFFFF · #F2F4F6 · 글자 #191F28/#8B95A1).
 * 테마 = useOcClass() 가 주는 'oc-root[ oc-night]' 위에 'cal-root' 를 더해 쓴다(포털도 같은 클래스).
 * 달 ↔ 날 접기 = 뿌리 변수 --pc(0 = 달 전체 · 1 = 접힌 달 + 날 시트)를 손가락·스프링이 직접 바꾼다(리렌더 없음).
 * 안전 영역 = var(--cal-sat|--cal-sab, env(...)) — 운영은 아무도 안 넣어 env 그대로, 미리보기 하네스만 상태바 자리를 흉내 낸다.
 * 글자 굵기 최대 700.
 */
export const CAL_CSS = `
.cal-root {
  --c-bg: #FFFFFF; --c-head: #FFFFFF; --c-line: #F0F1F3; --c-sheet: #FFFFFF; --c-sheet-line: #EEF0F2; --c-panel-line: #EEF0F2; --c-panel: #FFFFFF; --c-panel2: #F7F8FA; --c-band: #F2F3F5;
  --c-t1: #191F28; --c-t2: #333D4B; --c-t3: #8B95A1; --c-t4: #B0B8C1; --c-num: #333D4B; --c-sun: #F04452;
  --c-today-bg: #3182F6; --c-today-fg: #FFFFFF; --c-ring: #8B95A1; --c-handle: #D1D6DB;
  --c-glass: rgba(255,255,255,.82); --c-glass-solid: #F2F4F6; --c-glass-line: rgba(0,0,0,.06); --c-glass-shadow: 0 4px 18px rgba(0,0,0,.08), 0 1px 2px rgba(0,0,0,.04);
  --c-scrim: rgba(0,0,0,.42); --c-row-line: #F2F4F6; --c-field-line: #D1D6DB; --c-chip-line: #D1D6DB; --c-card: #F7F8FA;
  --c-switch-off: #E5E8EB; --c-press: rgba(0,0,0,.05); --c-sheet-shadow: 0 -1px 0 #EEF0F2, 0 -10px 30px rgba(0,0,0,.06);
  --c-blue: #3182F6; --c-teal: #00B8BE; --c-yellow: #F0A800; --c-purple: #8E6CEF; --c-red: #F37368; --c-green: #20B26C; --c-gray: #8B95A1;
  --c-confirm: #3182F6; --c-on-confirm: #FFFFFF;
  --pc: 0; --lift: 0px;
  background: var(--c-bg); color: var(--c-t1);
  -webkit-user-select: none; user-select: none; -webkit-touch-callout: none; letter-spacing: -0.3px;
}
.cal-root.oc-night {
  /* 261116 사장 지시: 중성 검정 → 원래 나이트 모드의 쿨블랙(마스터 나이트 사다리) — 단 사이 간격은 녹화 그대로 */
  --c-bg: #0B0F15; --c-head: #070A0F; --c-line: #151A22; --c-sheet: #131922; --c-sheet-line: #1B212B; --c-panel-line: #2A313D; --c-panel: #1B212B; --c-panel2: #222934; --c-band: #2A313D;
  --c-t1: #E7EAF1; --c-t2: #C9CED8; --c-t3: #848D9C; --c-t4: #474F5D; --c-num: #D2D7E0; --c-sun: #EE6B53;
  --c-today-bg: #3182F6; --c-today-fg: #FFFFFF; --c-ring: #586172; --c-handle: #535C6B;
  --c-glass: rgba(30,37,48,.86); --c-glass-solid: #1B212B; --c-glass-line: rgba(255,255,255,.07); --c-glass-shadow: 0 6px 20px rgba(0,0,0,.45);
  --c-scrim: rgba(0,0,0,.62); --c-row-line: #171C25; --c-field-line: #303845; --c-chip-line: #353D4A; --c-card: #1B212B;
  --c-switch-off: #353D4A; --c-press: rgba(255,255,255,.06); --c-sheet-shadow: none;
  --c-blue: #2D93F7; --c-teal: #00BEC4; --c-yellow: #F0A800; --c-purple: #9B7BF5; --c-red: #F37368; --c-green: #34C759; --c-gray: #848D9C;
}
.cal-root input, .cal-root textarea { -webkit-user-select: text; user-select: text; }
.cal-root button { -webkit-tap-highlight-color: transparent; border: 0; background: transparent; padding: 0; margin: 0; cursor: pointer; color: inherit; font: inherit; letter-spacing: inherit; }

/* ── 유리(네이티브가 없을 때 웹이 그리는 리퀴드 글라스) ── */
.cal-root .cal-glass { background: var(--c-glass); -webkit-backdrop-filter: blur(20px) saturate(180%); backdrop-filter: blur(20px) saturate(180%);
  box-shadow: var(--c-glass-shadow), inset 0 0 0 .5px var(--c-glass-line), inset 0 1px 0 rgba(255,255,255,.06); }
.cal-root .cal-gbtn { width: 44px; height: 44px; border-radius: 22px; display: flex; align-items: center; justify-content: center; color: var(--c-t1); flex-shrink: 0;
  transition: transform .18s cubic-bezier(.2,.9,.3,1.4), opacity .2s ease; }
.cal-root .cal-gbtn:active, .cal-root .cal-cap-btn:active, .cal-root .cal-today:active { transform: scale(.9); }
.cal-root .cal-cap { height: 44px; border-radius: 22px; display: flex; align-items: center; padding: 0 2px; }
.cal-root .cal-cap-btn { width: 40px; height: 44px; display: flex; align-items: center; justify-content: center; color: var(--c-t1); transition: transform .18s cubic-bezier(.2,.9,.3,1.4); }
.cal-root .cal-head { position: relative; height: 60px; display: flex; align-items: center; padding: 0 20px; background: var(--c-head); flex-shrink: 0; z-index: 3; }
/* 달 제목 = 왼쪽(261221 사장 "10월 이게 가운데 — 좌측에") */
.cal-root .cal-title { display: flex; align-items: center; gap: 3px; height: 44px; padding: 0; margin-left: -1px; border: 0; background: none;
  font-size: 21px; font-weight: 700; color: var(--c-t1); white-space: nowrap; letter-spacing: -0.6px; transition: opacity .15s ease; }
/* 머리 오른쪽 달력·알림·메뉴 = 바탕 없는 아이콘(261221 사장 "fill 알약으로 묶여 있는데 풀어줘") */
.cal-root .cal-ibtn { width: 40px; height: 44px; padding: 0; border: 0; background: none; display: flex; align-items: center; justify-content: center; color: var(--c-t1); cursor: pointer;
  -webkit-tap-highlight-color: transparent; transition: transform .18s cubic-bezier(.2,.9,.3,1.4), opacity .15s ease; }
.cal-root .cal-ibtn:active { transform: scale(.86); opacity: .6; }
.cal-root .cal-title:active { opacity: .55; }
.cal-root .cal-dow { display: grid; grid-template-columns: repeat(7, minmax(0, 1fr)); height: 24px; align-items: center; background: var(--c-head); flex-shrink: 0;
  box-shadow: 0 1px 0 var(--c-line); position: relative; z-index: 2; }
.cal-root .cal-dow span { text-align: center; font-size: 11.5px; font-weight: 500; color: var(--c-t3); }
.cal-root .cal-dow span.sun { color: var(--c-sun); }

/* ── 달(접힘 --p) ── */
.cal-root .cal-pager { position: relative; overflow: hidden; touch-action: none; }
.cal-root .cal-track { display: flex; width: 300%; height: 100%; will-change: transform; }
.cal-root .cal-month { width: 33.3333%; height: 100%; flex-shrink: 0; }
.cal-root .cal-week { position: relative; height: calc(var(--rowF) * (1 - var(--pc)) + var(--rowC) * var(--pc)); overflow: hidden; }
.cal-root .cal-week::before { content: ''; position: absolute; left: 0; right: 0; top: 0; height: 1px; background: var(--c-line); opacity: calc(1 - var(--pc) * 2.5); }
.cal-root .cal-week:first-child::before { display: none; }
.cal-root .cal-days { position: absolute; inset: 0; display: grid; grid-template-columns: repeat(7, minmax(0, 1fr)); }
.cal-root .cal-day { position: relative; height: 100%; min-width: 0; }
.cal-root .cal-num { position: absolute; left: 50%; top: calc(14px + 13px * var(--pc)); width: 32px; height: 32px; border-radius: 16px; display: flex; align-items: center; justify-content: center;
  transform: translate(-50%, -50%) scale(calc(.72 + .28 * var(--pc))); font-size: 17px; font-weight: 500; color: var(--c-num); font-variant-numeric: tabular-nums; letter-spacing: -0.4px;
  transition: background-color .2s ease, color .2s ease, box-shadow .2s ease; pointer-events: none; }
.cal-root .cal-num.sun { color: var(--c-sun); }
.cal-root .cal-num.out { opacity: .3; }
.cal-root .cal-num.sel { box-shadow: inset 0 0 0 1.3px var(--c-ring); }
.cal-root .cal-num.today { background: var(--c-today-bg); color: var(--c-today-fg); font-weight: 700; box-shadow: none; opacity: 1; }
.cal-root .cal-dot { position: absolute; left: 50%; top: 45px; width: 4px; height: 4px; margin-left: -2px; border-radius: 2px; opacity: calc(var(--pc) * 3 - 2); pointer-events: none; }
.cal-root .cal-bars { position: absolute; left: 0; right: 0; top: 26px; bottom: 0; opacity: calc(1 - var(--pc) * 3); pointer-events: none; }
.cal-root .cal-bar { position: absolute; height: 16px; border-radius: 3px; display: flex; align-items: center; gap: 2px; padding: 0 3px; overflow: hidden; white-space: nowrap;
  font-size: 11px; line-height: 16px; font-weight: 600; color: #FFFFFF; letter-spacing: -0.4px; }
.cal-root .cal-bar.cl { border-top-left-radius: 0; border-bottom-left-radius: 0; }
.cal-root .cal-bar.cr { border-top-right-radius: 0; border-bottom-right-radius: 0; }
.cal-root .cal-bar.hol { background: transparent !important; color: var(--c-sun); padding-left: 2px; font-weight: 600; }
.cal-root .cal-bar.done { opacity: .45; text-decoration: line-through; }
.cal-root .cal-bar .t { overflow: hidden; text-overflow: clip; min-width: 0; }
.cal-root .cal-more { position: absolute; font-size: 10.5px; line-height: 16px; height: 16px; font-weight: 600; color: var(--c-t3); text-align: center; }

/* ── 떠 있는 단추 ── */
.cal-root .cal-today { position: absolute; left: 50%; height: 32px; padding: 0 15px; margin-left: 0; transform: translateX(-50%); border-radius: 16px; font-size: 14px; font-weight: 600; color: var(--c-t2);
  display: flex; align-items: center; justify-content: center; z-index: 6; transition: transform .18s cubic-bezier(.2,.9,.3,1.4), opacity .2s ease; }
.cal-root .cal-today:active { transform: translateX(-50%) scale(.92); }
.cal-root .cal-add { position: absolute; right: 16px; width: 52px; height: 52px; border-radius: 26px; z-index: 6; display: flex; align-items: center; justify-content: center; color: var(--c-t1);
  transition: transform .32s cubic-bezier(.2,.9,.3,1.3), background-color .2s ease; }
.cal-root .cal-add:active { transform: scale(.9); }
.cal-root .cal-add .ic { transition: transform .34s cubic-bezier(.2,.9,.3,1.3); }
.cal-root .cal-add.open .ic { transform: rotate(90deg); }

/* ── 날 시트(접힌 달 아래) ── */
.cal-root .cal-daysheet { position: absolute; left: 0; right: 0; bottom: 0; background: var(--c-sheet); box-shadow: var(--c-sheet-shadow); z-index: 4; display: flex; flex-direction: column; overflow: hidden; }
.cal-root .cal-handle-zone { flex-shrink: 0; touch-action: none; cursor: grab; }
.cal-root .cal-handle { width: 36px; height: 4px; border-radius: 2px; background: var(--c-handle); margin: 8px auto 0; }
.cal-root .cal-dayhead { display: flex; align-items: baseline; gap: 8px; padding: 16px 20px 14px; border-bottom: 1px solid var(--c-sheet-line); }
.cal-root .cal-dayhead b { font-size: 17px; font-weight: 700; color: var(--c-t1); letter-spacing: -0.5px; }
.cal-root .cal-dayhead i { font-style: normal; font-size: 13px; color: var(--c-t3); font-weight: 500; }
.cal-root .cal-daylist { flex: 1; min-height: 0; overflow-y: auto; -webkit-overflow-scrolling: touch; overscroll-behavior: contain; padding: 6px 0 var(--cal-pad-b, 120px); }
.cal-root .cal-evrow { position: relative; display: flex; align-items: center; gap: 10px; width: 100%; min-height: 68px; padding: 8px 16px 8px 40px; text-align: left; transition: background-color .15s ease; }
.cal-root .cal-evrow:active { background: var(--c-press); }
.cal-root .cal-evbar { position: absolute; left: 18px; top: 4px; bottom: 4px; width: 4.5px; border-radius: 2.25px; }
.cal-root .cal-evico { width: 26px; height: 26px; border-radius: 13px; display: flex; align-items: center; justify-content: center; flex-shrink: 0; }
.cal-root .cal-evtxt { flex: 1; min-width: 0; }
.cal-root .cal-evtxt b { display: block; font-size: 16px; font-weight: 600; color: var(--c-t1); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; letter-spacing: -0.4px; }
.cal-root .cal-evtxt small { display: block; margin-top: 2px; font-size: 12.5px; color: var(--c-t3); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.cal-root .cal-pill { flex-shrink: 0; height: 26px; padding: 0 9px; border-radius: 13px; display: inline-flex; align-items: center; gap: 3px; font-size: 12px; font-weight: 600; color: var(--c-t2);
  box-shadow: inset 0 0 0 1px var(--c-chip-line); text-decoration: none; white-space: nowrap; }
.cal-root .cal-pill.red { color: var(--c-red); box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--c-red) 75%, transparent); }
.cal-root .cal-ai { display: inline-flex; align-items: center; gap: 2px; height: 17px; padding: 0 5px; border-radius: 5px; font-size: 10.5px; font-weight: 700; color: var(--c-blue);
  background: color-mix(in srgb, var(--c-blue) 14%, transparent); vertical-align: 1px; margin-left: 5px; }

/* ── 덮개(서랍·스피드다이얼·시트·폼) ── */
.cal-layer { position: fixed; inset: 0; z-index: 140; overflow: clip; overscroll-behavior: none; }
.cal-root .cal-scrim { position: absolute; inset: 0; background: var(--c-scrim); opacity: 0; transition: opacity .28s ease; }
.cal-root .cal-scrim.on { opacity: 1; }
.cal-root .cal-drawer { position: absolute; top: 0; right: 0; bottom: 0; width: calc(100% - 60px); max-width: 420px; background: var(--c-panel); display: flex; flex-direction: column;
  transform: translateX(100%); transition: transform .36s cubic-bezier(.2,.9,.25,1); touch-action: pan-y; will-change: transform; }
.cal-root .cal-drawer.on { transform: none; }
.cal-root .cal-dr-top { display: flex; align-items: center; height: 66px; padding: 0 12px 0 16px; }
.cal-root .cal-dr-top b { flex: 1; display: flex; align-items: center; gap: 6px; font-size: 18px; font-weight: 700; color: var(--c-t1); letter-spacing: -0.5px; }
.cal-root .cal-dr-ib { width: 40px; height: 40px; border-radius: 20px; display: flex; align-items: center; justify-content: center; color: var(--c-t1); transition: transform .15s ease, background-color .15s ease; }
.cal-root .cal-dr-ib:active { transform: scale(.9); background: var(--c-press); }
.cal-root .cal-views { display: flex; align-items: stretch; padding: 21px 4px 21px; border-top: 1px solid var(--c-panel-line); border-bottom: 1px solid var(--c-panel-line); }
.cal-root .cal-view { flex: 1; display: flex; flex-direction: column; align-items: center; gap: 8px; color: var(--c-t2); transition: transform .15s ease; }
.cal-root .cal-view:active { transform: scale(.92); }
.cal-root .cal-view span { font-size: 11px; line-height: 13px; font-weight: 500; color: var(--c-t3); }
.cal-root .cal-view.on { color: var(--c-t1); }
.cal-root .cal-view.on span { color: var(--c-t1); font-weight: 700; }
.cal-root .cal-view-sep { width: 1px; background: var(--c-panel-line); margin: 2px 0; }
.cal-root .cal-sec { padding: 15px 0 11px; border-bottom: 1px solid var(--c-panel-line); }
.cal-root .cal-sec-h { display: flex; align-items: center; height: 28px; padding: 0 12px 0 16px; }
.cal-root .cal-sec-h button.t { display: flex; align-items: center; gap: 3px; font-size: 12.5px; font-weight: 500; color: var(--c-t3); height: 28px; }
.cal-root .cal-sec-h button.t svg { transition: transform .25s ease; }
.cal-root .cal-sec-h button.t.closed svg { transform: rotate(180deg); }
.cal-root .cal-sec-body { display: grid; grid-template-rows: 1fr; transition: grid-template-rows .3s cubic-bezier(.2,.9,.3,1), opacity .2s ease; }
.cal-root .cal-sec-body.closed { grid-template-rows: 0fr; opacity: 0; }
.cal-root .cal-sec-body > div { min-height: 0; overflow: hidden; }
.cal-root .cal-check { display: flex; align-items: center; gap: 12px; width: 100%; height: 36px; padding: 0 16px; text-align: left; font-size: 15px; color: var(--c-t2); font-weight: 500; }
.cal-root .cal-check:active { background: var(--c-press); }
.cal-root .cal-box { width: 22px; height: 22px; border-radius: 4px; display: flex; align-items: center; justify-content: center; flex-shrink: 0; transition: background-color .18s ease, box-shadow .18s ease; }
.cal-root .cal-box svg { transition: transform .22s cubic-bezier(.2,.9,.3,1.5), opacity .15s ease; }
.cal-root .cal-dr-foot { margin-top: auto; display: flex; justify-content: space-between; align-items: center; height: 56px; padding: 0 20px calc(var(--cal-sab, env(safe-area-inset-bottom, 0px))); background: var(--c-panel2);
  box-sizing: content-box; }
.cal-root .cal-dr-foot button { font-size: 14px; font-weight: 500; color: var(--c-t2); height: 44px; }

.cal-root .cal-dial-item { position: absolute; right: 16px; display: flex; align-items: center; gap: 14px; opacity: 0; transform: translateY(24px) scale(.6); transform-origin: calc(100% - 26px) 50%;
  transition: transform .34s cubic-bezier(.2,.9,.3,1.25), opacity .2s ease; }
.cal-root .cal-dial-item.on { opacity: 1; transform: none; }
.cal-root .cal-dial-item span { font-size: 15.5px; font-weight: 700; color: #FFFFFF; letter-spacing: -0.3px; text-shadow: 0 1px 6px rgba(0,0,0,.35); }
.cal-root .cal-dial-item i { width: 52px; height: 52px; border-radius: 26px; display: flex; align-items: center; justify-content: center; color: #FFFFFF; box-shadow: 0 6px 18px rgba(0,0,0,.25); transition: transform .15s ease; }
.cal-root .cal-dial-item:active i { transform: scale(.9); }

.cal-root .cal-bsheet { position: absolute; left: 0; right: 0; bottom: 0; background: var(--c-panel); border-radius: 20px 20px 0 0; transform: translateY(100%);
  transition: transform .38s cubic-bezier(.2,.9,.25,1); padding-bottom: var(--cal-sab, env(safe-area-inset-bottom, 0px)); max-height: calc(100% - 48px); display: flex; flex-direction: column; will-change: transform; overflow-x: clip; touch-action: pan-y; }
.cal-root .cal-bsheet.on { transform: none; }
.cal-root .cal-bsheet.drag { transition: none; }
/* 모달 버튼 = 프리티풀 공통(56 · r17 · 17/600 · 보조 = 연한 파랑 — 261221 사장 견본) */
.cal-root .cal-confirm { display: flex; align-items: center; justify-content: center; height: 56px; margin: 0 16px 16px; border-radius: 17px; background: var(--c-confirm); color: var(--c-on-confirm);
  font-size: 17px; font-weight: 600; letter-spacing: -0.2px; transition: transform .12s ease, filter .12s ease; width: calc(100% - 32px); }
.cal-root .cal-confirm:active { transform: scale(.98); filter: brightness(.94); }
.cal-root .cal-confirm:disabled { opacity: .5; }
.cal-root .cal-sub-btn { display: flex; align-items: center; justify-content: center; height: 56px; margin: 0 16px 10px; width: calc(100% - 32px); border-radius: 17px; font-size: 17px; font-weight: 600; letter-spacing: -0.2px; color: #1B64DA; background: #E8F3FF; }
.cal-root.oc-night .cal-sub-btn { color: #8AB8FF; background: #1A2C47; }

/* 바퀴 */
.cal-root .cal-wheel { position: relative; height: 212px; display: flex; justify-content: center; gap: 4px; margin: 0 0 17px; touch-action: none; overflow: hidden; }
.cal-root .cal-wheel-band { position: absolute; left: 9px; right: 9px; top: 50%; height: 32px; margin-top: -16px; border-radius: 16px; background: var(--c-band); pointer-events: none; }
.cal-root .cal-wcol { position: relative; height: 100%; touch-action: none; cursor: grab; outline: none; border-radius: 12px; }
.cal-root .cal-wcol:focus-visible { box-shadow: inset 0 0 0 2px var(--c-blue); }
.cal-root .cal-witem { position: absolute; left: 0; right: 0; top: 50%; height: 32px; margin-top: -16px; display: flex; align-items: center; justify-content: center;
  font-size: 22px; font-weight: 500; color: var(--c-t3); white-space: nowrap; font-variant-numeric: tabular-nums; letter-spacing: -0.5px; will-change: transform, opacity; }
.cal-root .cal-witem.c { color: var(--c-t1); }

/* 폼(전체 화면 시트) */
.cal-root .cal-form { position: absolute; inset: 0; background: var(--c-bg); transform: translateY(100%); transition: transform .42s cubic-bezier(.2,.9,.25,1); display: flex; flex-direction: column; will-change: transform; }
.cal-root .cal-form.on { transform: none; }
.cal-root .cal-form-head { height: 60px; display: flex; align-items: center; justify-content: space-between; padding: 0 20px; flex-shrink: 0; }
.cal-root .cal-save { height: 44px; min-width: 60px; padding: 0 16px; border-radius: 22px; font-size: 15px; font-weight: 600; color: var(--c-t3); display: flex; align-items: center; justify-content: center;
  transition: transform .18s cubic-bezier(.2,.9,.3,1.4), color .2s ease; }
.cal-root .cal-save.ok { color: var(--c-t1); font-weight: 700; }
.cal-root .cal-save:active { transform: scale(.92); }
.cal-root .cal-form-body { flex: 1; min-height: 0; overflow-y: auto; -webkit-overflow-scrolling: touch; overscroll-behavior: contain; padding-bottom: calc(40px + var(--cal-sab, env(safe-area-inset-bottom, 0px))); }
.cal-root .cal-ftitle { display: flex; align-items: center; gap: 10px; margin: 8px 16px 10px; height: 52px; border-bottom: 1.5px solid var(--c-field-line); }
.cal-root .cal-ftitle input { flex: 1; min-width: 0; height: 100%; border: 0; outline: 0; background: transparent; font-size: 17px; color: var(--c-t1); padding: 0; font-weight: 500; letter-spacing: -0.3px; }
.cal-root .cal-ftitle input::placeholder { color: var(--c-t3); font-weight: 400; }
.cal-root .cal-frow { position: relative; display: flex; align-items: center; gap: 12px; min-height: 52px; margin: 0 16px; padding: 0 2px; font-size: 17px; font-weight: 500; letter-spacing: -0.3px; color: var(--c-t1); text-align: left; width: calc(100% - 32px); }
/* 줄 = 글자 시작(아이콘 뒤)부터 — 녹화 실측 */
.cal-root .cal-frow::after { content: ''; position: absolute; left: 34px; right: 0; bottom: 0; height: 1px; background: var(--c-row-line); pointer-events: none; }
.cal-root .cal-frow.noline::after { display: none; }
.cal-root .cal-frow .ic { width: 20px; display: flex; justify-content: center; color: var(--c-t2); flex-shrink: 0; }
.cal-root .cal-frow .grow { flex: 1; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.cal-root .cal-frow .dim { color: var(--c-t3); }
.cal-root .cal-frow .right { flex-shrink: 0; color: var(--c-t1); font-size: 17px; font-weight: 500; }
.cal-root .cal-frow input, .cal-root .cal-frow textarea { flex: 1; min-width: 0; border: 0; outline: 0; background: transparent; font: inherit; font-size: 17px; color: var(--c-t1); padding: 14px 0; resize: none; letter-spacing: -0.3px; }
.cal-root .cal-frow input::placeholder, .cal-root .cal-frow textarea::placeholder { color: var(--c-t3); }
.cal-root .cal-frow:active:not(.static) { background: var(--c-press); }
.cal-root .cal-fsep { height: 1px; background: var(--c-row-line); margin: 18px 0 8px; }
.cal-root .cal-chips { display: flex; flex-wrap: wrap; gap: 6px; padding: 2px 16px 14px 50px; border-bottom: 1px solid var(--c-row-line); margin: 0 16px 0 0; }
.cal-root .cal-chip { height: 30px; padding: 0 12px; border-radius: 15px; font-size: 13px; font-weight: 500; color: var(--c-t2); box-shadow: inset 0 0 0 1px var(--c-chip-line);
  transition: background-color .18s ease, color .18s ease, transform .15s cubic-bezier(.2,.9,.3,1.5); }
.cal-root .cal-chip.on { background: var(--c-t1); color: var(--c-bg); box-shadow: none; font-weight: 700; }
.cal-root .cal-chip:active { transform: scale(.92); }
.cal-root .cal-switch { width: 51px; height: 31px; border-radius: 16px; padding: 2px; background: var(--c-switch-off); display: flex; flex-shrink: 0; transition: background-color .22s ease; }
.cal-root .cal-switch.on { background: #34C759; }
.cal-root .cal-switch i { width: 27px; height: 27px; border-radius: 14px; background: #FFFFFF; box-shadow: 0 2px 6px rgba(0,0,0,.2); transition: transform .28s cubic-bezier(.2,.9,.3,1.25); }
.cal-root .cal-switch.on i { transform: translateX(20px); }
.cal-root .cal-tcheck { width: 20px; height: 20px; border-radius: 10px; box-shadow: inset 0 0 0 1.5px var(--c-t4); display: flex; align-items: center; justify-content: center; flex-shrink: 0; transition: background-color .18s ease, box-shadow .18s ease; }
.cal-root .cal-tcheck.on { background: var(--c-teal); box-shadow: none; }
.cal-root .cal-del { display: flex; align-items: center; justify-content: center; height: 50px; margin: 28px 16px 0; width: calc(100% - 32px); border-radius: 12px; color: var(--c-red); font-size: 15px; font-weight: 600; background: var(--c-card); }
.cal-root .cal-src { display: flex; align-items: center; gap: 8px; margin: 14px 16px 0; padding: 12px 14px; border-radius: 12px; background: var(--c-card); font-size: 13px; color: var(--c-t2); text-decoration: none; }

/* 목록 시트 */
.cal-root .cal-list-row { display: flex; align-items: center; gap: 12px; width: 100%; min-height: 52px; padding: 8px 20px; text-align: left; font-size: 15.5px; color: var(--c-t1); }
.cal-root .cal-list-row:active { background: var(--c-press); }
.cal-root .cal-sheet-title { padding: 20px 20px 10px; font-size: 19px; font-weight: 700; letter-spacing: -0.5px; color: var(--c-t1); flex-shrink: 0; }
.cal-root .cal-grp { padding: 16px 20px 6px; font-size: 13px; font-weight: 600; color: var(--c-t3); }

/* 다른 보기 */
.cal-root .cal-scroll { flex: 1; min-height: 0; overflow-y: auto; -webkit-overflow-scrolling: touch; overscroll-behavior: contain; }
.cal-root .cal-hour { position: relative; height: 56px; }
.cal-root .cal-hour::after { content: ''; position: absolute; left: 52px; right: 0; top: 0; height: 1px; background: var(--c-line); }
.cal-root .cal-hour span { position: absolute; left: 2px; top: -7px; width: 44px; text-align: right; font-size: 10px; white-space: nowrap; letter-spacing: -0.3px; color: var(--c-t3); font-variant-numeric: tabular-nums; }
.cal-root .cal-block { position: absolute; border-radius: 5px; padding: 3px 5px; font-size: 11.5px; line-height: 1.3; font-weight: 600; color: #FFFFFF; overflow: hidden; text-align: left; }
.cal-root .cal-now { position: absolute; left: 48px; right: 0; height: 2px; background: var(--c-sun); z-index: 2; pointer-events: none; }
.cal-root .cal-now::before { content: ''; position: absolute; left: -4px; top: -3px; width: 8px; height: 8px; border-radius: 4px; background: var(--c-sun); }
.cal-root .cal-agenda-date { position: sticky; top: 0; z-index: 1; display: flex; align-items: baseline; gap: 8px; padding: 14px 20px 8px; background: var(--c-bg); font-size: 14px; font-weight: 700; color: var(--c-t1); }
.cal-root .cal-agenda-date i { font-style: normal; font-size: 12px; font-weight: 500; color: var(--c-t3); }

@keyframes calSlideL { from { transform: translateX(28%); opacity: .2 } to { transform: none; opacity: 1 } }
@keyframes calSlideR { from { transform: translateX(-28%); opacity: .2 } to { transform: none; opacity: 1 } }
@keyframes calFade { from { opacity: 0 } to { opacity: 1 } }
@keyframes calPop { from { transform: scale(.6); opacity: 0 } to { transform: none; opacity: 1 } }
@keyframes calRise { from { transform: translateY(8px); opacity: 0 } to { transform: none; opacity: 1 } }
.cal-root .cal-rise { animation: calRise .36s cubic-bezier(.2,.9,.3,1) both; }
@media (prefers-reduced-motion: reduce) {
  .cal-root *, .cal-root { animation-duration: .01ms !important; transition-duration: .01ms !important; }
}
`
