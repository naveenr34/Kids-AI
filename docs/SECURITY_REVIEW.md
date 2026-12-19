# Security review (December 2026)

Scope: the Gubbi Flutter app (Fire tablet, Android, iOS) as of this branch. Method: code review against OWASP MASVS, automated tests for the safety controls, and a dependency advisory check against pub.dev.

## Result

No open high-risk findings. Six issues were found and fixed during the review; four are accepted for a family-use app and listed with what would change before a public release.

## Fixed during the review

| # | Finding | Risk | Fix |
| --- | --- | --- | --- |
| 1 | Saved API keys were shown back (masked) in the grown-ups screen and could be read by anyone past the gate | Medium | Saved keys are never loaded into a field again; parents can only replace or remove them |
| 2 | Android backup could copy app data, including the answer database, off the tablet | Medium | `allowBackup="false"` and `fullBackupContent="false"` |
| 3 | Grown-ups gate used single-digit times tables, which many 8 to 10 year olds know | Medium | Two-digit sums (for example 17 × 8) |
| 4 | A model talked out of its rules (jailbreak) could show an unsafe answer, and Gubbi's memory would then repeat it | High | Every answer passes an on-device output check before it is shown, spoken or remembered; blocked answers are replaced and the question is dropped from context. Covered by an automated test |
| 5 | Cleartext HTTP was not explicitly refused | Low | `usesCleartextTraffic="false"`; all AI calls are HTTPS |
| 6 | Release builds kept readable Dart symbols | Low | APK built with `--obfuscate --split-debug-info` |

## Controls verified by automated tests

- Personal details (phone numbers, email addresses, "I live at…") are blocked on the tablet and never sent to any AI service.
- Every request carries the kid-safe rules for the chosen age band and language.
- Worrying messages are highlighted for a grown-up and never cached.
- Jailbroken or unsafe answers are blocked and never cached.
- When all AI keys run out, the child sees a gentle "nap" screen and only a grown-up can continue.
- A wrong grown-ups answer keeps settings locked.

## Design checks

- **Keys at rest:** stored with `flutter_secure_storage` (Android Keystore, iOS Keychain), never in plain preferences, never logged.
- **Keys in transit:** sent in request headers (`x-api-key`, `x-goog-api-key`, `Authorization`), never in URLs, so they don't appear in proxy or server logs.
- **Voice:** the recording is deleted right after transcription. The wake word runs fully on the device; nothing is sent until "Gubbi" is heard.
- **Exported components:** only the launcher activity is exported.
- **Dependencies:** 88 hosted packages checked against pub.dev advisories. Two advisories matched package names (`http` below 0.13.3, `shared_preferences_android` 2.3.3); the versions used (1.7.0 and 2.5.5) are not affected.

## Accepted for family use, to revisit before a public release

1. **Keys live on the tablet.** A determined adult with a rooted device could extract them. For a public app, move AI calls behind a small server (for example Firebase Cloud Functions) so no provider key ships on devices.
2. **The output check is a word list.** It catches obvious failures, not subtle ones. For a public app, add a moderation model pass (for example OpenAI's free moderation endpoint or a second Claude call) and a red-team prompt set run before every release.
3. **No certificate pinning.** Acceptable with system trust on a family device; reconsider for a public release.
4. **Grown-ups gate is a sum, not a PIN.** Fine at home; a public release should offer an optional parent PIN, which Apple and Google kids programs also favour.
