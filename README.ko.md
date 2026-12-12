[English](README.md) | [简体中文](README.zh-Hans.md) | [繁體中文](README.zh-Hant.md) | [日本語](README.ja.md) | **한국어**

# Funds

iOS 26.0+용 시각적 개인 월간 예산 및 가계부 앱입니다. 온디바이스 OCR + 멀티 프로바이더 AI 영수증 스캔, 네이티브 Apple Numbers (`.numbers`) 및 CSV 가져오기/내보내기와 예약 자동 내보내기를 지원하며 SideStore / 무료 Apple ID 사이드로딩에 최적화되어 있습니다.

> [AtelierSuite/Funds](https://github.com/AtelierSuite/Funds)를 포크하여 월간 카테고리 예산 구조, 멀티 프로바이더 AI 영수증 스캔, 네이티브 `.numbers` 통합 문서 지원 및 로컬 폴더 자동 백업 기능을 중심으로 재구성했습니다.

## 스크린샷

<table>
  <tr>
    <td align="center">
      <img src="Assets/Screenshots/today.png" width="230" alt="오늘" /><br />
      <sub><b>오늘 (Today)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/month.png" width="230" alt="월간" /><br />
      <sub><b>월간 (Month)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/category-detail.png" width="230" alt="카테고리 상세" /><br />
      <sub><b>카테고리 상세 (Category Detail)</b></sub>
    </td>
  </tr>
  <tr>
    <td align="center">
      <img src="Assets/Screenshots/year.png" width="230" alt="연간" /><br />
      <sub><b>연간 (Year)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/more.png" width="230" alt="더 보기 및 설정" /><br />
      <sub><b>더 보기 및 설정 (More &amp; Settings)</b></sub>
    </td>
    <td align="center">
      <img src="Assets/Screenshots/onboarding-ai.png" width="230" alt="AI 영수증 스캔 설정" /><br />
      <sub><b>AI 스캔 설정 (AI Setup)</b></sub>
    </td>
  </tr>
</table>

## 주요 기능

### 1. 월간 카테고리 예산 및 시각적 보기
- **오늘(Today)**：오늘 총 지출과 건수, 이번 달 남은 예산 미니 링이 포함된 요약 카드, 한 손으로 쉽게 누를 수 있는 **영수증 스캔** 및 **지출 추가** 액션 타일, 8가지 기본 월간 예산 카테고리(**주거**, **교통**, **식비**, **생활용품**, **모임·선물**, **운동·학습**, **의료·건강**, **기타**) 실시간 진행 카드, 오늘 내역이 없을 때의 최근 지출 표시, 밀어서 삭제 후 실행 취소 배너를 제공합니다.
- **월간(Month)**：예산 초과 시에도 카테고리 색상을 유지하는 월간 예산 링과 이월 안내, 날짜별 지출 점이 표시되는 인터랙티브 캘린더(날짜를 탭해 해당 일자의 내역 확인 및 편집 가능), 터치 스크러빙과 일일 권장 예산 기준선을 지원하는 일별 지출 막대 차트, 도넛 차트 및 카테고리별 예산 진행률 목록을 제공합니다. 아무 카테고리나 탭하면 **카테고리 상세(Category Detail)** 로 이동해 전체 거래 내역을 확인할 수 있습니다.
- **연간(Year)**：연초 대비 현재(YTD) 예산 잔액, 인터랙티브 12개월 예산 vs 지출 막대 차트, 연간 카테고리별 내역 및 상세 드릴다운, 전역 월간 이월 옵션(**그대로 두기** / **다음 달로 이월**, 12월에서 다음 해 1월로의 연도 전환 포함)을 지원합니다.

### 2. 멀티 프로바이더 AI 영수증 스캔
- **온디바이스 OCR + 다양한 AI 프로바이더**：Apple `Vision` 프레임워크로 기기 내에서 결제 스크린샷이나 영수증 텍스트를 인식한 뒤, **DeepSeek**, **OpenAI**(및 OpenAI 호환 엔드포인트), **Anthropic**(및 Anthropic 호환 엔드포인트)을 통해 금액, 카테고리, 시간, 메모를 구조화하여 추출합니다. Base URL과 모델명을 자유롭게 설정할 수 있습니다.
- **프로바이더별 iOS Keychain 보안 저장**：각 프로바이더의 API 키는 iOS Keychain에 안전하게 저장되며 설정 파일이나 로그에 기록되지 않습니다. 온보딩 과정에서 안내에 따라 설정(건너뛰기 가능)하거나 키 없이 **영수증 스캔**을 누르면 자동으로 설정 화면이 열립니다.
- **세 가지 실행 방식**：
  1. **앱 내 영수증 스캔 타일**：**오늘** 탭의 **영수증 스캔** 타일에서 이미지를 선택하고 추출된 항목을 검토 및 수정한 뒤 저장합니다.
  2. **시스템 공유 시트**：사진 앱이나 결제 화면 캡처에서 시스템 공유 메뉴로 **Funds**를 선택하면 내용이 채워진 확인 시트가 바로 열립니다.
  3. **Apple 단축어(Shortcuts)**：내장된 `스크린샷으로 기록` (`Log Screenshot`) App Intent(기본 자동 저장, 저장 전 확인 토글 지원)를 공유 시트, 뒷면 탭 또는 iPhone 동작 버튼에 연결할 수 있습니다.

### 3. Apple Numbers (`.numbers`) & CSV 가져오기 / 내보내기 + 자동 내보내기
- **순수 Swift 네이티브 Apple Numbers 지원**：외부 변환 도구 없이 기기에서 직접 `Transactions`와 `Budget` 시트가 포함된 `.numbers` 통합 문서를 가져오고 내보낼 수 있습니다(수천 행의 데이터를 위한 멀티 타일 구조 지원).
- **CSV 가져오기 및 내보내기**：CSV 또는 `.numbers` 파일을 한 번에 여러 개 선택해 가져오며 중복 거래는 자동으로 건너뜁니다. 시스템 공유 시트를 통해 UTF-8 지출 및 월별 예산 CSV를 내보낼 수 있습니다.
- **예약 자동 내보내기**：**더 보기 > 가져오기 및 내보내기 > 예약 자동 내보내기**에서 iCloud Drive 또는 로컬 폴더를 지정하고 **매주** 또는 **매월** 주기(또는 언제든 **지금 내보내기**)로 CSV와 `.numbers` 백업을 해당 폴더에 직접 저장합니다.

### 4. 화면 스타일, 언어 전환 및 SideStore 배포
- **앱 내 화면 스타일 및 실시간 언어 전환**：**더 보기**에서 **화면 스타일**(시스템 설정 / 라이트 / 다크, 세련된 다크 모드 카드 팔레트 적용)과 **언어**(시스템 기본값 / English / 简体中文 / 繁體中文 / 日本語 / 한국어)를 즉시 전환할 수 있습니다.
- **SideStore / 무료 Apple ID 친화적**：`sidestore` 브랜치는 순수 로컬 SwiftData 저장소를 사용하고 내장 `.appex` 확장이 없어 **App ID 1개**만 사용하므로 무료 Apple ID의 3개 제한에 여유 있게 부합합니다.

## 시작하기

### 1. SideStore IPA 빌드 및 설치
macOS 및 Xcode 27.3+(iOS 26.0+ 배포 대상)가 필요합니다.

```bash
./scripts/build_sidestore_ipa.sh
```

스크립트를 실행하면 `build/sidestore/Funds-SideStore.ipa` 경로에 서명되지 않은 IPA가 생성됩니다. AirDrop 또는 iCloud Drive로 iPhone에 전송한 뒤 SideStore로 서명하여 설치하세요.

### 2. 카테고리 설정 및 기존 데이터 가져오기
1. 첫 실행 시 온보딩을 완료하거나 **더 보기 > 월간 카테고리 및 예산**에서 카테고리 이름, 아이콘, 월간 예산을 설정합니다.
2. 기존 내역을 가져오려면 **더 보기 > 가져오기 및 내보내기 > CSV 또는 Numbers 가져오기...**에서 `.numbers` 또는 CSV 파일을 선택하세요.
   - 예산 CSV 헤더 예시：`Category,Budget,Currency` (또는 `分类,预算,备注`)
   - 지출 CSV 헤더 예시：`Date,Time,Category,Amount,Currency,Note` (또는 `日期,类型,金额,分类,备注`)

### 3. AI 영수증 스캔 및 단축어 설정
1. **더 보기 > AI 영수증 스캔**(또는 온보딩 단계)에서 **DeepSeek**, **OpenAI**, **Anthropic** 또는 호환 엔드포인트를 선택하고 필요에 따라 Base URL / 모델을 조정한 뒤 API 키를 Keychain에 저장합니다.
2. **오늘** 탭에서 **영수증 스캔**을 눌러 영수증이나 결제 캡처로 테스트합니다.
3. 추천 Apple 단축어 구성：
   - **공유 시트 영수증 기록**：*공유 시트에서 보기* 활성화(이미지만 허용) -> **Funds**의 **스크린샷으로 기록** 동작 추가(입력: *단축어 입력*).
   - **원탭 스크린샷 기록**：*스크린샷 찍기* 동작 추가 -> **Funds**의 **스크린샷으로 기록** 동작 추가(입력: *스크린샷*) 후 iPhone **설정 > 손쉬운 사용 > 터치 > 뒷면 탭** 또는 **동작 버튼**에 연결합니다.

### 4. 예약 자동 내보내기 설정
1. **더 보기 > 가져오기 및 내보내기 > 예약 자동 내보내기**로 이동합니다.
2. **폴더 선택...**을 눌러 iCloud Drive 또는 '나의 iPhone'의 원하는 폴더를 선택합니다.
3. **자동 내보내기 활성화**를 켜고 **매주** 또는 **매월**을 선택합니다(언제든 **지금 내보내기** 실행 가능). 지정한 폴더에 `Funds-Spending-YYYY-MM-DD.csv`, `Funds-Budgets-YYYY-MM-DD.csv`, `Funds-Backup-YYYY-MM-DD.numbers` 파일이 생성됩니다.

## 감사의 말

본 프로젝트는 [AtelierSuite/Funds](https://github.com/AtelierSuite/Funds)를 기반으로 개발되었습니다. 훌륭한 설계와 오픈소스 기여에 감사드립니다.
