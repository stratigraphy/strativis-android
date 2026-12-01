# Strativis for iPhone and iPad (`v1.8.3`, Build `37`)

The iOS app is a native Swift wrapper (`ios/Strativis/`) around the same web app
as the Android version (`app/src/main/assets/www`). Nothing is copied: the Xcode
project references `../app/src/main/assets/www` directly, so one change to the
shared UI, drawing engine or R export (`sv_export.js`) updates both Android and iOS.

| Android (`app/src/main/java`)               | iOS (`ios/Strativis`)                                      |
|---------------------------------------------|------------------------------------------------------------|
| `AssetServer.java` (`http://127.0.0.1`)     | `AssetSchemeHandler.swift` (`strativis://app/`)            |
| `MainActivity.java`, `window.AndroidBridge` | `WebViewController.swift`, the same `window.AndroidBridge` |
| Rotation vector sensor + portrait lock      | Core Motion (gravity × magnetic field) + portrait lock     |
| "Save as" dialog (`ACTION_CREATE_DOCUMENT`) | "Save to Files" dialog (`UIDocumentPickerViewController`)  |
| Camera through `PhotoProvider.java`         | Native iOS Camera & Photo Library sheet                    |
| Play build without donation link            | iOS edition: the build copies `web/edition.js` over `www/edition.js` and removes the donation and Google Play strings from the translations (postBuildScripts in `project.yml`); the build fails if any is left. The iOS app has no switched-off features (Guidelines 3.1.1 and 5.6) |

Bundle identifier: `org.strativis.app`. Targets iOS 15.0 or newer, universal for iPhone and iPad.

## Building

There is no checked-in `.xcodeproj` directory; [XcodeGen](https://github.com/yonaskolb/XcodeGen)
generates `Strativis.xcodeproj` from `project.yml`.

* **Without a Mac (GitHub Actions):** `.github/workflows/ios.yml` compiles on `macos-26` (Xcode 26).
* **On a Mac:** `brew install xcodegen`, then `cd ios && xcodegen generate && open Strativis.xcodeproj`.

## Testing on This Windows PC

1. **Local Windows Virtual iOS Simulators:**
   - `D:\Apps\iOS_Simulator\iOS_Simulator_Studio.exe` (Desktop shortcut `iOS Simulator`) runs the live `assets/www` bundle inside iPhone 16 Pro / iPhone SE / iPad Pro viewports with CoreMotion 3D sliders, GPS prompt simulation, keyboard lift, and one-click GitHub `macos-26` Xcode builds + Appetize cloud streaming.
   - `D:\Apps\Strativis\ios_simulator_pc\Strativis_iOS_Simulator.exe --self-test <out.png>` runs automated headless verification.
2. **Real Xcode Simulator Build in Browser (Appetize):**
   - Push to GitHub (or click **Build Strativis.app on Mac** in `iOS Simulator Studio`) to compile `Strativis-simulator.zip` with `xcodebuild` on `macos-26`, then upload it to [appetize.io](https://appetize.io).

## Distribution Without a Paid Apple Account

1. **Installable Safari Web App (`web/README.md`):** Open the GitHub Pages URL in Safari and tap **Share > Add to Home Screen** (works offline).
2. **Unsigned IPA Sideloading:** Every GitHub Actions run produces `Strativis-unsigned.ipa` (`sideload` job) for AltStore Classic, SideStore, or Sideloadly (`ios/altstore/source_classic.json`).

## Publishing to the Apple App Store (Paid Apple Developer Program)

The **release** job in `.github/workflows/ios.yml` (`Actions > iOS > Run workflow > Sign and upload to App Store Connect = true`) archives, signs, and uploads directly to App Store Connect using four GitHub repository secrets:
- `APPLE_TEAM_ID` — 10-character Apple Developer Team ID
- `ASC_KEY_ID` — App Store Connect API Key ID
- `ASC_ISSUER_ID` — App Store Connect Issuer ID (UUID)
- `ASC_KEY_P8` — Full contents of `AuthKey_<KEY_ID>.p8`

Store listing copy, review notes, privacy answers, and category settings are ready in `D:\Apps\Strativis\app_store\store_listing.txt`.

## Version Synchronisation

Update `MARKETING_VERSION` in `ios/project.yml` together with `versionName` in `app/build.gradle.kts`. In App Store Connect uploads via GitHub Actions, `CURRENT_PROJECT_VERSION` is automatically set to `${{ github.run_number }}`.
