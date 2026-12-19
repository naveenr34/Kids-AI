# Gubbi: a kid-safe AI buddy

Gubbi (ಗುಬ್ಬಿ, "sparrow") is a voice-first AI helper for children aged 3 to 10. It runs on Amazon Fire tablets first, then Android and iOS, from one Flutter codebase.

- The child taps the big yellow button and asks out loud; Gubbi answers in a slow, calm voice.
- English, Kannada, or a mix of both.
- Two age bands (3 to 5, 6 to 10) shape the answer length and how gently stories are told.
- Trivia, science, animals, stories, Indian festivals, gods and history, told respectfully.
- Say "Gubbi" to call it hands-free (wake word runs on the tablet only; needs a free Picovoice key).
- Knows about 130 topics offline, in English and Kannada (Rama, Krishna, Hanuman, Vishnu's avatars, Shiva, Ganesha, festivals, Karnataka saints and history, India facts, everyday science). These are answered instantly with no internet and no AI key. Edit `tool/knowledge_src.py` and run it to add more.
- Remembers answers on the tablet, so a repeat question is answered without calling any AI.
- Works with Claude, Gemini and ChatGPT (OpenAI). A grown-up sets the order; when one key runs out, Gubbi uses the next, and when all are out it asks a grown-up to sign in or add a key.

## Safety and privacy

- Rules for every answer live in `lib/ai/prompt.dart` (age band, language, soft handling of scary topics, no personal details, "talk to a grown-up" for worrying messages).
- Personal details such as phone numbers or addresses are caught on the tablet and never sent.
- The child's voice recording is deleted straight after it is turned into text.
- API keys are stored encrypted on the device (Android Keystore). There is no server of our own.
- Settings sit behind a grown-ups question (a times-table sum).

## Testing

- `flutter test` runs unit tests, end-to-end flow tests with fake AI services, and kid-friendly UI checks (tap target size, text contrast, labels) at four Fire tablet screen sizes.
- `flutter test integration_test` runs the full flow on a real device or emulator; CI runs it on an Android 11 emulator (the base of Fire OS 8).
- `flutter test test/screenshots --run-skipped --update-goldens` renders the screens to `test/screenshots/out/` for UI review.
- Security review: [docs/SECURITY_REVIEW.md](docs/SECURITY_REVIEW.md).

## Install on a Fire tablet

1. Open the latest **Build Fire tablet APK** run under the repo's Actions tab and download `gubbi-fire-tablet-apk`.
2. On the tablet: Settings → Security & Privacy → Apps from Unknown Sources → allow your browser or file manager.
3. Copy the APK to the tablet and open it to install.
4. Open Gubbi → Grown-ups (answer the sum) → add at least one key:
   - Gemini: aistudio.google.com/apikey (free tier available; speech also needs Gemini or OpenAI)
   - OpenAI: platform.openai.com/api-keys
   - Claude: console.anthropic.com
5. Optional: turn on "Listen for Gubbi" and add a free Picovoice AccessKey. Until the trained "Gubbi" word files are added to `assets/wake/`, the test word is "Bumblebee".

## Develop

```
flutter pub get
flutter test
flutter run
```

Code map: `lib/ai/providers.dart` (Claude, Gemini, OpenAI calls and speech-to-text), `lib/ai/brain.dart` (fallback order), `lib/voice.dart` (recording and soothing text-to-speech), `lib/screens/` (child and grown-up screens).
