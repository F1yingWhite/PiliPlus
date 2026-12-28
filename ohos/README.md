# PiliPlus HarmonyOS (OHOS) Host

Zero-conflict HarmonyOS platform host for PiliPlus. Upstream `pubspec.yaml`, `android/`, `ios/`, and desktop targets stay untouched.

## Bundle ID & Signing

- Default `bundleName` in `AppScope/app.json5`: `com.piliplus.ohos` (intentionally separate from `com.piliplus.harmony` so both apps can be installed side-by-side on the same device or emulator).
- For signed device builds, configure `signingConfigs` in `ohos/build-profile.json5` via DevEco Studio (do not commit private `.p12`/`.p7b`/`.cer` credentials) or override `bundleName` locally to match your AGC signing profile.

## Native Modules & Host Plugins

- `entry/src/main/cpp/`: `libbilimpv.so` (`bilimpv.cpp`, `mpv_session.cpp`, `player_codec_capability.cpp`) and `libbiliavmux.so` (`bili_avmux.cpp`).
- `entry/libs/arm64-v8a/`: prebuilt `libmpv.so` and `libdep.so` for real HarmonyOS ARM64 devices.
- `entry/src/main/ets/bili_plugins/`:
  - `BiliPlayerPlugin`: `libbilimpv.so` + `AVPlayer` fallback over Flutter `TextureRegistry` (`com.piliplus.harmony/player`)
  - `BiliAvSessionPlugin`: `@kit.AVSessionKit` + `@kit.BackgroundTasksKit` (`com.piliplus.harmony/avsession`)
  - `BiliAvMuxPlugin`: `libbiliavmux.so` DASH muxer (`com.piliplus.harmony/avmux`)
  - `BiliMediaExportPlugin`: `PhotoLibrarySaver` (`photoAccessHelper`), `@kit.ShareKit` (`systemShare`), `DocumentViewPicker` (`com.piliplus.harmony/media_export`)
  - `BiliDevicePlugin`: brightness, volume, orientation, immersive bars, keepScreenOn, haptic, device info (`com.piliplus.harmony/device`)
  - `BiliPipPlugin`: `@kit.ArkUI` `PiPWindow` bridge (`com.piliplus.harmony/pip`)
  - `BiliWidgetPlugin`: `FollowUpdatesFormAbility` desktop widget publisher & deep-link router (`com.piliplus.harmony/widget`)
  - `BiliVaultPlugin`: `@kit.AssetStoreKit` + AES-256-GCM vault (`com.piliplus.harmony/vault`)
- `ohos_plugins/bili_harmony_native/`: federated Flutter OHOS plugin (`com.piliplus.harmony/native`) auto-registered via `GeneratedPluginRegistrant`, providing the unified Dart API + native liquid glass material & capability bridge.

## Building

Run from repository root:

```powershell
.\tool\ohos_build.ps1
```
