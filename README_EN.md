[中文](README.md) · **English**

# SkeuoReader

A native **iOS 6** skeuomorphic Universal document reader (**iPhone 3.5"/4" `@2x` & iPad `@1x/@2x`**) powered by **Obj-C UIKit + a pure-Rust parsing core** (zero C OpenSSL / `ring` / `aws-lc-rs`), verified on **iPad mini 1 (`iPad2,5`, A5 ARMv7, 512MB RAM, iOS `6.1.3`)**.

---

## Key Features

- **Six Document Formats (Pure-Rust, 512MB RAM Friendly)**
  - **PDF (`.pdf`)**: Native `CGPDFDocument` vector rendering (pinch/double-tap zoom + optional smart margin crop) + pure-Rust `lopdf` text reflow & page TOC.
  - **Word (`.docx`)**: Pure-Rust OOXML parser for headings, inline rich styles (`bold`, `italic`, `underline`, `strike`, color), lists, tables, and extracted embedded images.
  - **Excel (`.xlsx` / `.csv` / `.tsv`)**: Multi-sheet 2D spreadsheet grid with frozen headers, shared strings, cached formula values, column widths, and card view for narrow screens.
  - **PowerPoint (`.pptx`)**: Proportional EMU slide canvas with text shapes, colors, tables, extracted images, speaker notes, and left/right swipe paging.
  - **TXT (`.txt`)**: Auto encoding detection (`UTF-8`, `UTF-16`, `GB18030`/`GBK`, `Big5`) via `encoding_rs` with smart multi-volume/chapter splitting.
  - **Markdown (`.md`)**: GFM headings (H1–H6), quotes, task lists, horizontally scrollable code blocks, and tables via `pulldown-cmark`.
- **Three Layout Modes**: **Novel** (`2em` indent, airy spacing, tables as cards), **Document** (headings, quotes, code blocks, scrollable tables), and **Original** (vector PDF, 2D Excel grid, proportional PPTX canvas, raw monospace TXT).
- **1:1 Interactive Finger-Tracking Page Turns (Novel Mode)**: Dedicated visual picker with live draggable preview card and vector diagrams. Supports **Cover Overlap** (with soft spine shadow gradient), **Slide Push**, **3D Perspective Fold**, **Cross-Fade**, and **None**. Freezes mid-turn wherever your finger pauses, prefetches adjacent chapters, snapshots scrolled viewports accurately, and enforces re-entrancy guards against rapid taps/rotations.
- **Skeuomorphic Reading Experience**: Deep petrol blue leather + warm ivory cotton paper + antique brass + V-notched crimson silk bookmark ribbon; distinct format cover tints with `•••` quick-action menu; 4 paper themes (`Ivory`, `Parchment`, `Sage`, `Midnight`); `A-/A+` readout, 3 line heights, serif/sans/mono fonts, brightness slider; animated TOC/Bookmarks/Search drawer; quiet bottom mini-HUD in full-screen mode; zero off-screen `shouldRasterize + shadowOpacity`.
- **Transfer, System Books & Lifecycle**: On-demand Wi-Fi browser upload server with scannable QR code (auto-closed on background via `/api/memory/trim`), `Open In…` (`CFBundleDocumentTypes`), and jailbroken iBooks/Newsstand (`/var/mobile/Media/Books`) import/export. Core runs on-demand with `--watch-parent`.

---

## Installation (Jailbroken iOS 6)

1. Download `com.skeuoreader.app_0.1.0_iphoneos-arm.deb` from [Releases](https://github.com/reimurin/SkeuoReader/releases).
2. Install via SSH or Filza / iFile:
   ```sh
   dpkg -i com.skeuoreader.app_0.1.0_iphoneos-arm.deb
   su mobile -c uicache
   ```

---

## Building from Source (Ubuntu 22.04 + Theos + `iPhoneOS9.3.sdk`)

- **Rust core**: `core/targets/armv7-apple-ios6.json` + `core/shim/ios6_compat.c` (`clock_gettime`, `getentropy`, `CCRandomGenerateBytes`, `fstatat`; place `ios6_compat.o` first in the linker wrapper so it overrides `libc.tbd` stubs). Patch Mach-O `cpusubtype` to `9` (`armv7`) and sign with `ldid -S`.
- **Obj-C UIKit**: `cd app && make`; audit with `nm -u` to ensure no iOS 7+/8+/11+ symbols (`CGContextResetClip`, `NSMutableURLRequest`, `NSURLSession`, `NSLayoutConstraint`, etc.) are referenced.

---

## License

**MIT + NO CLAUDE License (`MITNC-1.0`)** — see [LICENSE](LICENSE).
`SPDX-License-Identifier: LicenseRef-MITNC-1.0` (Source-Available; excludes Anthropic/Claude entities and uses per Section 2).
