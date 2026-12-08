# 개발 서버 통합 검증

개발 사용자와 경제 수치는 운영 계정·정책이 아닌 일회용 검증 fixture다.
서버의 `docs/DEV_TEST_USER.md`, `docs/PRODUCT_API.md`를 따른다.

## 네이티브 실행

1. 서버에서 `bin/dev_product_harness.dart --mode=development`를 실행한다.
2. 출력된 비공개 `session.json`을 Dev 앱의 Application Support에
   `dev-test-session.json` 이름으로 복사한다. 파일 권한은 0600으로 유지한다.
3. 다음 명령을 순서대로 실행한다. 각 테스트는 별도 앱 프로세스로 실행된다.

하네스 버전과 재현 명령은 [통합 테스트 지원 문서](../integration_test/support/README.md)를
따른다.

첫 테스트는 새로운 서버 DB가 필요하다. 센서 입력만 5,000걸음으로 주입하고,
`--no-uninstall`로 테스트 종료 시 앱과 저장 데이터 삭제를 막는다.
실제 인증·HTTP·기기 저장·라우터·화면 버튼을 사용한다. 5,000걸음의 무료 보상
50P는 운영 보상 원장에 수령하고, 별도 fixture 시작 잔액 10P로 cloudy 배경을
3P에 구매·적용한다. 두 번째 테스트는 세션 가져오기 파일이 없어도 보안 저장소의
인증과 서버의 fixture 잔액 7P·운영 잔액 50P·적용 배경을 복원하는지 검사한다.
기존 Dev 온보딩이 있으면 유지하고, 없으면 테스트 친구를 생성한다.

실제 HealthKit 측정, 물리 Watch, 운영 경제 정책은 이 테스트의 검증 대상이 아니다.
실패하면 서버 프로세스 → 세션 유효성 → 앱 연결 오류 → 서버 기록 순서로 확인한다.
토큰을 로그나 Git에 넣지 않는다.

## 첫 출시 iOS 빌드

```sh
fvm flutter build ios --simulator --debug --flavor dev -d <simulator-id>
```

첫 출시에서는 Runner가 Watch 타깃을 빌드하거나 포함하지 않는다.
보존된 Watch 타깃 때문에 Flutter가 `Watch companion app found.`를 출력할 수 있지만,
이 로그는 Watch 포함 여부의 증거가 아니다. 실제 Runner.app에 `Watch/`가 없어야 한다.
공유 Swift 패키지와 재활성화 절차는 [첫 출시 Watch 제외](WATCH_FIRST_RELEASE.md)를 따른다.
