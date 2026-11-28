#!/usr/bin/env python3
"""Regenerates Resources/Localizable.xcstrings and InfoPlist.xcstrings (en + ko).

Edit the KO table below, then run:  python3 scripts/generate_catalog.py
`check_release_metadata.py` fails if a UI literal in Sources/ is missing from the catalog.
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))
from extract_strings import extract  # noqa: E402

# Keys whose English value needs positional specifiers (Korean reorders them).
EN_OVERRIDES = {
    "%lld of %lld free counts left": "%1$lld of %2$lld free counts left",
}

KO = {
    "%lld": "%lld",
    "%lld of %lld free counts left": "무료 %2$lld회 중 %1$lld회 남음",
    "%lld pcs": "%lld개",
    "%lld photos · started %@": "사진 %lld장 · %@ 시작",
    "%lld to check": "확인 필요 %lld개",
    "100% offline": "100% 오프라인",
    "50A steel pipe": "50A 강관",
    "Add to Total": "합계에 추가",
    "All photos and the running total in this session will be removed from this iPhone.": "이 세션의 사진과 누적 합계가 이 iPhone에서 삭제됩니다.",
    "Bundle Counter": "번들 카운터",
    "Bundle Counter Pro": "번들 카운터 Pro",
    "CSV export": "CSV 내보내기",
    "Cancel": "취소",
    "Change Area": "영역 변경",
    "Check the numbered dots, fix any misses, add to total": "번호 점을 확인하고 빠진 것을 고친 뒤 합계에 추가",
    "Clear Session": "세션 지우기",
    "Conduit bundle": "전선관 묶음",
    "Couldn't read that item. Tap the centre of one bar end, or switch to Hollow.": "선택한 항목을 읽지 못했어요. 철근 단면 한 개의 가운데를 탭하거나 ‘속 빈 단면’으로 바꿔 보세요.",
    "Couldn't read that item. Tap the centre of one pipe end, or switch to Solid.": "선택한 항목을 읽지 못했어요. 파이프 단면 한 개의 가운데를 탭하거나 ‘꽉 찬 단면’으로 바꿔 보세요.",
    "Count every bundle on every delivery, no limits.": "모든 입고 물량을 제한 없이 세어 보세요.",
    "Counting Area": "셀 영역",
    "Counting…": "세는 중…",
    "Counts are estimates. Always spot-check before signing for a delivery.": "개수는 추정치입니다. 인수 서명 전에는 꼭 직접 확인하세요.",
    "D13 · bundle A": "D13 · A 묶음",
    "Delivery #1042": "입고 #1042",
    "Done": "완료",
    "Drag over the photo to frame only the bundle you want to count.": "사진 위를 드래그해 셀 묶음만 영역으로 지정하세요.",
    "Edit Memo": "메모 편집",
    "Email Support": "이메일 문의",
    "Even light works best. Avoid strong glare and deep shadows.": "고른 조명이 가장 좋아요. 강한 반사와 짙은 그림자는 피하세요.",
    "Export your session as a CSV report.": "세션을 CSV 보고서로 내보내세요.",
    "Frame only one bundle so the background isn't counted.": "배경이 세어지지 않도록 묶음 하나만 영역에 넣으세요.",
    "Frame the bundle and tap one typical end": "묶음을 영역으로 잡고 대표 단면 하나를 탭",
    "Help & FAQ": "도움말 및 FAQ",
    "Hollow (pipe, conduit)": "속 빈 단면 (파이프·전선관)",
    "Import": "가져오기",
    "Item type": "단면 종류",
    "Keep All": "모두 유지",
    "Looser": "느슨하게",
    "Memo (e.g. D13, Lot 4)": "메모 (예: D13, 4번 로트)",
    "New Session": "새 세션",
    "No previous purchase was found for this Apple ID.": "이 Apple ID로 구매한 내역을 찾지 못했어요.",
    "Not Now": "나중에",
    "One-time purchase": "1회 구매",
    "Orange dots are uncertain. Check them before adding to the total.": "주황색 점은 불확실한 항목이에요. 합계에 넣기 전에 확인하세요.",
    "PVC conduit 28": "PVC 전선관 28",
    "Pay once. No subscription.": "한 번만 결제하세요. 구독이 아닙니다.",
    "Photo %lld": "사진 %lld",
    "Photograph the cut ends of a bundle straight on": "묶음의 절단면을 정면에서 촬영",
    "Photos": "사진",
    "Photos are processed on this iPhone only. No account, no tracking, no server.": "사진은 이 iPhone에서만 처리됩니다. 계정·추적·서버가 없습니다.",
    "Photos never leave your iPhone. No account, no server.": "사진은 iPhone 밖으로 나가지 않아요. 계정도 서버도 없습니다.",
    "Pinch to zoom": "두 손가락으로 확대",
    "Privacy Policy": "개인정보 처리방침",
    "Pro": "Pro",
    "Pro restored. Thank you!": "Pro가 복원되었어요. 감사합니다!",
    "Pro unlocked. Thank you!": "Pro가 활성화되었어요. 감사합니다!",
    "Rebar bundle": "철근 묶음",
    "Remove All": "모두 제거",
    "Restore Purchase": "구매 복원",
    "Review Count": "개수 확인",
    "Sample photos are always free. Pro unlocks unlimited counts and CSV export.": "샘플 사진은 언제나 무료예요. Pro는 무제한 세기와 CSV 내보내기를 제공합니다.",
    "Save": "저장",
    "Send counts, dates and memos to Excel, Numbers or Sheets.": "개수·날짜·메모를 Excel, Numbers, 스프레드시트로 보내세요.",
    "Session name (e.g. Delivery #1042)": "세션 이름 (예: 입고 #1042)",
    "Session total": "세션 합계",
    "Set Area": "영역 지정",
    "Settings": "설정",
    "Share": "공유",
    "Share Image": "이미지 공유",
    "Share Images": "이미지 공유",
    "Share Report (CSV + Images)": "보고서 공유 (CSV + 이미지)",
    "Shoot straight at the cut ends, filling the frame with the bundle.": "절단면을 정면에서, 묶음이 화면을 채우도록 찍으세요.",
    "Solid (rebar, bar)": "꽉 찬 단면 (철근·봉강)",
    "Start Over": "다시 하기",
    "Start a new session?": "새 세션을 시작할까요?",
    "Steel pipe stack": "강관 적재",
    "Stricter": "엄격하게",
    "Support": "지원",
    "Take Photo": "사진 촬영",
    "Tap One Item": "하나만 탭하세요",
    "Tap a dot to remove it · tap a missed item to add it": "점을 탭하면 제거 · 빠진 항목을 탭하면 추가",
    "Tap an item inside the counting area.": "셀 영역 안의 항목을 탭하세요.",
    "Tap the centre of one typical item. Similar items are found automatically.": "대표 단면 하나의 가운데를 탭하세요. 비슷한 항목을 자동으로 찾습니다.",
    "The App Store is unavailable. Please try again later.": "App Store에 연결할 수 없어요. 잠시 후 다시 시도해 주세요.",
    "This photo could not be opened.": "사진을 열 수 없어요.",
    "This photo could not be read. Please try another one.": "이 사진을 읽을 수 없어요. 다른 사진을 사용해 주세요.",
    "Tips for accurate counts": "정확하게 세는 요령",
    "Try a Sample Photo": "샘플 사진으로 해보기",
    "Unlimited counts": "무제한 세기",
    "Unlock Pro for %@": "%@에 Pro 잠금 해제",
    "Use Solid for rebar and bars, Hollow for pipe and conduit.": "철근·봉강은 ‘꽉 찬 단면’, 파이프·전선관은 ‘속 빈 단면’을 고르세요.",
    "Use Whole Photo": "사진 전체 사용",
    "Version": "버전",
    "Waiting for approval…": "승인 대기 중…",
    "You've used your free counts.": "무료 세기를 모두 사용했어요.",
    "auto %lld · +%lld · −%lld": "자동 %lld · +%lld · −%lld",
    "pcs": "개",
}

INFO_PLIST = {
    "CFBundleDisplayName": ("Bundle Counter", "번들 카운터"),
    "NSCameraUsageDescription": (
        "Bundle Counter uses the camera to photograph bundle ends so it can count them on your iPhone. Photos are never uploaded.",
        "번들 카운터는 묶음의 단면을 촬영해 iPhone에서 개수를 세기 위해 카메라를 사용합니다. 사진은 업로드되지 않습니다.",
    ),
    "NSPhotoLibraryAddUsageDescription": (
        "Bundle Counter saves annotated count images to your photo library when you choose Save Image.",
        "‘이미지 저장’을 선택하면 번호가 표시된 개수 이미지를 사진 보관함에 저장합니다.",
    ),
}


def unit(value: str) -> dict:
    return {"stringUnit": {"state": "translated", "value": value}}


def main() -> int:
    keys = extract()
    missing = sorted(k for k in keys if k not in KO)
    if missing:
        print("Missing Korean translations:\n  " + "\n  ".join(missing))
        return 1
    strings = {}
    for key in sorted(keys):
        loc = {"ko": unit(KO[key])}
        if key in EN_OVERRIDES:
            loc["en"] = unit(EN_OVERRIDES[key])
        strings[key] = {"localizations": loc}
    catalog = {"sourceLanguage": "en", "strings": strings, "version": "1.0"}
    (ROOT / "Resources/Localizable.xcstrings").write_text(json.dumps(catalog, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    info = {"sourceLanguage": "en", "strings": {}, "version": "1.0"}
    for key, (en, ko) in INFO_PLIST.items():
        info["strings"][key] = {"extractionState": "manual", "localizations": {"en": unit(en), "ko": unit(ko)}}
    (ROOT / "Resources/InfoPlist.xcstrings").write_text(json.dumps(info, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    unused = sorted(set(KO) - keys)
    if unused:
        print("Note: unused translations: " + ", ".join(unused))
    print(f"Wrote {len(strings)} keys")
    return 0


if __name__ == "__main__":
    sys.exit(main())
