# day-light

A small glass light for the corner of a Mac screen that shows how late it is, using only colour. There is no clock and no text. It is blue by day, orange in the evening and midnight blue at night, so you notice when you are still coding too late.

![A day passing in the light: dawn, blue daytime, orange sunset, then midnight blue with white glints crossing the glass](docs/day.webp)

[Watch the full video](launch/day-light.mp4) (21 seconds)

## What it does

- Sits at the top right of the main screen, on every space. Clicks go straight through it.
- Opens a large soft see-through circle around your mouse, so you can read what is under it.
- Every 90 minutes, a quick burst of three white glints crosses the glass and bends the light.

![The glints crossing the light at noon, at dusk and at 3am](docs/glints.png)

## Run it on your Mac

You need macOS 26 on Apple silicon and the Xcode command line tools (`xcode-select --install`).

```sh
./build.sh
open day-light.app
```

Open it again to turn it off.

To try it at another hour, turn it off and run it with an option:

```sh
./day-light.app/Contents/MacOS/day-light --hour 18.5   # pretend it is 6:30 in the evening
./day-light.app/Contents/MacOS/day-light --glimmer     # play the glints every 10 seconds
```

## Run it in a browser

Open `web/index.html`. It is one file with nothing to install.

- **Play a day** runs from dawn to midnight in 15 seconds, then returns to now.
- **Nudge me** plays the glints after half an hour, or one, two or three hours, then every five minutes until you choose never. Keep the page where you can see it.

## How it works

| File | What is in it |
| --- | --- |
| `main.swift` | The colours for each hour, the glass, the window and the mouse circle |
| `glimmer.swift` | The glints: ridged Musgrave noise in a Metal shader |
| `web/index.html` | The same colours and glints in WebGL |

To change the colours, edit `Light.day` in `main.swift`. Each row is one hour, and everything between is blended.

## Rough edges

- The colours follow fixed clock hours, not the real sunset where you are.
- It has only been tried on one Mac with one screen.
- The nudge timer is only in the browser version so far.
