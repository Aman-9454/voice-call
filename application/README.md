# Voice Call app

## Run
```bash
flutter run
```

The app uses the backend deployed on Railway.

## Use a backend on your computer instead
Run these in three terminals:

```bash
livekit-server --dev --bind 0.0.0.0     # call audio
cd backend && npm run dev               # API
cd application && flutter run --dart-define=API_BASE_URL=http://YOUR_LAN_IP:3000/api
```

Get your LAN IP with `ipconfig getifaddr en0`, and use the same IP in `LIVEKIT_URL` in `backend/.env`. A real phone must be on the same Wi-Fi.

On the Android emulator, `emulator -avd <name> -no-audio` avoids a crash seen when it used the computer's microphone.

## Current limits
- Incoming calls arrive over a WebSocket, so they ring only while the app is open.
- No ringtone yet.
- The assistant saves notes and the conversation (see Call notes), but no audio recording.

## Tests
`flutter test`

## Seeing only the API log
`flutter run` also shows Android's own messages. For the app's URL, request and response lines alone, run this in a second terminal:

```bash
~/Library/Android/sdk/platform-tools/adb logcat -s flutter:I -v raw
```

Passwords and tokens are printed as `***` (see `lib/utils/logger.dart`). Messages received over the WebSocket are printed too.
