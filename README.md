<p align="center"><img src="docs/icon.png" width="150" alt="Brr icon: a penguin with a jetpack"></p>
<h1 align="center">Brr</h1>
<p align="center">Keeps your Mac cool and runs Roblox at 144 FPS on a 60 Hz MacBook.</p>
<p align="center"><a href="https://huy100408.github.io/brr/"><b>See the penguin in 3D</b></a></p>
<p align="center"><img src="docs/boost.gif" width="280" alt="The penguin takes off, hovers in the night sky, then lands"> <img src="docs/roblox.png" width="560" alt="The Roblox tab"></p>

## Install

```sh
brew install --cask huy100408/tap/brr
```

Or download `Brr.zip` from [Releases](https://github.com/huy100408/brr/releases/latest), unzip it, and drag Brr to Applications. It's notarized by Apple. Needs an Apple Silicon Mac on macOS 14 or newer.

## What it does

**Mac.** Boost moves your background apps to the efficiency cores so the app in front gets the fast ones. Auto-chill does the same to any background app that hogs the chip. The penguin's ice melts as the chip heats up.

**Roblox.** Roblox waits for the screen before each frame, so a 60 Hz MacBook stops at 60 FPS. While Roblox is open, Brr creates a virtual 120, 144 or 240 Hz display and has your screen mirror it. Roblox follows the faster clock. Nothing is injected into Roblox and none of its files are changed except your own settings, which Brr backs up.

Measured on an M1 MacBook Air at 2880×1800, graphics level 5, in a game lobby: 60 FPS before, 144 after. Your panel still shows 60 frames a second. What improves is how quickly the game reacts. It also makes more heat, so pick 60 if you want the Mac cool.

**Ping.** Live ping to your router and to the internet, so you can see which one is the problem. *Steady Wi-Fi* pauses AirDrop's radio link, a common cause of ping spikes. *Slow* pushes an app that's eating your bandwidth to the back. Brr can't shorten the distance to a game server.

**Storage.** Finds caches, package downloads, Xcode leftovers and logs. You choose what goes and confirm before anything is deleted. Deleted files skip the Trash.

**Startup.** Shows what starts with your Mac, flags entries whose app is gone, and lets you switch them off.

## Good to know

- Everything Boost changes goes back when you stop it, quit the game or quit Brr. The display goes back even if Brr crashes.
- The virtual display and the temperature reading use private macOS APIs, so a macOS update could break them.
- Fast frames need the built-in screen to be the only one connected.
- Brr can force macOS Game Mode on only if Xcode is installed. Without it, macOS decides.
- Steady Wi-Fi asks for your password because turning off that radio needs root. AirDrop comes back when you switch it off or quit.
- No tracking and no accounts. The only network traffic is `ping` to 1.1.1.1 and your router while the Ping tab is open.

## Build

```sh
git clone https://github.com/huy100408/brr && cd brr
./build.sh
```

This needs Xcode 16 or newer. It runs the self-test and installs to `/Applications`.

The website lives in `site/`. `npm ci && npm run build` there writes it to `docs/`.

Built by Brian Nguyen. [MIT](LICENSE). Not affiliated with Roblox or Apple.
