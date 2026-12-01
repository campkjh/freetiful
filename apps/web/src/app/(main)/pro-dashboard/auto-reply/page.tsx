'use client';

import { useEffect, useState } from 'react';
import toast from 'react-hot-toast';
import { autoReplyApi, type AutoReplyItem, type Persona } from '@/lib/api/auto-reply.api';
import { MY_CARD, MySectionTitle, MyDetailHeader } from '../../my/_components/detail-ui';
import AiIcon from '@/components/icons/AiIcon';

/**
 * 사회자 자동응답 관리.
 *
 * 사장 261201 결정으로 자동응답을 단순화했다:
 *  - 대화방이 열리면 첫 인사말(인사말 자동 발송)이 나간다.
 *  - 고객이 처음 말을 걸면 사회자 대신 고정 안내 한 줄만 방마다 한 번 나간다
 *    (사회자가 이미 직접 쓴 방·방을 보고 있을 때는 안 나감). 켜고 끄기 = persona.aiEnabled.
 *  - 그다음부터는 자동으로 답하지 않고 푸시·알림톡으로 사회자에게 직접 답장을 부탁한다.
 * Q&A·견적 자동응답·견적서 자동 금액·말투 설정은 더 이상 쓰이지 않아 화면에서 뺐지만,
 * 저장(PUT)이 설정 묶음을 통째로 바꾸므로 불러온 값은 그대로 다시 보낸다(기존 데이터 보존).
 */
const FIRST_NOTICE = '날짜, 시간, 장소 정보 남겨주시면 확인하는대로 빠르게 답장드리겠습니다.';
const FIRST_NOTICE_SHORT = '남겨주신 정보 확인하는대로 빠르게 답장드리겠습니다.';

