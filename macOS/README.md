# DAWPresence for macOS

A menu bar app that shows an FL Studio session in Discord. Open Discord and FL Studio, then launch DAWPresence. Click the music note in the menu bar and choose Settings to customize the Discord message and optional second line, pause sharing, or hide elapsed time. Click Save Messages to apply text changes. Each nonempty line must contain 2–128 characters. The main message is required. Preferences are saved on this Mac. Opening the app again also opens Settings. The elapsed time starts when FL Studio launches and includes time spent in other apps. Pause and timer preferences persist across app restarts.

The first version detects the macOS FL Studio bundle ID `com.image-line.flstudio`. It uses the upstream FL Studio Discord application ID and image. The app communicates with the local Discord desktop client, which needs activity sharing enabled. If Discord restarts, DAWPresence reconnects automatically.

Project titles are not included in this build. Their reliable detection across saved, untitled, and switched projects still needs testing.

## Build

Install Xcode Command Line Tools, then run:

```sh
cd macOS
./build.sh
open build/DAWPresence.app
```

The script builds for the current Mac and signs the app locally. The resulting app is not notarized. You can move it to Applications after building.

The implementation follows the [Discord Rich Presence guide](https://docs.discord.com/developers/discord-social-sdk/development-guides/setting-rich-presence) and uses the local Discord RPC protocol. [DiscordRPC for Swift](https://github.com/aeddi/DiscordRPC) is another macOS implementation. The upstream project is licensed under GPL-3.0.
