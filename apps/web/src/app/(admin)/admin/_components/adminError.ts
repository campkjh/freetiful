/** 화면에 보일 오류 — 서버가 준 글이 있으면 그 글, 없으면 브라우저 글 */
export interface AdminErrorInfo {
  status?: number;
  message?: string;
}

export function extractAdminError(e: any): AdminErrorInfo {
  return {
    status: e?.response?.status,
    message: e?.response?.data?.message || e?.message || '알 수 없는 오류예요',
  };
}
