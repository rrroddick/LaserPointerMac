# LaserPointerMac

<p align="center">
  <img src="LaserPointer/Assets.xcassets/AppIcon.appiconset/icon_128x128.png" alt="LaserPointerMac Icon" width="128" />
</p>

[🇮🇹 Italiano](#italiano) | [🇬🇧 English](#english)

---

## Screenshots

<p align="center">
  <img src="Screenshot/1.png" alt="Neon laser with comet trail" width="49%" />
  <img src="Screenshot/2.png" alt="Arrow and freehand drawing" width="49%" />
  <img src="Screenshot/3.png" alt="Spotlight" width="49%" />
  <img src="Screenshot/4.png" alt="Welcome window" width="49%" />
</p>

---

## <a name="italiano"></a> 🇮🇹 Italiano

**LaserPointerMac** è una Menu Bar app nativa per macOS, scritta interamente in Swift e SwiftUI, pensata per chi fa presentazioni, demo, screencast o registrazioni schermo.
L'app crea un "puntatore laser" virtuale attorno al cursore del mouse, permettendo di evidenziare in tempo reale gli elementi a schermo, senza interferire con i click o le altre applicazioni.

### ✨ Funzionalità

- **Attivazione Veloce**: Accendi e spegni il laser con una scorciatoia da tastiera globale (default: `Option + Control + L`).
- **4 Tipi di Laser Visivo**:
  - `Dot`: Un classico puntino solido.
  - `Ring`: Un anello vuoto personalizzabile in spessore.
  - `Glow`: Un laser realistico con nucleo incandescente e alone, in HDR sugli schermi compatibili.
  - `Spotlight`: Scurisce lo schermo tranne un cerchio attorno al cursore.
- **Scia a Cometa e Onda al Click**: Il laser lascia una scia che segue la velocità, e ogni click è evidenziato da un'onda. Entrambe disattivabili.
- **Preset e Anteprima dal Vivo**: Cinque stili pronti (Neon, Classic, Laser, Comet, Spotlight) e un'anteprima animata nei Settings.
- **Altamente Personalizzabile**: Modifica colore, dimensione, opacità, e aggiungi una sottile animazione pulsante.
- **Disegna Frecce al Volo**: Con il laser attivo, tieni premuto **Ctrl** per disegnare una freccia affusolata, con contorno a contrasto leggibile su ogni sfondo. Quando rilasci il tasto svanisce dolcemente.
- **Disegno Libero con Dissolvenza**: Con il laser attivo, tieni premuto **Option** per disegnare con un inchiostro al neon che varia spessore con la velocità. Al rilascio il tratto si dissolve dall'inizio alla fine (0.3s – 5s, configurabile).
- **Scorciatoie personalizzate**: Se nei Settings imposti una scorciatoia per freccia o disegno libero, sostituisce il tasto singolo per quell'azione. Con una scorciatoia personalizzata il disegno libero funziona anche a laser spento. I tasti singoli partono dopo una breve pressione e si annullano se scrivi, quindi `Ctrl+C` e lettere accentate non disegnano nulla.
- **Supporto Multi-Monitor**: Il laser attraversa fluidamente tutti gli schermi (incluso l'iPad in modalità Sidecar).
- **Invisibile ai Click**: L'overlay è puramente visivo; puoi continuare a cliccare, scrivere e interagire con le app normalmente.

### 📥 Download (Pronto all'Uso)

Puoi scaricare l'app già compilata e pronta all'uso dalla pagina **[Releases](https://github.com/rrroddick/LaserPointerMac/releases)** di questo repository. Estrai lo zip e trascina `LaserPointer.app` nella cartella **Applicazioni**, poi avviala! L'app è distribuita **non firmata**: al primo avvio macOS la blocca: vai in *Impostazioni di Sistema → Privacy e sicurezza* e scegli *Apri comunque* (oppure rimuovi la quarantena con `xattr -dr com.apple.quarantine /Applications/LaserPointer.app`).

### 🛠 Dettagli Tecnici / Architettura

- **Linguaggio**: Swift 5+
- **Framework**: SwiftUI (Menu Bar e Settings), AppKit (Overlay, Event Monitoring), Core Animation + Core Graphics (Rendering ad alte performance).
- **Architettura Rendering**: 
  - Viene creato un `NSPanel` trasparente e click-through per **ogni schermo** (`.nonactivatingPanel`, `ignoresMouseEvents = true`, Level `CGWindowLevelForKey(.overlayWindow)`, su tutti gli Spaces) con dentro una `NSView` custom: troppo lento usare le view di SwiftUI per seguire il mouse a 60/120Hz.
  - Il rendering è basato su **Core Animation layer** (GPU): `dot`/`ring` con `CAShapeLayer`, `glow` con un gradiente radiale pre-renderizzato una sola volta in un `CGImage` dentro un `CALayer`. Frecce e disegno libero sono `CAShapeLayer`. Le mutazioni sincrone dei layer sono incapsulate in transazioni con le azioni implicite disabilitate, così girano solo le animazioni esplicite (pulsazione e dissolvenza, via `CABasicAnimation`).
  - Il tracciamento del cursore legge `NSEvent.mouseLocation` da un `CADisplayLink`, in sincrono con il refresh dello schermo su cui si trova il cursore.
- **Event Monitoring**: Il rilevamento avanzato della tastiera (per il draw della freccia e del freehand) utilizza la libreria open-source **[KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts)**. Le scorciatoie a modificatore singolo (solo `Ctrl` / solo `Option`) sono rilevate facendo polling di `NSEvent.modifierFlags` a 60Hz, dato che il monitoraggio globale di `flagsChanged` è inaffidabile su macOS 14+.
- **Persistenza**: Implementata con `@AppStorage` (UserDefaults).

### 🚀 Installazione & Compilazione (Per Sviluppatori)

1. Clona il repository.
2. Apri `LaserPointer.xcodeproj` con Xcode 15 o superiore.
3. Attendi la risoluzione automatica della dipendenza SPM (`KeyboardShortcuts`).
4. Seleziona il tuo Mac come target di destinazione e fai Build & Run (`⌘ + R`).
5. **Permessi**: non ne serve nessuno, nemmeno Accessibilità o Monitoraggio Input.

---

## <a name="english"></a> 🇬🇧 English

**LaserPointerMac** is a native macOS Menu Bar application written in Swift and SwiftUI, designed for presenters, educators, and screen recorders. 
It creates a virtual "laser pointer" effect around your mouse cursor, allowing you to highlight elements on screen in real-time without interfering with clicks or other application focus.

### ✨ Features

- **Quick Toggle**: Turn the laser on and off with a global keyboard shortcut (default: `Option + Control + L`).
- **4 Configurable Laser Types**:
  - `Dot`: A classic solid dot.
  - `Ring`: A customizable hollow ring.
  - `Glow`: A realistic laser with a white-hot core and halo, in HDR on supported displays.
  - `Spotlight`: Darkens the screen except for a circle around the cursor.
- **Comet Trail and Click Ripple**: The laser leaves a trail that follows your speed, and every click is highlighted by a ripple. Both can be turned off.
- **Presets and Live Preview**: Five ready-made looks (Neon, Classic, Laser, Comet, Spotlight) and an animated preview in Settings.
- **Highly Customizable**: Change color, size, opacity, and toggle a subtle pulsing animation.
- **On-the-fly Arrow Drawing**: While the laser is active, hold **Ctrl** to draw a tapered arrow with a contrast outline that stays readable on any background. It fades out smoothly when you release the key.
- **Freehand Drawing with Fade-Out**: While the laser is active, hold **Option** to draw with neon ink whose width follows your speed. When you release the key, the stroke dissolves from start to end (0.3s – 5s, configurable).
- **Custom Shortcuts**: A shortcut configured in Settings for arrow or freehand replaces the single key for that action. With a custom shortcut, freehand also works while the laser is off. Single keys start after a short hold and cancel if you type, so `Ctrl+C` and accented letters never draw.
- **Multi-Monitor Support**: The laser seamlessly transitions across all connected displays.
- **Click-Through Overlay**: The visual overlay is entirely non-interactive; you can type, click, and drag through it without interruption.

### 📥 Download (Ready-to-Use)

You can download the pre-compiled, ready-to-use application from the **[Releases](https://github.com/rrroddick/LaserPointerMac/releases)** page of this repository. Just extract the zip and drag `LaserPointer.app` to your **Applications** folder, then run it! The app ships **unsigned**, so macOS blocks it on first launch: go to *System Settings → Privacy & Security* and choose *Open Anyway* (or clear quarantine with `xattr -dr com.apple.quarantine /Applications/LaserPointer.app`).

### 🛠 Technical Architecture under the hood

- **Language**: Swift 5+
- **Frameworks**: SwiftUI (Menu Bar, Settings UI), AppKit (Overlays, Event handling), Core Animation + Core Graphics (High-performance rendering).
- **Rendering Architecture**: 
  - To achieve maximum 60/120fps tracking, the laser is **not** rendered via SwiftUI `.overlay`. Instead, the app generates a transparent, click-through `NSPanel` **per display** (`.nonactivatingPanel`, `ignoresMouseEvents = true`, Level `CGWindowLevelForKey(.overlayWindow)`, joining all Spaces) containing a custom `NSView`.
  - Rendering is **Core Animation layer** based (GPU): `dot`/`ring` use a `CAShapeLayer`, while `glow` uses a radial gradient pre-rendered once into a `CGImage` hosted in a plain `CALayer`. Arrows and freehand strokes are `CAShapeLayer`s. Synchronous layer mutations are wrapped in transactions with implicit actions disabled, so only the explicit pulse and fade-out animations (via `CABasicAnimation`) run.
  - Cursor tracking reads `NSEvent.mouseLocation` from a `CADisplayLink`, in sync with the refresh rate of the screen the cursor is on.
- **Event Monitoring**: Advanced global hotkey listening (for the arrow and freehand mechanics) is powered by the excellent open-source library **[KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts)**. Modifier-only shortcuts (`Ctrl` alone / `Option` alone) are detected by polling `NSEvent.modifierFlags` at 60Hz, since global `flagsChanged` monitoring is unreliable on macOS 14+.
- **Persistence**: Managed automatically via state-driven `@AppStorage` (UserDefaults).

### 🚀 Build & Run

1. Clone the repository.
2. Open `LaserPointer.xcodeproj` with Xcode 15 or newer.
3. Swift Package Manager will automatically resolve the `KeyboardShortcuts` dependency.
4. Select your Mac as the destination and run (`⌘ + R`).
5. **Permissions**: none required, not even Accessibility or Input Monitoring.
