/** @type {import('next').NextConfig} */
function getApiBaseUrl() {
  const raw = process.env.NEXT_PUBLIC_API_URL?.replace(/\/+$/, '');
  return raw?.replace(/\/api\/v1$/, '').replace(/\/api$/, '');
}

function oauthCompatibilityRedirects(provider) {
  const callback = `/auth/${provider}/callback`;
  return [
    { source: `/${provider}`, destination: callback, permanent: false },
    { source: `/${provider}/callback`, destination: callback, permanent: false },
    { source: `/callback/${provider}`, destination: callback, permanent: false },
    { source: `/auth/callback/${provider}`, destination: callback, permanent: false },
    { source: `/oauth/callback/${provider}`, destination: callback, permanent: false },
    { source: `/oauth2/callback/${provider}`, destination: callback, permanent: false },
    { source: `/login/${provider}/callback`, destination: callback, permanent: false },
    { source: `/login/oauth/${provider}/callback`, destination: callback, permanent: false },
    { source: `/login/oauth2/code/${provider}`, destination: callback, permanent: false },
    { source: `/users/auth/${provider}/callback`, destination: callback, permanent: false },
    { source: `/api/auth/${provider}/callback`, destination: callback, permanent: false },
  ];
}

const nextConfig = {
  compress: true,
  poweredByHeader: false,
  reactStrictMode: false,
  transpilePackages: ['@prettyful/types'],
  images: {
    domains: ['localhost', 'cdn.prettyful.co.kr', 'cdn.freetiful.co.kr', 'k.kakaocdn.net', 'lh3.googleusercontent.com', 'i.pravatar.cc', 'images.unsplash.com', 'picsum.photos', 'jnhwlzeyberhyv7s.public.blob.vercel-storage.com'],
    // Supabase Storage 공개 URL (프로젝트별 고유 서브도메인) 전부 허용
    remotePatterns: [
      { protocol: 'https', hostname: '*.supabase.co', pathname: '/storage/v1/object/public/**' },
    ],
    formats: ['image/avif', 'image/webp'],
    unoptimized: true,
    minimumCacheTTL: 2678400,
  },
  experimental: {
    optimizePackageImports: ['lucide-react'],
  },
  async headers() {
    // Universal Links(AASA) 는 개발/운영 무관하게 항상 application/json 으로 서빙해야 함.
    // 확장자가 없는 public 파일은 기본이 octet-stream 이라 iOS 가 도메인 연결을 거부한다.
    const wellKnown = [
      {
        source: '/.well-known/apple-app-site-association',
        headers: [
          { key: 'Content-Type', value: 'application/json' },
          { key: 'Cache-Control', value: 'public, max-age=3600' },
        ],
      },
      // 사회자용 양식 파일(행사기사 자료양식 — 문서에 '관계자 외 배포 금지') — 검색에 안 잡히게 · 받을 때 한글 이름 그대로(앱 웹뷰도 첨부로 알아본다)
      {
        source: '/forms/:file*',
        headers: [
          { key: 'X-Robots-Tag', value: 'noindex, nofollow, noarchive' },
          { key: 'Cache-Control', value: 'public, max-age=300' },
        ],
      },
      {
        source: '/forms/article-form-:id.hwp',
        headers: [
          { key: 'Content-Type', value: 'application/x-hwp' },
          { key: 'Content-Disposition', value: "attachment; filename=\"freetiful-article-form.hwp\"; filename*=UTF-8''%ED%94%84%EB%A6%AC%ED%8B%B0%ED%92%80_%ED%96%89%EC%82%AC%EA%B8%B0%EC%82%AC%20%EC%9E%90%EB%A3%8C%EC%96%91%EC%8B%9D.hwp" },
        ],
      },
    ];
    if (process.env.NODE_ENV !== 'production') return wellKnown;
    return [
      ...wellKnown,
      {
        source: '/:path*.js',
        headers: [
          { key: 'Cache-Control', value: 'public, max-age=31536000, immutable' },
        ],
      },
      {
        source: '/:path*.css',
        headers: [
          { key: 'Cache-Control', value: 'public, max-age=31536000, immutable' },
        ],
      },
    ];
  },
  async redirects() {
    return [
      { source: '/login', destination: '/main', permanent: false },
      { source: '/signin', destination: '/main', permanent: false },
      { source: '/sign-in', destination: '/main', permanent: false },
      { source: '/signup', destination: '/main', permanent: false },
      { source: '/sign-up', destination: '/main', permanent: false },
      { source: '/auth/kakao', destination: '/auth/kakao/callback', permanent: false },
      { source: '/auth/kakao/mobile/callback', destination: '/auth/kakao/mobile', permanent: false },
      { source: '/kakao/mobile', destination: '/auth/kakao/mobile', permanent: false },
      { source: '/kakao/mobile/callback', destination: '/auth/kakao/mobile', permanent: false },
      { source: '/oauth/kakao', destination: '/auth/kakao/callback', permanent: false },
      { source: '/oauth/kakao/callback', destination: '/auth/kakao/callback', permanent: false },
      { source: '/auth/naver', destination: '/auth/naver/callback', permanent: false },
      { source: '/auth/naver/mobile/callback', destination: '/auth/naver/mobile', permanent: false },
      { source: '/naver/mobile', destination: '/auth/naver/mobile', permanent: false },
      { source: '/naver/mobile/callback', destination: '/auth/naver/mobile', permanent: false },
      { source: '/oauth/naver', destination: '/auth/naver/callback', permanent: false },
      { source: '/oauth/naver/callback', destination: '/auth/naver/callback', permanent: false },
      ...oauthCompatibilityRedirects('kakao'),
      ...oauthCompatibilityRedirects('naver'),
      // (261225 사장 '안 쓰는 기능 소거') 지운 어드민 화면 — 즐겨찾기로 들어와도 어드민 홈으로
      {
        source: '/admin/:gone(partners|businesses|inquiries|wedding-mc-leads|banners|announcements|faqs|policies|referral-event|bookings|plan-templates|reception)/:rest*',
        destination: '/admin',
        permanent: false,
      },
    ];
  },
  async rewrites() {
    const apiUrl = getApiBaseUrl();
    if (!apiUrl) return [];
    return [
      {
        source: '/api/v1/:path*',
        destination: `${apiUrl}/api/v1/:path*`,
      },
      // 업로드된 이미지(프로 프로필 사진, 채팅 이미지 등)는 Railway 에서 서빙됨
      {
        source: '/uploads/:path*',
        destination: `${apiUrl}/uploads/:path*`,
      },
    ];
  },
};

module.exports = nextConfig;
