'use client';

/** 프로필 수정에서만 쓰는 부품 — 원라인 사규세팅(SettingsKit · RULES_FLAT_CSS)과 같은 모양. 스타일 = pro-edit.css */
import { useCallback, useEffect, useRef, useState, type CSSProperties, type InputHTMLAttributes, type ReactNode } from 'react';

const ICONS = {
  back: "<path d=\"M15.6999 20.6996C15.3999 20.6996 15.0999 20.5996 14.8999 20.2996L7.3999 12.7996C6.8999 12.2996 6.8999 11.5996 7.3999 11.0996L14.8999 3.59961C15.3999 3.09961 16.0999 3.09961 16.5999 3.59961C17.0999 4.09961 17.0999 4.79961 16.5999 5.29961L9.7999 11.9996L16.4999 18.6996C16.9999 19.1996 16.9999 19.8996 16.4999 20.3996C16.2999 20.5996 15.9999 20.6996 15.6999 20.6996Z\" fill=\"currentColor\"/>",
  info: "<g> <path d=\"M12.0001 6.60059C11.2271 6.60059 10.6001 7.22759 10.6001 8.00059C10.6001 8.77359 11.2271 9.40059 12.0001 9.40059C12.7731 9.40059 13.4001 8.77359 13.4001 8.00059C13.4001 7.22759 12.7731 6.60059 12.0001 6.60059Z\" fill=\"currentColor\"/> <path d=\"M12 17.635C11.448 17.635 11 17.188 11 16.635V12C11 11.448 11.448 11 12 11C12.552 11 13 11.448 13 12V16.635C13 17.188 12.552 17.635 12 17.635Z\" fill=\"currentColor\"/> <path d=\"M11.9999 23.1004C5.8789 23.1004 0.899902 18.1204 0.899902 12.0004C0.899902 5.87939 5.8789 0.900391 11.9999 0.900391C18.1199 0.900391 23.0999 5.87939 23.0999 12.0004C23.0999 18.1204 18.1199 23.1004 11.9999 23.1004ZM11.9999 3.10039C7.0919 3.10039 3.0999 7.09239 3.0999 12.0004C3.0999 16.9074 7.0919 20.9004 11.9999 20.9004C16.9069 20.9004 20.8999 16.9074 20.8999 12.0004C20.8999 7.09239 16.9069 3.10039 11.9999 3.10039Z\" fill=\"currentColor\"/> </g> ",
  plus: "<path d=\"M20.3178 10.7996H13.3178V3.79961C13.3178 3.48135 13.1913 3.17612 12.9663 2.95108C12.7413 2.72604 12.436 2.59961 12.1178 2.59961C11.7995 2.59961 11.4943 2.72604 11.2692 2.95108C11.0442 3.17612 10.9178 3.48135 10.9178 3.79961V10.7996H3.91777C3.59951 10.7996 3.29429 10.926 3.06925 11.1511C2.8442 11.3761 2.71777 11.6813 2.71777 11.9996C2.71777 12.3179 2.8442 12.6231 3.06925 12.8481C3.29429 13.0732 3.59951 13.1996 3.91777 13.1996H10.9178V20.1996C10.9178 20.5179 11.0442 20.8231 11.2692 21.0481C11.4943 21.2732 11.7995 21.3996 12.1178 21.3996C12.436 21.3996 12.7413 21.2732 12.9663 21.0481C13.1913 20.8231 13.3178 20.5179 13.3178 20.1996V13.1996H20.3178C20.636 13.1996 20.9413 13.0732 21.1663 12.8481C21.3913 12.6231 21.5178 12.3179 21.5178 11.9996C21.5178 11.6813 21.3913 11.3761 21.1663 11.1511C20.9413 10.926 20.636 10.7996 20.3178 10.7996Z\" fill-rule=\"evenodd\" clip-rule=\"evenodd\" fill=\"currentColor\"/>",
  close: "<path d=\"M13.8151 12.0001L19.4661 6.34912C19.5775 6.23769 19.666 6.1054 19.7264 5.95978C19.7867 5.81417 19.8178 5.6581 19.8179 5.50047C19.8179 5.34284 19.7869 5.18675 19.7266 5.0411C19.6664 4.89546 19.578 4.76311 19.4666 4.65162C19.3551 4.54013 19.2228 4.45167 19.0772 4.39131C18.9316 4.33094 18.7755 4.29985 18.6179 4.2998C18.4603 4.29976 18.3042 4.33076 18.1585 4.39104C18.0129 4.45132 17.8805 4.53969 17.7691 4.65112L12.1181 10.3031L6.46605 4.65112C6.23841 4.43849 5.93706 4.32263 5.62561 4.32799C5.31416 4.33335 5.01698 4.4595 4.79678 4.67983C4.57658 4.90015 4.4506 5.19741 4.44543 5.50887C4.44026 5.82032 4.5563 6.1216 4.76905 6.34912L10.4211 12.0001L4.76905 17.6511C4.60201 17.8193 4.48843 18.0331 4.4426 18.2657C4.39677 18.4983 4.42073 18.7392 4.51147 18.9582C4.60221 19.1772 4.75568 19.3645 4.95258 19.4965C5.14947 19.6285 5.381 19.6994 5.61805 19.7001C5.92505 19.7001 6.23205 19.5831 6.46605 19.3491L12.1181 13.6971L17.7691 19.3491C17.8803 19.4608 18.0126 19.5494 18.1582 19.6098C18.3038 19.6703 18.4599 19.7014 18.6176 19.7014C18.7752 19.7014 18.9313 19.6703 19.0769 19.6098C19.2225 19.5494 19.3548 19.4608 19.4661 19.3491C19.5776 19.2377 19.6661 19.1053 19.7265 18.9596C19.7869 18.814 19.818 18.6578 19.818 18.5001C19.818 18.3424 19.7869 18.1863 19.7265 18.0406C19.6661 17.8949 19.5776 17.7626 19.4661 17.6511L13.8151 12.0001Z\" fill-rule=\"evenodd\" clip-rule=\"evenodd\" fill=\"currentColor\"/>",
  camera: "<path d=\"M12.0002 18.2671C10.6094 18.2656 9.27595 17.7123 8.29248 16.7289C7.30901 15.7454 6.7558 14.412 6.75421 13.0211C6.75553 11.6301 7.30863 10.2965 8.29213 9.31277C9.27563 8.32909 10.6092 7.77574 12.0002 7.77415C13.3912 7.77574 14.7248 8.32909 15.7083 9.31277C16.6918 10.2965 17.2449 11.6301 17.2462 13.0211C17.2446 14.412 16.6914 15.7454 15.7079 16.7289C14.7245 17.7123 13.391 18.2656 12.0002 18.2671ZM20.1132 5.13615H17.1592L16.0462 2.96715C15.8697 2.62378 15.602 2.33571 15.2724 2.13459C14.9429 1.93348 14.5643 1.8271 14.1782 1.82715H9.76521C9.37154 1.8271 8.98579 1.93771 8.65196 2.14635C8.31813 2.35499 8.04967 2.65327 7.87721 3.00715L6.84121 5.13615H3.88721C3.5562 5.13602 3.2284 5.2011 2.92254 5.32769C2.61669 5.45427 2.33876 5.63987 2.10466 5.87389C1.87055 6.1079 1.68483 6.38575 1.55813 6.69156C1.43143 6.99736 1.36621 7.32513 1.36621 7.65615V19.2571C1.36621 19.5882 1.43143 19.9159 1.55813 20.2217C1.68483 20.5275 1.87055 20.8054 2.10466 21.0394C2.33876 21.2734 2.61669 21.459 2.92254 21.5856C3.2284 21.7122 3.5562 21.7773 3.88721 21.7771H20.1132C20.4442 21.7773 20.772 21.7122 21.0779 21.5856C21.3837 21.459 21.6617 21.2734 21.8958 21.0394C22.1299 20.8054 22.3156 20.5275 22.4423 20.2217C22.569 19.9159 22.6342 19.5882 22.6342 19.2571V7.65615C22.6342 7.32513 22.569 6.99736 22.4423 6.69156C22.3156 6.38575 22.1299 6.1079 21.8958 5.87389C21.6617 5.63987 21.3837 5.45427 21.0779 5.32769C20.772 5.2011 20.4442 5.13602 20.1132 5.13615Z\" fill-rule=\"evenodd\" clip-rule=\"evenodd\" fill=\"currentColor\"/> <path d=\"M12 9.66406C11.1104 9.66512 10.2575 10.0191 9.62849 10.6482C8.99951 11.2774 8.64581 12.1304 8.64502 13.0201C8.64555 13.9098 8.99916 14.7629 9.6282 15.3922C10.2572 16.0214 11.1103 16.3753 12 16.3761C12.8897 16.3753 13.7428 16.0214 14.3718 15.3922C15.0009 14.7629 15.3545 13.9098 15.355 13.0201C15.3542 12.1304 15.0005 11.2774 14.3715 10.6482C13.7426 10.0191 12.8897 9.66512 12 9.66406Z\" fill-rule=\"evenodd\" clip-rule=\"evenodd\" fill=\"currentColor\"/>",
  check: "<path d=\"M10.41 17.854C10.0707 17.854 9.73138 17.7409 9.50516 17.4016L4.3021 12.1985C3.73654 11.633 3.73654 10.8412 4.3021 10.2757C4.86765 9.71009 5.65942 9.71009 6.22497 10.2757L10.41 14.4607L17.8753 6.99545C18.4408 6.4299 19.2326 6.4299 19.7981 6.99545C20.3637 7.561 20.3637 8.35277 19.7981 8.91832L11.428 17.2885C11.0887 17.7409 10.7493 17.854 10.41 17.854Z\" fill=\"currentColor\"/>",
  search: "<path d=\"M17.7841 10.3882C17.7841 14.4723 14.4733 17.7832 10.3891 17.7832C6.305 17.7832 2.99414 14.4723 2.99414 10.3882C2.99414 6.30402 6.305 2.99316 10.3891 2.99316C14.4733 2.99316 17.7841 6.30402 17.7841 10.3882Z\" stroke-width=\"2.032\" stroke-miterlimit=\"10\" stroke=\"currentColor\"/> <path d=\"M15.6401 15.6377L21.1571 21.1547\" stroke-width=\"2.001\" stroke-miterlimit=\"10\" stroke-linecap=\"round\" stroke=\"currentColor\"/>",
} as const;

