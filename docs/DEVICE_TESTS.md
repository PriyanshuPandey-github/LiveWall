# Physical-device acceptance checks

These are required runtime checks, not claims that a device test was performed.

1. Open the default demo offline. Enter Test mode. Tap the figure, double-tap, tilt, shake, and inspect the event log. Repeat while the transform is animating.
2. Import transparent PNGs from Gallery and Files and a camera image. Deny a picker/camera action and return without losing edits. Import an HTTPS PNG; reject a non-image URL and an invalid scheme.
3. Drag, lock, hide, duplicate, reorder and delete layers. Change every property while watching the preview. Add and play an MP4. Try a long text layer and emoji sticker.
4. Create each trigger with each area. Put a custom zone away from the center. Test sensitivity, interval, local morning/night boundaries, battery charging, and battery crossing 20%.
5. Add multiple actions. Verify durations, target/partner validation, fade/toggle reversal, particles, audio file selection, and vibration. Reset the scene and confirm saved properties did not change.
6. Force-stop and restart. Verify projects and quality/battery settings persisted. Rapidly change sliders while autosave is in flight; return and reopen.
7. Export .livewall. Import on another device with no original gallery files. Verify image/video/sound files. Reject a traversal ZIP and missing media. Duplicate and delete an imported project without breaking its duplicate.
8. Apply to Home; confirm Android's picker. Navigate launcher pages, tap empty regions, tilt, lock/unlock, charge, and reopen the app. Check for launcher-consumed gestures.
9. Apply an edited scene, then cancel. The active wallpaper must remain unchanged. Apply and confirm a second scene. Reboot and verify the applied scene survives.
10. Try Lock and Both on an AOSP device and a manufacturer launcher. Record the destinations actually offered; lock-only is not available on every OS/OEM.
11. Switch to another app and turn the screen off. Verify frame scheduling and sensor subscriptions pause; return and verify resumption. Compare all four quality levels and battery saver.
12. Export MP4 with image, particle and video layers. Inspect duration, dimensions, playback and loop boundary in a media player. Cancel mid-export, retry, and check cleanup.
13. Use Android Studio profiler to inspect memory with large media and repeated editor/service preview creation/destruction. Check GPU texture capture and H.264 encoder compatibility.
14. Repeat the small-phone layout with a large system font, rotate the device, and test TalkBack labels and keyboard opening in dialogs.

Record device, Android version, launcher, build SHA and observed results with each release. Linux unit/widget checks cannot replace these checks.
