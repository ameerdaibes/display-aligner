<p align="center">
  <img src="icon.png" width="160" alt="Display Aligner icon">
</p>

<h1 align="center">Display Aligner</h1>

<p align="center">
  A small macOS app that lines up your external monitor with your MacBook screen,<br>
  so the cursor crosses from one screen to the other without jumping.
</p>

---

## The problem

When you connect an external monitor, macOS lets you drag its rectangle around in
**System Settings › Displays › Arrange**. But that picture has no idea where the monitor
*physically* sits on your desk. If the rectangle is even a little off, moving the cursor
up from the MacBook makes it pop out somewhere unexpected on the monitor (too far left,
too far right, or not at all).

Fixing it by dragging rectangles is trial and error. Display Aligner measures it instead,
using your cursor.

## How it works

The app covers both screens with an overlay and walks you through two steps.

### 1. Calibrate: two clicks

You click two spots on the external screen that are physically lined up with the two
ends of the MacBook screen:

- monitor **above or below** the MacBook: the spots directly above (or below) its
  **left** edge, then its **right** edge
- monitor **beside** the MacBook: the spots exactly level with its **top** edge,
  then its **bottom** edge

From those two clicks the app knows where the MacBook sits relative to the monitor, in
the monitor's own coordinates. It then moves the monitor in the display arrangement so
the centre of the MacBook screen lines up with the matching spot on the monitor.

### 2. Fine-tune: move the cursor back and forth

A pink line follows the cursor on **both** screens at the same position. If the screens
are aligned, the two lines form one straight line across the gap between them. If they
don't, nudge the monitor with the arrow keys until they do, then press **Return** to save.

### The maths, briefly

macOS moves the cursor between screens one *point* at a time: leaving the MacBook at
x = 500 puts you at x = 500 on the monitor. So the goal is to choose the monitor's
offset so that a point on the MacBook and the point physically above it share the
same x.

If the two clicks land at positions `q1` and `q2` on the monitor, and the MacBook screen
is `W` points wide, the monitor's offset relative to the MacBook becomes:

```
offset = W / 2 − (q1 + q2) / 2
```

which puts the MacBook's centre exactly under the midpoint of the two clicks.

The distance between the clicks, `q2 − q1`, also shows whether the two screens use the
same physical point size. If they don't (common with a Retina MacBook and a regular
monitor), alignment can only be perfect at one spot. The app tells you how many
millimetres the cursor drifts by the ends, and suggests a "looks like" resolution for
the monitor that would match the MacBook more closely.

## Safety checks

- **Screen check at launch:** the app tells you if only one screen is connected, the lid
  is closed, or the screens are mirrored, with a *Try Again* button. With two or more
  external screens, it asks which one to line up.
- **Swapped clicks:** if your second click lands on the wrong side of the first, it
  beeps and starts over. After the first click, the aiming line turns red on the wrong
  side so you can see the mistake before you click.
- **Implausible clicks:** the app compares the real-world distance between your clicks
  with your MacBook screen's real width. If they're far apart, it asks you to confirm.
- **Unplugged mid-way:** if a screen disconnects while you're working, it stops without
  saving anything.
- **Nothing is permanent until you press Return.** While you're adjusting, changes only
  last for this login session. **Esc** puts your original layout back.

## Requirements

- macOS 12 Monterey or later
- A MacBook with its lid open, plus one or more external displays in *Extended* mode
- Apple's command-line developer tools to build it (`xcode-select --install`)

## Build and run

```bash
git clone https://github.com/<your-username>/display-aligner.git
cd display-aligner
bash build.sh
```

This compiles `DisplayAligner.swift`, packages it as `DisplayAligner.app` with its
icon, and opens it. Drag the app to **Applications** to keep it.

To try it without building an app:

```bash
swift DisplayAligner.swift
```

## Controls

| Step | Key | What it does |
| --- | --- | --- |
| Calibrate | Click | Mark a spot on the external screen |
| Calibrate | ↑ ↓ ← → | Tell the app where the monitor physically is (above, below, left, right) |
| Calibrate | Delete | Undo the last click |
| Calibrate | T | Skip calibration and go straight to fine-tuning |
| Fine-tune | ← → or ↑ ↓ | Slide the line on the external screen (5 pt) |
| Fine-tune | Shift + arrow | Slide it 1 pt |
| Fine-tune | R | Calibrate again |
| Fine-tune | Return | Save the layout and quit |
| Anywhere | Esc | Cancel and restore the original layout |

## Project structure

```
display-aligner/
├── DisplayAligner.swift   # the whole app: overlay, calibration, display arrangement
├── build.sh               # compiles and packages DisplayAligner.app
├── AppIcon.icns           # app icon
├── icon.png               # icon preview for this README
└── README.md
```

## How it's built

- **AppKit** for the borderless full-screen overlay windows on each display
- **Core Graphics display APIs** (`CGDisplayBounds`, `CGConfigureDisplayOrigin`,
  `CGCompleteDisplayConfiguration`) to read and change the display arrangement
- `CGDisplayScreenSize` for the screens' physical size in millimetres, used by the
  click check and the scale advice

No extra permissions are needed: reading the cursor position and changing the display
arrangement are both allowed for normal apps.

## Limitations

- Lines up one external screen with the MacBook's built-in screen. Run it again for
  each extra monitor.
- Monitors that report the wrong physical size can trigger the "double-check your
  clicks" prompt. Press Return to use your clicks anyway.
- The app is ad-hoc signed, not notarised. It's built for your own Mac. If you share
  the built app, others may need to right-click › Open the first time.
