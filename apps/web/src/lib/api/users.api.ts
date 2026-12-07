import { apiClient } from './client';
import type { User } from '@prettyful/types';

const BASE = '/api/v1/users';

export type NotificationSettings = {
  chatPush: boolean;
  bookingPush: boolean;
  paymentPush: boolean;
  reviewPush: boolean;
  systemPush: boolean;
  marketingPush: boolean;
  marketingSms: boolean;
  marketingEmail: boolean;
};

export type ReferralEventStatus = {
  campaignKey: string;
  referralCode: string;
  referralCount: number;
  requiredReferrals: number;
  totalRewardAmount: number;
  stepRewardAmount: number;
  completedRewardAmount: number;
  claimedRewardAmount: number;
  availableRewardAmount: number;
  claimEligible: boolean;
  hasEnteredReferralCode: boolean;
  enteredReferralCode: string | null;
  inviterName: string | null;
  claim: {
    id: string;
    bankName: string;
    accountHolder: string;
    accountNumber: string;
    status: string;
    adminNote?: string | null;
    submittedAt: string;
  } | null;
  milestones: Array<{
    step: number;
    rewardAmount: number;
    completed: boolean;
    eligible: boolean;
    claimed: boolean;
    label: string;
  }>;
};

/* 같은 번호로 쓰던 비회원 계정 합치기(261207) */
export type MergeGuestSummary = {
  name: string;
  phone: string | null;
  createdAt: string;
  counts: { requests: number; chats: number; quotations: number; payments: number };
};
export type MergeGuestCheck = { eligible: true; guest: MergeGuestSummary } | { eligible: false; reason: string };
export type MergeGuestResult = {
  merged: true;
  phoneMoved: boolean;
  moved: { requests: number; chats: number; quotations: number; payments: number };
  user: User;
};

export const usersApi = {
  getProfile: () =>
    apiClient.get<User & { proProfile?: any; businessProfile?: any }>(`${BASE}/profile`).then((r) => r.data),

  updateProfile: (data: { name?: string; phone?: string; profileImageUrl?: string; profileImageDataUrl?: string }) =>
    apiClient.put<User>(`${BASE}/profile`, data).then((r) => r.data),

  uploadProfileImage: (file: File) => {
    const form = new FormData();
    form.append('file', file);
    return apiClient
      .post<{ profileImageUrl: string }>(`${BASE}/profile/image`, form, {
        headers: { 'Content-Type': 'multipart/form-data' },
      })
      .then((r) => r.data);
  },

  getNotificationSettings: () =>
    apiClient.get<NotificationSettings>(`${BASE}/notification-settings`).then((r) => r.data),

  updateNotificationSettings: (data: Partial<NotificationSettings>) =>
    apiClient.put<NotificationSettings>(`${BASE}/notification-settings`, data).then((r) => r.data),

  deleteAccount: () =>
    apiClient.post(`${BASE}/delete-account`).then((r) => r.data),

  getReferralEventStatus: () =>
    apiClient.get<ReferralEventStatus>(`${BASE}/referral-event`).then((r) => r.data),

  applyReferralEventCode: (code: string) =>
    apiClient.post<ReferralEventStatus>(`${BASE}/referral-event/code`, { code }).then((r) => r.data),

  claimReferralEventReward: (step: number) =>
    apiClient.post<ReferralEventStatus>(`${BASE}/referral-event/rewards/${step}/claim`).then((r) => r.data),

  submitReferralEventClaim: (data: { bankName: string; accountHolder: string; accountNumber: string }) =>
    apiClient.post<ReferralEventStatus>(`${BASE}/referral-event/claim`, data).then((r) => r.data),

  mergeGuestCheck: (guestToken: string) =>
    apiClient.post<MergeGuestCheck>(`${BASE}/me/merge-guest/check`, { guestToken }).then((r) => r.data),

  mergeGuest: (guestToken: string) =>
    apiClient.post<MergeGuestResult>(`${BASE}/me/merge-guest`, { guestToken }).then((r) => r.data),

  mergeGuestPhoneCandidate: (phone: string) =>
    apiClient.post<{ candidate: boolean; phone: string | null }>(`${BASE}/me/merge-guest/phone`, { phone }).then((r) => r.data),

  mergeGuestPhoneSend: (phone: string) =>
    apiClient.post<{ sent: true; phone: string | null; expiresIn: number }>(`${BASE}/me/merge-guest/phone/send`, { phone }).then((r) => r.data),

  mergeGuestPhoneVerify: (phone: string, code: string) =>
    apiClient.post<MergeGuestResult>(`${BASE}/me/merge-guest/phone/verify`, { phone, code }).then((r) => r.data),
};
