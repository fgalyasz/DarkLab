# iPhone Tethering Setup (Free Personal Apple ID + Xcode USB Install)

You do **not** need a paid Apple Developer account to run **DarkLab Tether iOS** on your personal iPhone.

## 1. Install `DarkLabTetherIOS` onto your iPhone (3 steps)
1. Connect your iPhone to your MacBook via USB-C/Lightning cable and open:
   `Apps/DarkLabTetherIOS/DarkLabTetherIOS.xcodeproj` in Xcode.
2. Select the **DarkLabTetherIOS** target → **Signing & Capabilities** → choose your personal **Apple ID (Personal Team)** under **Team**.
3. Select your connected iPhone as the run destination and press **Cmd + R**. (On first launch, approve the developer profile on iPhone under **Settings → General → VPN & Device Management**.)

## 2. Pair & Shoot
1. Open **DarkLab** on your MacBook and switch to the **Tether** tab.
2. Click **Pair**, open **DarkLab Tether** on your iPhone, and scan the QR code (or select your iPhone directly).
3. **Default iCloud Photos workflow:** Captures save full-res ProRAW / HEIF / Portrait Depth directly into iPhone Apple Photos, send a `< 500 ms` Quick Review JPEG to your MacBook, and automatically link once iCloud syncs — with zero duplicates.
