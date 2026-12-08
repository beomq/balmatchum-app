# 첫 출시 Watch 제외

첫 출시는 검증되지 않은 Watch 동반 앱을 심사 대상에서 제외한다. 출시 후 업데이트에서
다시 포함한다. 모든 Runner 구성(Debug/Release/Profile 및 `-dev`)에 적용한다.

## 변경 경계

Runner의 Watch 타깃 의존성과 `Embed Watch Content`를 제거한다. Watch 타깃, 소스,
자산, xcconfig, Info.plist는 보존한다. iPhone의 `PhoneWatchBridge`와
`WatchSyncContract` 패키지는 걸음 읽기·인증 경계에도 쓰이므로 유지한다.
Watch 타깃 자체가 Runner의 빌드 그래프에 포함되는 것은 아니다.

Fastlane match와 타깃별 서명 설정, Dev/Prod export plist는 iPhone 프로파일만 요청한다.
기존 서명 secret과 저장된 Watch 프로파일은 변경하지 않는다. CI와 archive/IPA 검증기는
`Runner.app/Watch`가 있으면 실패한다. Watch·phone Swift 계약 테스트는 유지한다.

Dart 변경은 없다. `PhoneWatchBridgePlugin`은 `WCSession.isSupported()`일 때만
활성화하고, 전송은 활성화·페어링·Watch 앱 설치 조건을 모두 만족해야 한다.
로컬 저장과 HealthKit 걸음 읽기는 이 전송 조건과 독립적이다.
`/debug/watch`와 진단 화면은 기존처럼 `kDebugMode && appFlavor == 'dev'`에서만 노출된다.
출시 설정 화면에 숨길 Watch 기능 안내는 없다.

## 검증과 문제 확인

```sh
plutil -lint ios/Runner.xcodeproj/project.pbxproj
xcodebuild -list -project ios/Runner.xcodeproj
xcodebuild -project ios/Runner.xcodeproj -scheme Runner -configuration Release -showBuildSettings
fvm dart analyze --fatal-infos
fvm flutter test --no-pub
ruby tool/apple/verify_package_test.rb
```

Prod는 `Runner` scheme이며 flavor 인자를 사용하지 않는다. 로컬 무서명 컴파일은
외부 임시 xcconfig의 `ADMOB_IOS_APP_ID`를 `XCODE_XCCONFIG_FILE`로 전달하고
`fvm flutter build ios --release --no-codesign --no-pub`를 실행한다.
Release에는 AdMob 샘플 ID가 허용되지 않는다. 로컬 형식 검증용 값은 실제 광고 설정이나
운영 준비의 증거가 아니며 커밋하지 않는다.

빌드 후 `ls build/ios/iphoneos/Runner.app`와
`test ! -e build/ios/iphoneos/Runner.app/Watch`로 직접 확인한다.
실패하면 빌드 로그의 최초 오류 → Runner 의존성/복사 단계 → Fastlane 프로파일 목록 →
export plist → 패키지 검증기 순서로 확인한다. 실제 서명·업로드와 물리 Watch QA는 별도다.

## 이번 변경의 로컬 실행 근거

- Xcode 27.2 (27B52), 저장소 FVM SDK를 사용했다.
- 잠금 설치, pbxproj·Dev/Prod export plist의 `plutil -lint`, `xcodebuild -list`,
  Runner/Release `-showBuildSettings` 모두 종료 0이다. Watch 타깃은 목록에 남아 있다.
- Runner dependencies는 빈 배열이다. Debug, Debug-dev, Release, Release-dev,
  Profile, Profile-dev가 같은 Runner 타깃을 사용하므로 모두 Watch 연결이 없다.
- 외부 임시 xcconfig의 형식 검증용 AdMob ID로 Prod 무서명 빌드를 실행했다.
  `fvm flutter build ios --release --no-codesign --no-pub` 종료 0,
  `Runner.app` 167.6MB, Xcode 컴파일 63.3초다.
  패키지 목록에는 `Runner`, `Info.plist`, `Frameworks`, `Assets.car`와 플러그인
  리소스 번들이 있고 `Watch/`는 없다. 부재 검사도 종료 0이다.
- `fvm dart analyze --fatal-infos`: `No issues found!`, 종료 0.
- `fvm flutter test --no-pub --reporter expanded`: `+832: All tests passed!`, 종료 0.
- Apple Ruby 테스트 42개/375 assertions, 실패·오류·skip 0, 종료 0.
  패키지 검증기는 9개/59 assertions다. 기존 검증기에서 Watch 없는 fixture가
  `Watch/BalmatchumWatch.app/Info.plist not readable!`로 실패함을 먼저 확인했다.
  새 검증기는 Watch 없는 패키지를 허용하고 Watch가 섞이면 명시적으로 거부한다.
- 두 CI YAML 파싱과 Fastfile Ruby 문법 검사는 통과했다. Ruby/YAML 언어 서버가
  로컬에 없어 LSP 진단은 실행하지 못했고 실행 테스트·문법 검사로 확인했다.
- 서명 archive/export, 원격 CI, 물리 기기, 서버 통합 및 사용자 직접 확인은 실행하지 않았다.

## 출시 후 다시 포함하는 순서

1. 보존된 `BalmatchumWatch` 타깃을 실기기에서 검증한다.
2. `project.pbxproj`에 아래 네 객체와 Runner 연결을 복원한다. 이 변경 커밋의 역방향
   diff를 참고하되 이후 변경을 덮어쓰지 않는다.
   - `A92800000000000000000003`: Watch 제품 PBXBuildFile
   - `A92800000000000000000034`: Embed Watch Content PBXCopyFilesBuildPhase
   - `A92800000000000000000035`: Watch PBXContainerItemProxy
   - `A92800000000000000000036`: Runner → Watch PBXTargetDependency
3. Runner dependencies에 `36`, buildPhases의 Thin Binary 앞에 `34`를 연결한다.
4. Fastlane match의 Dev/Prod `.watchkitapp` ID와 Watch 타깃 프로파일 설정,
   두 export plist의 Watch provisioningProfiles 항목을 복원한다.
5. `apple-ci.yml`/`apple-upload.yml`의 watchOS 도구 검증을 복원하고, CI 및
   `tool/apple/verify_package.rb`/테스트를 Watch 포함 계약으로 함께 바꾼다.
   iPhone/Watch 식별자·동반 ID·버전·서명·HealthKit 사용 목적을 다시 검증한다.
6. Dev/Prod archive·IPA와 물리 iPhone/Watch 연결을 검증한 뒤 업데이트 출시를 판단한다.

과거 Watch 포함 빌드 증거는 `WATCH_ICON_QA.md`, `APPLE_ARCHIVE_CHECK_20260929.md`,
`APPLE_CI_PREP_20260929.md`, `APPLE_MATCH_BOOTSTRAP_20260929.md`에 남아 있다.
이 문서들의 과거 패키지 구성은 현재 첫 출시 계약이 아니다.
