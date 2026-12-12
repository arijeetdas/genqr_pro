<p align="center">
  <img src="docs/banner.png" width="100%" alt="GenQR Pro — Offline Artistic QR Studio Banner" />
</p>

<h1 align="center">
  <img src="web/icons/Icon-512.png" width="48" valign="middle" alt="GenQR Pro Logo" />
  &nbsp;GenQR &amp; GenQR Pro
</h1>

<p align="center">
  <strong>An offline-first, open-source artistic QR studio with a hand-drawn drafting-table UI.</strong><br/>
  ✨ Free essential studio &amp; interactive gallery on the <strong>Web (GenQR)</strong> · 🚀 Full Pro suite unlocked <strong>100% free</strong> on <strong>Android &amp; iOS (GenQR Pro)</strong>.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-Web%20%7C%20Android%20%7C%20iOS-4ECDC4?style=for-the-badge&logo=flutter&logoColor=1E1E1E" alt="Flutter Cross-Platform" />
  <img src="https://img.shields.io/badge/Android%20%26%20iOS-Pro%20Unlocked%20Free-FFE66D?style=for-the-badge" alt="Pro Unlocked Free on Mobile" />
  <img src="https://img.shields.io/badge/100%25-Offline%20%26%20No%20Tracking-FF6B6B?style=for-the-badge" alt="100% Offline" />
  <img src="https://img.shields.io/badge/ZXing-Smart%20Scan%20Check-2EE59D?style=for-the-badge" alt="Built-in ZXing Smart Check" />
  <img src="https://img.shields.io/badge/Builds-arm64--v8a%20Signed%20APK%20%7C%20Unsigned%20IPA-1E1E1E?style=for-the-badge" alt="Platform Builds" />
</p>

<p align="center">
  <a href="https://git-genqr.arijeet.in"><strong>🌐 Project Home / Repo</strong></a> ·
  <a href="https://github.com/arijeetdas/genqr_pro/releases"><strong>📦 Releases</strong></a> ·
  <a href="https://github.com/arijeetdas/genqr_pro/issues"><strong>🐛 Report Issue</strong></a> ·
  <a href="https://github.com/arijeetdas/genqr_pro/stargazers"><strong>⭐ Star Repo</strong></a>
</p>

---

## 💡 Why I Built GenQR Pro — Developer's Note

> *"A simple QR code shouldn't cost a monthly subscription, leak your personal links, or turn blurry the moment you print it."* — **Arijeet Das**

I built **GenQR Pro** out of frustration with everyday QR tools across the web and app stores. Almost every generator either locks crisp vector/high-resolution downloads behind recurring paywalls, embeds tracking short-links inside "dynamic" codes, asks you to upload personal photos and Wi-Fi passwords to third-party servers, or forces generic black-and-white squares that lack personality. Even when artistic QR studios exist, most export low-res PNGs only, skip real scannability checks, or ignore regional standards like India's NPCI UPI payments and dialer-safe phone payloads.

**GenQR Pro** is my answer to that: a fast, privacy-first creative studio crafted in Flutter with a distinctive hand-drawn drafting-table feel. Everything—from matrix encoding, **Photo-Weave** pixel weaving, **SVG** geometry, **Bulk QR** batches, and **ZXing** scan verification—runs **100% offline on your device**. All Pro capabilities remain **completely free, ad-free, watermark-free, and open source** for everyone on Android and iOS, alongside a streamlined free browser studio on the web.

---

## 🆚 Why GenQR Pro? (What Similar Tools Lack)

