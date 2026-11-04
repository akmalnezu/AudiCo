# AudiCo UI demo

The active UI is `AudiCoShell`, `onboarding.dart`, `shop_flow.dart`, and `account_flow.dart`, using shared `widgets/design.dart` and the light theme. Older standalone screen/dialog components remain in the repository but are not routed by the redesigned app.

## Connected flows
- Welcome → login/register (validated email, eight-character sample password, visibility control) → permissions explanation → home.
- Marketplace search/category → detail and local preview → checkout → explicit simulated confirmation → success → session history/library.
- Profile → edit identity, security/help disclosure, subscription checkout, saved packs, offline simulation, logout.
- PRO costs Rp29.000 in the illustrative monthly checkout; the status changes only after explicit simulated success.
- Canceling confirmation leaves a pending order; backing out before requesting payment creates no order. History starts empty. Logout clears identity, orders, library and PRO state.

## Deliberate boundaries
This is an in-memory UI prototype, not a secure authentication or commerce service. Do not enter real passwords. No native overlay/capture permissions are requested, no AI service is connected, and no money is charged. Google/reset-password actions explain their unavailability. Offline mode is explicitly user-selected simulation, not network detection. Three bundled assets (Forest.mp3, Night.mp3, Rain.mp3) are available locally; the detail screen identifies the exact example used. Cyberpunk has no preview rather than pretending another clip is unique content. PRO features are concepts, not activated native capabilities. Restarting the app clears session data.

## Verification
`flutter test` exercises registration/login/editing, unavailable providers, password visibility, category/search behavior, cancel/success payments, history filtering, PRO, offline, logout isolation, and a 320×640 viewport (including checkout). `flutter analyze` checks the entire repository. Both debug APK and web build are supported.

Build commands:
```
flutter test
flutter analyze
flutter build apk --debug
flutter build web
```

APK: `build/app/outputs/flutter-apk/app-debug.apk`
Web: `build/web`

Visual browser checks were performed at 390×844 on welcome and marketplace. Native audio playback and OS integrations still require device-level testing; native scan integrations are intentionally not implemented.
