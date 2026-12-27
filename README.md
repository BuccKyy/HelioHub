<img src="docs/images/logo.png" width="112" alt="Helio Hub logo: a pixel dragon curled into a ring around a sun with a heart">

# Helio Hub

[Tiếng Việt](README.vi.md)

An iPhone app for the Amazfit Helio Strap. It reads the health data that Zepp writes to Apple Health, scores your day on the phone, and hands each score to a pixel beast that evolves as you do.

No account, no server, no analytics. The interface comes in **English and Vietnamese** and follows your iPhone; to use the other one, open the app's Settings and tap Language.

<p>
<img src="docs/images/home.jpg" width="24%" alt="Home screen with the daily summary">
<img src="docs/images/scores.jpg" width="24%" alt="Recovery and Strain cards in dark mode">
<img src="docs/images/basketball.jpg" width="24%" alt="3D basketball scene replaying a workout">
<img src="docs/images/calisthenics.jpg" width="24%" alt="3D calisthenics scene replaying a workout">
</p>

*Screenshots use sample data and the outfit the app wears in December.*

## What it does

- **Four scores:** Recovery, Strain, Sleep and Energy. Tap a card to see every step of the calculation. When data is missing the app says so and never shows a made-up zero.
- **Workout replays:** each session becomes a 3D scene for its sport. The ring of columns is your real heart rate. The athletes' moves are only an illustration.
- **Live heart rate** over standard Bluetooth while the app is open.
- **Direct strap reading (optional):** sleep, HRV, breathing rate and skin temperature, using your own strap key.
- **Trends, journal, daily plan,** Home Screen and Lock Screen widgets, and a local JSON backup.

## Install

You need a Mac with Xcode, an iPhone on iOS 17 or later, and a free Apple Account.

1. Clone this repository.
2. `cp Local.xcconfig.example Local.xcconfig`, then fill in a unique bundle ID and your Team ID.
3. Open `HelioHub.xcodeproj`, choose your iPhone and press Run. On the phone, turn on Developer Mode, and trust your certificate in Settings > General > VPN & Device Management.
4. In Zepp, turn on sharing with Apple Health.

To look around first, run it in the simulator and choose the sample data in Settings.

### The 7-day limit

Apps signed with a free account stop opening after 7 days. To renew automatically over Wi-Fi:

```bash
tools/install.sh
tools/renew.sh --install
```

Your Mac then checks every hour, and rebuilds and reinstalls the app when less than 3 days are left. The phone must be on the same Wi-Fi. If the app does expire, install over it. Deleting it deletes its data.

SideStore is not recommended: developers report that it drops the Apple Health permission.

## Privacy

Data stays on your iPhone. Apple Health access is read-only. The strap key is kept in the Keychain, and is never logged or exported. Treat it like a password, and never post it in an issue. Backups are plain, unencrypted JSON, so keep them private too.

## Limits

- Tested with one Helio Strap and one iPhone 12 Pro Max.
- The widgets animate with a private WidgetKit effect, so this build cannot go on the App Store as it is. If a future iOS removes the effect, the beasts stand still.
- **This is not a medical device.** Do not use it to diagnose or treat anything.

## Contributing

`tools/test.sh` runs the tests in the simulator. The project file is generated: change `project.yml` and run `xcodegen generate` (`brew install xcodegen`). How everything works is described in [docs/DEVELOPMENT.vi.md](docs/DEVELOPMENT.vi.md) (Vietnamese).

**Text and translations.** Strings in the code are Vietnamese and act as keys. English lives in `Resources/Localizable.xcstrings`, which you can edit in Xcode. `tools/test.sh` fails if a string has no translation. New languages are welcome.

**Icon.** The dragon is a pixel grid in `tools/icon.py`. Its body carries the colors of the four scores, the ring is the strap, and the sun is Helio.

## License

[MIT](LICENSE). The strap protocol code builds on other people's work, see [THIRD_PARTY.md](THIRD_PARTY.md). Keep that file if you redistribute the app.

Not affiliated with or endorsed by Amazfit, Zepp Health or Apple.
