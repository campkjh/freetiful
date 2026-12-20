'use client';

import { useState, useEffect } from 'react';
import { useParams, useRouter } from 'next/navigation';
import { ChevronLeft, Camera, X } from 'lucide-react';
import toast from 'react-hot-toast';
import { useAuthStore } from '@/lib/store/auth.store';
import { reviewApi } from '@/lib/api/review.api';

const BRAND = '#3180F7';

const SCORE_CATEGORIES = ['경력', '만족도', '구성력', '위트', '발성', '이미지'] as const;
const BADGE_OPTIONS = ['개인', 'Biz·기업', '대행사/에이전시'];
const ORDER_RANGES = ['30만원 이하', '30만원 ~ 50만원', '50만원 ~ 80만원', '80만원 ~ 100만원', '100만원 ~ 200만원', '200만원 이상'];

function InteractiveStars({ value, onChange, size = 32 }: { value: number; onChange: (v: number) => void; size?: number }) {
  const [hover, setHover] = useState(0);
  return (
    <div className="flex items-center gap-1">
      {[1, 2, 3, 4, 5].map((star) => (
        <button
          key={star}
          onMouseEnter={() => setHover(star)}
          onMouseLeave={() => setHover(0)}
          onClick={() => onChange(star === value ? star - 0.5 : star)}
          className="p-0.5"
        >
          <svg width={size} height={size} viewBox="0 0 24 24" fill={(hover || value) >= star ? BRAND : '#E5E7EB'}>
            <path d="M12 2l2.9 6.5 7.1.8-5.3 4.9 1.5 7L12 17.8 5.8 21.2l1.5-7L2 9.3l7.1-.8L12 2z" />
          </svg>
        </button>
      ))}
      <span className="ml-2 text-[18px] font-bold text-gray-900">{value.toFixed(1)}</span>
    </div>
  );
}

function MiniStars({ value, onChange, label }: { value: number; onChange: (v: number) => void; label: string }) {
  return (
    <div className="flex items-center justify-between py-2.5">
      <span className="text-[14px] text-gray-700 font-medium">{label}</span>
      <div className="flex items-center gap-0.5">
        {[1, 2, 3, 4, 5].map((star) => (
          <button
            key={star}
            onClick={() => onChange(star === value ? star - 0.5 : star)}
            className="p-0"
          >
            <svg width={18} height={18} viewBox="0 0 24 24" fill={value >= star ? BRAND : '#E5E7EB'}>
              <path d="M12 2l2.9 6.5 7.1.8-5.3 4.9 1.5 7L12 17.8 5.8 21.2l1.5-7L2 9.3l7.1-.8L12 2z" />
            </svg>
          </button>
        ))}
        <span className="ml-1.5 text-[13px] font-bold text-gray-500 w-6 text-right">{value.toFixed(1)}</span>
      </div>
    </div>
  );
}

