# Voice Call app

## Run locally (3 terminals)
```bash
livekit-server --dev --bind 0.0.0.0     # call audio
cd backend && npm run dev               # API
cd application && flutter run           # app
```

On a real phone (same Wi-Fi as the computer):

```bash
flutter run --dart-define=API_URL=http://YOUR_LAN_IP:3000
```

`LIVEKIT_URL` in `backend/.env` must use the same LAN IP (`ipconfig getifaddr en0`).

On the Android emulator, `emulator -avd <name> -no-audio` avoids a crash seen when it used the computer's microphone.

## Current limits
- Incoming calls appear only while the app is open on the home screen.
- No ringtone yet.
- The assistant does not answer calls yet.

## Tests
`flutter test`
