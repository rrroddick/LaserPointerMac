## LaserPointer 2.0

A completely new look, and no permissions to grant.

### New
- **Realistic laser**: white-hot core and soft halo, in HDR on supported displays
- **Comet trail** that follows your speed
- **Spotlight** mode: darkens everything except a circle around the cursor
- **Click ripple**: every click is highlighted
- **Neon ink** for freehand: width follows your speed, strokes dissolve from start to end
- **Redesigned arrows** with a contrast outline, readable on any background
- **Presets and live preview** in Settings, plus Reset All Settings
- Welcome window on first launch, new app and menu bar icons

### Improved
- No Accessibility or Input Monitoring permission needed. If you granted them to a previous version, you can remove them in System Settings → Privacy & Security
- Movement is in sync with each display, up to 120 Hz
- Sharp on Retina and on mixed-resolution setups
- Ctrl and Option start drawing after a short hold: Ctrl+C and accented letters no longer draw by accident

### Fixed
- A new freehand stroke could vanish while the previous one was fading
- Freehand with a custom shortcut now works while the laser is off

### Good to know
- New defaults: green laser, magenta arrow and freehand. Settings you had changed are kept
- The app is unsigned, so macOS blocks it on first launch: go to System Settings → Privacy & Security and choose Open Anyway, or run
  `xattr -dr com.apple.quarantine /Applications/LaserPointer.app`

Requires macOS 14 or later.
