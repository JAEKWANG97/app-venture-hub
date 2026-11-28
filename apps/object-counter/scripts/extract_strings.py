#!/usr/bin/env python3
"""Lists user-facing string literals in Sources/ as String Catalog keys.

Covers SwiftUI initialisers that take LocalizedStringKey (Text, Button, Label, …),
String(localized:), LocalizedStringResource literals and LocalizedStringKey returns.
Interpolations become format specifiers: Int-like → %lld, everything else → %@.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

CALLS = r"(?:Text|Button|Label|Toggle|Section|TextField|Picker|Menu|LabeledContent|ProgressView|navigationTitle|confirmationDialog|alert|LocalizedStringKey)"
LOCALIZED_PATTERN = re.compile(r"String\(localized:\s*\"((?:[^\"\\]|\\.|\\\([^)]*\))*)\"")
PATTERN = re.compile(CALLS + r"\(\s*\"((?:[^\"\\]|\\.|\\\([^)]*\))*)\"")
RETURN_PATTERN = re.compile(r"return \"((?:[^\"\\]|\\.)*)\"")
MESSAGE_PATTERN = re.compile(r"(?:message|title) = \"((?:[^\"\\]|\\.)*)\"|\? \"((?:[^\"\\]|\\.)*)\"\s*$|^\s*: \"((?:[^\"\\]|\\.)*)\"", re.M)
TIP_PATTERN = re.compile(r"(?:benefit|tip)\(\"[^\"]*\",\s*\"((?:[^\"\\]|\\.)*)\"(?:,\s*\"((?:[^\"\\]|\\.)*)\")?")

INT_HINTS = ("count", "total", "remaining", "limit", "index", "uncertain", "autoDetected", "added", "removed", "n)")


def to_key(literal: str) -> str:
    def repl(m):
        expr = m.group(1)
        return "%lld" if any(h in expr for h in INT_HINTS) and "displayPrice" not in expr and "formatted" not in expr else "%@"
    key = re.sub(r"\\\(((?:[^()]|\([^()]*\))*)\)", repl, literal)
    return key.replace('\\"', '"')


def extract() -> set[str]:
    keys: set[str] = set()
    for path in sorted((ROOT / "Sources").rglob("*.swift")):
        text = path.read_text(encoding="utf-8")
        if "verbatim" in text:
            text = re.sub(r"Text\(verbatim:[^)]*\)", "", text)
        for m in PATTERN.finditer(text):
            keys.add(to_key(m.group(1)))
        for m in LOCALIZED_PATTERN.finditer(text):
            keys.add(to_key(m.group(1)))
        for m in TIP_PATTERN.finditer(text):
            for g in m.groups():
                if g:
                    keys.add(to_key(g))
        # LocalizedStringKey / LocalizedStringResource returns in switch statements.
        for block in re.finditer(r"(?:LocalizedStringKey|LocalizedStringResource)(?:\?)?\s*\{(.*?)\n    \}", text, re.S):
            for m in RETURN_PATTERN.finditer(block.group(1)):
                keys.add(to_key(m.group(1)))
        for m in re.finditer(r"message = (?:kind == \.hollow\s*\?\s*)?\"((?:[^\"\\]|\\.)*)\"(?:\s*:\s*\"((?:[^\"\\]|\\.)*)\")?", text):
            for g in m.groups():
                if g:
                    keys.add(to_key(g))
        for m in re.finditer(r"\? \"((?:[^\"\\]|\\.)*)\" : \"((?:[^\"\\]|\\.)*)\"", text):
            for g in m.groups():
                keys.add(to_key(g))
    # Not user-facing.
    for k in ["", "OK"]:
        keys.discard(k)
    return {k for k in keys if re.search(r"[A-Za-z]", k)}


if __name__ == "__main__":
    for k in sorted(extract()):
        print(k)
