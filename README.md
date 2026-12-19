# Jarvis X

This is an Xcode project. It is the iPhone app, not the website.

## Run it

1. Unzip this folder on your Mac.
2. Open `JarvisX.xcodeproj` in Xcode.
3. At the top, choose an iPhone simulator, or your iPhone.
4. Press Run.

If Xcode asks for a signing team, pick your Apple ID under Signing & Capabilities. The simulator usually runs without one. A real iPhone needs a team.

Then open Settings in the app, paste your xAI key, and tap Test connection. Save key puts it in the iPhone Keychain. The app does not include a key.

## What works

- Jarvis X, Bond, Moneypenny, Splinter, Atlas, Link, Therapist, and Don Juan.
- Voices are Grok, not the iPhone voice: Jarvis X is Lux, Moneypenny is Eve, Sofia is Ursa, Q is Sirius.
- Tap Talk, or turn on Hands-free and say "Hey Jarvis".
- Look uses the iPhone camera and sends one frame. The simulator usually has no camera, so Look is for a real iPhone.
- Memory stays on the phone.

Atlas only says: Be calm. God is watching. Don't let this man get to you.

## What this is not

Ray-Ban Meta is not connected. There is no Meta package to fetch, so the project builds without it. The bundle id is `com.jarvisx.billy.ios`, so it can be installed beside Jarvis 2.1.3.

The microphone is more reliable on a real iPhone than in the simulator. Typing works in both.
