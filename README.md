# FnASR

Hold **Fn**. Speak. Release. The words land where your cursor is.

FnASR is a tiny macOS menu-bar dictation app. Speech stays on your Mac. The engine is [TinyASR](https://github.com/dkaraush/tinyasr). English and Persian follow the keyboard you are already using.

## Install

You need Apple Silicon or Intel Mac, macOS 14+, Command Line Tools, and [Rust](https://rustup.rs).

```bash
git clone https://github.com/hamedpro/fnasr.git
cd fnasr
./scripts/install.sh
```

`install.sh` fetches TinyASR **source only** (not the model tree), builds `FnASR.app`, copies it to `/Applications`, and opens it.

On first launch the app downloads four official packs (about 72 MB compressed) from a pinned Hugging Face revision:

- `fa.tzf.gz`
- `en-ru-uk.tzf.gz`
- `silero_vad.onnx.gz`
- `tinypar.tpar.gz`

Every download is verified with SHA-256 before and after unpacking; failed downloads are retried and never leave a half-written model behind. Unpacked models are cached in `~/Library/Application Support/FnASR/models/` and loaded into memory until you quit. **Repair Models…** in the menu redownloads them.

## Permissions

macOS asks once for:

1. **Microphone**
2. **Accessibility** — so FnASR can see Fn and type at the caret

If a prompt is dismissed, open **System Settings → Privacy & Security → Accessibility** (on newer macOS: **Device Control and Data Access**), enable FnASR, then choose **Grant Permissions…** from the menu bar item. The app keeps checking and becomes ready as soon as both permissions are granted.

Local builds are signed with a stable **FnASR Local Signing** certificate so the Accessibility grant survives rebuilds. Ad-hoc signing (`codesign --sign -`) would pin the grant to the binary hash and make macOS ask again after every build.

Set **System Settings → Keyboard → Press fn key to → Do Nothing** so macOS dictation or emoji does not react to the same key. Fn chords such as Fn+Delete and Fn+arrows keep working normally and do not toggle dictation.

## Use

1. Leave FnASR running. The menu bar shows **Fn**. There is no Dock icon.
2. Switch the keyboard to Persian or English. The menu shows which language the next session will use.
3. Click in any text field.
4. Press **Fn** once to start. Speak; words are typed into the field as they appear, including the sentence still in progress. If recognition revises an in-progress word, FnASR corrects the typed text with backspaces. A small draggable microphone badge shows **EN** or **FA** for about two seconds; hover over it to keep it visible, and it remembers where you moved it.
5. Press **Fn** again to stop. The session also closes automatically after 25 seconds with no new words.
6. Press **Esc** or switch to another app to cancel without finishing. Dictation is refused while macOS secure input (password fields) is active.
7. Quit from the menu bar when you want dictation off.

## System sound and echo

FnASR uses Apple's voice-processing/echo-cancellation path on the microphone input, using what the Mac is playing as a reference to suppress speaker leakage. If voice processing cannot start on a device, it automatically falls back to normal microphone capture.

The menu item **Mute System Audio While Dictating** (on by default) additionally mutes the current output device for the duration of a session and restores its previous mute state when the session finishes or is cancelled. Uncheck it if you want music or a call to keep playing while you dictate.

**Microphone Modes…** opens the macOS microphone-mode picker, where macOS may offer Voice Isolation for the active input. Voice Isolation is a system-controlled mode (the API is read-only for apps), so FnASR cannot force it; it depends on the user/device selection.

## Build & test

```bash
./scripts/build-tinyasr.sh
./scripts/test.sh
./scripts/build-app.sh
```

The app bundle is `.build/FnASR.app`. The scripts compile with `swiftc` directly (there is no `Package.swift`). The binary targets macOS 14.

Diagnostics:

```bash
.build/FnASR.app/Contents/MacOS/FnASR --diagnose
```

This prints permission status, verifies the model files, and loads the engine with an empty session.

To check live microphone capture (voice-processing and fallback paths), launch the installed app with `--audio-test`; results are written to `~/Library/Application Support/FnASR/audio-test.log`:

```bash
open -n -W -a /Applications/FnASR.app --args --audio-test
```

## This machine

FnASR was built and installed on the author's Mac at `/Applications/FnASR.app`. Start it with:

```bash
open /Applications/FnASR.app
```

Quit from the menu bar item.

## License

Apache-2.0. TinyASR and its models are Apache-2.0. Silero VAD is MIT. See [TinyASR](https://github.com/dkaraush/tinyasr) and [TelegramMessenger/TinyASR](https://huggingface.co/TelegramMessenger/TinyASR).