export function EditIcon({ name, size = 24 }: { name: keyof typeof ICONS; size?: number }) {
  return <svg viewBox="0 0 24 24" width={size} height={size} fill="none" aria-hidden="true" style={{ flexShrink: 0, display: 'block' }} dangerouslySetInnerHTML={{ __html: ICONS[name] }} />;
}

/** 제목 옆 ⓘ — 누르면 말풍선, 바깥을 누르거나 화면을 넘기면 닫힌다 */
function Info({ text, label }: { text: ReactNode; label: string }) {
  const [open, setOpen] = useState(false);
  const [leaving, setLeaving] = useState(false);
  const [tipX, setTipX] = useState(20);
  const btn = useRef<HTMLButtonElement>(null);
  const tip = useRef<HTMLDivElement>(null);
  const close = useCallback(() => {
    setLeaving(true);
    window.setTimeout(() => { setOpen(false); setLeaving(false); }, 140);
  }, []);
  useEffect(() => {
    if (!open || leaving) return;
    const onDown = (e: Event) => {
      const t = e.target as Node | null;
      if (t && (btn.current?.contains(t) || tip.current?.contains(t))) return;
      close();
    };
    document.addEventListener('pointerdown', onDown, true);
    window.addEventListener('scroll', close, { passive: true });
    window.addEventListener('resize', close);
    return () => {
      document.removeEventListener('pointerdown', onDown, true);
      window.removeEventListener('scroll', close);
      window.removeEventListener('resize', close);
    };
  }, [open, leaving, close]);
  const toggle = () => {
    if (open) { close(); return; }
    const b = btn.current?.getBoundingClientRect();
    const row = btn.current?.closest('.pe-head')?.getBoundingClientRect();
    if (b && row) setTipX(Math.max(16, Math.min(row.width - 16, b.left + b.width / 2 - row.left)));
    setOpen(true);
  };
  return (
    <>
      <button ref={btn} type="button" className="pe-info" aria-label={`${label} 설명`} aria-expanded={open && !leaving} onClick={toggle}><EditIcon name="info" size={17} /></button>
      {open && <div ref={tip} role="tooltip" className={`pe-tip${leaving ? ' out' : ''}`} style={{ '--pe-tip-x': `${tipX}px` } as CSSProperties} onClick={close}>{text}</div>}
    </>
  );
}

