# [Dots] 식물·그로우라이트 조도계: 레드팀 검증 및 2주 iOS MVP

- 범위: 1번 트랙만. 미국 영어 우선, 글로벌 iOS 배포를 고려한다. iOS 17+ SwiftUI. 2주 목표는 실기기 검증을 거친 TestFlight 후보이며 App Store 승인이나 매출을 뜻하지 않는다.
- [원본 리서치 §1](https://app.notion.com/p/425aa358f1af8118b558f24dcd9ec6c5) · [아이디어 백로그](https://app.notion.com/p/425aa358f1af811cab04e03fc965d746) · [핸드오프](https://app.notion.com/p/425aa358f1af81f3ab03fbfe3e5024be)
- 이 PR은 시작점이다. 스캐폴딩에서 작동하는 범위는 README 참조. 실시간 카메라 계측, 정확도 또는 App Store 결제 승인 완료를 의미하지 않는다.

## 1. 제품 판단: 구독 불만보다 “값을 믿어도 되는가”를 먼저 해결

**첫 사용자:** 실내 식물 키우는 취미 사용자. 램프를 옮기거나 밝기를 바꾼 직후 잎 높이에서 과한 빛/부족한 빛을 비교한다. 생산·상업 재배의 계측기 대체가 아니다.

| 검증할 가설 | 반대 증거/실패 경로 | 결정 |
|---|---|---|
| 유료 앱에 결제 피로가 있다 | 리서치의 Photone 결제 불만 29/58은 저평점 표본이며 전체 고객 비율·지불의사·검색량이 아니다. Photone은 구독 외 광원별 소유 옵션도 있다. | 무료 측정으로 먼저 신뢰 형성. 판매 주장은 하지 않는다. |
| 종이 한 장으로 쓸 만한 절대값을 얻는다 | 카메라·렌즈·종이·AE·광원 SPD·입사각이 달라지면 Lux와 PPFD에 서로 다른 체계 오차가 생긴다. | 캘리브레이션이 검증된 조합만 절대값 표시. 실패하면 수동 계산과 같은 세팅에서의 상대 비교만 제공한다. |
| US $6.99가 매력 있다 | Photone 일부 개별 광원 영구 해제가 더 저렴하다. 1회성 지급 모델은 고객지원과 OS/기기 유지비를 계속 부담한다. | 지원하는 광원을 한 번에 해제. 인앱 가격·무료 범위를 먼저 보여 주고, 무료 사용 뒤에만 판매 제안. |
| App Store에 단순 유틸로 진입 가능하다 | 최소 기능·유사 앱, 허위 센서/부정확한 메타데이터, 결제 미완성으로 리젝 가능. | 잎 높이 비교, 측정 신뢰 상태, 프로필/로컬 히스토리를 실제 작동하는 흐름으로 완성한 다음 제출. |

**패키지:** 무료 = 앱에서 검증된 기본 주광 프리셋 Lux/PPFD 또는 명시된 수동 입력, 보정/가이드/권한 거부 경로. Pro = 출시 시 검증된 광원 프리셋 전체 + 예상 DLI + 위치별 로컬 기록, US **$6.99 일회성** 가설. 사용자가 구매 전에 자기 조명에 맞는 프리셋이 있는지 볼 수 있다. 검증 광원 수가 부족하면 “all lights”라고 하지 말고 해당 기능/결제를 출시 보류한다. 무료 측정 결과를 처음부터 paywall로 가리지 않는다. 홈 위젯, iCloud, 백그라운드 측정·실측 DLI, 범용 LED 변환, 전문 재배 처방은 제외.

## 2. 측정과 수식

### 2.1 AVFoundation: 입사광 추정은 모델이 아니라 측정 구성 전체의 보정

ISO = (S), 실제 노출 시간(초) = (t), 실제 조리개 f-number = (N). 동일 물리 렌즈·포맷·노출 정책·디퓨저에서 안정화된 자동 노출을 써서 다음과 같이 모델링한다.

```text
q = N² / (S × t)
EV100 = log2(100 × q)
E_lux_est = C_profile × q
C_profile = median(E_lux_reference / q) across calibrated levels
```

(C)는 iPhone의 보편 상수나 ISO 2720의 카탈로그 상수가 아니다. 센서, 렌즈, 측정 기하, 종이 투과, 카메라가 선택하는 밝기 목표의 효과를 합친 **경험적** 값이다. 디퓨저가 포함된 (C)에 종이 보정 배율을 별도로 곱하지 않는다. 기기 × 전면/후면 물리 렌즈 × 해상도/센서 포맷 및 FPS × 디퓨저 규격 × 노출 정책 버전으로 프로필을 구분한다. 사용자가 보정하지 않은 새 카메라/OS 조합에 기존 (C)를 이식하지 않는다.

- 고정 물리 렌즈를 우선 사용한다. 가상 멀티 카메라, 자동 렌즈 스위치·줌·저조도/동적 노출 정책 변화를 피하거나 감지하면 샘플을 폐기한다. 노출값은 `AVCaptureDevice.iso`, `exposureDuration`, `lensAperture`; 카메라 프레임의 정밀 메타데이터와 같은 것으로 가정하지 않고, AE 안정화 후 캡처 시계에 함께 스냅샷한다. 완전히 덮은 렌즈의 AE 동작은 실기기에서 확인한다.
- 각 비교 지점에서 AE가 멈춘 후 1초 이상 다수 표본을 취하고 중앙값을 사용한다. 실제 노출 제한, 프레임 과다 포화/암부, 손 떨림, 노출 변화, PWM 의심 변동, 레인지 밖 값에서 ‘측정 불가/다시 시도’를 표시한다. 프레임을 일시 분석할 수 있으나 이미지·동영상은 저장하거나 전송하지 않는다.
- ‘수동 입력’, ‘상대 비교’, ‘카메라 추정’은 화면과 기록에 구분한다. 알고 있는 Lux 수치를 직접 입력할 때만 수동 절대값이다. 상대 비교는 동일 광원·폰·디퓨저·각도에서만 제공하며 Lux/PPFD 단위를 붙이지 않는다. 소수점 과다 표시를 피한다.
- 참고: [AVFoundation AVCaptureDevice](https://developer.apple.com/documentation/avfoundation/avcapturedevice), [ISO 2720 입사/반사 노출계](https://www.iso.org/standard/7690.html). 공개 주변광 센서 API나 사진 EXIF의 밝기값을 직접 Lux 센서로 취급하지 않는다.

### 2.2 광원별 Lux → PPFD → DLI

```text
PPFD_est [µmol·m⁻²·s⁻¹] = E_lux × k_source
DLI_projected [mol·m⁻²·day⁻¹] = PPFD_est × lit_hours × 0.0036
DLI_sampled = 10⁻⁶ × Σ(PPFD_i × Δt_i_seconds)    # 출시 범위 밖
```

- (k_{source})의 단위는 µmol·m⁻²·s⁻¹/lx. [Apogee 예시](https://www.apogeeinstruments.com/conversion-ppfd-to-lux/): 주광 0.0185, 냉백색 형광 0.0135, HPS 0.0122, 메탈할라이드 0.0141. 이는 예시이며 현대 LED의 만능 계수가 아니다. LED는 실측 광원표 또는 원 제조사의 해당 모델 SPD를 사용하고 모델·버전·조건·출처를 저장한다. 색온도가 같아도 SPD는 다르다. 적색/청색 특수광, 혼합, 미상은 검증 전 PPFD 숨김.
- SPD 기반 계수는 광합성 파장대(400–700 nm) 광자수 적분을 인간 명소시 조도 적분으로 나눈다. `k = [1e6/(N_A·h·c) × ∫400–700nm λ·Eλ dλ] / [683 × ∫ V(λ)·Eλ dλ]`; 광자 에너지 식의 λ는 m로 변환하고 적분의 파장 그리드·단위를 일치시킨다. 분모는 [CIE 명소시 V(λ)](https://cie.co.at/datatable/cie-spectral-luminous-efficiency-photopic-vision)의 커버리지를 쓴다.
- 예시: 주광 예시의 k는 1/54 µmol·m⁻²·s⁻¹/lx (반올림 0.0185)로 정의하고 Lux에 곱한다. 주광 5,400 lx → 100 µmol·m⁻²·s⁻¹ → 12시간 같은 조도 가정 시 4.32 mol·m⁻²·day⁻¹. 250 PPFD × 16시간 → 14.4. 앰비언트가 변화하는 창가 값은 1회 측정 × 시간으로 대표되지 않는다. “Projected DLI · assumes constant light”와 사용자가 입력한 시간을 표시한다. [DLI/PPFD 변환](https://www.apogeeinstruments.com/conversion-instantaneous-ppfd-to-integrated-ppfd/).
- MVP 테스트: 단위/계수/반올림, 0·음수·NaN/∞·24초과 시간 등 경계, unknown source, 보정 없는 카메라 경로. 기록에는 원 Lux, 추정 PPFD, 시간, 예상 DLI, 광원/보정 프로필 버전, 위치, 시간, 데이터 유형을 둔다. 수정 시 원 측정과 추정 근거를 섞지 않는다.
- **MVP 기록 범위:** 수동 Lux 입력만 영구 저장한다. 카메라 상대 비교는 같은 광원·기기·디퓨저·각도의 한 세션에서 기준값 대비 무단위 비율만 표시하고 종료 시 지운다. 검증되지 않은 기준값을 세션 간 재사용하거나 Lux·PPFD·DLI로 오해할 수 있으므로 이 MVP에는 상대 비교 저장을 넣지 않는다. 추후 검증 후 추가할 경우 `relative` 유형과 기준·조건을 함께 별도 저장하고 물리 단위 필드는 비워 둔다.

### 2.3 종이 디퓨저 보정과 출시 기준

1. **선택:** 지원 기기/카메라 프로필 선택. 무광 흰 복사용지 한 겹(목표 80 g/m², 정확한 규격과 실제 종이 편차 기록), 렌즈 평면을 빈틈 없이 덮는다. 테이프는 바깥만, 겹침·주름·반투명 플라스틱·손 그림자 금지. [Photone 지원](https://growlightmeter.com/support/)은 방식의 선례이지 이 앱의 정확도 인증은 아니다.
2. **정렬:** MVP의 측정 대상은 잎 높이의 **수평면 PPFD**다. 표시한 지점에서 휴대폰의 디퓨저 면과 기준기의 센서 면을 번갈아 같은 높이·위치에 수평으로 둔다. 광원이 옆으로 옮겨져도 센서를 램프 쪽으로 기울이지 않는다. 램프 예열과 의도적으로 바꾸는 변수 외의 조건을 일정하게 유지하고 AE 안정·포화 여부를 확인한다. 수평면의 법선과 60°를 이루며 입사하는 평행광은 이상적인 예에서 수직 입사의 절반이지만, 이 값은 휴대폰 보정 계수가 아니다. [LI-COR의 코사인 응답 설명](https://www.licor.com/support/LI-190R-and-LI-191R/topics/quantum-performance.html). 앱이 종이 부착을 자동 검증했다고 말하지 않는다.
3. **보정:** 기준 Lux 미터 수치 입력 또는 검증된 같은 구성의 프로필 사용. 사용자 단일점 보정은 해당 조건 부근에서만; 제품 프로필은 최소 3 수준에서 적합, 다른 강도·폰·종이 세팅에서 홀드아웃 검증. PPFD는 별도 양자 센서와 비교한다. 다른 기기나 종이로 바꾸면 보정 다시 시작, 조명 자체가 지원되지 않으면 PPFD 비활성.
4. **통과 게이트(가설, 마케팅 주장 아님):** 물리 iPhone 최소 3기종, 주광/지원 백색 LED 후보 2종, 약/중/강, 세팅마다 5회. 별도 파라미터 피팅·홀드아웃을 둔다. 제안된 사용구간 1,000–30,000 lx 및 50–700 PPFD는 실제 검증 범위로 좁힌다. 대상 범위 내 홀드아웃 Lux와 PPFD 각각 중앙 절대 상대오차 ≤15%, p90 ≤25%; 동일 지점 반복 변동계수 ≤8%. 0 부근은 상대오차 대신 절대 오차로 따로 보고한다. 기기×광원별 결과도 확인해 나쁜 그룹을 전체 평균으로 숨기지 않는다. PWM/각도/종이 교체 사례는 실패 경계로 별도 기록. 미달 조합은 숨기며, 절대 측정이 유용한 핵심 조합마저 실패하면 유료 판매/심사 신청 대신 수동 테스트플라이트로 남긴다.
5. **전후 비교 검증:** 램프를 옆으로 움직이기 전후 선반 중앙·가장자리에서 수평면을 고정해 짝지어 측정한다. 각 위치에서 기준기 → 휴대폰 → 기준기 순서로 광원 드리프트를 확인한다. 램프를 그대로 두고 휴대폰을 들어 다시 놓는 반복 대조도 수행한다. 지점·높이·각도·광원·종이·두 센서 값을 기록한다. 기준기와 변화 방향이 맞는지 확인하고, 무변경 반복 변동폭 이내의 차이는 ‘판단 보류’로 표시한다. 허용 각도와 감지 가능한 최소 변화는 데이터 수집 후 정한다. 절대 오차는 독립 홀드아웃 조건 단위의 수와 함께 보고한다.
6. **표시 카피(권한 요청 전, 결과 화면, 스토어 설명):** “Estimates light using your iPhone camera. Results vary with the phone, diffuser, light spectrum, and setup. Projected DLI assumes constant light. For guidance only; not a substitute for a calibrated lux or PAR meter.” 면책은 성능 검증을 대체하지 못한다.

## 3. 온디바이스 설계 및 StoreKit 2

| 구성 | 책임 |
|---|---|
| SwiftUI 화면 | 측정·수동 입력, 보정 가이드, 결과, Pro, 기록. 카메라 권한 거부/기기 미지원/StoreKit 실패 시 대체 흐름. |
| Camera + estimator | AVFoundation 권한·세션 격리, 물리 렌즈 선택, 휘도품질 검사, 추정/진단. 장치 샘플 없이 계산 도메인을 테스트. |
| Pure Swift domain + bundled profiles | 단위 변환, 광원·카메라 프로필/버전·범위, 결과 유효성, 예상 DLI. 프로필은 로컬 리소스, 업데이트는 앱 버전으로 배포. |
| Local storage | SwiftData 또는 작은 Codable 저장소. App sandbox에 측정/보정만 저장; iCloud 동기화 없음. 사용자 삭제 및 설정 초기화. 네트워크 없음, 카메라 프레임 지속 저장 없음. |
| StoreKit 2 | Apple이 상품 정보/거래/복원 처리. 계정 서버·백엔드·분석 SDK·광고·클라우드 저장 없음. 구매/복원 시 App Store 연결이 필요할 수 있음. |

- **출시 ID 확정:** Bundle `com.jaekwang.plantlightmeter`, non-consumable Pro 상품 `com.jaekwang.plantlightmeter.pro`. App Store Connect 등록 및 실제 US $6.99/현지 가격 설정은 아직 하지 않았다. 앱은 `Product.products(for:)`와 `displayPrice`를 사용하고 상품 미수신 시 구매를 비활성화한다. 할인·구독 타이머 없음.
- 로딩 때 `Transaction.currentEntitlements`의 검증된 동일 상품만 열고 만료/철회 처리. 앱 수명 중 `Transaction.updates` 구독. `Product.purchase()`의 검증 성공에서만 권한 반영하고 `finish()`; 취소·pending·미검증은 기존 상태를 훼손하지 않는다. 거래 업데이트 시 전체 entitlement를 재평가해 환불을 반영한다. `Restore Purchases` 탭에서만 `AppStore.sync()` 호출 후 재평가한다. 로컬 Boolean을 최종 권한으로 쓰지 않는다. 오프라인일 때 마지막 확인된 권한의 처리와 첫 실행·복원 불가 안내를 별도 검증한다. [Transaction](https://developer.apple.com/documentation/storekit/transaction) · [Product](https://developer.apple.com/documentation/storekit/product) · [AppStore.sync](https://developer.apple.com/documentation/storekit/appstore/sync()).
- Xcode StoreKit test → 실제 Sandbox/TestFlight에서 성공/취소/pending/실패/복원/환불/재설치, 오프라인 무료·Pro, 전환 중 기존 기록 보존을 확인한다. 시뮬레이터 결제/화면 테스트는 센서 검증이 아니다.

## 4. App Store 리젝 대응

[Apple App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/): 1.1.6 및 2.3 (부정확·오해 유도 기능/메타데이터), 2.1 (기능/IAP 완결), 2.5.1 (공개 API), 3.1.1 (인앱결제, 복원), 4.1/4.2/4.3 (모방·최소 기능·스팸), 5.1.1 (개인정보). 심사 통과 보장은 아니다.

- 권한 목적: “The camera estimates light levels for your plants. Photos and video are not saved or uploaded.” 실제 구현과 일치할 때만 사용. 첫 요청 전에 사용 이유를 보여 주고, 거부·제한·시뮬레이터에도 수동 모드가 작동한다. 비공개 센서 API, 주어진 값을 실측으로 표시하는 데모, 유명 경쟁앱 상표/화면·프로급 정확도 주장은 금지.
- 개인정보 처리방침 URL을 ASC 및 앱 내에 노출한다. 최종 바이너리의 네트워크·SDK·데이터 흐름 확인 뒤 App Privacy 답변과 required-reason API 사용 여부를 결정한다; 스캐폴딩만 보고 “Data Not Collected”를 확정하지 않는다.
- 심사 메모: 실제 지원 기기/광원/종이 사용법, 카메라 불가 시 수동 입력 재현 단계, `10,000 lx / daylight` 샘플이 입력값이라는 표시, Pro 구매 및 복원 탐색 경로, 요청 시 실기기 녹화. 첫 IAP를 제출할 버전에 연결. 미동작 화면이나 임시 상품을 남기지 않는다.
- 너무 유사한 단일 계산기 리스크: 한 화면에서 잎 위치 비교와 신뢰 상태를 읽게 하고, 지원 출처 및 보정 조건, 위치별 기록이 사용 가능한 완성 버전만 제출한다. App Store 스크린샷은 실제 작동 흐름만.

## 5. 미국 ASO와 검증

| 필드 | en-US 초안 |
|---|---|
| Title (30자 이내, 템플릿) | `{Brand}: Grow Light Meter` (브랜드 최대 12자, 출시명 미정) |
| Subtitle (26/30 자) | Plant PPFD & DLI Estimates |
| Keywords (69/100 bytes) | par,houseplant,led,hydroponics,canopy,greenhouse,illuminance,seedling |
| Screenshot 1 | Check light at leaf level |
| Screenshot 2 | See what changed when you move your lamp |
| Screenshot 3 | Know when a reading needs a recheck |

[Apple ASC 플랫폼 메타데이터 제한](https://developer.apple.com/help/app-store-connect/reference/app-information/platform-version-information) 및 [앱 정보](https://developer.apple.com/help/app-store-connect/reference/app-information/app-and-compliance-information/). **이름 탈락:** [Leaflux: Plant Light Meter](https://apps.apple.com/al/app/leaflux-plant-light-meter/id6827524301)가 동일 카테고리에 이미 있다. 미국 판매 여부·가격은 미확인이나 글로벌 이름에서는 제외한다. 내부 라벨은 Plant Light Meter로 유지하고, App Review §2.3.7에 맞춰 출시 전 후보별 미국·우선 시장 App Store 및 상표 중복을 확인한다. 키워드 검색량·랭킹 가설은 측정 전이며, 후속 언어는 스토어별 번역 및 가격 확인 후 적용.

미국 [Photone App Store](https://apps.apple.com/us/app/photone-grow-light-meter/id1450079523) 확인 기준 2026-11-27: Pro 연 $29.49, Lifetime $97, 월 $5.49, 일부 광원별 평생 $5.49–$6.49. 개발사 [가격표](https://growlightmeter.com/pricing/)에는 PPFD/DLI/Lux 무료 기능과 기록/보정 등도 나와 있다. Photone은 ‘구독만 가능’하지 않고, 가격은 국가·상품·시점에 따라 바뀐다. 경쟁사 기능/정확도 우위를 단정하지 않는다. 경쟁명/가격을 스토어 제목·키워드·스크린샷에 넣지 않는다.

**자사 설명 초안:** “Check estimated light at leaf level. Compare conditions before and after moving your lamp. Unlock every supported light preset, projected DLI, and on-device history with one optional purchase. No account. No subscription.” 위 문구는 해당 기능이 동작할 때만 배포. 가격 표기는 인앱에는 현지화된 StoreKit 가격. ASO는 미국 App Store Connect 검색 유입·상품 페이지 전환(표본과 기간 명시)을 기본으로 검증하고, 앱 내부 분석 수집은 하지 않는다.

추가 반례: [PPFD Meter 미국 스토어](https://apps.apple.com/us/app/id6479329051)도 무료 진입과 PPFD/DLI를 제공한다. 표시된 IAP 이름만으로 결제 주기를 알 수 없어 가격 비교 대상에서 제외한다. 미국 리뷰의 스토어·기간·표본 편향을 명시한다.

**가까운 대안 (2026-11-27, 판매자 설명):** [PAR PPFD Grow Light Meter](https://apps.apple.com/us/app/par-ppfd-grow-light-meter-app/id6809813426)는 주광·백색 LED의 Lux/PPFD/DLI 무료, Lifetime $20. [Luxdeck](https://apps.apple.com/us/app/luxdeck/id6791576612?platform=ipad)은 디퓨저 없이 온디바이스 측정 및 신뢰도 배지를 표방하고 Lifetime Pro $19.99를 표시한다. Leaflux도 한 번 구매, 로컬 저장, 기준기 보정을 이미 내세운다. 실제 정확도·고객 선호를 검증한 것은 아니다. 무료 DLI·백색 LED가 있는 만큼 $6.99는 유지하되 가설로만 두고, 가격이나 신뢰도 표시만으로 차별화됐다고 하지 않는다.

## 6. 2주 일정과 Go / No-Go

[Apple 업로드 요건](https://developer.apple.com/news/upcoming-requirements/) 기준 App Store Connect/TestFlight 업로드에는 Xcode 26+와 iOS 26 SDK+가 필요하다. 프로젝트의 iOS 17+ 배포 타깃과는 별개다.

| 시점 | Deliverable / 판정 |
|---|---|
| D1–2 | 스캐폴딩, 계산 테스트, 카메라·기준기 준비, 초기 보정표. 실제 기기+기준 Lux/PAR 미터 확보 못 하면 정확도 트랙은 블로킹. |
| D3–5 | AVFoundation 샘플·프로필, 디퓨저 가이드, 홀드아웃 오차/반복 검증. 통과 조합만 남긴다. |
| D6–8 | 측정 → 전후 비교 → 예상 DLI → 위치 기록. 접근성, 권한 거부, 수동·오프라인 경로, 로컬 저장. |
| D9–11 | StoreKit 2 상품·복원, US 카피/프라이버시/심사 메모, 샌드박스 테스트. 카메라/결제 placeholder가 있으면 리뷰 제출 안 함. |
| D12–14 | 실기기 TestFlight 회귀. 독립된 식물 키우는 사용자 5명 중 최소 4명이 도움 없이 2분 내 첫 유효 비교(관찰된 행위), 5명 중 최소 2명이 $6.99 설명을 본 뒤 Pro에 실제 관심 행동(예: 테스트 빌드 Pro 화면 진행 또는 정식 구매 알림 신청)을 하는지 예비 관찰. 구매 없음은 구매율로 오해하지 않는다. 모집이나 외부 공개는 별도 승인 범위에서만. |

**비교 검증:** 첫 실기기 평가에서 미국 무료 대안 한 개와 같은 잎 높이/램프 이동 과제를 순서 교차로 비교한다. 첫 유효 비교까지 걸린 시간, 잘못된 조건의 결과를 신뢰하는지, 다음 조명 조정을 말할 수 있는지 기록한다. 무료 대안보다 장점이 관찰되지 않으면 유료 패키지를 확정하지 않는다.

**Go:** 검증된 조합에서 정확도/반복성, 권한 거부/복원/환불 회귀 및 유효 비교 성공 기준 통과. **Hold:** 기준 센서/기기가 없거나 홀드아웃 실패, 지원 광원에 실제 차별점 부족, StoreKit/수동 모드 미완성. 두 번째 트랙은 변경하지 않는다.

## Next Action

- [ ] [Dots] 실기기·기준 조도계·PAR 미터로 주광과 지원 LED 후보를 비교하고 보정 프로필을 확정한다.
- [ ] [Dots] macOS/Xcode에서 빌드 및 테스트, Camera/StoreKit 샌드박스 흐름을 확인한다.
