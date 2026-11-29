#!/usr/bin/env python3
"""Lists user-facing string literals as String Catalog keys.

Covers SwiftUI initialisers that take LocalizedStringKey (Text, Button, Label, …),
String(localized:), the `benefit(…)` helper, and InvoiceCore preset strings (trade preset
titles/units and tax preset labels), which the app looks up at runtime via `Labels.preset`.
Interpolations become format specifiers: Int-like → %lld, everything else → %@.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

STR = r"\"((?:[^\"\\]|\\.|\\\((?:[^()]|\([^()]*\))*\))*)\""
CALLS = (r"(?<!\w)(?:Text|Button|Label|Toggle|Section|TextField|Picker|Menu|LabeledContent|ProgressView|Link|Stepper|"
         r"ContentUnavailableView|navigationTitle|confirmationDialog|alert|DecimalField)")
PATTERN = re.compile(CALLS + r"\(\s*" + STR)
LOCALIZED = re.compile(r"String\(localized:\s*" + STR)
BENEFIT = re.compile(r"benefit\(\"[^\"]*\",\s*" + STR + r",\s*" + STR + r"\)")
SEARCH_PROMPT = re.compile(r"prompt:\s*Text\(\s*" + STR)

INT_HINTS = ("count", "remaining", "limit", "Days", "page", "total")


def to_key(literal: str) -> str:
    def repl(m):
        expr = m.group(1)
        return "%lld" if any(h in expr for h in INT_HINTS) and "displayPrice" not in expr else "%@"
    key = re.sub(r"\\\(((?:[^()]|\([^()]*\))*)\)", repl, literal)
    return key.replace('\\"', '"')


def core_presets() -> set[str]:
    keys: set[str] = set()
    trade = (ROOT / "Sources/Core/TradePresets.swift").read_text(encoding="utf-8")
    for m in re.finditer(r"item\(\"([^\"]+)\",\s*\"([^\"]+)\"", trade):
        keys.update([m.group(1), m.group(2)])
    tax = (ROOT / "Sources/Core/TaxPresets.swift").read_text(encoding="utf-8")
    for m in re.finditer(r"label:\s*\"([^\"]+)\"", tax):
        keys.add(m.group(1))
    return keys


def extract() -> set[str]:
    keys: set[str] = set()
    for path in sorted((ROOT / "Sources").rglob("*.swift")):
        if "/Core/" in str(path):
            continue
        text = path.read_text(encoding="utf-8")
        text = re.sub(r"Text\(verbatim:[^\n]*", "", text)
        for pattern in (PATTERN, LOCALIZED, SEARCH_PROMPT):
            for m in pattern.finditer(text):
                keys.add(to_key(m.group(1)))
        for m in BENEFIT.finditer(text):
            keys.update(to_key(g) for g in m.groups())
    keys |= core_presets()
    keys.discard("")
    keys.discard("OK")
    # Pure format strings ("%@ · %@") are not translated.
    return {k for k in keys if re.search(r"[A-Za-z]", re.sub(r"%(?:\d\$)?(?:lld|@)", "", k))}


if __name__ == "__main__":
    for k in sorted(extract()):
        print(k)
