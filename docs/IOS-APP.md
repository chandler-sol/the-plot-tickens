# The native iPhone app and widgets

`ios/` holds a native SwiftUI app with a WidgetKit extension. It reads the same quotation database as the web app (`public/data`), bundled inside the app, so everything works offline.

| Part | What it does |
| --- | --- |
| **App** (`ios/PlotTickens`) | Full-screen clock that changes exactly on the minute and resynchronises on resume, time-zone and daylight-saving changes. Quotations are sized to fill the screen. Tap for previous/next, favourite, share (text or a rendered image), library and settings. Keeps the screen awake while open. Themes, typefaces (EB Garamond plus the iOS serifs), reading filters, night dimming and burn-in protection. |
| **Widgets** (`ios/PlotTickensWidget`) | Home Screen small/medium/large (and extra-large on iPad), Lock Screen rectangular and inline. StandBy uses the small widget. iOS receives the next 90 minutes of quotations at a time and shows each one as its minute begins. Long-press a widget → **Edit Widget** to choose its theme, the author line, the time and family-friendly mode. |
| **Shared core** (`ios/Shared`) | Database decoding, minute maths, rotation (no repeats until every quotation for a minute has been shown), filters, themes, fonts and text fitting. |
| **Tests** (`ios/PlotTickensTests`) | Database integrity, AM/PM consistency, the 3:02 example, UTF-16 highlight offsets, daylight saving, rotation, filters, widget picks and text fitting. They also render widget previews. |

The Xcode project is generated from `ios/project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen), so nothing in `ios/*.xcodeproj` is committed. To change the bundle identifier, edit `APP_BUNDLE_ID` in `project.yml`; the widget appends `.widget`.

## Cloud builds (no Mac required)

`.github/workflows/ios.yml` runs on GitHub's macOS 26 / Xcode 26 machines. These are free for public repositories.

1. **Every push or pull request** touching `ios/` or `public/data/` generates the project, builds the app and widget, runs the tests in the iPhone simulator, and takes screenshots. Pushes (not pull requests) also publish the screenshots to the `ci/ios-screenshots` branch.
2. **Pushes to `main`** then archive a signed Release build and upload it to App Store Connect, where it appears in TestFlight. This step is skipped until the four secrets below exist.

## One-time setup for TestFlight

Do these in a desktop browser; the MacBook is fine, since this is all web pages.

### 1. Register the app's bundle ID
[developer.apple.com/account](https://developer.apple.com/account) → **Certificates, IDs & Profiles** → **Identifiers** → **+** → **App IDs** → **App** →
- Description: `Plot Tickens`
- Bundle ID: **Explicit**, `cloud.arsenik.plottickens`
- No extra capabilities needed → **Continue** → **Register**.

The widget's ID (`cloud.arsenik.plottickens.widget`) is registered automatically on the first cloud build.

### 2. Create the app in App Store Connect
[appstoreconnect.apple.com](https://appstoreconnect.apple.com) → **Apps** → **+** → **New App**
- Platform: iOS · Name: `The Plot Tickens` (must be unique on the App Store; pick another if taken) · Language: English
- Bundle ID: `cloud.arsenik.plottickens` · SKU: `plottickens` · User access: Full.

### 3. Create an API key for the cloud builds
App Store Connect → **Users and Access** → **Integrations** → **App Store Connect API** → **Team Keys** → **+**
- Name: `GitHub builds` · Access: **Admin**. Admin access lets the build create signing certificates and profiles by itself.
- **Download** the `.p8` file. Apple only lets you download it once.
- Note the **Key ID** (in the table) and the **Issuer ID** (above the table).

### 4. Find your Team ID
developer.apple.com/account → **Membership details** → **Team ID** (10 characters).

### 5. Add four secrets to GitHub
github.com/chandler-sol/the-plot-tickens → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**:

| Name | Value |
| --- | --- |
| `ASC_KEY_ID` | the Key ID |
| `ASC_ISSUER_ID` | the Issuer ID |
| `ASC_KEY_P8` | the entire contents of the `.p8` file, including the `-----BEGIN PRIVATE KEY-----` and `-----END PRIVATE KEY-----` lines (open it in TextEdit) |
| `APPLE_TEAM_ID` | the Team ID |

Secrets are encrypted and never shown in logs, even though the repository is public. Don't paste the key anywhere else, including chats.

### 6. Build and install
- Merge the iOS pull request, or run **Actions → iOS app → Run workflow** on `main`. The upload takes about 15 minutes, and App Store Connect processing about 10–30 more.
- App Store Connect → your app → **TestFlight** → **Internal Testing** → **+** create a group (e.g. "Me") → add yourself.
- Install **TestFlight** from the App Store on your iPhone and accept the invitation. Each later push to `main` delivers a new build automatically.

Internal TestFlight builds need no App Review and last 90 days. Any push to `main` that touches `ios/` or the data produces a fresh one, or you can run the workflow by hand.

## Adding the widget
Long-press the Home Screen → **Edit** → **Add Widget** → search "Plot Tickens" → choose a size. For the Lock Screen: long-press the Lock Screen → **Customize** → **Lock Screen** → tap the widget area. For StandBy, charge the phone on its side, locked; the small widget appears in the widget stacks.

## Building on a Mac (optional)
With macOS Sequoia 15.6 or later and Xcode 26:

```bash
brew install xcodegen
cd ios && xcodegen generate && open PlotTickens.xcodeproj
```

Select your team under *Signing & Capabilities* for both targets and press Run. A Mac that can't run Xcode 26 (such as a 12-inch MacBook, which stops at macOS Ventura) can't build for current iOS, so use the cloud builds instead.

## App Store submission later
Guideline 4.2 requires apps to offer more than a website. This app is fully native: SwiftUI clock, WidgetKit widgets, Lock Screen and StandBy support, and an offline library. Before submitting, add screenshots, a privacy policy URL (a short page saying no data is collected is enough), and the App Privacy answers ("Data Not Collected"). `PrivacyInfo.xcprivacy` is already included.