| Capability | Typical Free / Visual QR Tools | GenQR (Web) &amp; GenQR Pro (Mobile) |
| :--- | :--- | :--- |
| 🔒 **Privacy &amp; Payloads** | Remote image uploads, forced tracking redirects, paywalls | **100% client-side &amp; offline** — direct payloads, zero servers, zero watermarks |
| 🧬 **QR Clone &amp; Raw Bytes *(Pro)*** | Re-encodes decoded text as UTF-8, corrupting encrypted/binary QR data | **Pre-import multi-QR check** + **bit-for-bit raw byte clone** (preserves encrypted payloads under **`Others`**, or auto-fills matching fields with raw bytes intact) |
| 🔍 **Smart Scan Check &amp; Auto-Optimise** | Blind exports without scanning or broken contrast warnings | **Built-in pure-Dart ZXing scanner** checks **preserved raw bytes** + **one-click `Optimise QR`** preserves style while guaranteeing readability |
| 📐 **Vector &amp; Print Export** | Raster PNG only (even in visual photo-QR studios) | **Pure-geometry `SVG` vectors** + up to **4096 px `PNG`**, custom names &amp; **Random** name button |
| 🖼️ **Photo-Weave + Subject Art** | Fixed grid distortion that blurs faces or logos | **3×3 luminance-pushed Pixel &amp; Halftone weave**, **Ellipse/Rectangle Subject** masking, draggable outline, soft edge &amp; scan protection |
| 🌄 **Backgrounds &amp; Code Margin** | Plain white card or unreadable full-bleed background images | **Background Color, Multi-Stop Gradient, or Image** with Zoom/Pan/Opacity + adjustable **Code margin thickness** |
| 🗂️ **Bulk QR &amp; Batch History** | Single code at a time or expensive SaaS plans | Guided **4-step Bulk QR flow** (individual entry, #1 preview, shared style, interactive per-card grid edit) + **grouped History** with multi-select delete |
| 🏷️ **9 Printable Export Frames** | Plain square or a single edge style | Free **`Card`**, **`Rounded`**, **`Stamp`**, **`Ticket`**, **`Sketch`** + Pro collector frames **`Chamfer`**, **`Polaroid`**, **`Scallop`**, and **`Plaque`** (PNG &amp; SVG) |
| 💸 **NPCI UPI &amp; 📶 Wi-Fi Cards** | Basic URL/text fields only | **`upi://pay` standee** (quick ₹ chips, ECC `H` lock, **Payment Card / Standee Label**) &amp; **Wi-Fi SSID card label** |
| 📞 **Dialer Compatibility** | Hardcodes `tel:` (often T9-converted by dialers) | Optional **`Include tel: prefix`** toggle on Phone codes |
| 📱 **Native Adaptive Icons** | Legacy static PNG launcher icons | **Android 13+ Material You (Monet) vector `<monochrome>`** icon &amp; **iOS 18+ Light / Dark / Tinted** icons |

---

## 🌀 Interactive Web Landing Gallery

Before entering the editor on the Web, **GenQR** welcomes visitors with a smooth, GPU-cached **3D Spiral &amp; Orbit gallery** of 12 real, scannable sample QR cards (`Draft bold QR codes with soul.`):

- 🔄 Switch smoothly between **SPIRAL** and **ORBIT** layouts, or **scroll / drag** to spin through styles.
- 📖 Toggle **`ABOUT`** at the bottom bar for project details or **`GET PRO APP`** for direct mobile release links.
- 🎨 Click any floating sample card (**`TRY STYLE`**) to import its **exact shapes, custom finder eyes, multi-stop gradients, frames, and payload** straight into the studio—or hit **`Enter Studio`** to start from scratch.

---

## 📸 Visual Studio Showcase

<table>
  <tr>
    <td width="50%">
      <img src="docs/screenshots/web-home.png" alt="GenQR Web Home Studio" />
      <p align="center"><sub><strong>🏠 Drafting-Table Studio:</strong> Auto-fitting live canvas + real-time WCAG scan-safe meter</sub></p>
    </td>
    <td width="50%">
      <img src="docs/screenshots/upi-standee-stamp.png" alt="UPI Standee Card with Stamp Frame" />
      <p align="center"><sub><strong>💸 NPCI UPI Payment Mode:</strong> Quick ₹ chips, ECC H lock, Standee Label &amp; Stamp frame</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/screenshots/wifi-ssid-ticket.png" alt="Wi-Fi SSID Card with Ticket Frame" />
      <p align="center"><sub><strong>📶 Wi-Fi SSID Label &amp; Ticket Frame:</strong> Clean network badge rendered cleanly beneath the code</sub></p>
    </td>
    <td width="50%">
      <img src="docs/screenshots/color-scannability.png" alt="Color Tab and Scannability Meter" />
      <p align="center"><sub><strong>🎨 Color &amp; Scan Safety:</strong> Instant contrast telemetry &amp; warnings as palette stops change</sub></p>
    </td>
  </tr>
  <tr>
    <td width="50%">
      <img src="docs/screenshots/image-background.png" alt="Image and Background Mode Controls" />
      <p align="center"><sub><strong>🖼️ Image &amp; Background Studio:</strong> Photo-Weave, Subject outline, and Background Color/Gradient/Image + Margin</sub></p>
    </td>
    <td width="50%">
      <img src="docs/screenshots/pro-dialog.png" alt="Get GenQR Pro Dialog in Web Version" />
      <p align="center"><sub><strong>🔓 Pro Feature Prompt:</strong> Transparent comparison &amp; direct links to free Android and iOS builds</sub></p>
    </td>
  </tr>
</table>

---

## 🔓 GenQR Pro — Unlocked Free on Android &amp; iOS

Every Pro capability shown locked on the web edition is **completely unlocked for free** in the native **GenQR Pro** Android and iOS apps:

<p align="center">
  <img src="docs/screenshots/pro-features-free.png" alt="GenQR Pro Features Unlocked Free on Android and iOS" />
</p>

---

## 📖 How to Use GenQR &amp; GenQR Pro

### 1️⃣ Draft &amp; Customise a QR Code (or Clone an Existing QR)
1. **Content Tab (`What should it open?`):** Pick **`URL`**, **`Text`**, **`Wi-Fi`**, **`Email`**, **`Phone`** (toggle `Include tel: prefix`), **`UPI`** (with quick `Open` / `₹100` / `₹500` / `₹1000` chips), or Pro **`SMS`**, **`Contact (vCard)`**, &amp; **`Others`**.
   - **🧬 QR Clone *(Pro)*:** Tap **`QR Clone`** right in the Content header to import any image containing a QR code (even screenshots or artwork with extra clutter). A pre-import detector checks for `0`, `1`, or multiple QR codes—prompting you to pick a single-QR image if more than one is found. It copies every **raw payload byte** without altering or dropping a single byte (even encrypted/binary payloads), auto-fills supported content types while keeping raw bytes locked intact, or places binary/custom data in **`Others`** so you can restyle the QR freely.
2. **Shape Tab:** Choose data module shapes (**Square**, **Rounded**, and Pro **Dots**, **Diamond**, **Liquid**, **Micro-Dot**) and customize outer **Finder Eye Frames** &amp; inner **Pupils** independently (**Square**, **Rounded**, **Circle**, **Leaf**, **Double-Ink**), plus 7 one-tap offline presets.
3. **Color Tab:** Pick solid ink &amp; contrast-checked colors, or unlock multi-stop **Linear** &amp; **Radial Gradients** for modules, eye frames, and pupils.
4. **Image Tab:**
   - **Centre Logo / Photo-Weave:** Upload any picture, switch between a masked **Center Logo** (Scale, Padding, Border, Opacity) or Pro **Photo-Weave** (`Pixels` / `Halftone`, **Subject** `Ellipse`/`Rectangle` with draggable outline on the live preview, Soft edge, dot weights &amp; scan protection), plus **Zoom**, **Position X/Y**, **Brightness**, **Contrast**, and **Saturation**.
   - **Background Studio:** Pick **Color**, **Gradient**, or **Image** (`Opacity`, `Zoom`, `Position X/Y`, `Base color`, plus **Code margin** + **Margin thickness** slider to cushion the QR over busy photos), or toggle **Transparent background**.
5. **Quick Reset (`Reset`):** Tap the sketched **Reset** button in the top bar anytime to clear all user text, cloned bytes, uploaded images, and customisations back to a clean slate.

### 2️⃣ Smart Scan Check &amp; Export (`Check Scan Safety`)
1. Open the **Export** tab, pick from **9 frames** (free **Card**, **Rounded**, **Stamp**, **Ticket**, **Sketch** or Pro collector frames **Chamfer**, **Polaroid**, **Scallop**, **Plaque**), format (**PNG** up to `4096 px` or vector **SVG**), and enable optional **UPI Standee** or **Show Wi-Fi Name (SSID)** labels.
2. Tap **Save &amp; share** (or **Download** on Web) to open the **Smart Check** popup:
   - **`Check Scan Safety`** *(Pro)*: Renders your final design and scans it offline with **ZXing** to verify that decoded **raw payload bytes** (and text/URIs) match your input byte-for-byte.
   - If contrast, transparency, background clutter, or shapes prevent reliable reading, tap **`Optimise QR`**—GenQR Pro makes the smallest progressive adjustments needed while preserving your style until it scans accurately.
   - **`Save Anyway`**: Proceeds directly to export.
3. **Custom Filename:** Enter your own filename or hit **`Random`** (e.g. `GenQR-Sketch-4821`) before saving.

### 3️⃣ Bulk QR Wizard (`⋮` → `Bulk QR`, Pro)
Create cohesive batches of QR codes (event passes, table standees, inventory tags) in 4 quick steps:
1. **Setup:** Select the number of QRs (`2–50`) and batch content type.
2. **Details:** Fill in each QR’s data on one clean page; tap **`Preview #1`** anytime to inspect the first card in a quick popup.
3. **Style All:** Choose presets, module/eye shapes, colors, frame, format, and size—applied across the entire batch.
4. **Grid Review &amp; Name:** Inspect every QR in a responsive grid, tap any card to tweak its **individual info or style**, then click **`Save batch`** and name your batch. Files export sequentially as `<Given-Name>-1`, `<Given-Name>-2`, … and save as **one grouped batch entry** in History.

### 4️⃣ History Library &amp; About (`⋮` Menu)
- **`⋮` → `History`** *(Pro)*: Browse your saved single codes and **grouped Bulk QR batches** with fast cached thumbnails. Tap **Save** or **Delete** on individual cards, expand batches to save single items inside them, switch on **Select** for multi-select deletion, or use **Delete all**.
- **`⋮` → `About`**: View project details and tap the black sketched **`GitHub`** button to visit [`git-genqr.arijeet.in`](https://git-genqr.arijeet.in).

---

## 📦 Build &amp; Platform Availability

| Edition | Platform | Build Format | Notes |
| :--- | :--- | :--- | :--- |
| 🌐 **GenQR** | Web Browser | Static Web App (`CanvasKit`) | Essential free studio + interactive Spiral/Orbit gallery; Pro features clearly marked |
| 🤖 **GenQR Pro** | Android | **Signed `arm64-v8a` APK** | `GenQR-Pro-v<version>-arm64-v8a.apk` · Signed release APK only (`arm64-v8a` for modern 64-bit Android devices); Pro unlocked free |
| 🍎 **GenQR Pro** | iOS | **Unsigned IPA** | `GenQR-Pro-v<version>-iOS.ipa` · Unsigned bundle ready for AltStore, SideStore, Sideloadly, or Xcode signing; Pro unlocked free |

---

## 🛠️ Local Development &amp; Building

### Prerequisites
- Flutter SDK (`^3.14.0` Dart SDK)

### Analyze &amp; Run Automated Tests
```powershell
flutter analyze --no-pub
flutter test --no-pub
```
The test suite includes matrix &amp; raw-byte encoding tests, QR Clone multi-QR pre-import &amp; auto-classification tests, tier-gating &amp; image-sampler tests, **ZXing** scannability &amp; raw-byte checks across every shape, eye style, preset, Photo-Weave + Subject mask, UPI standee, Wi-Fi label, background margin, and all 9 export frames (`Card`, `Rounded`, `Stamp`, `Ticket`, `Sketch`, `Chamfer`, `Polaroid`, `Scallop`, `Plaque`), plus widget tests across Landing, Studio, Pro locks, Smart Check, Reset, History, Bulk QR, and About dialogs.

### Build Web (`GenQR`)
```powershell
flutter build web --release
# Optional local preview with Pro unlocked:
flutter run -d chrome --dart-define=GENQR_FORCE_PRO=true
```

### Build Signed Android `arm64-v8a` APK (`GenQR Pro`)
1. Copy `android/key.properties.example` to `android/key.properties` and set your keystore path (`storeFile`), alias (`keyAlias`), and passwords (`storePassword`, `keyPassword`). *(Keystores and `key.properties` are gitignored.)*
2. Build the `arm64-v8a` release APK:
   ```powershell
   flutter build apk --release --target-platform android-arm64 --split-per-abi
   ```

### Build Unsigned iOS IPA (`GenQR Pro`)
```bash
flutter build ios --release --no-codesign
```

---

## ⭐ Support &amp; Contribute

If **GenQR / GenQR Pro** saved you time, helped your shop/event, or inspired your own Flutter project:

- ⭐ **Star the repository** on GitHub (**[arijeetdas/genqr_pro](https://github.com/arijeetdas/genqr_pro)** / **[git-genqr.arijeet.in](https://git-genqr.arijeet.in)**) — it helps others discover an ad-free, privacy-first alternative!
- 📣 **Share it** with friends, indie makers, small businesses, and developers.
- 🐛 **Report bugs or request features** in **[Issues](https://github.com/arijeetdas/genqr_pro/issues)**.
- 🔧 **Contribute PRs:** Fork the repo, make your improvements, and verify `flutter analyze --no-pub` and `flutter test --no-pub` pass before opening a pull request.

<p align="center">
  Made with ❤️ &amp; Flutter by <a href="https://git-genqr.arijeet.in"><strong>Arijeet Das</strong></a> · Free &amp; Open Source
</p>
