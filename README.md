<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="Windhover icon">
</p>

<h1 align="center">Windhover</h1>

A native macOS app that pins the Mac desktop in space inside VITURE Luma Ultra XR glasses. It replaces SpaceWalker for desk work: text, Figma, a browser, a code editor.

The goal is a picture as steady and as sharp as a direct cable connection. When the head is still the picture does not move at all, and wherever the geometry allows it the desktop reaches the glasses pixel for pixel.

Everything runs on the Mac. No server, no network, no account.

Windhover is an independent project. It is not affiliated with or endorsed by VITURE.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/screen-dark.png">
    <img src="docs/screen-light.png" width="720" alt="The Screen section of the control window: where the screen stands, how many screens there are and how large they look">
  </picture>
</p>

## What it does

- Finds the glasses over USB and reconnects after they are unplugged.
- Reads the fused head pose from the official VITURE SDK: 3DoF, or 6DoF with the glasses' cameras.
- Captures one display with ScreenCaptureKit and draws it with Metal on the glasses display, in step with its 120 Hz refresh.
- Keeps the virtual monitor fixed in the room or fixed to the head, with recentring.
- One to three screens side by side in an arc. The extra ones are virtual displays that macOS treats as real monitors.
- The Mac's volume and brightness keys control the glasses while showing.
- Tilt correction of up to 5° for glasses that sit a little crooked.
- Starts showing as soon as the glasses are connected, and can open at login.
- Size from 25% to 100%, shown with the matching distance in metres, and a separate close-up of 125% to 200% for small details.
- When you turn away, the monitor can stay where it is or come along once most of it has left the view. It returns to its place when you look back.
- Can show the room through the camera in the glasses while you are turned away.
- Optional sharpening for text.
- Shortcuts that work in any app and can be changed.
- Has a test chart and live measurements to tell tracking noise from resampling artefacts.
- Optional: voice commands recognised on the Mac, and automatic tuning of the stabilisation to your own head tremor.

## Requirements

- Apple Silicon Mac, macOS 14 or later.
- VITURE Luma Ultra connected by USB-C (product ID `0x1104` or `0x1101`).
- Xcode 16 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
- The VITURE XR Glasses SDK for macOS arm64, version 2.4.3 or later.

SpaceWalker must not be running: only one app can hold the glasses.

## Getting the SDK

The SDK is VITURE's own code under the VITURE SDK License Agreement, which does not allow publishing it, so it is not in this repository.

1. Open <https://www.viture.com/developer>, choose **VITURE XR Glasses SDK → Download → macOS arm64**, and accept the licence.
2. Unpack the archive and copy its `include` and `aarch64` folders into `Vendor/VitureSDK/`:

```
Vendor/VitureSDK/include/viture_glasses_provider.h   (and the other headers)
Vendor/VitureSDK/aarch64/libglasses.dylib
Vendor/VitureSDK/aarch64/libcarina_vio.dylib
Vendor/VitureSDK/aarch64/libusb-1.0.0.dylib
```

`Vendor/VitureSDK/` is ignored by git.

## Build

```bash
./Scripts/build.sh
open build/Windhover.app
```

The script signs ad hoc by default. macOS then forgets the Screen Recording permission after every rebuild, and library validation is off because ad-hoc code has no team. To avoid both, sign with an identity from your keychain:

```bash
security find-identity -v -p codesigning
WINDHOVER_SIGN_IDENTITY="<identity hash or name>" ./Scripts/build.sh
```

Tests and checks:

```bash
xcodegen generate
xcodebuild -project Windhover.xcodeproj -scheme Windhover -derivedDataPath build/DerivedData test
build/Windhover.app/Contents/MacOS/Windhover --selftest
```

`--selftest` opens no window and changes no display. It renders off screen and proves that the head-locked picture, the pixel-snapped flat pan and the 2:1 downscale reproduce the source exactly. With the glasses plugged in it also reads the real tracker for a few seconds in 3DoF and 6DoF and prints the pose read time and the micro-jitter in pixels before and after stabilisation.

## First run

1. Quit SpaceWalker. Plug in the glasses.
2. Open Windhover. It has a control window with a sidebar of sections, and an eyeglasses icon in the menu bar with Start and Recenter.
3. Press **Start**. macOS asks for Screen Recording permission once. Allow it, then press **Relaunch** in the control window.
4. If the glasses mirror the Mac display, Windhover turns mirroring off for as long as it is showing and puts it back on Stop or Quit.
5. Look straight ahead and press **Recenter**.