export default function AutoReplyPage() {
  const [loading, setLoading] = useState(true);
  // 내 설정을 못 불러왔으면 저장을 막는다 — 빈 값으로 저장하면 인사말·자동 승인 등 기존 설정이 지워진다
  const [mineLoaded, setMineLoaded] = useState(false);
  const [saving, setSaving] = useState(false);
  const [greeting, setGreeting] = useState('');
  const [greetingEnabled, setGreetingEnabled] = useState(true);
  const [defaultGreeting, setDefaultGreeting] = useState('');
  // 아래 넷은 화면에선 안 보이지만 저장 때 그대로 돌려보내야 사회자 기존 설정이 지워지지 않는다
  const [items, setItems] = useState<AutoReplyItem[]>([]);
  const [quoteReply, setQuoteReply] = useState('');
  const [quoteAmount, setQuoteAmount] = useState('');
  const [quoteEnabled, setQuoteEnabled] = useState(true);
  const [autoApprove, setAutoApprove] = useState(false);
  const [persona, setPersona] = useState<Persona | null>(null);
  const [rewriting, setRewriting] = useState<string | null>(null);
  const [personaError, setPersonaError] = useState(false);

  useEffect(() => {
    loadMine();
    loadPersona();
  }, []);

  const loadMine = () => {
    setLoading(true);
    autoReplyApi
      .getMine()
      .then((data) => {
        setGreeting(data.greeting || '');
        setGreetingEnabled(data.greetingEnabled);
        setDefaultGreeting(data.defaultGreeting || '');
        setQuoteReply(data.quoteReply || '');
        setQuoteAmount(data.quoteAmount ? String(data.quoteAmount) : '');
        setQuoteEnabled(data.quoteEnabled !== false);
        setAutoApprove(Boolean(data.autoApprove));
        // 자동응답이 비어 있으면 이미 써 둔 프로필 FAQ 를 그대로 채워 준다
        setItems(
          data.items.length > 0
            ? data.items
            : (data.faqSuggestions || []).map((faq) => ({ question: faq.question, answer: faq.answer })),
        );
        setMineLoaded(true);
      })
      .catch((e: any) => {
        // 401 은 로그인 모달이 이미 덮고 있으므로 따로 알리지 않는다
        if (e?.response?.status !== 401) toast.error('불러오지 못했어요');
      })
      .finally(() => setLoading(false));
  };

  /** 자아 설정 불러오기. 실패하면 기본값으로 덮어쓰지 않고 다시 시도할 수 있게 남겨 둔다
   *  (기본값을 보여주고 저장하면 사회자가 예전에 해 둔 설정이 통째로 날아간다) */
  const loadPersona = () => {
    setPersonaError(false);
    autoReplyApi
      .getPersona()
      .then((data) => {
        // 화면용 값(aiAvailable·signaturePresets)은 떼어 내고 저장할 자아만 들고 있는다
        const { aiAvailable: _aiAvailable, signaturePresets: _signaturePresets, ...rest } = data;
        setPersona(rest);
      })
      .catch((e: any) => {
        // 401 은 로그인 모달이 이미 덮고 있으므로 따로 알리지 않는다
        if (e?.response?.status !== 401) setPersonaError(true);
      });
  };

  const save = async () => {
    if (!mineLoaded) return;
    setSaving(true);
    try {
      await autoReplyApi.saveMine({
        greeting,
        greetingEnabled,
        items,
        quoteReply,
        quoteAmount: quoteAmount ? Number(quoteAmount.replace(/[^\d]/g, '')) : null,
        quoteEnabled,
        autoApprove,
      });
      if (persona) await autoReplyApi.savePersona(persona);
      toast.success('저장했어요');
    } catch (e: any) {
      const msg = e?.response?.data?.message;
      toast.error(typeof msg === 'string' ? msg : '저장에 실패했어요');
    } finally {
      setSaving(false);
    }
  };

  /**
   * 내 말투로 다듬기 — 인사말 문구를 다듬는다.
   * 결과는 폼에만 반영되고 사회자가 저장을 눌러야 들어간다(사람이 반드시 눈으로 본다).
   */
  const rewriteWith = async (tag: string, text: string, apply: (next: string) => void) => {
    if (!text.trim()) { toast('먼저 문구를 적어주세요'); return; }
    setRewriting(tag);
    try {
      const r = await autoReplyApi.rewrite(text);
      if (!r.changed) { toast(r.reason || '고칠 부분이 없었어요'); return; }
      apply(r.text);
      toast.success('내 말투로 다듬었어요. 확인하고 저장해주세요');
    } catch {
      toast.error('다듬기에 실패했어요');
    } finally {
      setRewriting(null);
    }
  };

  const RewriteButton = ({ tag, text, apply }: { tag: string; text: string; apply: (v: string) => void }) => (
    <button
      type="button"
      disabled={rewriting !== null}
      onClick={() => rewriteWith(tag, text, apply)}
      className="flex shrink-0 items-center gap-1 text-[13px] font-bold text-[#3180F7] disabled:opacity-50"
    >
      <AiIcon size={18} spin={rewriting === tag} />
      {rewriting === tag ? '다듬는 중...' : '내 말투로 다듬기'}
    </button>
  );

  const inputCls =
    'w-full rounded-[14px] bg-[#F2F3F5] px-4 py-3 text-[15px] font-medium text-[#2B313D] outline-none transition-colors placeholder:font-normal placeholder:text-[#A4ABBA] focus:bg-[#EDEFF2]';

  return (
    <div className="mx-auto min-h-screen max-w-lg bg-white pb-16" style={{ letterSpacing: '-0.02em' }}>
      <MyDetailHeader title="자동응답 관리" />

      <div className="space-y-5 px-4 pt-2">
        <p className="px-1 text-[13px] leading-[1.7] text-[#8B95A1]">
          고객과 대화방이 열리면 인사말이 먼저 나가요. 고객이 처음 말을 걸면 아래 안내 한 줄만 자동으로 나가고,
          그다음부터는 사회자님이 직접 답장해 주세요. 새 고객과 채팅이 시작되거나 고객이 답장을 기다리면 푸시와 카카오 알림톡으로 알려 드려요(알림톡은 같은 방에서 10분에 한 번까지).
          자동응답은 응답률과 평균 응답시간에 영향을 주지 않아요.
        </p>

        {/* 자동 승인 */}
        <div>
          <MySectionTitle>섭외 요청이 오면</MySectionTitle>
          <div className={`${MY_CARD} p-5`}>
            <label className="flex items-start justify-between gap-3">
              <span className="min-w-0 flex-1">
                <span className="block text-[15px] font-bold text-[#2B313D]">자동 승인</span>
                <span className="mt-1 block text-[13px] leading-[1.7] text-[#8B95A1]">
                  켜 두면 새 요청을 수락하지 않아도 대화방이 바로 열리고 인사말이 나갑니다.
                  고객이 기다리지 않아도 되지만, 받을 수 없는 일정도 대화가 시작됩니다.
                </span>
              </span>
              <input
                type="checkbox"
                checked={autoApprove}
                onChange={(e) => setAutoApprove(e.target.checked)}
                className="mt-1 h-5 w-5 shrink-0 accent-[#3180F7]"
              />
            </label>
          </div>
        </div>

        {/* 고객 첫 말 — 사회자 대신 고정 안내 한 줄(방마다 한 번). 켜고 끄기 = persona.aiEnabled */}
        <div>
          <MySectionTitle>고객이 처음 말을 걸면</MySectionTitle>
          <div className={`${MY_CARD} p-5`}>
            <label className="flex items-start justify-between gap-3">
              <span className="min-w-0 flex-1">
                <span className="block text-[15px] font-bold text-[#2B313D]">자동 안내 한 줄 보내기</span>
                <span className="mt-1 block text-[13px] leading-[1.7] text-[#8B95A1]">
                  사회자님 대신 아래 한 줄만 보내요. 이미 직접 대화한 방이나 채팅방을 보고 계실 때는 보내지 않아요.
                </span>
              </span>
              {persona && (
                <input
                  type="checkbox"
                  checked={persona.aiEnabled}
                  onChange={(e) => setPersona({ ...persona, aiEnabled: e.target.checked })}
                  className="mt-1 h-5 w-5 shrink-0 accent-[#3180F7]"
                />
              )}
            </label>
            {!persona && personaError && (
              <div className="mt-3 flex items-center justify-between gap-3">
                <p className="text-[13px] leading-[1.7] text-[#8B95A1]">설정을 불러오지 못했어요.</p>
                <button
                  type="button"
                  onClick={loadPersona}
                  className="h-10 shrink-0 rounded-[12px] bg-[#F2F3F5] px-4 text-[14px] font-bold text-[#51535C]"
                >
                  다시 시도
                </button>
              </div>
            )}
            <div className="mt-4 rounded-[14px] rounded-tl-[4px] bg-[#F2F3F5] px-4 py-3 text-[14px] leading-[1.7] text-[#2B313D]">
              {FIRST_NOTICE}
            </div>
            <p className="mt-1.5 text-[12px] leading-[1.6] text-[#A4ABBA]">
              고객이 날짜와 시간·장소를 먼저 적어 보냈다면 &lsquo;{FIRST_NOTICE_SHORT}&rsquo;로 짧게 나가요.
            </p>
          </div>
        </div>

        {/* 인사말 */}
        <div>
          <MySectionTitle>첫 인사말</MySectionTitle>
          <div className={`${MY_CARD} p-5`}>
            <label className="mb-3 flex items-center justify-between">
              <span className="text-[15px] font-bold text-[#2B313D]">인사말 자동 발송</span>
              <input
                type="checkbox"
                checked={greetingEnabled}
                onChange={(e) => setGreetingEnabled(e.target.checked)}
                className="h-5 w-5 accent-[#3180F7]"
              />
            </label>
            <textarea
              value={greeting}
              onChange={(e) => setGreeting(e.target.value)}
              rows={7}
              placeholder={defaultGreeting}
              className={`${inputCls} resize-none leading-[1.7]`}
            />
            <div className="mt-2 flex items-center justify-between gap-2">
              <p className="text-[12px] text-[#A4ABBA]">비워 두면 위 기본 문구가 나갑니다</p>
              <RewriteButton tag="greeting" text={greeting} apply={setGreeting} />
              {defaultGreeting && greeting !== defaultGreeting && (
                <button
                  type="button"
                  onClick={() => setGreeting(defaultGreeting)}
                  className="shrink-0 text-[13px] font-bold text-[#3180F7]"
                >
                  기본 문구 넣기
                </button>
              )}
            </div>
          </div>
        </div>

        {/* 저장 — 하단 네비에 가리지 않도록 흐름 안에 둔다. 못 불러왔으면 저장 대신 다시 불러오기 */}
        {!loading && !mineLoaded && (
          <button
            type="button"
            onClick={loadMine}
            className="h-[52px] w-full rounded-[14px] bg-[#F2F4F6] text-[15px] font-bold text-[#4E5968] transition-colors active:scale-[0.99]"
          >
            설정을 불러오지 못했어요 · 다시 불러오기
          </button>
        )}
        <button
          type="button"
          onClick={save}
          disabled={saving || loading || !mineLoaded}
          className="h-[52px] w-full rounded-[14px] bg-[#3180F7] text-[15px] font-bold text-white transition-colors active:scale-[0.99] disabled:opacity-60"
        >
          {saving ? '저장 중...' : '저장하기'}
        </button>
      </div>
    </div>
  );
}