/** 묶음 한 장(적어도 한 화면 높이) — 제목 20 · ⓘ · 오른쪽 개수 + 내용 + 아래 선. id = 머리 메뉴 · 주소 끝(#pe-…) 자리 */
export function EditCard({ id, title, info, aside, children }: { id: string; title: string; info?: ReactNode; aside?: ReactNode; children: ReactNode }) {
  return (
    <section id={`pe-${id}`} className="pe-sec" data-pe-page={id === 'detail' ? undefined : ''}>
      <div className="pe-head">
        <div><h2>{title}</h2>{info && <Info text={info} label={title} />}</div>
        {aside && <small>{aside}</small>}
      </div>
      {children}
    </section>
  );
}

/** 라벨 + 밑줄 글칸 */
export function EditField({ label, children, ...input }: { label: string; children?: ReactNode } & InputHTMLAttributes<HTMLInputElement>) {
  if (children) return <div className="pe-field"><span className="pe-label">{label}</span>{children}</div>;
  return <label className="pe-field"><span className="pe-label">{label}</span><input {...input} className="pe-input" /></label>;
}

export function EditChip({ on, onClick, radio, children }: { on: boolean; onClick: () => void; radio?: boolean; children: ReactNode }) {
  return <button type="button" role={radio ? 'radio' : undefined} aria-checked={radio ? on : undefined} aria-pressed={radio ? undefined : on} className={`pe-chip${on ? ' on' : ''}`} onClick={onClick}>{children}</button>;
}