| Shortcut | Action |
|---|---|
| ⌃⌥⌘R | Recenter |
| ⌃⌥⌘↑ / ⌃⌥⌘↓ | Larger / smaller |
| ⌃⌥⌘M | Close-up on or off |
| ⌃⌥⌘S | Stabilization on or off |
| ⌃⌥⌘Space | Hold to speak a command |
| ⌃⌥⌘Q | Stop showing |
| ⌃⌥⌘P | Save a screenshot of the glasses |
| ⌃⌥⌘V | Start or stop recording video of the glasses |

Change any of them in **Settings → Shortcuts**.

Screenshots and videos hold exactly the picture sent to the glasses: the screens and, when it is showing, the room camera. Messages and the red recording dot are left out. Files go to the folder macOS uses for its own screenshots, the Desktop unless you changed it. Video is 60 frames a second and carries the microphone, which can be turned off in **General**; sound played by the Mac is not recorded.

`open build/Windhover.app --args --start` starts showing at launch.

## Permissions

| Permission | Needed for | When macOS asks |
|---|---|---|
| Screen Recording | Capturing the desktop | First Start |
| Accessibility | Moving windows that macOS opens on the glasses display back to the Mac display; reading the volume and brightness keys | When you press **Allow…** |
| Camera | The room view; finding your hands | When you turn the room view or hands on |
| Microphone and Speech Recognition | Voice commands; your voice in videos | When you turn voice commands on or record a video |

Only Screen Recording is required.

## Sharpness

- **Size 100%** shows one desktop point on one glasses pixel. With tracking off, or at rest with pixel snap, nothing is resampled.
- At any other size the desktop is captured at native Retina pixels. A smaller picture is averaged over each pixel's footprint, so a pushed-back monitor stays sharp and does not shimmer.
- **Text → Sharpest** moves the picture without perspective or rotation. A resting picture is then a pixel-for-pixel copy everywhere, at the cost of slightly wrong geometry near the edges during head turns. **True perspective** keeps the geometry exact.
- **Sharpness** adds contrast-adaptive sharpening on top.
- Texture sampling for comparison, in **Settings → Expert**: nearest, bilinear, sharp bilinear, bicubic, trilinear mipmaps with anisotropy.

## Extra screens

**Screens** in the Screen section adds one or two screens beside the main one. They appear in System Settings → Displays for as long as Windhover is showing, and windows are dragged onto them like onto any monitor. Turn your head to look at a neighbour; Recenter puts the main screen in front of you. Drag the main screen in the small arrangement under **Screens** to put it on the left, in the middle or on the right.

The main screen can be a copy of the Mac display or a **separate screen**: a second display that macOS places above the Mac's own. A separate screen has the same pixels as the glasses, 1920 × 1200 at full size, so text is shown without rescaling; a smaller size lowers its resolution instead of shrinking the picture.

The extra screens are made through a CoreGraphics interface that Apple does not document. If a macOS update removes it, the Screens control disappears and the app keeps working with one screen. `--selftest` reports whether the interface is present.

## Stabilisation

The **Steadiness** section has one switch and three strengths: Low, Medium, High. Each mechanism also has its own switch below them so it can be compared alone.

| Mechanism | What it does |
|---|---|
| One Euro filter on the quaternion | Low-pass whose cut-off rises with head speed taken from the gyro: steady at rest, no lag in motion. No Euler angles. |
| Adaptive dead zone | Ignores movement smaller than the sensor noise. Its radius follows the measured noise and shrinks to zero in motion. |
| Rest / motion hysteresis | Separate thresholds for entering and leaving rest, with a dwell time. |
| Rest lock | Freezes the whole transform at rest. It opens without a jump: the small gap is removed only while the head moves, in proportion to that movement, so the monitor never drifts back on its own. |
| Pixel snap | At rest, shifts the picture by less than a pixel so texels land on display pixels. |
| Adaptive prediction | Pose prediction covers the time to the next frame in motion and fades to zero at rest, where it would only amplify gyro noise. |
| Late pose sampling | The pose is read inside the display-link callback, right before drawing. Reading it takes about 0.05 ms. |

