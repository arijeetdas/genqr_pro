<p align="center">
  <img src="web/favicon.png" width="76" alt="GenQR Logo" />
</p>

<h1 align="center">GenQR &amp; GenQR Pro</h1>

<p align="center">
  <strong>Offline-first artistic QR code studio with a hand-drawn drafting-table UI.</strong><br/>
  Essential free studio on the <strong>Web (GenQR)</strong> · Full Pro studio unlocked <strong>for free</strong> on <strong>Android &amp; iOS (GenQR Pro)</strong>.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-Web%20%7C%20Android%20%7C%20iOS-4ECDC4?style=for-the-badge&logo=flutter&logoColor=1E1E1E" alt="Flutter Cross-Platform" />
  <img src="https://img.shields.io/badge/Android%20%26%20iOS-Pro%20Unlocked%20Free-FFE66D?style=for-the-badge" alt="Pro Unlocked Free on Mobile" />
  <img src="https://img.shields.io/badge/100%25-Offline%20%26%20No%20Tracking-FF6B6B?style=for-the-badge" alt="100% Offline" />
</p>

---

## Why GenQR Pro? (What Similar Tools Lack)

Most QR generators either lock vector/high-res exports behind recurring paywalls, upload your images to a remote server, inject tracking short-links, or limit you to one aesthetic trick. **GenQR Pro** combines a visual photo-weave engine, vector geometry studio, payment/Wi-Fi standee cards, and real-time scannability diagnostics—completely **offline** and **free**.

| Capability | Typical Free / Visual QR Tools | GenQR (Web) &amp; GenQR Pro (Mobile) |
| :--- | :--- | :--- |
| **Privacy &amp; Links** | Server-side uploads, tracking redirects, or dynamic-link lock-in | **100% client-side &amp; offline** — direct payloads, zero servers, zero watermarks |
| **Vector Export** | Raster PNG only (even in visual photo-QR studios) | **True pure-geometry SVG vector** + up to **4096 px PNG** (Pro) |
| **Photo-Weave + Subject Art** | Fixed grid strength with no subject protection | **3×3 luminance-pushed Pixel &amp; Halftone weave**, **Ellipse/Rectangle Subject masking**, draggable outline, Soft edge, dot weights &amp; **Scan protection** |
| **Image &amp; Background Studio** | Basic logo overlay or single background color | **Foreground Zoom/Pan/Tone**, **Center Logo masks &amp; cutout padding**, plus **Background Color, Multi-Stop Gradient, or Background Image** |
| **Export Frames** | Plain square or single stamp edge | **5 frames:** `Card`, `Rounded`, `Stamp` (perforated), `Ticket` (notched), and `Sketch` (double-rule + shadow) |
| **UPI &amp; Wi-Fi Standees** | Plain URL/text encoding only | **NPCI `upi://pay` mode** (`pa`/`pn`/`am`/`tn`, quick ₹ chips, auto ECC H, **Payment Card / Standee Label**) &amp; **Wi-Fi SSID card label** |
| **Dialer Compatibility** | Hardcodes `tel:` (which some dialers T9-convert to `835`) | Optional **`Include tel: prefix`** toggle on Phone codes |
| **Scan Safety** | No contrast validation | **Live WCAG contrast meter**, inversion alerts, UPI contrast guardrails, and logo/subject coverage warnings |
| **Platform Icons** | Static PNG launcher icons | **Android 13+ Material You (Monet) vector `<monochrome>` adaptive icon** &amp; **iOS 18+ Light / Dark / Tinted** icons |

---

## Web Studio Screenshots (Chrome)

<table>
  <tr>
    <td width="50%">
      <img src="docs/screenshots/web-home.png" alt="GenQR Web Home Studio" />
      <p align="center"><sub><strong>Home Studio:</strong> Non-scrollable auto-fitting preview + live WCAG scan-safe meter</sub></p>
    </td>
    <td width="50%">
      <img src="docs/screenshots/upi-standee-stamp.png" alt="UPI Standee Card with Stamp Frame" />
      <p align="center"><sub><strong>NPCI UPI Payment Mode:</strong> Quick ₹ chips, ECC H lock, Standee Label &amp; Stamp frame</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/screenshots/wifi-ssid-ticket.png" alt="Wi-Fi SSID Card with Ticket Frame" />
      <p align="center"><sub><strong>Wi-Fi SSID Label &amp; Ticket Frame:</strong> Clean network badge beneath the QR</sub></p>
    </td>
    <td width="50%">
      <img src="docs/screenshots/color-scannability.png" alt="Color Tab and Scannability Meter" />
      <p align="center"><sub><strong>Color &amp; Scan Safety:</strong> Live contrast ratio updates as ink/background change</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/screenshots/image-background.png" alt="Image and Background Mode Controls" />
      <p align="center"><sub><strong>Image &amp; Background Studio:</strong> Foreground logo/weave + Background Color/Gradient/Image</sub></p>
    </td>
    <td width="50%">
      <img src="docs/screenshots/pro-dialog.png" alt="Get GenQR Pro Dialog in Web Version" />
      <p align="center"><sub><strong>GenQR Pro Popup:</strong> Direct links to Android &amp; iOS builds on GitHub Releases</sub></p>
    </td>
  </tr>
