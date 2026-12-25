'use client';

import type { ReactNode, SVGProps } from 'react';

/** 어드민 선 아이콘 — 견본(토스 편집기)처럼 작고 가는 선. 색은 글자색을 따른다. */
type P = Omit<SVGProps<SVGSVGElement>, 'children'> & { size?: number };

function line(children: ReactNode, width = 1.7) {
  return function Icon({ size = 16, ...rest }: P) {
    return (
      <svg width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth={width} strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" {...rest}>
        {children}
      </svg>
    );
  };
}

export const IcCheck = line(<path d="M5 12.6 9.8 17.4 19.2 7.4" />, 2.4);
export const IcCheckSm = line(<path d="M6 12.4 10.4 16.8 18.4 8.2" />, 3.2);
export const IcMinus = line(<path d="M7 12h10" />, 3.2);
export const IcChev = line(<path d="M9.5 6.5 15 12l-5.5 5.5" />, 1.9);
export const IcChevDown = line(<path d="M6.5 9.5 12 15l5.5-5.5" />, 1.9);
export const IcBack = line(<path d="M14.5 5.5 8 12l6.5 6.5" />, 2);
export const IcUp = line(<path d="M12 19V5.5M6.2 11 12 5.2 17.8 11" />, 1.9);
export const IcDown = line(<path d="M12 5v13.5M6.2 13 12 18.8 17.8 13" />, 1.9);
export const IcX = line(<path d="M6.5 6.5l11 11M17.5 6.5l-11 11" />, 1.9);
export const IcSearch = line(<><circle cx="11" cy="11" r="6.4" /><path d="M15.9 15.9 20 20" /></>, 1.9);
export const IcBell = line(<><path d="M6.2 10.2a5.8 5.8 0 0 1 11.6 0c0 4.6 1.9 6 1.9 6H4.3s1.9-1.4 1.9-6Z" /><path d="M10 19.4a2.2 2.2 0 0 0 4 0" /></>);
export const IcMenu = line(<path d="M4.5 7h15M4.5 12h15M4.5 17h15" />, 1.9);
export const IcHome = line(<path d="M4.5 11 12 4.8 19.5 11v7.6a.9.9 0 0 1-.9.9h-4.1v-5.2h-5v5.2H5.4a.9.9 0 0 1-.9-.9V11Z" />);
export const IcUser = line(<><circle cx="12" cy="8.4" r="3.7" /><path d="M5 19.4c.8-3.4 3.6-5.1 7-5.1s6.2 1.7 7 5.1" /></>);
export const IcFilter = line(<><path d="M4.5 8h9M18 8h1.5M4.5 16H6M10.5 16h9" /><circle cx="15.8" cy="8" r="2.1" /><circle cx="8.2" cy="16" r="2.1" /></>);
export const IcPlus = line(<path d="M12 5.5v13M5.5 12h13" />, 2);
export const IcTrash = line(<path d="M5 7.2h14M9.6 7V5.2a.9.9 0 0 1 .9-.9h3a.9.9 0 0 1 .9.9V7M7 7.2l.8 11.4a1.2 1.2 0 0 0 1.2 1.1h6a1.2 1.2 0 0 0 1.2-1.1L17 7.2M10.4 11v5M13.6 11v5" />);
export const IcOut = line(<path d="M13.5 4.8H19.2v5.7M19 5l-7.4 7.4M10.3 6H6.4A1.6 1.6 0 0 0 4.8 7.600v10A1.6 1.6 0 0 0 6.4 19.200h10a1.600 1.600 0 0 0 1.600-1.600v-3.900" />);
export const IcLogout = line(<path d="M14.500 8V6.400a1.600 1.600 0 0 0-1.600-1.600H6.400a1.600 1.600 0 0 0-1.600 1.600v11.200a1.600 1.600 0 0 0 1.600 1.600h6.500a1.600 1.600 0 0 0 1.600-1.600V16M10 12h9.500M16.600 8.900 19.700 12l-3.100 3.100" />);
export const IcCopy = line(<><rect x="8.600" y="8.600" width="10.600" height="10.600" rx="2.200" /><path d="M15.400 5.900A1.900 1.900 0 0 0 13.700 4.800H6.700a1.900 1.900 0 0 0-1.900 1.900v7a1.900 1.900 0 0 0 1.100 1.700" /></>);
export const IcPhone = line(<path d="M8.300 4.800H6.200a1.500 1.500 0 0 0-1.500 1.600c.5 7 5.900 12.400 12.900 12.900a1.500 1.500 0 0 0 1.600-1.500v-2.100a1.300 1.300 0 0 0-1-1.300l-2.300-.6a1.300 1.300 0 0 0-1.300.400l-.7.900a10.800 10.800 0 0 1-4.900-4.900l.9-.7a1.300 1.300 0 0 0 .4-1.300l-.6-2.300a1.300 1.300 0 0 0-1.400-1.100Z" />);
export const IcEdit = line(<path d="M5 19l.700-3.700L15.900 5.100a1.700 1.700 0 0 1 2.400 0l.6.600a1.700 1.700 0 0 1 0 2.400L8.700 18.300 5 19ZM14.200 6.800l3 3" />);
export const IcMore = line(<path d="M6 12h.01M12 12h.01M18 12h.01" />, 2.800);
export const IcSort = line(<path d="M12 5v13.500M6.700 13.400 12 18.700l5.300-5.300" />, 2.200);
export const IcSortNone = line(<path d="M8 19V5.200M4.900 8.300 8 5.200l3.100 3.100M16 5v13.800M12.900 15.700l3.100 3.100 3.100-3.100" />, 1.800);
export const IcImage = line(<><rect x="4.500" y="5.500" width="15" height="13" rx="2.600" /><circle cx="9.200" cy="10" r="1.500" /><path d="M5 16.600l4.300-3.800 3.200 2.700 2.600-2.200 4 3.500" /></>);
export const IcGrip = line(<path d="M9 7h.01M15 7h.01M9 12h.01M15 12h.01M9 17h.01M15 17h.01" />, 2.600);
export const IcLink = line(<path d="M10.300 13.700a3.600 3.600 0 0 0 5.100 0l2.700-2.700a3.600 3.600 0 0 0-5.100-5.100l-1.200 1.200M13.700 10.300a3.600 3.600 0 0 0-5.100 0L5.900 13a3.600 3.600 0 0 0 5.100 5.100l1.200-1.200" />);
export const IcCalendar = line(<><rect x="4.500" y="5.800" width="15" height="13.700" rx="2.800" /><path d="M4.500 10.300h15M8.500 4v3.300M15.500 4v3.300" /></>);
export const IcUndo = line(<path d="M8.600 5.800 4.800 9.600l3.800 3.800M5.200 9.600h8.500a5.200 5.200 0 0 1 0 10.400H9.200" />, 1.900);
export const IcStar = ({ size = 14, on = true }: { size?: number; on?: boolean }) => (
  <svg width={size} height={size} viewBox="0 0 24 24" aria-hidden="true">
    <path d="M12 3.300l2.700 5.500 6 .900-4.400 4.200 1.100 6-5.400-2.900-5.400 2.900 1.100-6L3.300 9.700l6-.900L12 3.300Z" fill={on ? '#FFC342' : '#E5E5EB'} />
  </svg>
);

