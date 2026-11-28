# Aurora · File Observatory

A local, read-only file viewer for iPhone and iPad (iOS 16+). Tap **Browse Files** to open a file, or select a format lens to filter the picker. **Explore the night-sky sample CSV** exercises the Rust bridge without needing a file of your own. The glass dashboard switches to opaque panels when Reduce Transparency is enabled.

| Files | Reader |
| --- | --- |
| DOC, DOCX, PDF | System Quick Look preview |
| XLS, XLSX, CSV | Rust parser → scrollable cell grid; Excel previews the first sheet |
| TeX | Selectable UTF-8 source, not a compiler |
| MP4, MOV, M4V, MP3 | Native player; supported codecs depend on iOS |

## Build

Push this folder, including `.github/workflows/build.yml`, to GitHub. Under **Actions → Build Aurora**, select a run (or choose **Run workflow**). After the simulator build succeeds, download the simulator artifact and unpack `Aurora-simulator.zip`. Drag the extracted `Aurora.app` onto a running iOS Simulator on a Mac with matching architecture. This is not a signed IPA.

For a local build, install full Xcode and select it as the active developer directory. Install stable Rust via rustup and XcodeGen via Homebrew, then run:

```sh
cargo test --manifest-path core/Cargo.toml
bash scripts/build-simulator.sh
```

The script generates `Aurora.xcodeproj` and writes `build/Aurora-simulator.zip`. For a physical device, open the generated project in Xcode, choose your development team and unique bundle identifier, select your device, then Run. CI does not require distribution credentials.

## Smoke check

Open the sample: the first grid row should read `Object`, `Constellation`, `Type`. Go back, choose **Pages**, open a PDF, then try an MP3 under **Sound**. Cancel a picker to return to the dashboard without opening a file.
