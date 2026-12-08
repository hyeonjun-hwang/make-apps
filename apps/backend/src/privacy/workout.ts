/**
 * workout(운동 기록) 앱 개인정보처리방침 HTML.
 * `.html` 파일 import 대신 TS 문자열로 둔다(vitest 호환).
 * 문의처·저장 국가는 wrangler.jsonc vars(PRIVACY_CONTACT_EMAIL, PRIVACY_DATA_REGION)에서 받는다.
 */

/** 값이 비어 있을 때 표시하는 안내 문구 */
export const PRIVACY_PLACEHOLDER = '(앱 주인이 입력해야 함)'

export const PRIVACY_EFFECTIVE_DATE = '2026-11-02'

export const escapeHtml = (value: string) =>
  value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;')

const orPlaceholder = (value: string | undefined) => {
  const v = value?.trim()
  return v ? escapeHtml(v) : `<span class="todo">${PRIVACY_PLACEHOLDER}</span>`
}

export type WorkoutPrivacyOptions = {
  contactEmail?: string
  dataRegion?: string
}

export const renderWorkoutPrivacyHtml = ({ contactEmail, dataRegion }: WorkoutPrivacyOptions) => {
  const email = contactEmail?.trim()
  const contact = email
    ? `<a href="mailto:${escapeHtml(email)}">${escapeHtml(email)}</a>`
    : orPlaceholder(email)
  const region = orPlaceholder(dataRegion)

  return `<!doctype html>
<html lang="ko">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>개인정보처리방침 - 운동 기록</title>
<style>
  body { font-family: -apple-system, BlinkMacSystemFont, "Apple SD Gothic Neo", "Noto Sans KR", sans-serif;
         max-width: 720px; margin: 0 auto; padding: 24px 16px 48px; line-height: 1.7; color: #1f2328; background: #fff; }
  h1 { font-size: 1.6rem; margin-bottom: 4px; }
  h2 { font-size: 1.15rem; margin-top: 32px; }
  table { border-collapse: collapse; width: 100%; }
  th, td { border: 1px solid #d0d7de; padding: 8px; text-align: left; vertical-align: top; }
  th { background: #f6f8fa; }
  .meta { color: #59636e; }
  .todo { color: #cf222e; font-weight: 600; }
  @media (prefers-color-scheme: dark) {
    body { color: #e6edf3; background: #0d1117; }
    th { background: #161b22; }
    th, td { border-color: #30363d; }
    .meta { color: #9198a1; }
  }
</style>
</head>
<body>
<h1>개인정보처리방침</h1>
<p class="meta">운동 기록 앱 · 시행일 ${PRIVACY_EFFECTIVE_DATE}</p>

<p>운동 기록 앱(이하 "앱")은 「개인정보 보호법」에 따라 이용자의 개인정보를 보호하고, 관련 고충을 빠르게 처리하기 위해 다음과 같이 개인정보처리방침을 둡니다.</p>

<h2>1. 수집하는 개인정보 항목</h2>
<ul>
  <li><strong>계정 정보</strong>: 이메일 주소, 비밀번호(복원할 수 없는 해시 값으로만 저장하며 원문은 저장하지 않습니다)</li>
  <li><strong>운동 기록</strong>: 운동 종목(직접 만든 종목 포함), 무게, 횟수, 운동 날짜, 메모</li>
  <li><strong>서비스 이용 과정에서 자동 생성되는 정보</strong>: 로그인 세션 정보, 기록의 생성·수정 시각</li>
</ul>

<h2>2. 수집·이용 목적</h2>
<ul>
  <li>회원 가입 및 로그인(본인 확인)</li>
  <li>운동 기록의 백업 및 여러 기기 간 동기화</li>
</ul>
<p>위 목적 외의 용도(광고, 마케팅, 분석 판매 등)로는 이용하지 않습니다.</p>

<h2>3. 보유 및 이용 기간</h2>
<p>회원 탈퇴(계정 삭제) 시까지 보관하며, 계정을 삭제하면 계정 정보와 모든 운동 기록을 <strong>지체 없이 즉시 삭제</strong>합니다. 계정 삭제는 앱 안의 <strong>설정 &gt; 계정 삭제</strong>에서 직접 할 수 있습니다.</p>

<h2>4. 개인정보의 제3자 제공</h2>
<p>앱은 이용자의 개인정보를 제3자에게 제공하지 않습니다. 다만 법령에 따라 요구되는 경우는 예외로 합니다.</p>

<h2>5. 개인정보 처리 위탁 및 국외 이전</h2>
<p>앱은 서비스 운영을 위해 아래와 같이 개인정보 처리 업무를 위탁하며, 이 과정에서 개인정보가 국외에 저장·처리됩니다.</p>
<table>
  <tr><th>수탁자</th><th>위탁 업무</th><th>이전되는 항목</th><th>저장 국가</th></tr>
  <tr><td>Neon Inc.</td><td>데이터베이스 및 로그인(인증) 서비스</td><td>1항의 모든 항목</td><td>${region}</td></tr>
  <tr><td>Cloudflare Inc.</td><td>서버 실행(요청 처리)</td><td>요청 처리 중 전달되는 1항의 항목(저장하지 않음)</td><td>이용자와 가까운 Cloudflare 데이터센터</td></tr>
</table>
<p>이전 시기 및 방법: 서비스 이용 시 암호화된 네트워크(HTTPS)를 통해 전송됩니다. 보유 기간: 3항과 같습니다. 국외 이전을 원하지 않으면 회원 가입을 하지 않거나 계정을 삭제할 수 있으며, 이 경우 동기화 서비스를 이용할 수 없습니다.</p>

<h2>6. 이용자의 권리와 행사 방법</h2>
<ul>
  <li>이용자는 언제든지 자신의 개인정보를 열람·정정·삭제하거나 처리 정지를 요구할 수 있습니다.</li>
  <li>운동 기록은 앱에서 직접 확인·수정·삭제할 수 있고, 계정과 모든 데이터는 <strong>설정 &gt; 계정 삭제</strong>로 즉시 삭제할 수 있습니다.</li>
  <li>그 밖의 요청은 아래 문의처로 연락하면 지체 없이 처리합니다.</li>
</ul>

<h2>7. 개인정보의 안전성 확보 조치</h2>
<ul>
  <li>비밀번호는 해시 값으로만 저장합니다.</li>
  <li>모든 통신은 HTTPS로 암호화합니다.</li>
  <li>각 이용자는 자신의 기록에만 접근할 수 있도록 서버에서 확인합니다.</li>
</ul>

<h2>8. 개인정보 보호책임자 및 문의처</h2>
<p>개인정보 관련 문의, 불만 처리, 피해 구제 요청은 아래로 연락해 주세요.</p>
<p>이메일: ${contact}</p>
<p>개인정보 침해에 대한 신고나 상담이 필요하면 개인정보침해신고센터(국번 없이 118, privacy.kisa.or.kr) 또는 개인정보분쟁조정위원회(1833-6972, www.kopico.go.kr)에 문의할 수 있습니다.</p>

<h2>9. 개인정보처리방침의 변경</h2>
<p>이 방침의 내용이 바뀌면 시행 7일 전부터 이 페이지와 앱을 통해 알립니다.</p>
<p class="meta">시행일: ${PRIVACY_EFFECTIVE_DATE}</p>
</body>
</html>
`
}