export default function WriteReviewPage() {
  const { id } = useParams<{ id: string }>();
  const router = useRouter();
  const authUser = useAuthStore((s) => s.user);
  const [paymentId, setPaymentId] = useState<string | null>(null);
  const [canSelfReview, setCanSelfReview] = useState(false);
  const [checkingAuth, setCheckingAuth] = useState(true);

  // 결제 완료 건 또는 본인 프로필 여부 확인
  useEffect(() => {
    if (!authUser) {
      setCheckingAuth(false);
      return;
    }
    let alive = true;
    setCheckingAuth(true);
    setPaymentId(null);
    setCanSelfReview(false);

    (async () => {
      let nextPaymentId: string | null = null;
      let nextCanSelfReview = false;
      try {
        const { apiClient } = await import('@/lib/api/client');
        const res = await apiClient.get('/api/v1/payment', { params: { limit: 100 } });
          const payments = res.data?.data || [];
          // 이 사회자(id)와의 거래가 완료되고 아직 리뷰를 안 쓴 결제만 유효
          const valid = payments.find((p: any) =>
            p.status === 'completed' &&
            !p.reviewId &&
            (p.proProfileId === id || p.proProfile?.id === id || p.quotations?.some((q: any) => q.proProfileId === id))
          );
        if (valid) nextPaymentId = valid.id;
      } catch {}

      if (!nextPaymentId && authUser.role === 'pro') {
        try {
          const { prosApi } = await import('@/lib/api/pros.api');
          const profile: any = await prosApi.getMyProfile();
          nextCanSelfReview = Boolean(profile?.id && (profile.id === id || profile.userId === id));
        } catch {}
      }

      if (!alive) return;
      setPaymentId(nextPaymentId);
      setCanSelfReview(nextCanSelfReview);
      setCheckingAuth(false);
    })();

    return () => { alive = false; };
  }, [authUser?.id, authUser?.role, id]);

  const [overallRating, setOverallRating] = useState(0);
  const [scores, setScores] = useState<Record<string, number>>(
    Object.fromEntries(SCORE_CATEGORIES.map(c => [c, 0]))
  );
  const [content, setContent] = useState('');
  const [badge, setBadge] = useState('');
  const [orderRange, setOrderRange] = useState('');
  const [photos, setPhotos] = useState<string[]>([]);
  const [submitting, setSubmitting] = useState(false);
  const [showSuccess, setShowSuccess] = useState(false);

  const updateScore = (key: string, val: number) => {
    setScores(prev => ({ ...prev, [key]: val }));
  };

  const handleAddPhoto = () => {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = 'image/*';
    input.multiple = true;
    input.onchange = (e) => {
      const files = Array.from((e.target as HTMLInputElement).files || [])
        .filter((file) => file.type.startsWith('image/'))
        .slice(0, Math.max(0, 5 - photos.length));
      files.forEach((file) => {
        const reader = new FileReader();
        reader.onload = () => setPhotos(prev => prev.length < 5 ? [...prev, reader.result as string] : prev);
        reader.readAsDataURL(file);
      });
    };
    input.click();
  };

  const isValid = overallRating > 0 && content.trim().length >= 10 && badge;

  const handleSubmit = async () => {
    if (!isValid) return;
    setSubmitting(true);

    // Save to API if authenticated
    if (authUser) {
      try {
        await reviewApi.create({
          proProfileId: id || '',
          paymentId: paymentId || undefined,
          ratingSatisfaction: scores['만족도'] || overallRating,
          ratingComposition: scores['구성력'] || overallRating,
          ratingExperience: scores['경력'] || overallRating,
          ratingAppearance: scores['이미지'] || overallRating,
          ratingVoice: scores['발성'] || overallRating,
          ratingWit: scores['위트'] || overallRating,
          comment: content.trim(),
          photos,
          isAnonymous: !canSelfReview,
        });
      } catch (e: any) {
        const message = e?.response?.data?.message || '리뷰 등록에 실패했습니다.';
        toast.error(Array.isArray(message) ? message[0] : message);
        setSubmitting(false);
        return;
      }
    }

    await new Promise(r => setTimeout(r, 1000));
    setSubmitting(false);
    setShowSuccess(true);
  };

  // 로딩 중
  if (checkingAuth) {
    return (
      <div className="min-h-screen flex items-center justify-center bg-white">
        <div className="w-6 h-6 border-2 border-gray-200 border-t-gray-900 rounded-full animate-spin" />
      </div>
    );
  }

  // 로그인 필요 또는 결제 완료 건 없으면 접근 차단
  if (!authUser || (!paymentId && !canSelfReview)) {
    return (
      <div className="min-h-screen flex flex-col items-center justify-center bg-white px-8">
        <div className="w-16 h-16 bg-gray-100 rounded-full flex items-center justify-center mb-4">
          <svg width="28" height="28" viewBox="0 0 24 24" fill="none">
            <path d="M12 2l2.9 6.5 7.1.8-5.3 4.9 1.5 7L12 17.8 5.8 21.2l1.5-7L2 9.3l7.1-.8L12 2z" fill="#D1D5DB"/>
          </svg>
        </div>
        <p className="text-[17px] font-bold text-gray-900 mb-1">리뷰 작성 불가</p>
        <p className="text-[14px] text-gray-400 text-center mb-6">
          {!authUser
            ? <>로그인 후 거래 내역이 있어야<br/>리뷰를 작성할 수 있습니다.</>
            : <>이 사회자와 행사를 진행하고<br/>결제가 완료된 후 리뷰를 작성할 수 있습니다.</>}
        </p>
        <button onClick={() => router.back()} className="bg-gray-900 text-white font-semibold text-[14px] px-6 py-3 rounded-xl">
          돌아가기
        </button>
      </div>
    );
  }

  // Success page
  if (showSuccess) {
    return (
      <div className="fixed inset-0 bg-white flex flex-col items-center justify-center px-8" style={{ height: '100dvh' }}>
        <div
          className="w-20 h-20 rounded-full bg-blue-50 flex items-center justify-center mb-6"
        >
          <svg width="40" height="40" viewBox="0 0 24 24" fill="none">
            <path d="M12 2l2.9 6.5 7.1.8-5.3 4.9 1.5 7L12 17.8 5.8 21.2l1.5-7L2 9.3l7.1-.8L12 2z" fill={BRAND} />
          </svg>
        </div>
        <h2 className="text-[22px] font-bold text-gray-900 text-center">
          리뷰가 등록되었습니다!
        </h2>
        <p className="text-[14px] text-gray-500 text-center mt-2">
          소중한 후기 감사합니다.
        </p>
        <button
          onClick={() => router.push(`/pros/${id}/reviews`)}
          className="mt-8 w-full max-w-xs py-4 bg-[#3180F7] text-white rounded-2xl font-bold text-[16px]"
        >
          리뷰 보러가기
        </button>
      </div>
    );
  }

  return (
    <div className="fixed inset-0 bg-white flex flex-col" style={{ height: '100dvh' }}>
      {/* Header — iOS 앱(261014)은 상태바 칸(--ft-sat)만큼 위를 띄우고 흰 바탕이 그 뒤까지 */}
      <div className="shrink-0 sticky top-0 z-30 bg-white border-b border-gray-100 pt-[var(--ft-sat)]" data-native-back-header>
        <div className="flex items-center px-3 h-[52px]">
          <button onClick={() => router.back()} aria-label="뒤로가기" data-native-glass="icon" className="p-1.5">
            <ChevronLeft size={24} className="text-gray-900" />
          </button>
          <h1 className="ml-1 text-[18px] font-bold text-gray-900">리뷰 작성</h1>
        </div>
      </div>

      {/* Content — scrollable */}
      <div className="flex-1 overflow-y-auto px-4 py-5">
        {/* Overall Rating */}
        <div className="text-center mb-8">
          <p className="text-[16px] font-bold text-gray-900 mb-3">전체 만족도를 평가해주세요</p>
          <div className="flex justify-center">
            <InteractiveStars value={overallRating} onChange={setOverallRating} size={36} />
          </div>
        </div>

        {/* Category Scores */}
        <div className="mb-6">
          <p className="text-[13px] font-bold text-gray-400 uppercase tracking-wider mb-2">항목별 평가</p>
          <div className="bg-gray-50 rounded-2xl px-4 divide-y divide-gray-100">
            {SCORE_CATEGORIES.map((cat) => (
              <MiniStars key={cat} label={cat} value={scores[cat]} onChange={(v) => updateScore(cat, v)} />
            ))}
          </div>
        </div>

        {/* Badge Selection */}
        <div className="mb-6">
          <p className="text-[13px] font-bold text-gray-400 uppercase tracking-wider mb-2">고객 유형</p>
          <div className="flex gap-2">
            {BADGE_OPTIONS.map((b) => (
              <button
                key={b}
                onClick={() => setBadge(b)}
                className={`px-4 py-2.5 rounded-xl text-[14px] font-medium transition-colors ${
                  badge === b ? 'bg-[#3180F7] text-white' : 'bg-gray-100 text-gray-600'
                }`}
              >
                {b}
              </button>
            ))}
          </div>
        </div>

        {/* Order Range */}
        <div className="mb-6">
          <p className="text-[13px] font-bold text-gray-400 uppercase tracking-wider mb-2">결제 금액대</p>
          <div className="flex flex-wrap gap-2">
            {ORDER_RANGES.map((r) => (
              <button
                key={r}
                onClick={() => setOrderRange(orderRange === r ? '' : r)}
                className={`px-3 py-2 rounded-lg text-[13px] font-medium transition-colors ${
                  orderRange === r ? 'bg-[#3180F7] text-white' : 'bg-gray-100 text-gray-500'
                }`}
              >
                {r}
              </button>
            ))}
          </div>
        </div>

        {/* Review Content */}
        <div className="mb-6">
          <p className="text-[13px] font-bold text-gray-400 uppercase tracking-wider mb-2">후기 작성</p>
          <textarea
            value={content}
            onChange={(e) => setContent(e.target.value)}
            placeholder="서비스 이용 후기를 10자 이상 작성해주세요"
            className="w-full h-32 bg-gray-50 border border-gray-200 rounded-2xl px-4 py-3 text-[16px] text-gray-900 placeholder:text-gray-400 outline-none focus:border-[#3180F7] resize-none transition-colors"
          />
          <div className="flex items-center justify-between mt-1.5">
            <p className={`text-[12px] ${content.length >= 10 ? 'text-[#3180F7]' : 'text-gray-400'}`}>
              {content.length}자 / 최소 10자
            </p>
          </div>
        </div>

        {/* Photo Upload */}
        <div className="mb-6">
          <p className="text-[13px] font-bold text-gray-400 uppercase tracking-wider mb-2">사진 첨부 (선택)</p>
          <div className="flex gap-2 overflow-x-auto scrollbar-hide">
            <button
              onClick={handleAddPhoto}
              disabled={photos.length >= 5}
              className="w-[72px] h-[72px] shrink-0 rounded-xl border-2 border-dashed border-gray-200 flex flex-col items-center justify-center gap-1 disabled:opacity-50"
            >
              <Camera size={18} className="text-gray-400" />
              <span className="text-[10px] text-gray-400">{photos.length}/5</span>
            </button>
            <>
              {photos.map((photo, i) => (
                <div
                  key={i}
                  className="relative w-[72px] h-[72px] shrink-0 rounded-xl overflow-hidden"
                >
                  <img src={photo} alt="" className="w-full h-full object-cover" />
                  <button
                    onClick={() => setPhotos(prev => prev.filter((_, idx) => idx !== i))}
                    className="absolute top-1 right-1 w-5 h-5 bg-black/60 rounded-full flex items-center justify-center"
                  >
                    <X size={10} className="text-white" />
                  </button>
                </div>
              ))}
            </>
          </div>
        </div>
      </div>

      {/* Submit Button — 아래 32 그대로, iOS 앱(261014)은 홈 표시줄(--ft-sab) + 16 중 큰 쪽 */}
      <div className="shrink-0 px-4 pb-[max(32px,calc(16px+var(--ft-sab)))] pt-3 bg-white border-t border-gray-100">
        <button
          onClick={handleSubmit}
          disabled={!isValid || submitting}
          className="w-full py-4 rounded-2xl bg-[#3180F7] text-white font-bold text-[16px] disabled:bg-gray-200 disabled:text-gray-400 disabled:opacity-100"
        >
          {submitting ? '등록 중...' : '리뷰 등록'}
        </button>
      </div>
    </div>
  );
}