/** ⓘ — 제목 옆 설명 */
export function IcInfo({ size = 14 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
      <circle cx="12" cy="12" r="9" stroke="currentColor" strokeWidth="1.900" />
      <path d="M12 11.200v5" stroke="currentColor" strokeWidth="2.100" strokeLinecap="round" />
      <circle cx="12" cy="7.900" r="1.300" fill="currentColor" />
    </svg>
  );
}

/** 엑셀 아이콘(261005 사장 제공 icon-excel.svg 그대로) */
export function IcExcel({ size = 17 }: { size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="none" aria-hidden="true">
      <path fillRule="evenodd" clipRule="evenodd" d="M15 16.172V22L22 15H16.172C15.523 15 15.01 15.523 15.01 16.162" fill="#26A06B" />
      <path fillRule="evenodd" clipRule="evenodd" d="M7.918 7.60351L9.889 10.4965C9.95 10.8775 9.661 10.9855 9.33 10.9855H8.584C8.263 10.9695 8.205 10.9525 7.999 10.5855L6.983 8.72051L6.97 8.70551L6.957 8.72051L5.941 10.5855C5.735 10.9525 5.677 10.9695 5.356 10.9855H4.61C4.279 10.9855 3.99 10.8775 4.051 10.4965L6.022 7.60351L6.023 7.60251L5.985 7.55851L4.085 4.73851C3.935 4.52151 4.207 4.22151 4.587 4.22151H5.333C5.664 4.22151 5.705 4.26451 5.871 4.53651L6.955 6.46251L6.97 6.48051L6.985 6.46251L8.069 4.53651C8.235 4.26451 8.276 4.22151 8.607 4.22151H9.353C9.733 4.22151 10.005 4.52151 9.856 4.73851L7.955 7.55851L7.917 7.60251L7.918 7.60351ZM20.818 1.99951H3.182C2.528 1.99951 2 2.52751 2 3.18151V20.8285C2 21.4825 2.528 21.9995 3.172 21.9995H13.177V16.1215C13.177 14.4955 14.496 13.1765 16.121 13.1765H22V3.18151C22 2.52751 21.472 1.99951 20.818 1.99951Z" fill="#26A06B" />
    </svg>
  );
}
