// 백엔드 주소 단일 관리.
// 빌드/실행 시: --dart-define=BACKEND_URL=https://xxxx.lambda-url.ap-northeast-2.on.aws  (끝에 슬래시 없이)
// 지정하지 않으면 아래 기본값(로컬 개발용)을 사용.
const String kBackendUrl = String.fromEnvironment(
  'BACKEND_URL',
  defaultValue: 'http://172.21.21.229:3000',
);
const String kApiBase = '$kBackendUrl/api';

// 체험(데모) 계정. 값이 비어 있으면 로그인 화면에 "체험하기" 버튼이 나타나지 않습니다.
// 빌드 시: --dart-define=DEMO_EMAIL=... --dart-define=DEMO_PASSWORD=...
// 주의: 웹 번들에 그대로 포함되므로, 다른 곳에서 쓰지 않는 공개용 계정만 사용하세요.
const String kDemoEmail = String.fromEnvironment('DEMO_EMAIL');
const String kDemoPassword = String.fromEnvironment('DEMO_PASSWORD');
