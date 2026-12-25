// 개발용 프로그램(--seed)이 문서가 열리기 전에 넣는 가짜 로그인 — 이 컴퓨터의 개발 서버에서만, 한 번만
(function () {
  if (location.origin !== 'http://localhost:3350' || localStorage.getItem('ft-seeded')) return;
  var user = { id: 'u-coo', role: 'admin', name: '박시험', phone: null, email: 'coo@example.com', profileImageUrl: null, referralCode: 'MOCK', isActive: true, createdAt: new Date().toISOString() };
  localStorage.setItem('prettyful-auth', JSON.stringify({ state: { user: user, accessToken: 'mock-coo', refreshToken: 'mock-coo' }, version: 0 }));
  localStorage.setItem('ft-seeded', '1');
})();