**Tune to My Head** measures five seconds of your natural tremor and fits the rest thresholds and the lock to it. The result is the fourth strength, **Tuned to me**.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/steadiness-dark.png">
    <img src="docs/steadiness-light.png" width="720" alt="The Steadiness section: one switch, a strength and the separate mechanisms">
  </picture>
</p>

## Diagnostics

The **Diagnostics** section has a test chart (1 px lines, checkerboards, small text, interface shapes), frame rate and frame times, raw and filtered pose, a gyro noise chart, and the micro-jitter of the monitor centre in pixels before and after stabilisation. The same readings can be shown inside the glasses.

**Freeze the head pose, keep drawing** separates the two possible causes of shimmer. If it stays with the pose frozen, it comes from resampling or the display. If it goes away, it comes from tracking noise.

## Voice commands

Off by default; turn them on in the **Voice** section. Recognition is on-device only. Say the wake word, then the command: “Glasses, center”, “Glasses, closer”, “Glasses, farther”, “Glasses, screenshot”, “Glasses, record”, “Glasses, stop recording”. No spoken command turns the screen off. The wake word can be changed to any word the recogniser hears well. Russian is supported: «Очки, центр», «Очки, ближе», «Очки, дальше». Commands are heard only in the language chosen in the settings.

By default the app listens all the time and acts only after the wake word. It can instead listen only while the talk shortcut is held; the wake word is then not needed.

## Hands

Off by default; turn it on in the **Hands** section. The camera in the glasses looks for your hands, on the Mac only.

**Show my hands over the screen** cuts the hands out of the camera picture and draws them on top of the screen. The outline comes from person segmentation near the tracked joints; it is a little late and shifted for things close to the face.

**Control with hand gestures** makes the hands work like a touchscreen. Pinch thumb and index finger together with the hand raised in front of the glasses; a ring shows where the pinch will land.

| Gesture | Action |
|---|---|
| Pinch and let go | Click what is under the ring. Twice for a double click |
| Pinch and move straight away | Scroll what is under the ring |
| Pinch, hold still until the ring turns blue, then move | Drag |
| Pinch with both hands, pull apart or together | Zoom what is between the hands |
| Wave an open hand left or right | Next screen; with one screen, the next space or full-screen app on the Mac |

Gestures need the hand model, a 7.8 MB download the app offers when you turn them on. It is kept in `~/Library/Application Support/Windhover` and can be removed in the same place. Clicking, scrolling and switching spaces need Accessibility access. Gestures wait while you turn your head, and hands that look small to the camera, such as people further away, are ignored.

## SDK and firmware notes

Checked on a Luma Ultra with firmware `12.0.02.002_20260901` and SDK 2.4.3:

- `xr_device_provider_initialize` succeeds and `xr_device_provider_get_gl_pose_carina` returns the fused pose in 3DoF and 6DoF. The `-7` rejection reported with SDK 2.3.1 no longer blocks tracking, so no custom sensor fusion is needed. A `do sync data transfer :-7` line still appears in the SDK log during 6DoF start and is harmless.
- The IMU callback runs at 1000 Hz; the glasses also report their vsync.
- 6DoF needs the cameras to see the room. Face down on a desk the tracker stays in its "converging" state.

Windhover does not touch the glasses firmware or SpaceWalker.

## Layout

```
Sources/Bridge/            C layer over libglasses
Sources/Windhover/
  App/                     state, settings, hot keys, start and stop
  Glasses/                 USB hot-plug, display arrangement, window rescue
  Tracking/                SDK wrapper, pose maths
  Stabilization/           filters, rest lock, auto-tuning
  Render/                  Metal renderer, pixel mapping, test pattern
  Capture/                 ScreenCaptureKit, the camera in the glasses
  Diagnostics/             jitter and frame meters
  Voice/                   on-device voice commands
  SelfTest/                the `--selftest` checks
  UI/                      control window, settings, diagnostics
Tools/probe/               stand-alone SDK probe used during bring-up; the project does not build it
```

## Acknowledgements

- The bicubic sampler follows the nine-tap Catmull-Rom technique described by Matt Pettineo.
- The sharpening follows the contrast-adaptive sharpening idea from AMD FidelityFX CAS.
- The stabilisation uses the One Euro filter by Géry Casiez, Nicolas Roussel and Daniel Vogel.

## Licence

MIT, see [LICENSE](LICENSE). The VITURE SDK is not part of this repository and is licensed separately by VITURE. The hand models the app downloads come from Google MediaPipe, converted to Core ML, under the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0).
