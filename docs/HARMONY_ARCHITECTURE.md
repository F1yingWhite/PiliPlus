# PiliPlus HarmonyOS + Android Dual-Platform Architecture

This document describes how `F1yingWhite/PiliPlus` supports **HarmonyOS (OHOS)** alongside **Android** while syncing daily with upstream [`bggRGjQaUbCoE/PiliPlus`](https://github.com/bggRGjQaUbCoE/PiliPlus) at near-zero merge-conflict cost.

---

## 1. Core Principle: Android Stays Android, HarmonyOS Lives in Isolated Modules

- **Android (and iOS / Desktop)** remains **100% upstream PiliPlus** (plus the existing `lib/bili_stream/` gRPC + CDN failover engine). Every HarmonyOS UI override is gated behind `HarmonyPlatform.isHarmony` and short-circuits to `null` / no-op on non-HarmonyOS builds.
- **HarmonyOS** adds its own platform host (`ohos/`), native plugin bridge (`ohos_plugins/`), ephemeral dependency override tooling (`tool/ohos_*`), and self-contained Dart UI/motion/feature module (`lib/harmony/`).

```mermaid
flowchart TB
    UP["Upstream bggRGjQaUbCoE/PiliPlus (main)"] -->|"Daily sync/upstream-YYYYMMDD"| FORK["F1yingWhite/PiliPlus (main)"]

    subgraph SHARED["Upstream Core (99%+ untouched)"]
        LIB["lib/** (pages, grpc, http, models, services)"]
        HOOKS["<10 Thin Hooks (1-3 lines each, gated by HarmonyPlatform.isHarmony)"]
        STREAM["lib/bili_stream/ (PlayViewUnite gRPC + CDN failover)"]
        PUB["pubspec.yaml (100% untouched)"]
    end

    subgraph ANDROID["Android Build (100% Upstream UX)"]
        AND["android/ + standard Flutter 3.50.x"]
        APK["sync-and-build.yml -> PiliPlus_Stream_*_arm64-v8a.apk"]
    end

    subgraph OHOS["HarmonyOS Build (Isolated, 0-Conflict)"]
        HLIB["lib/harmony/ (Tokens, Liquid Glass, Motion, Reply Share, Facade)"]
        HOST["ohos/ (EntryAbility, bilimpv C++, AVSession/PiP, FormAbility)"]
        PLUG["ohos_plugins/bili_harmony_native/ (ArkTS <-> Dart bridge)"]
        OVR["tool/ohos_pubspec.dart -> pubspec_overrides.yaml (gitignored)"]
    end

    FORK --> SHARED
    HOOKS -->|"!isHarmony -> upstream default"| AND
    HOOKS -->|"isHarmony -> HarmonyOverrides"| HLIB
    PUB --> AND
    PUB -->|"read-only input"| OVR
    OVR --> HOST
    HLIB --> PLUG
    PLUG --> HOST
    AND --> APK
```

### Directory Ownership Map

| Path | Owner | Touched by Upstream? | Merge Conflict Risk |
| --- | --- | --- | --- |
| `lib/harmony/**` | HarmonyOS Dart module (tokens, liquid glass, motion, Reply Share, `HarmonyOverrides`) | Never | **Zero** |
| `ohos/**` | HarmonyOS ArkTS host, C++ `bilimpv` / `bili_avmux`, `FollowUpdatesFormAbility` | Never | **Zero** |
| `ohos_plugins/**` | HarmonyOS federated/native Flutter plugins (`bili_harmony_native`, etc.) | Never | **Zero** |
| `tool/ohos_*` | Local OHOS `pubspec_overrides.yaml` generator & 1-command HAP build script | Never | **Zero** |
| `docs/HARMONY_ARCHITECTURE.md` | Dual-platform architecture & sync runbook | Never | **Zero** |
| `.github/workflows/sync-upstream.yml` & `sync-and-build.yml` | Daily upstream merge, verification, and Android APK release CI | Never | **Zero** |
| `.gitignore` | Minimal EOF append for `pubspec_overrides.yaml` & OHOS build artifacts | Rarely | Minimal |
| `lib/bili_stream/**` & `test/bili_stream_test.dart` | Custom PlayViewUnite gRPC & dynamic CDN failover engine | Never | **Zero** |
| `<10` Thin-Hook files in `lib/` | 1–3 line delegates to `HarmonyOverrides` behind `HarmonyPlatform.isHarmony` | Occasionally | Low (trivial 1-line re-apply) |
| `pubspec.yaml`, `android/`, `ios/`, `windows/`, `linux/`, `macos/` | Upstream PiliPlus | Frequently | **Zero** (keep untouched!) |

---

## 2. The Strict Thin-Hook Rule (`<10` Upstream Files)

To keep daily upstream merges effortless, **never fork or heavily edit upstream pages in `lib/pages/**`**. All HarmonyOS-specific widgets, transitions, themes, and features live inside `lib/harmony/` and are invoked through `lib/harmony/harmony_overrides.dart`.

### Hard Constraints
1. **Budget**: Strictly **fewer than 10 files** in upstream `lib/` may contain HarmonyOS hooks.
2. **Size**: Each hook is **1–3 lines**, calling a single facade method on `HarmonyOverrides` guarded by `HarmonyPlatform.isHarmony`.
3. **Android invariance**: When `HarmonyPlatform.isHarmony == false` (default on Android/iOS/Desktop), every hook is a strict no-op returning upstream behavior unchanged.
4. **Preview flag**: Pass `--dart-define=FORCE_HARMONY_UI=true` on any desktop/Android debug build to preview `lib/harmony/` UI without an OHOS device.
5. **Dart syntax compatibility**: Code under `lib/harmony/` should stay compatible with **Dart `>=3.12`** (current `flutter_ohos` toolchain) while passing `flutter analyze --no-fatal-infos` on upstream **Dart `3.14+`**.

### Wired Thin-Hook Injection Points (5 Files)

| # | Upstream File | Exact Location | Hook Purpose (100% gated by `HarmonyPlatform.isHarmony`) |
| --- | --- | --- | --- |
| 1 | `lib/utils/platform_utils.dart` | `PlatformUtils.isOhos`, `isMobile` | Add `@pragma("vm:platform-const") isOhos` (`Platform.operatingSystem == 'ohos'`) and include HarmonyOS in `PlatformUtils.isMobile` without affecting Android/iOS/Desktop |
| 2 | `lib/main.dart` | `main()`, `MyApp.getAllTheme()`, `MyApp.build()` | Bootstrap `HarmonyOverrides.init()` (wires `HarmonyNativeBridge` MethodChannels), apply `HarmonyOverrides.buildTheme(...)` for light/dark themes, and set `HarmonyOverrides.defaultTransition` |
| 3 | `lib/router/app_pages.dart` | `Routes.getPages` | Wrap route page builders via `HarmonyOverrides.resolveHarmonyPage(...)` when `HarmonyPlatform.isHarmony` |
| 4 | `lib/utils/page_utils.dart` | `PageUtils.toVideoPage()` | Push `/videoV` via `HarmonyOverrides.pushSinkRoute(...)` (mirrored launcher-style video background sink transition, preserving all arguments/`off`/GetX routing) |
| 5 | `lib/pages/video/reply/widgets/reply_item_grpc.dart` | `_morePanel()` (after `保存评论`) | Add `分享评论卡片` tile calling `HarmonyOverrides.showReplyShareSheet(...)` |

*(Optional Phase 3 player hooks, if not shimmed via `pubspec_overrides.yaml`, would add at most 2 files: `lib/plugin/pl_player/controller.dart` and `lib/plugin/pl_player/widgets/simple_video_texture.dart` — keeping total upstream touchpoints <=7, well below the `<10` budget. Existing stream-engine hooks from commit `908124aa0` remain in `lib/common/constants.dart`, `lib/http/api.dart`, `lib/http/video.dart`, `lib/utils/video_utils.dart`, and `lib/plugin/pl_player/controller.dart` and are tracked alongside HarmonyOS hooks in CI.)*

---

## 3. Zero-Conflict Dependency Overrides (`pubspec_overrides.yaml`)

Upstream `pubspec.yaml` must stay **100% unmodified** in Git so upstream dependency bumps never cause merge conflicts.

### Why Overrides Are Needed
- Upstream `pubspec.yaml` pins `environment: { sdk: ">=3.14.0", flutter: 3.50.4 }` and depends on native plugins (`media_kit`, `audio_service`, `flutter_inappwebview`, `saver_gallery`, `piliplus_share`, `flutter_volume_controller`, `screen_brightness_platform_interface`, `wakelock_plus`, etc.) that lack upstream OHOS implementations.
- Local HarmonyOS Flutter (`C:\src\flutter_ohos`) currently runs **`Flutter 3.44.9+ohos-1.0.0` (Dart `3.12.2`)** (until `openharmony-tpc/flutter_flutter` `oh-3.50.x` reaches release stability).

### How the Ephemeral Override Pipeline Works
1. **`tool/ohos_pubspec.dart`** reads `pubspec.yaml` **read-only** and writes a gitignored **`pubspec_overrides.yaml`** at the repo root that:
   - Maps HarmonyOS-native capabilities to `ohos_plugins/bili_harmony_native` (and any companion `ohos_plugins/*` stubs/bridges);
   - Redirects supported plugins to `openharmony-tpc/flutter_packages` OHOS forks;
   - Maps Android/Desktop-only plugins to safe OHOS no-ops where needed.
2. **`tool/ohos_build.ps1`** runs on Windows in one command:
   - Invokes `tool/ohos_pubspec.dart` to generate `pubspec_overrides.yaml`;
   - Runs `C:\src\flutter_ohos\bin\flutter.bat pub get` and `flutter build hap` (handling any ephemeral SDK constraint staging outside tracked `pubspec.yaml` when Dart 3.12 vs 3.14 constraints differ);
   - Leaves `pubspec.yaml` and `git status` completely clean.
3. **`.gitignore`** ignores `pubspec_overrides.yaml` plus OHOS build directories (`.hvigor/`, `ohos/.hvigor/`, `ohos/oh_modules/`, `ohos/entry/oh_modules/`, `ohos/entry/build/`, `ohos/build/`).

---

## 4. Daily Upstream Sync CI & Conflict Resolution Playbook

### Workflow Architecture (Single Daily Cron, Zero Duplication)

| Workflow | Trigger | Responsibility |
| --- | --- | --- |
| [`.github/workflows/sync-upstream.yml`](../.github/workflows/sync-upstream.yml) | Daily `cron: "0 2 * * *"` (10:00 Asia/Shanghai) + `workflow_dispatch` | Fetches `bggRGjQaUbCoE/PiliPlus@main`, merges into `sync/upstream-YYYYMMDD`, verifies `lib/harmony/` + `lib/bili_stream/` with `flutter analyze` & `flutter test`, opens PR (auto-merging when clean + verified on schedule or `auto_merge: true`), then invokes Android APK build. |
| [`.github/workflows/sync-and-build.yml`](../.github/workflows/sync-and-build.yml) | `workflow_call` (from `sync-upstream.yml`) + `workflow_dispatch` | Builds & signs `PiliPlus_Stream_<version>_arm64-v8a.apk`, publishes GitHub Release `stream-<upstream>-<synced>`, and uploads `Android_arm64-v8a` artifact. |

### Clean Merge Flow
1. `prepare_sync` checks out `origin/main`, fetches `upstream/main`, creates `sync/upstream-YYYYMMDD`, and runs `git merge --no-edit --no-ff upstream/main`.
2. Verifies protected paths (`lib/harmony/`, `ohos/`, `ohos_plugins/`, `tool/ohos_*`, `lib/bili_stream/`, sync workflows) are intact and reports whether any of the `<10` thin-hook files or `pubspec.yaml` were touched upstream.
3. `verify_and_pr` applies upstream's `lib/scripts/patch.ps1 android`, runs `flutter pub get`, verifies:
   - `flutter analyze --no-fatal-infos --no-fatal-warnings lib` (ensuring `lib/harmony/` compiles against latest upstream `lib/`),
   - `flutter analyze --no-fatal-infos lib/harmony` (when present),
   - `flutter analyze --no-fatal-infos lib/bili_stream lib/http/video.dart lib/utils/video_utils.dart lib/plugin/pl_player/controller.dart`,
   - `flutter test test/bili_stream_test.dart` (plus any `test/harmony*_test.dart`).
4. Opens a PR with commit log, thin-hook watchlist report, and verification results. On scheduled runs (or `workflow_dispatch` with `auto_merge: true`), merges the PR into `main` and triggers `sync-and-build.yml` to build & publish the Android APK release automatically.
5. If `flutter analyze` or `flutter test` fails after a clean merge (e.g., an upstream signature change broke a call in `lib/harmony/`), CI opens a **Draft PR** with the exact error output and skips auto-merge.

### Conflict Resolution Playbook (~2 Minutes)
When `git merge upstream/main` hits a conflict:
- CI aborts the dirty merge, pushes `upstream/main` to `sync/upstream-YYYYMMDD`, and opens a **Draft PR** (falling back to a GitHub Issue if PR permissions or workflow-file changes block push) listing the **exact conflicting files** (isolated HarmonyOS directories are guaranteed conflict-free).
- Resolve locally in minutes:

```bash
git fetch origin
git fetch upstream
git checkout -B sync/upstream-$(date -u +%Y%m%d) origin/main
git merge upstream/main

# 1. Inspect the few conflicting lines (almost always a 1-3 line thin hook or bili_stream hook):
git status --short

# 2. Keep upstream's surrounding logic and preserve our 1-3 line HarmonyOS/stream hook.
# 3. Verify locally (optional if Flutter 3.50 is installed):
#    flutter analyze --no-fatal-infos lib/harmony lib/bili_stream
#    flutter test test/bili_stream_test.dart

git add -A
git commit
git push --force-with-lease origin HEAD
```

Then mark the Draft PR ready and merge; trigger `Sync Upstream & Build Android APK` (`sync-and-build.yml`) manually if you want an immediate release build.

> **Secret note (`SYNC_PAT`)**: If upstream modifies `.github/workflows/*`, GitHub's default `GITHUB_TOKEN` cannot push workflow changes. Configure a repository secret `SYNC_PAT` with `repo` + `workflow` scopes so daily sync handles upstream workflow updates seamlessly.

---

## 5. Phased Migration Checklist from `biliharmony` (`5a045bc`)

Reference source: `C:\Users\f1yin\code\biliharmony` at commit `5a045bc` (native HarmonyOS ArkTS) and `ca439ed` (prior Flutter-OHOS host scaffold).

### Phase 1 — Dual-Platform Scaffolding & Zero-Conflict Foundation
- [x] **Daily Upstream Sync CI & Docs**: `.github/workflows/sync-upstream.yml`, reusable `.github/workflows/sync-and-build.yml`, `.gitignore` OHOS entries, `docs/HARMONY_ARCHITECTURE.md`.
- [x] **SDK & Plugin Compatibility Audit**: Completed `pubspec.yaml` 91/91 dependency audit (`tool/ohos_pubspec.dart` + `tool/ohos_build.ps1 -ReportOnly -StrictAudit`, 0 unclassified) and thin-hook signatures.
- [x] **HarmonyOS Dart Module (`lib/harmony/`)**: Ported `HarmonyTheme` / `HarmonySurfaceTokens` / `HarmonyLayoutTokens` / `HarmonyTypographyTokens`, `HarmonyMotionTokens` / `HarmonySinkPageRoute` mirrored sink transition, `HarmonyLiquidGlassHeader` / `HarmonyFloatingDock` liquid glass widgets, `HarmonyReplyShareCard` / `HarmonyReplyShareSheet` / `HarmonyReplyShareExporter`, and `HarmonyOverrides` facade.
- [x] **HarmonyOS Host & Plugin Bridge (`ohos/`, `ohos_plugins/`, `tool/ohos_*`)**: Scaffolded `ohos/` Flutter host, `ohos_plugins/bili_harmony_native/`, `tool/ohos_pubspec.dart`, and `tool/ohos_build.ps1`.

### Phase 2 — Thin-Hook Wiring & First Bootable Builds
- [x] Wire 5 thin hooks into upstream `lib/` strictly behind `HarmonyPlatform.isHarmony` + `HarmonyNativeBridge` raw MethodChannel facade in `lib/harmony/`.
- [ ] Verify Android release APK builds cleanly and renders 100% upstream PiliPlus UI with zero regressions.
- [ ] Verify `tool/ohos_build.ps1` compiles an OHOS HAP (`x86_64` simulator & `arm64-v8a` device) without modifying `pubspec.yaml`, and launches into the home feed.

### Phase 3 — Core HarmonyOS Pages, Reply Thread Tree & Native Bridges (from `biliharmony@5a045bc`)
- [x] **Core HarmonyOS Page Overrides (`lib/harmony/pages/`, `lib/harmony/adapters/`)**: Implemented and registered all 5 HarmonyOS route overrides inside `HarmonyOverrides.init()`:
  - `'/'` -> `HarmonyMainShell` (`HarmonyFloatingDock` + `HarmonySinkProgress` mirrored background sink synced with `HarmonySinkPageRoute`)
  - `'/home'` -> `HarmonyHomePage` (progressive top blur + `HarmonyLiquidGlassHeader` + handedness-aware floating sub-tabs capsule)
  - `'/dynamics'` -> `HarmonyDynamicsPage` (liquid-glass header + `FloatingDynTypeFilter` pill + `HarmonyDynamicUpSidebar`)
  - `'/dynamicDetail'` -> `HarmonyDynamicDetailPage` (`HarmonyImmersiveDynamicHeader` + separated editorial surfaces)
  - `'/videoV'` -> `HarmonyVideoDetailPage` (OLED theme scope + `HarmonyVideoToolbar` + route/sink coordination composing `VideoDetailPageV`)
- [x] **DFS Sub-Reply Thread Sheet (`lib/harmony/features/reply_tree/`)**: Ported `HarmonyReplyTree`, `HarmonyReplyThreadGuides`, `HarmonyReplyThreadStickyBar`, and `HarmonyReplyThreadSheet` (exposed via `HarmonyOverrides.showReplyThreadSheet(...)`).
- [ ] Port & wire native C++ playback engine (`entry/src/main/cpp/bilimpv.cpp`, `mpv_session.cpp`, `bili_avmux.cpp`, `player_codec_capability.cpp`) via `ohos_plugins/bili_harmony_native` XComponent/texture channel.
- [ ] Connect `lib/bili_stream/` (`PlayViewUnite` gRPC + dynamic CDN failover) to the OHOS player controller.
- [ ] Wire HarmonyOS system services: `PlayerAvSessionHelper` (AVSession media controls), `PlayerPictureInPicture` (PiP), `PhotoLibrarySaver` (Reply Share & video screenshot gallery save), `systemShare`, brightness/volume/wakelock, immersive status bar, and haptics.

### Phase 4 — Signature HarmonyOS UX Parity & Verification
- [ ] Verify liquid glass headers (`HarmonyLiquidGlassHeader`, `HarmonyImmersiveDynamicHeader`, `HarmonyFloatingDock`) on Home, Dynamics, Dynamic Detail, and Video Detail pages on real HarmonyOS device/emulator.
- [ ] Verify mirrored launcher-style video background sink transition (`HarmonySinkPageRoute` -> `HarmonySinkProgress` -> `HarmonyMainShell`) and `HarmonyPlayerControlsMotion` physics on real HarmonyOS device/emulator.
- [ ] Verify end-to-end **Reply Share** (`HarmonyReplyShareCard` multi-theme preview -> high-DPI PNG capture -> HarmonyOS photo gallery save & system share) and **Reply Thread Tree** (`HarmonyReplyThreadSheet`).
- [ ] Bridge `FollowUpdatesFormAbility` desktop widget refresh from Flutter account/dynamic updates.
- [ ] Validate automated daily `sync-upstream.yml` dry run + conflict Draft PR path + Android APK release pipeline end-to-end.
