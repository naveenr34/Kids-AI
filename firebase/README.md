# Gubbi backend on Firebase (ready, not deployed)

Needed once Gubbi is a public free app. While it's family-only, the app runs entirely on the tablet.

What it does:
- `askGubbi` Cloud Function: the app sends the child's question here instead of to an AI service. AI keys live in Google Secret Manager, never in the app. Same kid-safe rules, personal-info block and unsafe-answer check as the app, plus Gemini → Claude → OpenAI fallback.
- Shared answer memory in Firestore: one child's answered question is served free to every other child (90-day freshness, worrying or blocked answers never stored).
- Daily question limit per child account (150) to cap the AI bill.
- Firestore rules deny all direct access from devices.
- Hosting: a simple landing page in `public/`.
- Region: asia-south1 (Mumbai).

## Deploy (about 10 minutes, from a laptop)

1. Create a project at console.firebase.google.com (suggested id `gubbi-kids`; update `.firebaserc` if different) and switch it to the Blaze plan (needed for Functions; family-scale use stays within the free quota). Set a budget alert of ₹500 in Google Cloud Billing.
2. Enable Firestore (production mode, asia-south1) and Authentication → Anonymous sign-in.
3. Install the CLI and sign in: `npm install -g firebase-tools && firebase login`
4. Add the AI keys you have (any you skip are simply not used):
   ```
   cd firebase
   firebase functions:secrets:set GEMINI_API_KEY
   firebase functions:secrets:set ANTHROPIC_API_KEY
   firebase functions:secrets:set OPENAI_API_KEY
   ```
5. `firebase deploy`

## Test

`cd functions && npm ci && npm test` (runs in CI on every push).

The app switches to this backend in a later step: a `ServerProvider` that calls `askGubbi` after anonymous Firebase sign-in.
