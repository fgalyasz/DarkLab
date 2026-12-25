# PRD: DarkLab v2.1 — iPhone Tethering (Pro Camera Control, Eye-Focus Live View & Portrait Mode)

- **Status:** Approved
- **Track:** Feature
- **Date:** 2026-12-25
- **Target Release:** `v2.1.0`

## Problem & Goal
iPhone photographers shooting portraits, studio setups, or tripod compositions cannot inspect fine eye focus or exposure on a small phone screen. macOS Continuity Camera only exposes a webcam stream without ProRAW, 48 MP capture, manual exposure, tap-to-focus, or direct Apple Photos saving. DarkLab v2.1 adds a native macOS Tether Studio paired with an ultra-lightweight iOS companion app (`DarkLabTetherIOS`) over USB-C peer-to-peer / Wi-Fi, plus Continuity Camera fallback and a built-in Mock Pro Camera simulator.

## Functional Requirements
- **FR-301 (Discovery & Pairing):** Discover companion iPhones via Bonjour (`_darklab-tether._tcp`) over USB-C and local Wi-Fi using `Network.framework`, and authenticate via 6-digit PIN or QR code (`darklab-tether://pair?...`).
- **FR-302 (Low-Latency Live View):** Stream 30 fps adaptive JPEG live view frames from iPhone to MacBook with live RGB histogram, optional live DarkLab Look preview, and connection/interface badge.
- **FR-303 (Click-to-Focus & AE Split):** Clicking the live canvas maps coordinates accurately (aspect-fit + front mirror) to iPhone `focusPointOfInterest`; `Shift+Click` sets independent `exposurePointOfInterest`; supports `AF-C`, `AF-S`, `AF Lock`, `AE Lock`, and manual focus (`0.00–1.00`).
- **FR-304 (Eye-Focus Inspection & Vision Eye-AF):** Provide 200%/400% Eye-Focus Loupe PIP centered on the focus/eye point, GPU Focus Peaking (red/yellow/cyan), Zebra highlight clipping (>96%), composition grids (Thirds/Golden/Center), live gyro horizon level, and one-key Vision Eye-AF (`E`).
- **FR-305 (Pro Exposure Modes `P / S / ISO / M`):** Support `P` (Auto + 1/3 EV bias), `S` (1/3-stop shutter priority + Auto-ISO cap), `ISO` (1/3-stop ISO priority), and `M` (manual shutter + ISO) using standard 1/3-stop photographic tables (`1/8000`..`1"`, `ISO 50..3200`, `-3.0..+3.0 EV`), plus live `-3..+3 EV` exposure meter and viewfinder HUD.
- **FR-306 (Portrait Mode & Simulated Aperture `f/1.4–f/16`):** Toggleable Portrait Mode capturing `AVDepthData` + `AVPortraitEffectsMatte` with live and saved `CIDepthBlurEffect` simulated aperture (`f/1.4..f/16` in 1/3 stops). Enabling Portrait Mode automatically switches ProRAW/RAW to HEIF and restricts lenses to depth-capable cameras.
- **FR-307 (Lens, Format & Resolution Control):** Dynamically expose hardware lenses (`0.5x`, `1x`, `2x/3x/5x`, `Front`), formats (`ProRAW`, `HEIF`, `JPEG`, `Bayer RAW`, `ProRAW + HEIF`), resolutions (`12 MP`, `24 MP`, `48 MP`), aspect ratios (`4:3`, `3:2`, `16:9`, `1:1`), and quality priority.
- **FR-308 (White Balance & Lighting):** Support Auto and preset WB modes plus custom Kelvin (`2500K–10000K`) + Tint, Flash (`Auto/On/Off`), and continuous Torch brightness.
- **FR-309 (Remote Shutter, Timer, AEB & Intervalometer):** Trigger capture via Mac UI or `Space` / `Cmd+Return`, with `Single`, `3s`/`10s` timer, 3-frame `AEB` bracket, and `Intervalometer`.
- **FR-310 (Apple Photos Direct Save & Quick Review):** Default `.iPhoneApplePhotos` mode saves full-res ProRAW/HEIF/Portrait directly to iPhone Apple Photos (preserving native Portrait depth and ProRAW DNG), returns an instant Quick Review JPEG (<500 ms) to Mac, and auto-links iCloud-synced `PHAsset`s via `PHPhotoLibraryChangeObserver` with zero duplicates.
- **FR-311 (Optional Direct Mac Transfer):** Selectable `.macApplePhotosDirect` mode transfers full-resolution files over USB-C/Wi-Fi and saves directly into Mac Apple Photos (optional album, default `DarkLab Tether`).
- **FR-312 (Develop Handoff):** Session filmstrip on the Tether workspace allows 1-click "Open in Develop" immediately from Quick Review or the linked Apple Photos asset.
- **FR-313 (Tripod Blackout & Telemetry):** Remote Blackout mode dims the iPhone screen to pure black (double-tap wakes locally) while streaming battery %, thermal state, free storage MB, live shutter/ISO/aperture, and roll/pitch telemetry.
- **FR-314 (Continuity Camera Fallback):** When no companion app is paired, users can preview and capture from macOS Continuity Camera (`AVCaptureSession`) with clear notice of companion-only features.
- **FR-315 (Mock Pro Camera Simulator):** Built-in deterministic Mock iPhone 16 Pro camera allows full UI/control testing and `--tether-verify` E2E validation without physical iOS hardware.
- **FR-316 (Personal Team iOS Project):** Provide `Apps/DarkLabTetherIOS/DarkLabTetherIOS.xcodeproj` configured with `CODE_SIGN_STYLE = Automatic` for free Apple ID USB installation via Xcode and documented setup steps.

## Non-Functional Requirements
- **NFR-301:** Live view frame-to-display latency `< 120 ms` over USB-C / local Wi-Fi with stale-frame drop under backpressure.
- **NFR-302:** Quick Review JPEG arrives on Mac within `< 500 ms` after capture completion.
- **NFR-303:** `Packages/DarkLabTether` maintains `>= 95%` deterministic unit test coverage with zero UI/PhotoKit dependencies.
- **NFR-304:** Zero duplicate Apple Photos saves when `.iPhoneApplePhotos` (iCloud default) is active.
- **NFR-305:** `DarkLabTetherIOS` compiles cleanly via `xcodebuild` for iOS 18+ (`iphonesimulator` & `iphoneos`).
