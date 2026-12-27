# Voice call backend

## Setup
1. `npm install`
2. `cp .env.example .env`, then fill in `MONGODB_URI` and `JWT_SECRET`
3. `npm run dev`

No Atlas account yet? `npm run dev:memory` runs with a temporary database.

`npm test` runs the API tests.

## Calls (LiveKit)
Free local server: `brew install livekit`, then `livekit-server --dev --bind 0.0.0.0` and set

```
LIVEKIT_URL=ws://YOUR_LAN_IP:7880
LIVEKIT_API_KEY=devkey
LIVEKIT_API_SECRET=secret
```

Get your LAN IP with `ipconfig getifaddr en0`. These dev keys are public: use only on a trusted network.
To use LiveKit Cloud instead, put your project's URL, key and secret in `.env`.

## Assistant
Set `GOOGLE_API_KEY` (free key from https://aistudio.google.com/apikey). When a call is declined or rings out,
the callee's assistant joins the room and talks to the caller through Gemini Live, using the callee's settings.

- The call's status is `assistant` while it is talking. Only the caller can end it then.
- A conversation is cut off after 3 minutes, to protect the free quota.
- The assistant hangs up by itself after saying goodbye.
- After the call, the conversation and a summary are saved as the callee's note. No audio is recorded.
- `GEMINI_NOTES_MODEL` changes the model that writes the summary (default `gemini-flash-lite-latest`).
- On Gemini's free tier, Google may use the audio to improve its products.
- `GEMINI_MODEL` changes the model (default `gemini-3.8-live`).

## API
| Method | Path | Auth | Body |
|---|---|---|---|
| POST | /api/auth/register | no | name, email, password (8+ characters) |
| POST | /api/auth/login | no | email, password |
| GET | /api/users/me | Bearer | |
| GET | /api/settings | Bearer | |
| PATCH | /api/settings | Bearer | any of: enabled, assistantName, languages, tone, status, instructions, answerAfterSeconds |
| POST | /api/calls | Bearer | email of the person to call |
| GET | /api/calls/incoming | Bearer | |
| GET | /api/calls/:id | Bearer | |
| POST | /api/calls/:id/answer | Bearer (callee) | |
| POST | /api/calls/:id/decline | Bearer (callee) | |
| POST | /api/calls/:id/end | Bearer (either side) | |
| GET | /api/notes | Bearer | |
| GET | /health | no | |
| WebSocket | /ws | Bearer header | server sends `{type: "call", call}` on every call change |
