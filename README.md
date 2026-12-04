# LIVEWALL STUDIO

An offline-first Flutter editor for layered, interactive Android live wallpapers. The editor, device test mode, and Android `WallpaperService` use the **same Dart renderer and trigger/action engine**. This is an implementation, not a web mockup.

## Run

Install Flutter **3.38.5** (Dart 3.10.4), Android SDK 36, and JDK 17. Android minimum: API 24. Connect an Android phone with USB debugging enabled.

```sh
flutter pub get
flutter run
```

```sh
dart format --output=none --set-exit-if-changed lib test
flutter analyze --fatal-infos
flutter test
flutter build apk --debug
```

The debug APK is at `build/app/outputs/flutter-apk/app-debug.apk`. GitHub Actions runs these checks and uploads an APK artifact. A physical phone is required to validate launcher gestures, lock-screen destinations, sensors, and hardware video encoding. Passing unit tests does not certify those device-specific paths.

## First project

“Luffy Gear 5 Demo” is created on first launch. It contains bundled vector demo art: a dark city, a straw-hat normal form, a glowing white transformation, and a caption. **Replace the two character layers with your own Normal/Gear 5 images** using Properties → Replace media. No downloads or copyrighted image assets are required to open the demo.

- Tap the character to crossfade between forms, burst sparks, and vibrate.
- Tilt to move both forms together with depth 20.
- Double-tap to restore Normal.
- Enter full-screen test mode to see FPS, event logs, and simulation controls.

## Editing

Create a blank project or one of five editable presets: Gear Shift, Parallax World, Swipe Story, Touch Magic, Day/Night. The project gallery supports search, recent/name sorting, animated thumbnails, edit, apply, duplicate, and confirmed deletion.

The editor has a 9:19.5 preview and three panels:

1. **Layers:** add image, text, shape, emoji sticker, ambient particle, or MP4 layers; reorder with drag handles; toggle visibility and lock. No fixed layer-count limit is imposed. Actual capacity depends on device memory and media sizes.
2. **Properties:** drag unlocked layers in Edit mode; adjust opacity, scale, rotation, normalized X/Y, width/height, crop, blend, blur, brightness, contrast, saturation, hue, grayscale, sepia, glow, vignette, depth, and edge/gradient masks. Every change updates the preview immediately. Duplicate, rename, or remove the selected layer. Background gradient colors are editable here too.
3. **Triggers:** create a recipe, choose its scope, sensitivity, and actions. Action animations run concurrently in listed order. Recipes and layers are saved locally with a short debounce; Save-and-back flushes changes. Undo retains the most recent 40 editing snapshots.

Use the hand button to switch from dragging to interacting with the preview. Reset restores authored layer states; it never changes the saved project.

### Triggers and actions

| Input | Implementation |
| --- | --- |
| Tap, double-tap | Single tap waits 300 ms so a double-tap does not also trigger a single tap |
| Long press | 500 ms hold |
| Four directional swipes, swipe + hold | Normalized gesture recognition shared with Android wallpaper input |
| Tilt left/right/up/down | Smoothed accelerometer input through `sensors_plus`; continuous parallax runs on every sample |
| Shake | User-accelerometer strength threshold plus sensitivity |
| Home-screen scroll | Native launcher offsets; simulator slider in device test mode |
| Every X seconds | Active-scene time; paused while scene is hidden |
| Unlock | Android `ACTION_USER_PRESENT` receiver |
| Morning/night | Local device time: 06:00–17:59 / 18:00–05:59, evaluated on activation and hour changes |
| Low battery, charging | Native battery receiver; low battery threshold 20% |

Areas: whole screen, selected layer's transformed bounds, or a normalized custom rectangle. Sensitivity affects event strength thresholds; parallax remains continuous. Sensor and system events can be simulated in device test mode.

Actions: switch image layer, fade in/out, zoom in/out, pulse, move, parallax, rotate, shake, bounce, show/hide, flip, spin, wobble, glow pulse, particle burst (fire/sparks/stars/smoke), background color/gradient, local audio, vibration, and two-layer toggle. Add multiple actions to the same recipe to create “fade + particles + vibration.” The toggle action crossfades two distinct layers and works after one layer has become invisible.

## Media and files

Gallery, camera, file picker, and HTTPS URL image import are implemented. MP4 comes from Files. Imported media is copied to private app storage so gallery changes do not break projects. Camera uses the system capture flow; gallery uses the platform picker rather than requesting access to all photos. URL import is the only app feature that intentionally uses the network; it has a timeout, type checks, and a 25 MB download bound. Local media is limited to 200 MB per import.

**Background removal is transparent PNG/WebP support, not on-device AI segmentation.** The cutout toggle preserves alpha or adds a solid backdrop. An opaque JPEG stays opaque. Import a prepared cutout to remove its background. Crop modes include fill, fit, stretch, circle, and rounded corners.

