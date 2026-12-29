<p align="center"><img src="docs/images/banner.svg" alt="Helio Hub. Live well, and four pixel beasts evolve. An open-source iPhone app for the Amazfit Helio Strap."></p>

<p align="center">
<a href="https://github.com/BuccKyy/HelioHub/actions/workflows/test.yml"><img src="https://github.com/BuccKyy/HelioHub/actions/workflows/test.yml/badge.svg" alt="Test status"></a>
<img src="https://img.shields.io/badge/iOS-17%2B-14110E" alt="iOS 17 or later">
<img src="https://img.shields.io/badge/Swift-SwiftUI%20%2B%20SceneKit-E5522B" alt="Built with SwiftUI and SceneKit">
<img src="https://img.shields.io/badge/dependencies-0-74A83F" alt="No dependencies">
<img src="https://img.shields.io/badge/license-MIT-3C8FD6" alt="MIT license">
<a href="https://ko-fi.com/bucckyy"><img src="https://img.shields.io/badge/Ko--fi-Buy%20me%20a%20coffee-FF5E5B?logo=ko-fi&logoColor=white" alt="Support on Ko-fi"></a>
</p>

<p align="center">English · <a href="README.vi.md">Tiếng Việt</a> · <a href="https://bucckyy.github.io/HelioHub/">Free Web Tools</a></p>

**Health apps give you charts. This one gives you a dragon.**

