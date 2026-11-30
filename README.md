# Display Aligner

A lightweight native macOS utility for aligning an external monitor with your MacBook's built-in display, so the cursor moves naturally between screens.

## The problem

macOS lets you arrange displays in **System Settings → Displays → Arrange**, but the virtual arrangement does not necessarily match the physical positions of your screens. Even a small mismatch can cause the cursor to jump when crossing between displays.

Display Aligner replaces trial-and-error positioning with cursor-based calibration.

## Features

- Two-click physical display calibration.
- Support for monitors above, below, left or right of the MacBook.
- Live alignment guide across both screens.
- Keyboard-controlled fine adjustments.
- Physical scaling mismatch detection and suggested display resolution.
- External monitor selection when multiple monitors are connected.
- Cancel and restore the original display arrangement before saving.
- Native Swift implementation using AppKit and Core Graphics.

## Requirements

- macOS 12 Monterey or later.
- A MacBook with its lid open and an external display in extended mode.
- Apple command-line developer tools to compile the application.

Install the developer tools if needed:

```bash
xcode-select --install
```

## Build and run

Once the source files have been uploaded to this repository:

```bash
git clone https://github.com/ameerdaibes/display-aligner.git
cd display-aligner
bash build.sh
```

The build script compiles the Swift source, packages it as `DisplayAligner.app` with its icon, and launches it. You can move the resulting application into your Applications folder.

Alternatively, run the Swift source directly:

```bash
swift DisplayAligner.swift
```

## How to use

### 1. Calibrate

Select the physical position of your external monitor using the arrow keys.

- For a monitor above or below the MacBook, click the positions aligned with the left and right edges of the built-in display.
- For a monitor beside the MacBook, click the positions aligned with the top and bottom edges.

The application calculates an appropriate display offset from these two points.

### 2. Fine-tune

A pink alignment line appears on both displays. Move your cursor between the screens and adjust the arrangement using the arrow keys until the lines align physically.

Press **Return** to save the arrangement, or **Esc** to cancel and restore the original layout.

## Keyboard controls

| Stage | Key | Action |
| --- | --- | --- |
| Calibration | Click | Mark a calibration point |
| Calibration | Arrow keys | Select monitor position |
| Calibration | Delete | Undo the last click |
| Calibration | T | Skip to fine-tuning |
| Fine-tuning | Arrow keys | Adjust by 5 points |
| Fine-tuning | Shift + arrow | Adjust by 1 point |
| Fine-tuning | R | Restart calibration |
| Fine-tuning | Return | Save and quit |
| Any stage | Esc | Cancel and restore original layout |

## Technical implementation

Display Aligner uses **Swift**, **AppKit** and **Core Graphics**. AppKit provides the full-screen overlays, while Core Graphics display APIs read and modify the virtual arrangement.

For vertically arranged screens, given two calibration positions `q1` and `q2` on the external monitor and a built-in display width `W` in logical points, the alignment offset is:

```text
offset = W / 2 - (q1 + q2) / 2
```

The same principle applies along the vertical axis for side-by-side screens.

The application also uses physical screen dimensions to detect differences in logical-point size and estimate cursor drift when the two displays use different scaling.

Key APIs include:

- `CGDisplayBounds`
- `CGConfigureDisplayOrigin`
- `CGCompleteDisplayConfiguration`
- `CGDisplayScreenSize`

## Safety checks

The application checks for disconnected or mirrored displays, validates calibration clicks, detects implausible measurements, and stops if a display disconnects during calibration. Adjustments remain session-only until confirmed with Return.

## Project structure

The intended source distribution contains:

```text
display-aligner/
├── DisplayAligner.swift
├── build.sh
├── AppIcon.icns
├── icon.png
├── .gitignore
└── README.md
```

## Limitations

- Aligns one external monitor at a time with the built-in display.
- Different physical point sizes may prevent perfect alignment along the entire shared edge.
- Incorrect physical dimensions reported by a monitor may trigger a calibration warning.
- The locally built app is ad-hoc signed and not notarized.

## License

Distributed under the [MIT License](LICENSE).

## Author

[ameerdaibes](https://github.com/ameerdaibes)
