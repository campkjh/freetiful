'use client';

/**
 * 행사 기사 작성 신청(261215 사장 그림 '01 마이페이지 → 02 행사 기사 작성 신청') — 사회자 마이 첫 화면 카드(261216 부대표 '마이페이지 메인에') 와 프로필 수정 '언론 기사' 칸 맨 위, 두 곳에서 온다.
 * 기사 작성 = 네오크리에이터포스트 언론국(이은수 대표) · 건당 50,000원 · 행사비 정산 때 공제.
 *  STEP 1 [양식 신청] = 언론국 구글폼(261217 이은수 대표 '버튼을 이 주소로') — 처음 1회 이름·메일·전화 등록 → 자료양식 + 본인 전용 업로드 링크가 메일로 자동 발송.
 *  STEP 2 양식 안내대로 1~3번 필수(기본 정보 · 한줄평 · 동의 확인) 작성 + 행사 사진 3장 이상을 그 링크로. 2회차부터는 같은 링크.
 * 기사가 나오면 사회자가 프로필 수정 '언론 기사'에 링크를 넣는다 → 상세 화면 '언론 보도' 카드(카톡 링크 카드처럼).
 * 양식 파일(261216 사장이 줌) = public/forms/article-form-<무작위>.hwp — 문서에 '관계자 외 배포 금지'라
 *  ① 주소를 짐작 못 하게 ② 검색 막음(next.config X-Robots-Tag) ③ 받기 단추는 사회자·관리자 계정에만.
 *  양식 파일 바로 받기는 아래 작은 글씨 링크로만 남김(2회차 사회자가 메일 뒤지지 않게).
 *  받기: 웹·iOS 앱 = <a download>(앱은 받아서 미리보기·공유 시트) · 안드 앱 = 웹뷰에 받기가 없어 intent:// 로 크롬에 넘긴다(채팅 첨부 선례).
 *  구글폼: iOS 앱 = 다른 주소라 앱이 인앱 사파리로 · 안드 앱 = 웹뷰 구글 로그인 막힘 대비 intent:// 로 크롬.
 */
import { useEffect } from 'react';
import type { MouseEvent } from 'react';
import { handleAppLinkClick } from '@/components/AppLinkSheet';
import { useAuthStore } from '@/lib/store/auth.store';
import { MY_CARD, MyDetailHeader } from '../_components/detail-ui';

const ARTICLE_FORM_URL = '/forms/article-form-3945cf8ff972.hwp';
const ARTICLE_FORM_NAME = '행사기사_자료양식.hwp';
/** 언론국(네오크리에이터포스트) 처음 신청 구글폼 — 등록하면 양식·전용 업로드 링크가 메일로 자동 발송(이은수 대표 안내) */
const ARTICLE_SIGNUP_URL = 'https://forms.gle/we9paFsBeLFfRZMK8';
const ARTICLE_EMAIL = 'jacobholy67@gmail.com';

/** 안드 앱(웹뷰) — 파일 받기가 없고 구글 로그인도 막힌다 → intent:// 로 기본 브라우저(크롬)에 넘긴다. 그 밖(웹·iOS 앱)은 링크 그대로 */
function openOnAndroidApp(e: MouseEvent<HTMLAnchorElement>) {
  if (typeof window === 'undefined' || !(window as unknown as { Android?: unknown }).Android) return;
  e.preventDefault();
  const u = new URL(e.currentTarget.getAttribute('href') || '/', window.location.origin);
  window.location.href = `intent://${u.host}${u.pathname}${u.search}#Intent;scheme=https;action=android.intent.action.VIEW;end`;
}

