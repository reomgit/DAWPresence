# DAWPresence for macOS

A menu bar app that shows an FL Studio session in Discord. Open Discord and FL Studio, then launch DAWPresence. Click the music note in the menu bar and choose Settings to customize the Discord message and optional second line, pause sharing, or hide elapsed time. Click Save Messages to apply text changes. Each nonempty line must contain 2–128 characters. The main message is required. Preferences are saved on this Mac. Opening the app again also opens Settings. The elapsed time starts when FL Studio launches and includes time spent in other apps. Pause and timer preferences persist across app restarts.

The first version detects the macOS FL Studio bundle ID `com.image-line.flstudio`. It uses the upstream FL Studio Discord application ID and image. The app communicates with the local Discord desktop client, which needs activity sharing enabled. If Discord restarts, DAWPresence reconnects automatically.

Project titles are not included in this build. Their reliable detection across saved, untitled, and switched projects still needs testing.

## Install

Download the macOS DMG from [GitHub Releases](https://github.com/reomgit/DAWPresence/releases), open it, and drag DAWPresence into Applications. Launch the app from Applications.

The release is ad hoc signed and is not notarized, so macOS may block a downloaded copy. See [Apple’s guidance on opening apps safely](https://support.apple.com/en-us/102445). An Apple Developer ID and notarization would be needed for a fully signed distribution.

## Build

Install Xcode 26 or later and select it with `xcode-select`, then run:

```sh
cd macOS
./build-dmg.sh
open build/DAWPresence-macOS.dmg
```

The editable icon lives in `DAWPresence.icon`, with its SVG layers in the bundle. The build compiles it into a Liquid Glass asset and a fallback icon for older macOS releases.

The DMG contains a universal app for Apple silicon and Intel Macs. The build uses an ad hoc signature and is not notarized. To set its version, run `DAWPRESENCE_VERSION=1.2.3 ./build-dmg.sh`.

## Release

Pushes to the `macos` branch build a DMG as a GitHub Actions artifact. Pushing a tag such as `macos-v1.2.3` builds the DMG and creates a GitHub release with the DMG and its SHA-256 checksum. The version in the app is taken from the tag. Releases do not change the repository’s latest release.

The implementation follows the [Discord Rich Presence guide](https://docs.discord.com/developers/discord-social-sdk/development-guides/setting-rich-presence) and uses the local Discord RPC protocol. [DiscordRPC for Swift](https://github.com/aeddi/DiscordRPC) is another macOS implementation. The upstream project is licensed under GPL-3.0.
