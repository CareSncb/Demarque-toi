# Web version — report

Branch `ameliorations-2026`, commit `ab78fed`. Address:
**https://caresncb.github.io/Demarque-toi/**

## What was done

- **Build on GitHub** (`.github/workflows/web.yml`). On every push to
  `ameliorations-2026` or `main`, a Linux runner:
  - downloads Godot 4.7.2 and its official web templates;
  - exports the "Web" preset;
  - publishes the page on GitHub Pages.

  Free; nothing is downloaded on the PC. GitHub Pages was turned on for the
  repository (published by the workflow), and the `ameliorations-2026` branch
  is allowed to publish there.
- **No threads**: the page needs no special server headers (GitHub Pages
  cannot set them) and works in Safari.
  - The other matches of a championship round, computed in a thread in the
    app, advance a few steps per frame on the web (`OtherMatches`).
  - A test checks that the results are identical to the threaded version.
- **Orientation**: a web page cannot rotate the screen.
  - On a touch screen, a card asks the child to turn the phone (menus
    upright, match sideways).
  - In a computer browser, the menus keep their shape in a centred column,
    and the match fills the window.
- **Colours**: the web renderer (Compatibility, WebGL 2) gave colours that
  were too saturated. An adjustment (`compatibility_colour`) brings them
  close to the app's.
- **Coach voice**: the browser lists its voices a moment after the page
  opens, so the French voice is looked up again before speaking.

## Checks

- **Published page** (built-in browser, Chromium):
  - the game launches with WebGL 2, single-threaded, with no errors in the
    console;
  - the home menu and a match display correctly
    (`web-page-accueil.jpg`, `web-page-match.jpg`).
- **Web renderer on PC** (Compatibility, Windows):
  - 59 images per second, GPU 3.1 ms, 115,520 triangles, 63 MB of video
    memory;
  - captures `web-compat-match.jpg` and `web-accueil-ordinateur.jpg`.
- **Image rate in the browser: not measured.** The browser pane was hidden,
  so the browser slowed the page down (1 image per second). Nothing was
  measured on an iPhone or a tablet.
- **Tests**: 199 passed, 0 failed. The app (Odin 2 profile, PC) is unchanged
  at 60 images per second.

## Known limits

- On the web, Godot plays sounds in "samples" mode: the master limiter
  (lot 33) does not apply.
- The first load weighs several tens of MB (the Godot engine plus the game);
  the browser then keeps it in its cache.
- The site shows the most recently pushed branch (`ameliorations-2026` or
  `main`).