Already wear an [Amazfit Helio Strap](https://us.amazfit.com/products/helio-strap)? See your recovery, strain, energy and sleep on your iPhone. No subscription, no Helio Hub account, no server.

<p align="center">
<img src="docs/images/home.jpg" width="19%" alt="Home: Recovery 82 out of 100 with a one-sentence summary">
<img src="docs/images/sleep.jpg" width="19%" alt="Energy and sleep cards with a sleep stage chart">
<img src="docs/images/heart.jpg" width="19%" alt="Live heart rate with the beasts circling a 3D heart">
<img src="docs/images/workout.jpg" width="19%" alt="Basketball session with heart rate, zones and calories">
<img src="docs/images/trends.jpg" width="19%" alt="Trends: HRV against your own 28-day average, recovery zones and sleep times">
</p>

<p align="center"><sub>Sample data.</sub></p>

## Next to a WHOOP 5.0

| | Helio Strap + Helio Hub | WHOOP 5.0 |
|---|---|---|
| First year | [$99.99](https://us.amazfit.com/products/helio-strap) for the strap, the app is free | [from $199](https://www.whoop.com/us/en/membership/) |
| Every year after | $0 | from $199 |
| Recovery, strain and sleep scores | Yes | Yes |
| Open-source app, every step of a score shown | **Yes** | No |
| What the app uploads | Nothing | Your data syncs to WHOOP's cloud |
| Battery, by the maker | Up to 10 days | 14+ days |
| ECG | No | Only on WHOOP MG |
| Android | No | Yes |
| Install | Build it with Xcode for now | App Store |

<sub>US list prices, December 2026. The strap still syncs through the Zepp app, which has its own account and cloud. The two apps use different formulas, so their scores can't be compared. Not made by, linked to or approved by WHOOP or Amazfit.</sub>

<p align="center">
  <a href="https://ko-fi.com/bucckyy"><img src="https://storage.ko-fi.com/cdn/kofi3.png?v=3" height="36" alt="Buy Me a Coffee at ko-fi.com"></a><br>
  <sub>Free &amp; open-source — help fund the <strong>$99/yr Apple Developer Program</strong> (or grab the <a href="https://ko-fi.com/s/2d8475781c"><strong>$15 SwiftUI 3D &amp; WidgetKit Starter Kit</strong></a>). Supporters get <strong>first access to the TestFlight beta</strong> as soon as we hit $99.</sub>
</p>

## Your workout, replayed

<p align="center"><img src="docs/images/sports.gif" alt="Eight animated 3D scenes: basketball, running, cycling, swimming, badminton, boxing, calisthenics and soccer"></p>

Finish a session and it becomes a 3D diorama of your sport. **The wall around the arena is your heart rate,** one column at a time, and you can scrub through it. The athletes are only an illustration: the strap can't see your jump shot.

## Meet the guardians

The *Tứ linh* are the four sacred beasts carved on Vietnamese temples. Here, each one guards a score.

| | Beast | Guards | A good day means |
|:-:|---|---|---|
| <img src="docs/images/phoenix.svg" width="64" alt=""> | **Phoenix** (Phụng) | Recovery | Recovery of 65 or more |
| <img src="docs/images/dragon.svg" width="64" alt=""> | **Dragon** (Rồng) | Strain | Strain of 45 or more, or a rest day when Recovery is low |
| <img src="docs/images/qilin.svg" width="64" alt=""> | **Qilin** (Lân) | Energy | Ending the day with Energy at 25 or more |
| <img src="docs/images/turtle.svg" width="64" alt=""> | **Turtle** (Quy) | Sleep | Sleep Score of 75 or more |

They start as hatchlings and evolve after **3, 10 and 21 good days**. Miss a day and nothing is lost. Growth never goes backwards, and resting when you need it counts as progress.

## What's new (Dec 2026)

- **Five focused tabs:** Today, Sleep, Heart, Training and Journal, with plain metric names and one HRV measure.
- **Morning card & cherry garden:** One small daily prompt from your guardians, a cherry garden year-round (plus a December snow village & Tet look), and a no-guilt aura rule (**3 good days in the last 7** — missed days never reset growth).
- **On-device habit insights:** Quick-log habits right on Home, and see your strongest statistically clear correlation (Welch 3 SE, 100% offline) when enough nights are logged — plus custom-habit CSV export with escaping and delete confirmation.
- **Accessibility & App Store readiness:** WCAG AA light-mode contrast, ≥11 pt interactive & widget text, VoiceOver button/adjustable traits, non-overlapping holiday tab lights, tighter above-the-fold Home layout, actionable HealthKit empty/error buttons, `PrivacyInfo.xcprivacy`, and least-privilege widget entitlements.

<p align="center">
<img src="docs/images/vi/home.jpg" width="30%" alt="Updated Home with cherry garden, morning prompt and all three topic tiles visible above the fold">
<img src="docs/images/home-dark.jpg" width="30%" alt="December snow village in dark English mode with non-overlapping tab lights">
<img src="docs/images/vi/journal-insight.jpg" width="30%" alt="Quick log and on-device journal correlation card on Home">
</p>

## A look inside

- **A sentence before the charts.** Every day opens with what happened, in plain words.
- **Live heart rate** over standard Bluetooth. The beasts run in time with your pulse.
- **Direct strap reading (experimental, optional):** sleep, HRV, breathing rate and skin temperature with [your own strap key](https://gadgetbridge.org/basics/pairing/huami-xiaomi-server/). So far it has only been tested against a simulated strap, not confirmed on a real one. Apple Health is the main data path.
- **The Lab.** Turn the phone sideways to inspect every raw sample of a signal.
- **Trends, journal, bedtime plan, records, shareable day cards** and a local JSON backup.
- **English and Vietnamese,** light and dark.

### Widgets that wander

<p align="center"><img src="docs/images/widget.gif" width="620" alt="Animated widget: beasts in Santa hats fly and jump over a sunset beach"></p>

The beasts roam your Home Screen, and the sky follows the time of day. In December, everyone gets a hat.

## The math is not a secret

Tap any score to see each step. If data is missing, the app says **No data**. It never shows a made-up zero.

| Score | How it's built | Based on |
|---|---|---|
| **Recovery** | 50% HRV, 30% resting heart rate, 20% sleep, against *your* recent baseline. 70 is your normal | Plews 2013, Munoz 2015 |
| **Strain** | Minutes in 5 heart rate zones × 1 to 5, then `100 × (1 − e^(−load / 250))` | Edwards 1993, Tanaka 2001 |
| **Sleep** | 65% duration, 35% quality: time awake and the Sleep Regularity Index | Phillips 2017, Windred 2024 |
| **Energy** | Starts at your Recovery, then drains with time awake, heart rate and training | The app's own model |

The papers support the inputs. **The weights are choices made for this app and are not clinically validated,** and the app tells you so on the same page. Don't compare these scores with those of another app.

## What has been tested

| Part | Status |
|---|---|
| Sleep, heart rate and workouts through Apple Health | Works on one iPhone with a real Helio Strap |
| Live heart rate over Bluetooth | Uses the standard heart rate service. No recorded test with a real strap yet |
| Direct strap reading | Simulated strap only |
| Score weights | The app's own choice, not clinically validated |
| Live heart rate from [LOOPØ](https://github.com/Het-Bhavsar/loop0), an open band in development | Written from its firmware code. No band exists to test with yet |

## Try it in five minutes

You need a Mac with Xcode. No strap and no iPhone are needed for a first look:

```bash
git clone https://github.com/BuccKyy/HelioHub.git
open HelioHub/HelioHub.xcodeproj
```

Pick a simulator, press Run, then choose **Sample data** in Settings.

<details>
<summary><b>Install on your iPhone with a free Apple Account</b></summary>

1. `cp Local.xcconfig.example Local.xcconfig`, then fill in a unique bundle ID and your Team ID.
2. Open `HelioHub.xcodeproj`, choose your iPhone and press Run.
3. On the phone, turn on Developer Mode, and trust your certificate in Settings > General > VPN & Device Management.
4. In Zepp, turn on sharing with Apple Health.

**The 7-day limit.** Apps signed with a free account stop opening after 7 days. Let your Mac renew it over Wi-Fi:

```bash
tools/install.sh
tools/renew.sh --install
```

It checks every hour, and reinstalls when less than 3 days are left. If the app does expire, install over it. Deleting it deletes its data.

</details>

> **Want TestFlight & App Store instead of 7-day Xcode rebuilds?** Help fund the **$99/year Apple Developer Program** so everyone can install Helio Hub in 1 tap:
>
> <a href="https://ko-fi.com/bucckyy"><img src="https://storage.ko-fi.com/cdn/kofi3.png?v=3" height="36" alt="Buy Me a Coffee at ko-fi.com"></a>

## How it works

```mermaid
flowchart LR
    S([Helio Strap]) -->|Zepp app| H[(Apple Health)]
    S -->|Bluetooth| B[Live heart rate and experimental direct reading]
    subgraph iPhone[Only on your iPhone]
        H --> C[Core: scores and signals]
        B --> C
        C --> A[SwiftUI app]
        C --> W[Widgets]
        C --> D[SceneKit scenes]
    end
```

All Apple frameworks, no packages. Even the logo and the banner above are pixel grids drawn by short scripts: [`tools/icon.py`](tools/icon.py) and [`tools/banner.py`](tools/banner.py).

## Privacy

- Your data stays on your iPhone, and Apple Health access is read-only.
- The strap key lives in the Keychain and is never logged or exported. **Treat it like a password and never post it in an issue.**
- Backups are plain, unencrypted JSON. Keep them somewhere private.

## Good to know

- Tested with one Helio Strap and one iPhone 12 Pro Max. Reports from other setups are very welcome.
- The widgets animate with a private WidgetKit effect, so this build can't go on the App Store as it is.
- **This is not a medical device.** Do not use it to diagnose or treat anything.

## Join in

Some things that would really help:

- **Try it** on another iPhone or with another Zepp device and [tell us what happens](https://github.com/BuccKyy/HelioHub/issues). Leave out your health data and your key.
- **Add your sport.** Each scene is a small set of moves in [`Core/Moves.swift`](Core/Moves.swift).
- **Add your language** in `Resources/Localizable.xcstrings`. Vietnamese strings are the keys, and English is the example to follow.
- **Question the math.** Bring a paper.

Run `tools/test.sh` before a pull request. The project file is generated: edit `project.yml`, then run `xcodegen generate`. The developer guide is in [Vietnamese](docs/DEVELOPMENT.vi.md) for now.

## Thanks and neighbors

The strap protocol code stands on [unstrap](https://github.com/sayed0am/unstrap) and [helio-strap-protocol](https://github.com/aamikus/helio-strap-protocol). See [THIRD_PARTY.md](THIRD_PARTY.md).

Not on iPhone? Try [unstrap](https://github.com/sayed0am/unstrap) for Android, [HelioBar](https://github.com/TirthCodes/HelioBar) for the Mac menu bar, or [ha-amazfit-helio-ble](https://github.com/ciaran-png/ha-amazfit-helio-ble) for Home Assistant.

## Support

Helio Hub is free, open-source, and has zero subscriptions. Right now you have to build it with Xcode every 7 days because I don't have a paid Apple Developer account yet.

If you'd like to help bring Helio Hub to **TestFlight and the App Store** (**$99/year Apple Developer Program** goal):

<a href="https://ko-fi.com/bucckyy"><img src="https://storage.ko-fi.com/cdn/kofi3.png?v=3" height="36" alt="Buy Me a Coffee at ko-fi.com"></a>

[MIT licensed](LICENSE). Not affiliated with or endorsed by Amazfit, Zepp Health or Apple.

If a pixel dragon made you smile, a ⭐ helps other strap owners find it.
