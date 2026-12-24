<p align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce) and (prefers-color-scheme: dark)" srcset="docs/hero-dark-still.png">
    <source media="(prefers-reduced-motion: reduce)" srcset="docs/hero-light-still.png">
    <source media="(prefers-color-scheme: dark)" srcset="docs/hero-dark.webp">
    <img src="docs/hero-light.webp" alt="AGK Wind. Your agents bring the heat. A ship under full sail, made of small lights." width="100%">
  </picture>
</p>

# AGK Wind

**Maximum wind for macOS. One key.**

You started one agent. It started eleven friends. Now they all run the test suite, and your MacBook would like to be a toaster.

AGK Wind is a tiny menu bar app with three modes and no opinions.

| Mode | Shortcut | What it does | What it feels like |
| --- | --- | --- | --- |
| <img src="docs/auto.svg" width="32" height="32" alt=""><br>**Auto** | ⌃⌥⌘A | macOS decides | A responsible adult is in charge |
| <img src="docs/silent.svg" width="32" height="32" alt=""><br>**Silent** | ⌃⌥⌘S | Fans at their minimum | "No, I'm not running anything. Why?" |
| <img src="docs/blast.svg" width="32" height="32" alt=""><br>**Blast** | ⌃⌥⌘B | Every fan at its maximum | Cleared for take-off |

Open the menu and it shows the real speed of your fans, so you don't have to hold a hand against the vent like a doctor.

Hide the icon if you like a clean menu bar. The shortcuts keep working. Open the app again and the icon comes back, no hard feelings.

## Install

You need an Apple silicon Mac with a fan, macOS 14 or later, and Apple's Command Line Tools (`xcode-select --install`). A MacBook Air has no fan. We wish it well.

```sh
git clone https://github.com/agentik-os/AGK-Wind.git
cd AGK-Wind
./install.sh
```

It builds the app on your Mac and asks for your password once, because macOS lets only an administrator touch the fans. No account, no tracking, no subscription. It's wind.

Had enough? `./uninstall.sh` removes everything.

## Measured, with agents running

One MacBook Pro M5 Max, one afternoon, far too many agents:

| Mode | Left fan | Right fan |
| --- | --- | --- |
| Auto | 5,772 rpm | 6,235 rpm |
| Blast | 6,256 rpm | 6,758 rpm |
| Silent, held for 8 seconds | 1,355 rpm | 1,354 rpm |

**An honest note about Blast.** When the Mac is already cooking, Auto is close to the maximum and Blast adds only a little. Blast is most useful *before* the heat: press it, then release the agents. It goes up to the maximum Apple sets for each fan, and not beyond.

## Will it melt my Mac?

We worked on that part without jokes.

- **Silent gives up before your processor does.** At 95 °C it hands the fans back to macOS. Below 80 °C it goes quiet again. The menu tells you when that happens.
- **If the app quits or crashes, the fans return to Auto.** The same when its helper stops.
- **The part that runs as administrator is tiny.** It knows three words: Auto, Silent, Blast. It listens only to the copy of AGK Wind you installed.
- **Your Mac's own heat protection stays on**, in every mode.

Tested on one Mac: a MacBook Pro M5 Max (`Mac17,10`) with macOS 27.2. Other chips use other names for the same sensors, so a mode may refuse to start there. Then the menu says why. [Tell us](https://github.com/agentik-os/AGK-Wind/issues) your model and what it said.

Don't run it next to another fan app. They will argue, and you will hear it.

## Questions nobody asked

**Does it make my agents faster?**
We haven't measured that. It does make them sound busier.

**Can I start it at login?**
Yes: System Settings › General › Login Items › add AGK Wind. It always starts in Auto.

**Why not just run fewer agents?**
We don't understand the question.

## For people who read source code

It's plain Swift without dependencies. [`Sources/App`](Sources/App) is the menu, [`Sources/Helper`](Sources/Helper) is the part that runs as administrator, [`Sources/Shared/SMC.swift`](Sources/Shared/SMC.swift) talks to the fans. `./test.sh` checks the menu and the shortcuts without touching a fan.

## Licence

[MIT](LICENSE). The names and logos of AGK and Agentik OS are not part of it.

Made by [Agentik OS](https://github.com/agentik-os), whose agents caused the problem.