export default function ArticleRequestPage() {
  useEffect(() => { window.scrollTo(0, 0); }, []);
  // 양식은 '관계자 외 배포 금지' — 사회자·관리자 계정에만 받기 단추
  const role = useAuthStore((s) => s.user?.role);
  const canDownload = role === 'pro' || role === 'admin';

  return (
    <div className="mx-auto min-h-screen max-w-lg bg-white pb-12" style={{ letterSpacing: '-0.02em' }}>
      <MyDetailHeader title="행사 기사 작성 신청" />

      <div className="qd-body space-y-3 px-6 pt-1" onClickCapture={handleAppLinkClick}>
        {/* 소개 */}
        <section className={`${MY_CARD} p-5`}>
          <div className="flex items-center gap-3">
            <span className="flex h-12 w-12 shrink-0 items-center justify-center rounded-[14px] bg-[#E8F3FF]">
              <img src="/icons/toss/document.svg" alt="" className="h-7 w-7" />
            </span>
            <p className="text-[18px] font-bold leading-[1.4] text-[#191F28]">나의 행사 경력을<br />기사로 남겨보세요.</p>
          </div>
          <div className="mt-4 flex items-center justify-center gap-3 rounded-full bg-[#F2F7FF] px-4 py-2.5 text-[14.5px]">
            <b className="font-bold text-[#3182F6]">건당 50,000원</b>
            <span className="h-3.5 w-px bg-[#C9D6E8]" aria-hidden />
            <span className="font-medium text-[#4E5968]">행사비 정산 시 공제</span>
          </div>
        </section>

        {/* STEP 1 — 자료양식 */}
        <section className={`${MY_CARD} p-5`}>
          <h2 className="text-[17px] font-bold text-[#191F28]">STEP 1. 행사기사 자료양식</h2>
          <div className="mt-3 flex items-center gap-2.5 rounded-[14px] bg-[#F9FAFB] py-2.5 pl-3.5 pr-2.5">
            <svg width="20" height="20" viewBox="0 0 24 24" fill="none" aria-hidden className="shrink-0">
              <path d="M7 3h7l5 5v12a1 1 0 0 1-1 1H7a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1z" stroke="#6B7684" strokeWidth="1.6" strokeLinejoin="round" />
              <path d="M14 3v5h5M9 13h6M9 16.5h6" stroke="#6B7684" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" />
            </svg>
            <span className="min-w-0 flex-1 truncate text-[14.5px] font-medium text-[#333D4B]">{ARTICLE_FORM_NAME}</span>
            <a href={ARTICLE_SIGNUP_URL} target="_blank" rel="noopener noreferrer" onClick={openOnAndroidApp} data-article-signup className="shrink-0 rounded-[10px] bg-[#3182F6] px-3.5 py-2 text-[14px] font-semibold text-white active:bg-[#1B64DA]">
              양식 신청
            </a>
          </div>
          <p className="mt-3 text-[13.5px] leading-[1.6] text-[#6B7684]">
            처음 한 번 이름 · 이메일 · 전화번호를 등록하면 <b className="font-semibold text-[#333D4B]">자료양식과 본인 전용 업로드 링크</b>가 메일로 자동 발송돼요. 2회차부터는 받으신 링크를 계속 쓰시면 돼요.
          </p>
          {canDownload && (
            <a href={ARTICLE_FORM_URL} download={ARTICLE_FORM_NAME} onClick={openOnAndroidApp} data-article-form className="mt-2 inline-block text-[13px] font-medium text-[#8B95A1] underline underline-offset-2">
              양식 파일만 다시 받기
            </a>
          )}
        </section>

        {/* STEP 2 — 사진·자료 제출 */}
        <section className={`${MY_CARD} p-5`}>
          <h2 className="text-[17px] font-bold text-[#191F28]">STEP 2. 사진 및 자료 제출</h2>
          <p className="mt-4 text-center text-[15.5px] font-medium leading-[1.6] text-[#333D4B]">
            첨부된 행사기사 자료양식의 안내에 따라<br />행사 사진 및 정보를 제출해 주세요.
          </p>
          <p className="mx-auto mt-3 w-fit rounded-full bg-[#F2F7FF] px-4 py-2 text-center text-[14px] font-semibold text-[#3182F6]">
            행사 사진 3장 이상 · 기본 정보 · 한줄평
          </p>
          <div className="mt-4 flex gap-2 rounded-[14px] bg-[#F9FAFB] px-3.5 py-3 text-[13.5px] leading-[1.6] text-[#4E5968]">
            <svg width="18" height="18" viewBox="0 0 24 24" fill="none" aria-hidden className="mt-[1px] shrink-0">
              <circle cx="12" cy="12" r="9" stroke="#8B95A1" strokeWidth="1.6" />
              <path d="M12 11v5" stroke="#8B95A1" strokeWidth="1.8" strokeLinecap="round" />
              <circle cx="12" cy="8" r="1.1" fill="#8B95A1" />
            </svg>
            <span>최초 신청 및 재신청 방법은 첨부 양식 내 안내사항을 확인해 주세요.</span>
          </div>
        </section>

        {/* 기사가 나오면 — 프로필 수정 '언론 기사'에 링크(여기는 프로필 수정에서 들어온 곳이라 뒤로가기로 돌아간다) */}
        <div className={`${MY_CARD} flex items-center gap-3 p-4`}>
          <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-[12px] bg-[#F2F4F6]">
            <img src="/icons/toss/share.svg" alt="" className="h-6 w-6" />
          </span>
          <span className="min-w-0 flex-1">
            <span className="block text-[15px] font-bold text-[#191F28]">기사가 나오면 프로필에 넣어 주세요</span>
            <span className="mt-0.5 block text-[13px] text-[#8B95A1]">프로필 수정 → 언론 기사에 링크를 넣으면 카드로 보여요</span>
          </span>
        </div>

        {/* 문의 */}
        <section className={`${MY_CARD} p-5`}>
          <div className="flex items-center gap-2">
            <img src="/icons/toss/headphone.svg" alt="" className="h-6 w-6" />
            <h2 className="text-[17px] font-bold text-[#191F28]">문의</h2>
          </div>
          <p className="mt-2 text-[15px] font-medium leading-[1.6] text-[#333D4B]">네오크리에이터포스트 언론국<br />이은수 대표</p>
          <div className="my-3 h-px bg-[#F2F4F6]" />
          <p className="text-[13px] text-[#8B95A1]">문의사항 E-mail</p>
          <a href={`mailto:${ARTICLE_EMAIL}`} className="mt-0.5 inline-block text-[15.5px] font-semibold text-[#3182F6]">{ARTICLE_EMAIL}</a>
        </section>
      </div>
    </div>
  );
}
