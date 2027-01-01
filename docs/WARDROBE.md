# 꾸미기(옷장): 아이템 · 세트 · 매달 구독 선물

서버 계약은 서버 저장소 `docs/WARDROBE_API.md`. 가격, 보유, 입을 수 있는지, 세트 완성 여부는 모두 서버가 정하고 앱은 그대로 그린다. 디자인 근거는 `~/dori/balmatchum-art/wardrobe-design/DESIGN.md`(마지막 '주인님 결정' 절이 우선).

## 화면 (`lib/features/wardrobe/wardrobe_screen.dart`)
- 위: 미리보기(배경 + 입은 강아지 + 보유 포인트). 세트가 완성되면 `<세트> 완성` 띠와 세트 효과. 입어 보는 중이면 `입어 보는 중` 표시와 `입은 옷으로 돌아가기`.
- `지금 입은 것`: 칸(머리·몸·발)마다 한 줄, 세트 표시 또는 `색 다름`, 벗기기. 세트 완성이면 `세트 한 번에 벗기기`.
- 세트에 가까우면 `<세트>까지 N개 남았어요` 안내(옷이 다 맞고 배경만 다르면 배경 안내).
- 탭: 세트(처음) / 아이템 / 배경.
  - 세트 카드: 내 강아지가 고른 색 세트를 입고 세트 배경 위에 선 그림(효과는 정지 프레임), `SET · 이름` 또는 `구독자 선물 · 이름` 띠, 색 동그라미, 들어 있는 것과 `보유`, 따로 산 값(취소선) · 20% 할인 · 낼 값, `입어 보기`와 한 개의 주 버튼(사기 / 세트로 입히기 / 세트 한 번에 벗기기 / 구독하고 받기 / 선물 받기 / 곧 입을 수 있어요).
  - 아이템 카드: 그 색을 입은 강아지, 색 동그라미(이 견종이 입을 수 없는 색은 흐리게), `입어 보기`, 사기(150P) / 입히기 / 벗기기 / 세트로만 받아요 / 곧 입을 수 있어요.
  - 배경: 누르면 입어 보기, 사기(100P) / 고르기.
- 입어 보기는 누구나 할 수 있고 서버를 부르지 않는다. 입어 보면 미리보기가 보이도록 맨 위로 스크롤한다. 사는 것은 확인 창을 거친다.

## 그림 (`assets/wardrobe/`)
- 원본은 기존 `export_monthly.py`로 별도 폴더에 내보낸다. 새 `catalog.json`을 앱에 반영하고 `wardrobe_art.dart`의 표를 맞춘다. 원본은 앱에 함께 넣지 않는다.
- 앱 루트에서 `uv run tool/pack_wardrobe.py <내보낸 폴더>/assets/wardrobe/items`를 실행한다. 여러 색이 있는 옷은 `<아이템>/<색>/<견종>.png` 또는 `.webp`를 읽어 색마다 같은 범위를 자르고 카탈로그 순으로 가로로 붙인다. `colours/<아이템>.<견종>.webp`와 원래 위치·색 순서를 담은 `colours/index.json`을 함께 커밋한다. 모든 색을 원래 크기로 복원해 RGBA가 같은지 확인한 뒤에만 쓴다. 앱을 빌드할 때는 Python이 필요 없다.
- 한 색인 조끼 `items/vest/classic/<견종>.webp`와 `items/<아이템>/{cut,fur,over}/<견종>.webp`는 묶지 않는다. 새로 생긴 별도 그림 폴더는 `pubspec.yaml`에 더한다. 배경은 `backgrounds/<id>.png`, 효과 설정은 `effects/presets.json`이다.
- `fvm flutter test test/features/wardrobe`로 카탈로그와 색 순서, 그림 경로, 겹침과 갈아입기를 확인한다.
- 30견종 모두 모든 아이템을 겹쳐 입는다(조끼만 닥스훈트·시추). 강아지 전체에 구운 패딩 그림은 더 쓰지 않는다. 다른 견종의 그림을 빌려 쓰지 않는다.
- 매달 선물 세트(2026-11 단풍, 2027-03~10 봄 벚꽃·봄 소풍·어린이날·장마·여름 바다·수박·추석·핼러윈) 그림은 앱에 미리 실리고, 보여줄지는 서버가 그 달 1일 0시(KST)에 정한다.

## 그리기 (`dog_sprite.dart`, `wardrobe_art.dart`)
원본 강아지 → 입은 아이템의 `cut`을 모두 지움(`BlendMode.dstOut`) → 발 → 머리 털 고리 → 몸 → 머리 → 모든 `over` 털. 고른 색은 강아지의 원래 캔버스에 먼저 복원한 뒤 다른 레이어와 똑같이 `FilterQuality.none`으로 contain 맞춤한다. 잘라낸 부분만 따로 축소하면 픽셀 경계에서 반올림이 달라진다. 그림이 다 풀리기 전에는 같은 강아지의 직전 착장을 유지하고, 첫 로드라면 원본 강아지를 보여 준다.

## 효과 (`set_effect.dart`)
`presets.json`의 falling / rising / burst / sparkle을 768×512, 48프레임 12fps로 그린다. 기기 '동작 줄이기'면 불꽃 없는 정지 프레임, 화면이 가려지면(TickerMode) 멈춘다. 상점 카드는 정지 프레임만.

## 실제 서버로 걸어 보기 (iOS 시뮬레이터)
`integration_test/wardrobe_server_test.dart`. 로컬 서버(일회용 DB `balmatchum_dev_test`)와 개발 가상 사용자 세션(서버 `docs/DEV_TEST_USER.md`)이 필요하다. 세션 JSON을 앱 컨테이너의 `Library/Application Support/dev-test-session.json`에 넣고(가져오면 지워짐) 실행한다.

```sh
XCODE_XCCONFIG_FILE=ios/Flutter/AdMobTest.xcconfig RUN_TMP=<임시 폴더> fvm flutter drive \
  --driver=test_driver/records_driver.dart --target=integration_test/wardrobe_server_test.dart \
  -d <시뮬레이터 id> --flavor dev --dart-define=SERVER_URL=http://localhost:8080/ \
  --dart-define=WARDROBE_PHASE=buy   # 구독을 끝낸 뒤 다시 WARDROBE_PHASE=kept
```
`buy`는 그 계정이 말티즈, 1,000P, 구독 중이고 이달 선물이 크리스마스 세트일 때의 흐름(아이템 사기 → 세트 320P → 세트로 입히기 → 선물 받기)이다. `kept`는 구독이 끝난 뒤 받은 선물을 입는다.