/** 켜고 끄는 한 줄 */
export function EditFlag({ on, onClick, disabled, children }: { on: boolean; onClick: () => void; disabled?: boolean; children: ReactNode }) {
  return (
    <button type="button" role="switch" aria-checked={on} disabled={disabled} className={`pe-flag${on ? ' on' : ''}`} onClick={onClick}>
      <span>{children}</span><span className={`pe-switch${on ? ' on' : ''}`} aria-hidden="true"><i /></span>
    </button>
  );
}

/** 넣는 칸 — 밑줄 글칸 + 파란 [+] · 엔터로도 넣는다 */
export function EditAdd({ onAdd, busy, ready = true, icon = 'plus', label, ...input }: { onAdd: () => void; busy?: boolean; ready?: boolean; icon?: 'plus' | 'search'; label: string } & Omit<InputHTMLAttributes<HTMLInputElement>, 'onKeyDown'>) {
  return (
    <div className="pe-add">
      <input {...input} className="pe-input" aria-label={input['aria-label'] ?? input.placeholder} onKeyDown={(e) => { if (e.key === 'Enter' && !e.nativeEvent.isComposing) { e.preventDefault(); onAdd(); } }} />
      <button type="button" aria-label={label} disabled={busy || !ready} onClick={onAdd}>{busy ? <span className="pe-spin" /> : <EditIcon name={icon} size={20} />}</button>
    </div>
  );
}
