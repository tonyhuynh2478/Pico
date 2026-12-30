# Pico

A 3D desktop cat for Apple Silicon Macs running macOS 14 or later. Built with Swift, AppKit and Metal.

Pico walks, runs and flies after the pointer. Scroll to flip, click to drop food, or drag Pico to the house or hanging hook. Use the menu bar or Dock menu to change the coat, size and name.

[Play with Pico in your browser](https://tonyhuynh2478.github.io/Pico/) · [Download Pico 7.30 for Mac](https://github.com/tonyhuynh2478/Pico/releases/download/v7.30/Pico-7.30-arm64.dmg)

## Build and run

Install Xcode Command Line Tools and Python 3. From the repository root, run

```sh
./build.sh
open build/Pico.app
```

The build uses ad hoc signing. It does not include an Apple Developer ID signature or notarization.

## Input and permissions

Pico observes mouse activity and uses keyboard event counts to animate typing. The optional Move Aside While Typing feature requests Accessibility permission to detect editable fields and their bounds. Without permission, typing detection is approximate.

## Version

7.30 (88) · Created by Tony Huynh

## License

Pico is free for **personal, non-commercial use**. You may build and modify it privately. To share Pico, link to the official releases. Commercial use or redistribution requires prior written permission from Tony Huynh.

Read the [Pico Personal Use License](LICENSE) or [contact Tony](mailto:huynhn.tony@gmail.com) for other uses. The bundled Bricolage Grotesque font has its own [SIL Open Font License](docs/fonts/OFL.txt).
