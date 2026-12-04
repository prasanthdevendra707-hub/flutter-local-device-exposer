# PH PHOTO EDITOR — Offline MVP

A Flutter offline-first photo editor starter app. The existing repository is a VS Code extension, so the app is isolated in `ph_photo_editor/` and does not replace the extension.

## Run

Install Flutter and an Android/iOS toolchain, then:

```sh
cd ph_photo_editor
flutter create . --platforms=android,ios
flutter pub get
flutter run
```

To build an Android debug APK: `flutter build apk --debug` (output: `build/app/outputs/flutter-apk/app-debug.apk`).

## Implemented offline features

- Select a photo or take one with the camera.
- 1,000 locally generated style variations across the 16 requested categories.
- Local CPU image adjustments (cinematic, warm, monochrome, contrast and color looks); preview updates on selection.
- Style search, category filtering, favorites persisted locally, and recent styles.
- Press-and-hold or compare button to view the original; save to gallery and share the edited image.
- Processing indicator and user-facing error messages.

The styles are deterministic local color treatments, not generative AI. This MVP does not claim to implement background removal/replacement, identity-aware face restoration, object removal, 4K upscaling, Firebase/cloud AI, subscriptions, or ads. Those require trained models or securely hosted services and platform credentials. All image processing happens on-device; the app does not upload photos.

### Notes

- `image_picker` may require camera/gallery permission configuration when generating the native app with `flutter create`.
- `gal` requests gallery permission when saving. Test permission behavior on target Android/iOS versions.
- 1,000 catalog entries are generated from category-specific counts; variations share 10 core local filter recipes with distinct adjustment parameters. They are not 1,000 unique AI models.
