# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this
project follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added
- Save As… (⇧⌘S) in the arrow menu next to Save in the area-capture toolbar: pick the folder, name and format.
- Open in Image Viewer (⌘O) in the area-capture toolbar: shows the selection in the default image viewer (usually Preview).

### Fixed
- Copy and Save picked in the toolbar were ignored for delayed area captures.

## [0.3.1] - 2026-12-30

### Fixed
- Microphone and camera never worked: the signed app lacked the required entitlements, so macOS refused silently and the app did not appear in System Settings → Privacy & Security.
- Microphone and system audio are now mixed into one track; many players only played the first one.
- Recording without the microphone or camera because access is off now shows a message.
- The discard button asks before deleting the recording.
- Screenshots and other tools work while a recording is running.
- A recorded window stays in the picture when it is moved.
- The end of a video was cut off when nothing moved on screen before stopping.
- After resuming, changes made on screen during the pause show up right away.
- Quitting the app while recording lost the video; the recording is now finished and saved first.
- The recording shortcut now cancels the 3-2-1 countdown instead of being ignored.

## [0.3.0] - 2026-12-30

### Added
- Video editor: split at the playhead (⌘B), delete parts (⌫), trim each part separately and undo (⌘Z).

### Changed
- Video recordings now open in the editor before anything is saved; closing it asks to save or discard. Turn this off in Settings → Recording to save right away.

### Fixed
- The pause, stop and discard buttons of the recording controls did nothing when clicked, and neither did the options toolbar (camera, microphone, system audio, clicks, keystrokes) shown while choosing the area.
- On macOS 15 the app could crash when a recording was stopped or an edited video was exported.

## [0.2.0] - 2026-12-01

### Added
- Quick markup in the area-capture toolbar: draw rectangles, ovals, arrows, freehand lines and text right on the selection before capturing, with a color picker and undo (⌘Z). Marks are burned into the capture and into Copy / Save.

## [0.1.5] - 2026-11-27

### Fixed
- The editor, Settings and other windows could still open behind the active app (macOS refused the activation request); the app now forces activation so they open in front.

### Changed
- The editor window stays on top of other apps until it is closed.

## [0.1.4] - 2026-11-26

### Added
- Quick actions in the area-capture toolbar: Copy to Clipboard (⌘C) and Save to File (⌘S) skip the preview and act immediately.

### Fixed
- The About pane and the Dock showed a generic icon; the icon is now loaded directly from the app bundle.
- The editor (and other windows) could open behind the previously active app after a capture; they now reliably come to the front.

## [0.1.3] - 2026-11-26

### Fixed
- The Dock showed a generic icon while the app's windows were open; the app icon is now applied when the app switches into the Dock.

## [0.1.2] - 2026-11-26

### Fixed
- Editor: the traffic lights and the toolbar were misaligned on some systems; the toolbar is now a native unified toolbar, so macOS keeps them on one row.
- Screen Recording permission: the Permissions pane now registers the app with macOS before opening System Settings, and offers "Quit & Reopen" because macOS only applies the permission after a restart.

### Changed
- Development builds use a separate bundle identity ("ScreenShotForMac Dev"), so their permissions, preferences and history no longer collide with the installed release.

## [0.1.1] - 2026-11-26

### Added
- App icon.
- `ssfm://backdrop?path=<file>` opens an image in Backdrop, and `ssfm://combine?path=<a>&path=<b>` opens images in Combine.

### Fixed
- The image count in the Combine window and the item count in the History window are now translated.

## [0.1.0] - 2026-11-26

### Added

#### Capture
- Area capture with live dimensions, coordinates and a pixel magnifier.
- Window capture with hover highlight and an optional window shadow, including windows behind other windows.
- Fullscreen capture for the active display or all displays, with multi-monitor and mixed-DPI support.
- UI element snapping through the Accessibility API.
- Scrolling capture with automatic scrolling and frame stitching.
- Capture with a timer and a countdown, and recapture of the previous area.
- Frozen screen during selection.
- Action toolbar on the selection overlay.

#### Recording
- Video and GIF screen recording of an area, a window or a full screen.
- Optional system audio and microphone audio.
- Click highlighting and cursor visibility options.
- Pause, resume and cancel controls with an elapsed time display.

#### Editor
- Annotation tools: arrow (single or double headed), line, rectangle, ellipse, text, highlighter, pen, blur, pixelate, spotlight, magnifier, smart erase, step counter and image layers.
- Crop with aspect presets, rotate and flip.
- Selection, moving, resizing, layer ordering, copy/paste, and undo/redo.
- Zoom, pan and pixel grid.
- Single-letter tool shortcuts.

#### Tools
- Color picker with HEX, RGB, HSL, SwiftUI and NSColor formats.
- Pixel ruler with edge detection, and point and area measurement.
- On-device OCR with selectable recognition languages.
- QR code and barcode scanning.
- Backdrop backgrounds (gradient, solid, blurred wallpaper) with padding, corner radius, shadow and saved presets.
- Pinned floating screenshots with opacity, click-through, rotation and zoom.

#### Output and history
- Copy to clipboard, and save as PNG, JPEG or HEIC with a quality setting.
- File name templates and optional Retina-to-1x downscaling.
- Quick Access preview with copy, save, edit, pin and drag-and-drop.
- Capture history with a menu bar submenu, OCR text search and automatic retention cleanup.

#### App
- Menu bar app with customizable global shortcuts.
- Permission onboarding for Screen Recording, Accessibility and Microphone.
- Settings for general, shortcuts, output, recording, tools, history and permissions.
- Launch at login.
- `ssfm://` URL scheme for capture, OCR, color picking, QR scanning and settings.
- English and Turkish localization, with an in-app language picker.

#### Sharing and automation
- Uploads to S3-compatible storage (AWS S3, Cloudflare R2, MinIO, B2) and custom HTTP endpoints, with credentials in the Keychain.
- Workflows with per-workflow global shortcuts, `ssfm://` URL automation and Shortcuts.app actions.
- `ssfm` command-line tool (`scripts/install-cli.sh`).
- Video trimming editor and image combine/split tool.
- Automatic updates via Sparkle, published through GitHub Releases.
- English and Turkish localization.

[Unreleased]: https://github.com/atak946/ScreenShotForMac/compare/v0.3.1...HEAD
[0.3.1]: https://github.com/atak946/ScreenShotForMac/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/atak946/ScreenShotForMac/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/atak946/ScreenShotForMac/compare/v0.1.5...v0.2.0
[0.1.5]: https://github.com/atak946/ScreenShotForMac/compare/v0.1.4...v0.1.5
[0.1.4]: https://github.com/atak946/ScreenShotForMac/compare/v0.1.3...v0.1.4
[0.1.3]: https://github.com/atak946/ScreenShotForMac/compare/v0.1.2...v0.1.3
[0.1.2]: https://github.com/atak946/ScreenShotForMac/compare/v0.1.1...v0.1.2
[0.1.1]: https://github.com/atak946/ScreenShotForMac/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/atak946/ScreenShotForMac/releases/tag/v0.1.0