`.livewall` is a versioned ZIP containing `project.json` and bundled `media/` files, including action sounds. Export opens Android's share sheet. Import copies files to a new project, remaps their local paths, and rejects traversal paths, missing assets, unsupported manifests, duplicate layer identifiers, and oversized archives. Projects are stored in Hive without generated adapters. Corrupt stored records are retained rather than silently overwritten. Deleting a project removes its record; media is retained so an applied wallpaper or duplicated project cannot lose shared files. Uninstalling removes private media and projects, so export projects you want to keep.

## Apply a real Android wallpaper

Export → **Set as Home Screen Wallpaper**, **Set as Lock Screen Wallpaper**, or **Set as Both** opens the system preview for `StudioWallpaperService`. Confirm the destination offered by Android. Cancelling the picker does not commit the pending scene. The wallpaper runs an independent Flutter engine using the `wallpaperMain` entrypoint and renders the same scene directly onto its surface. It supports touch, sensors, particles, and local media; it is not just a static-image setter.

Android's public live-wallpaper picker controls the final destination. Some Android versions/OEMs offer Home and Both but cannot force a separate interactive lock-only wallpaper. The three buttons explain this before handoff. Launchers may consume swipes, long presses, or double taps, or never send page offsets. Use full-screen test mode to exercise every event even on such launchers. Lock screens may suppress input, sound, or vibration. Sensors do work inside the service; an Activity is not required for accelerometer access.

The service uses Skia with Impeller disabled for its direct `SurfaceHolder` lifecycle. Motion subscriptions stop and the scene pauses when hidden. Quality selects 50/65/85/100% render resolution and 20/30/45/60 FPS. Battery saver caps FPS at 30. Reapply after changing quality. Each engine is released when its surface/service is destroyed; preview and applied engines have independent state.

## Video export

“Export looping MP4” renders 90 frames at 360 × 780, 30 FPS: initial scene, tap at 0.5 seconds, then a return transition in the final 0.5 seconds. The stream is encoded with Android `MediaCodec` and `MediaMuxer` on a worker thread. Only one decoded frame is held at a time; no FFmpeg service or network upload is used. Export includes cancellation and cleanup. It produces a silent, fixed interaction sequence; it does not record arbitrary real-time gestures or sound. Devices need a compatible H.264 YUV420 encoder. Video-layer texture capture needs verification on the target GPU. Continuous ambient effects may have a small loop-boundary discontinuity.

## iOS

An iOS runner and camera/photo/motion explanations are included for later support. Editing, local projects, and interactive preview use Flutter. **Interactive system wallpapers, MP4 encoding, and project sharing currently have Android native implementations only.** iOS reports this clearly instead of pretending to apply an interactive system wallpaper. Build iOS on a Mac with Xcode; it has not been validated by Linux CI.

## Structure

```text
lib/
  models/project.dart          Versioned serializable scene, layer, rule and action data
  providers/studio_provider.dart  Project collection and persisted preferences
  services/trigger_engine.dart    Runtime states, animation scheduler and gesture routing
  services/storage_service.dart   Hive, media import, portable project archives
  services/platform_bridge.dart  Sensors, system events, effects and Android calls
  services/presets.dart           Five editable presets and default demo
  widgets/                       Shared renderer, particles, video, controls and players
  screens/                       Gallery, editor, recipes, test, export and settings
android/app/src/main/kotlin/com/livewall/studio/
  MainActivity.kt               Activity and wallpaper-result handoff
  PlatformHost.kt               Native bridge, battery/unlock, sharing and export worker
  StudioWallpaperService.kt     Surface lifecycle and independent Flutter engine
  Mp4Recorder.kt                Streamed H.264/YUV conversion and MP4 muxing
test/                           Engine, storage/archive and small-phone widget tests
```

Coordinates are normalized to scene dimensions. Rotations are degrees. Runtime animation state is separate from saved authored properties. Native touch and Flutter preview gestures enter the same engine. No analytics, account server, or monetization SDK is included. Music/beat detection is optional in the requested scope and is not implemented.

## Release signing

Release builds are intentionally not signed with a debug certificate. Create your own upload keystore and a local, git-ignored `android/key.properties`:

```properties
storeFile=/absolute/path/livewall-upload.jks
storePassword=your-local-store-password
keyAlias=upload
keyPassword=your-local-key-password
```

```sh
flutter build appbundle --release
```

Keep keys and credentials out of source control. Before store submission: run the physical-device checks in [docs/DEVICE_TESTS.md](docs/DEVICE_TESTS.md), supply your privacy-policy URL and store artwork, and verify the current store target-SDK requirements. This repository does not claim physical-device certification or an App Store release.