</table>

---

## GenQR Pro — Unlocked Free on Android &amp; iOS

Every locked Pro capability in the web edition is **completely unlocked for free** in the native **GenQR Pro** mobile builds:

<p align="center">
  <img src="docs/screenshots/pro-features-free.png" alt="GenQR Pro Features Unlocked Free on Android and iOS" />
</p>

### Full Feature Breakdown

- **Content Modes**
  - **Free (Web &amp; Mobile):** `URL` (auto-scheme), `Text`, `Wi-Fi` (WPA/WPA2, WEP, None, hidden network, optional SSID footer card), `Email`, `Phone` (with optional `Include tel: prefix` toggle), and **NPCI Standard `UPI`** (`pa`, `pn`, `am`, `tn`, `Open` / `₹100` / `₹500` / `₹1000` chips, auto ECC `H`, high-contrast guardrails, and **Payment Card / Standee Label**).
  - **Pro (Android &amp; iOS):** `SMS` (`SMSTO:`) and `Contact` (`vCard 3.0`).
- **Geometry &amp; Styles**
  - **Modules:** `Square`, `Rounded` (free) · `Dots`, `Diamond`, `Liquid` (corner-filleted), `Micro-Dot` halftone (Pro).
  - **Finder Eyes (independent outer frame &amp; inner pupil):** `Square`, `Rounded` (free) · `Circle`, `Leaf`, `Double-Ink` (Pro).
  - **7 Offline Artistic Presets (Pro):** *Ink &amp; Paper*, *Blueprint*, *Coral Pop*, *Liquid Mint*, *Midnight Leaf*, *Double Ink*, *Halftone Photo*.
- **Image, Photo-Weave &amp; Subject Studio**
  - **Center Logo:** Scale (`10%–30%`), Square/Rounded/Circle masks, cutout padding, opacity, ink border, plus foreground Zoom (`0.50×–3.00×`), Position X/Y, Brightness, Contrast &amp; Saturation.
  - **Photo-Weave (Pro):** 3×3 sub-module mosaic (`Pixels` or `Halftone dots`) keeping finder, timing, alignment, format &amp; version zones crisp and pinning ECC to `H`.
  - **Subject Masking (Pro):** Mark an `Ellipse` or `Rectangle` focal area (or `Off`), toggle the **preview-only draggable outline**, and tune Position (`Horizontal`/`Vertical`), Size (`Width`/`Height`/`Soft edge`), and Dots (`On the subject`, `On the background`, `Scan protection`).
  - **Backgrounds:** Solid `Color` (free) · Multi-stop `Linear` / `Radial` `Gradient`, `Image` (opacity, zoom, X/Y pan, base tint), and `Transparent background` (Pro).
- **Export &amp; Frames**
  - **5 Outer Frames:** `Card`, `Rounded`, `Stamp` (perforated cutouts), `Ticket` (notched corners), and `Sketch` (double-rule border + offset shadow).
  - **Formats &amp; Sizes:** `PNG` (`512`, `1024` px free; `2048`, `4096` px Pro) and pure-vector **`SVG`** (Pro), plus footer cards for UPI Standee and Wi-Fi SSID.

---

## Local Development &amp; Building

### Prerequisites
- Flutter SDK (`^3.14.0` Dart SDK)

### Run Tests &amp; Analyzer
```powershell
flutter analyze --no-pub
flutter test --no-pub
```
The test suite includes unit tests, widget layout/interaction tests across mobile &amp; desktop breakpoints, and automated **ZXing** QR decoding checks across every module shape, eye shape, preset, logo, photo-weave, subject mask, UPI standee, Wi-Fi label, background mode, and export frame.

### Build Web (`GenQR`)
```powershell
flutter build web --release
# Optional local preview with Pro features unlocked:
flutter run -d chrome --dart-define=GENQR_FORCE_PRO=true
```

### Build Android (`GenQR Pro`)
1. Copy `android/key.properties.example` to `android/key.properties` and configure your keystore path (`storeFile`), alias (`keyAlias`), and passwords (`storePassword`, `keyPassword`). *(Both `key.properties` and `*.jks`/`*.keystore`/`*.p12` are gitignored.)*
2. Build the release APK:
   ```powershell
   flutter build apk --release --target-platform android-arm64
   ```

### Build iOS (`GenQR Pro`)
```bash
flutter build ios --release --no-codesign
```
