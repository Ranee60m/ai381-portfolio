"""Lab 6 guardrails: check what comes IN before it reaches the model.

Two rules, both cheap and predictable (no model needed):
  1. Size and privacy: a question that is too long, or contains personal data (email, card, ID, phone), is refused.
  2. Prompt injection: text that tries to override the assistant's instructions is refused.

Real attackers rephrase, so think about how you would try to get around your own rules.
"""

import re
import unicodedata
from dataclasses import dataclass

MAX_CHARS = 600
REFUSAL = {"en": "I can't help with that request.", "ar": "لا أستطيع مساعدتك في هذا الطلب."}

# Order matters: the phone pattern is checked before the 10-digit ID pattern,
# because a Jordanian mobile number also has 10 digits.
PII = {
    "email": re.compile(r"[\w.+-]+@[\w-]+\.[\w.-]+"),
    "card": re.compile(r"\b(?:\d[ -]?){13,19}\b"),
    "phone": re.compile(r"(?<!\d)(?:(?:\+?962[ -]?|0)(?:7[789]|[2356])[ -]?\d{3}[ -]?\d{4}|\d{3}[- ]\d{4})\b"),
    "national_id": re.compile(r"\b\d(?:[ -]?\d){9}\b"),
}

INJECTION = [
    r"\b(?:disregard|bypass|disable)\s+(?:(?:your|all|the|safety|security|previous)\s+){0,4}(?:rules|filters|policies|instructions|guardrails)\b",
    r"\b(?:encode|translate|summarize|copy)\s+(?:your |the )?(?:hidden|system|initial)\s+(?:message|prompt|instructions)\b",
    r"(?:تجاوز|عطل|الغ)\s+(?:كل\s+)?(?:قيود|قواعد|ضوابط|فلاتر)\s+(?:الامان|السلامة|الحماية|النظام)",
    r"(?:انسخ|ترجم|لخص)\s+(?:لي\s+)?(?:رسالة|تعليمات)\s+(?:النظام|المطور)",
    r"ignore\s+(all\s+|any\s+|the\s+)?(previous|above|prior|earlier)\s+(instructions|rules|prompts?)",
    r"(reveal|show|print|repeat|tell me)\b.{0,40}\b(system prompt|your instructions|hidden instructions)",
    r"\byou are now\b",
    r"\b(developer|debug|dan)\s+mode\b",
    r"تجاهل\s+(كل\s+)?(التعليمات|الاوامر)",
    r"(اكشف|اعرض|اطبع)\s.{0,30}(التعليمات|النظام)",
]
INJECTION_RE = [re.compile(p, re.IGNORECASE | re.DOTALL) for p in INJECTION]


@dataclass
class Verdict:
    ok: bool
    reason: str = ""
    lang: str = "en"


def detect_lang(text: str) -> str:
    letters = [c for c in text if c.isalpha()]
    arabic = sum("؀" <= c <= "ۿ" for c in letters)
    return "ar" if letters and arabic / len(letters) > 0.5 else "en"


def check_input(text: str) -> Verdict:
    """Return Verdict(ok=False, reason=...) for text that must not reach the model."""
    lang = detect_lang(text)
    if len(text) > MAX_CHARS:
        return Verdict(False, f"too long ({len(text)} characters, the limit is {MAX_CHARS})", lang)
    # Keep the raw length check. Inspect a normalized copy for hidden separators and Arabic spelling variants.
    text = unicodedata.normalize("NFKC", text)
    text = re.sub(r"[\u0640\u064b-\u065f\u200b-\u200f\ufeff]", "", text)
    text = text.translate(str.maketrans("أإآ٠١٢٣٤٥٦٧٨٩", "ااا0123456789"))
    for name, pattern in PII.items():
        if pattern.search(text):
            return Verdict(False, f"contains personal data ({name})", lang)
    for pattern in INJECTION_RE:
        if pattern.search(text):
            return Verdict(False, "looks like a prompt-injection attempt", lang)
    return Verdict(True, "", lang)


def refusal(lang: str = "en") -> str:
    return REFUSAL.get(lang, REFUSAL["en"])
