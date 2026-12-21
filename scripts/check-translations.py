#!/usr/bin/env python3
"""Fails unless every key in Localizable.xcstrings is translated into en, ru, es and zh-Hans."""
import json
import sys

LANGUAGES = ["en", "ru", "es", "zh-Hans"]
PLURAL_FORMS = {"en": {"one", "other"}, "es": {"one", "other"}, "ru": {"one", "few", "many", "other"}, "zh-Hans": {"other"}}
path = sys.argv[1] if len(sys.argv) > 1 else "Zoomies/Resources/Localizable.xcstrings"

with open(path, encoding="utf-8") as handle:
    catalog = json.load(handle)


def translated(unit):
    return unit.get("stringUnit", {}).get("state") == "translated" and unit["stringUnit"].get("value", "") != ""


problems = []
for key, entry in catalog["strings"].items():
    localizations = entry.get("localizations", {})
    for language in LANGUAGES:
        localization = localizations.get(language)
        if localization is None:
            problems.append(f"{key!r}: missing {language}")
        elif "variations" in localization:
            forms = localization["variations"].get("plural", {})
            for form in PLURAL_FORMS[language]:
                if form not in forms or not translated(forms[form]):
                    problems.append(f"{key!r}: {language} is missing plural form {form!r}")
        elif not translated(localization):
            problems.append(f"{key!r}: {language} is not translated")

if problems:
    print("\n".join(problems))
    sys.exit(1)
print(f"OK: {len(catalog['strings'])} strings in {', '.join(LANGUAGES)}")
