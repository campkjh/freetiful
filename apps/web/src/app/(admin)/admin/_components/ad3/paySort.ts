/* 결제 조회 · 정산 내역 순서(261026 운영팀 '결제일/예식일 오름차순/내림차순') — 서버 apps/api/src/payment/admin-list.ts 의 AdminPaySort 와 같은 이름 */
export type PaySort = 'paid_desc' | 'paid_asc' | 'event_asc' | 'event_desc';

export const PAY_SORTS: Array<{ value: PaySort; label: string }> = [
  { value: 'paid_desc', label: '결제일 최신순' },
  { value: 'paid_asc', label: '결제일 오래된순' },
  { value: 'event_asc', label: '예식일 빠른순' },
  { value: 'event_desc', label: '예식일 늦은순' },
];

/** 표 머리 '결제일' · '행사' 를 눌러 바꾸기 — 같은 칸을 다시 누르면 앞뒤가 뒤집힌다 */
export function sortHead(field: 'paid' | 'event', value: string, onChange: (v: PaySort) => void) {
  const on = value.startsWith(field);
  const asc = value.endsWith('_asc');
  const next: PaySort = field === 'paid' ? (on && !asc ? 'paid_asc' : 'paid_desc') : (on && asc ? 'event_desc' : 'event_asc');
  return { on, asc, onClick: () => onChange(next), title: `${PAY_SORTS.find((o) => o.value === next)?.label}으로 보기` };
}
