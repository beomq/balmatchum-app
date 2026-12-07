# ASC 읽기 전용 및 match staging 검증

## ASC 실제 조회

2026-09-29 API key `92H5A2KQDS`, issuer `2da40195-da6d-460f-98b2-11ce9390c5f5`로 직접 HTTPS GET 조회했다. Node 표준 crypto ES256/P1363 서명, 120초 JWT, 요청별 GET scope를 사용했다. p8와 JWT는 메모리에서만 소비했고 출력·파일·argv에 넣지 않았다. redirect는 거절하고 pagination은 동일 ASC origin만 허용했다.

| 조회 | 결과 |
| --- | --- |
| `/v1/apps?filter[bundleId]=com.beomq.balmatchum,com.beomq.balmatchum.dev&limit=200` | HTTP 200, 1페이지, 앱 2개, next 없음 |
| `/v1/apps/6816329763/betaGroups?limit=200` | HTTP 200, 1페이지, groups 0, next 없음 |
| `/v1/apps/6816329577/betaGroups?limit=200` | HTTP 200, 1페이지, groups 0, next 없음 |
| `/v1/certificates?filter[certificateType]=DISTRIBUTION&limit=200` | HTTP 200, 1페이지, 기존 배포 인증서 1개 |

- Dev: `6816329763`, `발맞춤 Dev`, `com.beomq.balmatchum.dev`.
- Prod: `6816329577`, `발맞춤`, `com.beomq.balmatchum`.
- 기존 Distribution certificate ID: `848N8ZSD6A`, SHA-1 `854F9BAF7FF80F154488723861262200C0F9960D`로 기존 로컬 신원과 일치.

공식 BetaGroup.Attributes 스키마에 `isInternalGroup`, `hasAccessToAllBuilds`, `publicLinkEnabled` 등이 있다. 이번에는 그룹 객체 자체가 없으므로 자동 배포 속성을 false라고 꾸미지 않는다. **현재 Dev/Prod 모두 내부·외부 그룹이 없고, 자동 전달할 내부 그룹도 없다.** 이후 그룹 생성·정책 변경 가능성이 있어 업로드 직전에도 전체 페이지를 다시 확인해야 한다. 조회 성공은 업로드 권한이나 App Store 처리 성공까지 증명하지 않는다. POST/PATCH/업로드는 실행하지 않았다.

## match bootstrap 로컬 준비

원래 checkout에 `tool/apple/prepare_match_staging.rb`만 추가했다. integration worktree와 다른 담당자의 workflow는 수정하지 않았다. 도구는 git/network 명령이 없으며 기존 자료만 사용한다.

- `p12-password.txt`, `match-password.txt` 권한 0600 확인. 비밀번호 내용은 출력하지 않았고 argv로 전달하지 않았다.
- 원본 p12를 openssl의 stdin password로 읽어 키와 인증서를 프로세스 메모리에서 대조했다.
- match가 별도 p12 password 없이 import할 수 있도록 제한된 임시 공간에서 p12를 정규화한 뒤 match v2 암호화했다. 기존 키·인증서를 재사용하며 발급·revoke 없음.
- 파일/디렉터리는 umask 077. 평문은 제한된 temp에서만 잠시 존재하고 복호화 검증 temp는 삭제됐다. 남은 staging의 6파일은 모두 암호화돼 있다.
- fastlane 2.228.0의 실제 Match::Encryption::OpenSSL로 암호화/복호화. 6파일 모두 roundtrip byte equality 통과.
- 복호화한 PKCS12를 OpenSSL로 parse/import해 private key와 certificate 일치 및 기존 지문을 확인했다. **새 임시 macOS keychain import까지 실행한 것은 아니다.** 실제 기존 신원의 macOS 서명 증거는 앞선 Dev/Prod archive 검증이다. hosted match readonly/keychain 설치 검증은 게시 승인 이후 남아 있다.
- `ruby -c` 종료 0, 준비 도구 실행 종료 0. Ruby LSP는 미설치이며 추가 설치하지 않았다.

암호화 staging 경로:
`/var/folders/3r/x0sqsx_d3012q12cpbyzhbp80000gn/T/balmatchum-match-encrypted-20260929-8251-f5l6ij`

## 승인받을 정확한 원격 write

대상은 기존 private `beomq/balmatchum-signing`, 기본 main 브랜치다. 아래 **암호화된 6파일만** 초기 게시하는 별도 승인이 필요하며 아직 git init/commit/push하지 않았다.

| 공개 경로명 | 암호화 파일 SHA-256 |
| --- | --- |
| `certs/distribution/848N8ZSD6A.cer` | `1933774dac790385392e245550a5dec11a2c5ffdee22ba1f9777b413410723b8` |
| `certs/distribution/848N8ZSD6A.p12` | `891a626d0a53e6bf41e853377dcf49ba4fec0577130b836e69195b2a897b7773` |
| `profiles/appstore/AppStore_com.beomq.balmatchum.mobileprovision` | `466a14d9a0bb049933b48ee702c9bd615eb4c3c69e14fa8f939a80a0cc175767` |
| `profiles/appstore/AppStore_com.beomq.balmatchum.watchkitapp.mobileprovision` | `455b43439980fabc57c20f4c69a3674b716faf31588e6cc273748c83a5500f2f` |
| `profiles/appstore/AppStore_com.beomq.balmatchum.dev.mobileprovision` | `8180d8504095dadeeea21bcc4d63f80c168d2d18fd75b5fab08418a8293ff1ac` |
| `profiles/appstore/AppStore_com.beomq.balmatchum.dev.watchkitapp.mobileprovision` | `6c8f5db930859d325cba3b89993f199479d63133824505cc5c0e009e7b449fef` |

게시 전 권한·위 hash·암호화 형식을 확인한다. 암호 파일은 게시하지 않는다. GitHub staging의 기존 MATCH_PASSWORD와 새 로컬 파일 값의 동일성은 비밀을 조회하지 않아 미확인이다. 승인된 secret 동기화 또는 CI readonly decrypt 검증이 필요하다. MATCH_GIT_PRIVATE_KEY의 저장소 접근도 CI에서 확인해야 한다. 직접 p12 Secrets 대안은 추가하지 않는다.

게시 승인 후 `match(type: appstore, readonly: true, git_branch: main, team_id: Q4E6NKD9VN)`로 정확한 환경의 iOS/watch 두 ID를 가져와 임시 keychain 설치를 검증한다. 기존 프로파일 이름을 보존했으므로 기존 Dev/Prod archive 설정을 유지한다. match가 새 인증서/프로파일을 생성하거나 갱신하지 않도록 readonly를 고정한다.

## 공식 근거

- https://developer.apple.com/documentation/appstoreconnectapi/generating-tokens-for-api-requests
- https://developer.apple.com/documentation/appstoreconnectapi/betagroup/attributes-data.dictionary
- https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/
- https://docs.fastlane.tools/actions/match/

최종 판정: ASC 실제 앱·그룹 확인 완료, 현재 자동 배포 그룹 없음. match 로컬 암호화 및 복호화/PKCS12 검증 완료. signing 저장소 게시·hosted match 설치·업로드는 미실행이며 리드의 정확한 대상 승인 이후 진행한다.
