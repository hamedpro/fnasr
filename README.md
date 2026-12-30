# FnASR

Hold **Fn**. Speak. Release. The words land where your cursor is.

FnASR is a tiny macOS menu-bar dictation app. Speech stays on your Mac. The engine is [TinyASR](https://github.com/dkaraush/tinyasr). Persian and English follow the keyboard you are already using.

## Install

You need Apple Silicon or Intel Mac, macOS 14+, Command Line Tools, and [Rust](https://rustup.rs).

```bash
git clone https://github.com/hamedpro/fnasr.git
cd fnasr
./scripts/install.sh
```

`install.sh` fetches TinyASR **source only** (not the 2 GB model tree), builds `FnASR.app`, copies it to `/Applications`, and opens it.

On first launch the app downloads about 72 MB of official packs from Hugging Face:

- `fa.tzf.gz`
- `en-ru-uk.tzf.gz`
- `silero_vad.onnx.gz`
- `tinypar.tpar.gz`

They are cached in `~/Library/Application Support/FnASR/models/` and loaded into memory until you quit.

## Permissions

macOS will ask for:

1. **Microphone**
2. **Accessibility** — so FnASR can see Fn and type at the caret

If the Fn tap does not start, open **System Settings → Privacy & Security → Accessibility** and enable FnASR.

Set **System Settings → Keyboard → Press fn key to → Do Nothing**. Otherwise macOS dictation or emoji can steal the same key.

## Use

1. Leave FnASR running. The menu bar shows **Fn**. There is no Dock icon.
2. Switch the keyboard to Persian or English. The menu shows which language the next hold will use.
3. Click in any text field.
4. Hold **Fn**, speak, release. A small box shows live words. Committed words are typed into the field.
5. Quit from the menu bar when you want dictation off.

## Build

```bash
./scripts/build-tinyasr.sh
./scripts/test.sh
./scripts/build-app.sh
```

The app bundle is `.build/FnASR.app`.

Swift Package Manager on some Command Line Tools installs cannot compile `Package.swift`. The scripts use `swiftc` directly.

## This machine

FnASR was built and installed on the author’s Mac at `/Applications/FnASR.app`. Start it with:

```bash
open /Applications/FnASR.app
```

Quit from the menu bar item.

## License

Apache-2.0. TinyASR and its models are Apache-2.0. Silero VAD is MIT. See [TinyASR](https://github.com/dkaraush/tinyasr) and [TelegramMessenger/TinyASR](https://huggingface.co/TelegramMessenger/TinyASR).
