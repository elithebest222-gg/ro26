# webblox

Roblox in the browser, as a static GitHub Pages site. webblox hosts Roblox's own browser
client: the `WebClientApp` binary type, an Emscripten build that Roblox ships to its CDN. It adds
the pieces Roblox's site normally provides: a host page, cross-origin isolation, networking
over Wisp, a sign-in browser and a game launcher.

Nothing runs on a server you operate. The site is plain static files. Roblox traffic is
tunnelled through a [Wisp](https://github.com/MercuryWorkshop/wisp-protocol) server, with TLS
terminated in your browser by [epoxy](https://github.com/MercuryWorkshop/epoxy-tls).

## Deploying to GitHub Pages

1. In the repository settings, open **Pages** and set **Source** to **GitHub Actions**.
2. Push to `main` (or run the **Deploy to GitHub Pages** workflow by hand).

The workflow runs the tests, downloads the pinned engine from Roblox's CDN into the Pages
artifact, and deploys. Every day it also checks for a newer `WebClientApp` build. When there is
one, it pins it, commits the new pin and flags to `engine/`, and redeploys.

| Setting | Where | Default |
| --- | --- | --- |
| Engine source: `local` copies the engine (≈230 MB) into the site; `cdn` streams it from Roblox's CDN at play time | repository variable `WEBBLOX_ENGINE`, or the workflow's `engine` input | `local` |
| Wisp server | in the app: Settings | `wss://wisp.mercurywork.shop/` |
| Game connection: direct, through the Wisp server, or automatic (direct, falling back to Wisp) | in the app: Settings | automatic |
| Renderer (WebGPU / WebGL 2) | in the app: Settings | automatic |

## Using it

1. **Sign in.** Joining a game needs a Roblox session; without one, Roblox answers with error 524
   "Not authorized". *Sign in* offers four ways in; **Cookie** is the most reliable through a Wisp
   server, so it's the default:
   - **Cookie**: paste a `.ROBLOSECURITY` value from a browser where you're already signed in.
     webblox checks it with Roblox before saving it, keeps it in this browser, and only ever sends
     it to roblox.com. No CAPTCHA and no location check, so it works whatever the Wisp server is.
     Signing out of webblox forgets it but leaves the browser you copied it from signed in.
   - **Password**: your Roblox username (or email) and password. The site checks them with
     Roblox's own login service, from your browser; TLS runs in the browser, so the Wisp server
     only relays encrypted bytes, and the password is never stored. If Roblox asks for 2-step
     verification, enter the code right there: authenticator app, email, text message or a
     recovery code. Roblox's background "prove you're not a bot" puzzle is solved automatically.
     Two things can't be done outside roblox.com:
     - **Roblox's CAPTCHA.** Roblox shows it more often to data-center addresses, like most
       public Wisp servers. If it asks for one, the dialog moves you to the Cookie option, which
       avoids it.
     - **Some 2-step methods.** Security keys, passkeys and approving in the Roblox app aren't
       supported.
   - **Quick sign-in**: Roblox's own Quick Log In. webblox shows a code (and QR code); approve it
     at roblox.com/crossdevicelogin/confirmcode, or in the Roblox app under Settings → Quick Log
     In, on a device where you're signed in. As an anti-scam measure, Roblox usually **refuses**
     a quick sign-in approved from a different location than where the request comes from — and
     the request comes from the Wisp server, not you — so this works only when the Wisp server is
     near you (your own, on your network). Otherwise, use the Cookie option.
   - **roblox.com**: the normal login page inside a Scramjet 2 browser. Its verification steps can
     be slow or loop behind the proxy, which is why the others exist.

   **The Wisp server has to be near you.** Roblox ties a session to the place it's used from, and
   webblox reaches Roblox through the Wisp server — so Roblox sees the Wisp server's location, not
   yours. Through a far-away public Wisp server, Roblox rejects the cookie, flags the login, or
   refuses a quick sign-in; the error then says the cookie wasn't accepted even when it's valid.
   Sign-in works when the Wisp server is on your own connection — one you run on your network (see
   [On networks that block Roblox](#on-networks-that-block-roblox) for the one-line way to run
   one). That is the same server that makes games run, so once games work, sign-in does too.
2. **Find a game.** Search, or paste a game link, a `roblox://` or `roblox-player:` link, a share
   link, or a place id. **Charts** on the home page has Roblox's own lists (Top Trending, Most
   Popular, Top Rated, the genre lists…), signed in or not. The details sheet lists public servers
   if you want a specific one.
3. **Play.** The player opens in its own tab. It has to be a top-level page, because the engine
   needs cross-origin isolation.

Signed in, the home page also has:

- **Friends**: who's online, in Studio or in a game (and which one), refreshed every minute.
  **Join** follows a friend into their server when their privacy settings allow it. *Requests*
  lists friend requests to accept or decline; *Add friend* sends one by username. If Roblox
  wants a CAPTCHA for that, send it from the Roblox app instead.
- **Avatar** (click your name at the top): your avatar, R6 or R15, skin tone, and everything you
  own by category (hats, hair, heads and faces, accessories, clothing, layered clothing, body
  parts, animations), plus your saved outfits. Tap items to put them on or take them off, within
  Roblox's limits (three hats, ten accessories, one shirt…). Save sends the changes and Roblox
  renders a new picture.

Pressing Play (or Join on a friend) on roblox.com inside the sign-in browser also works. The
launch is caught and opened in the player instead of the desktop app.

Requirements: a current Chrome or Edge (other browsers are untested). The browser needs
WebAssembly threads, WebTransport, and WebGPU with BC/ETC2 texture compression or WebGL 2. Only
one game tab can run at a time. Private servers are not supported yet.

### On networks that block Roblox

Everything except the game itself (sign-in, search, joining, assets) always goes through the Wisp
server. The game connection is WebTransport (QUIC over UDP) to `*.qdmux.roblox.com`. Settings →
*Game connection* decides how it travels:

- **Automatic** (default): straight to Roblox. If that fails, or hasn't connected after 3 seconds,
  it goes through the Wisp server instead, and later connections in that tab go through Wisp
  straight away.
- **Direct to Roblox**: never through Wisp, as before.
- **Always through the Wisp server**: for networks where the direct connection never works.

Through Wisp, the browser runs its own QUIC client and sends the game's UDP packets over a Wisp
UDP stream. That needs a Wisp server that allows UDP. Many public servers turn it off, so run your
own (for example `pip install wisp-python`, then `python3 -m wisp.server`) somewhere that can
reach Roblox, and enter its address in Settings — a server on your own machine listens on
`ws://127.0.0.1:6001/`. Running it on your own connection is also what makes **sign-in** work (see
*Using it* above), so it's worth setting up once. Keep it running while you use webblox. The Wisp server only relays encrypted packets:
TLS runs in your browser, and the game server's certificate is checked the way the browser would
check it. The game is only as fast as the route through the Wisp server, and packets ride a
WebSocket (TCP), so a lossy link adds more lag than a direct connection would. The diagnostics
under a failed join show which route each connection took.

### If the Wisp server is blocked too (run one at home)

A stricter network blocks Roblox **and** public Wisp servers **and** tunnel services (Cloudflare,
ngrok…). Then the Wisp server has to run somewhere Roblox still works — a computer at home — and be
reachable from the blocked network on a host its filter allows.

`scripts/home-wisp.sh` sets that up on a Linux machine at home (Fedora and most distros), with no
root, no account, no router changes and no Cloudflare. It installs a Wisp server in its own Python
venv and starts it on localhost, opens a free **SSH reverse tunnel** so that server is reachable at
a public `https` URL, prints a `wss://…/` URL, and keeps the machine (laptop) awake while it runs.

Run it at home and leave it running (and the laptop awake and plugged in) while you play:

```bash
./scripts/home-wisp.sh
```

Paste the `wss://…/` URL it prints into webblox → **Settings → Wisp server** on the blocked network.
The URL changes when you restart the script, so re-paste it if you do. Because traffic goes home →
your home internet → Roblox, this also fixes sign-in: Roblox sees your home connection, not a
datacenter.

While it runs, that URL relays traffic through your home connection for anyone who has it, so keep
it to yourself and press Ctrl+C to stop the script when you're done.

**If that relay's domain is blocked too**, try another:

```bash
PROVIDER=serveo ./scripts/home-wisp.sh
```

```bash
PROVIDER=pinggy ./scripts/home-wisp.sh
```

None is guaranteed — a strict filter may block them all, because they are shared, known domains. The
surest way past a strict filter is a host **you** name, which it has no reason to block:

- **Your own hostname through the home server.** If you can forward a port on your home router, run
  the Wisp server behind an HTTPS reverse proxy (for example [Caddy](https://caddyserver.com), which
  gets a free certificate automatically) on a free dynamic-DNS hostname (for example
  [DuckDNS](https://www.duckdns.org)), forward port 443 to the laptop, and connect to
  `wss://yourname.duckdns.org/`. The filter sees only your own hostname on normal HTTPS. This needs
  access to your router.
- Or sidestep the whole thing with **mobile data** (a phone hotspot) on the blocked device, where
  Roblox usually isn't blocked at all.

## How it works

```
launcher (index.html) ─search/details─▶ Wisp ─TLS (epoxy)─▶ *.roblox.com
      │ opens tab
      ▼
player/ (index.html + boot.js)            player/sw.js (scope player/)
  WasmPlayer.js ─▶ WebClient.js/.wasm ──▶   • adds COOP/COEP to every response → crossOriginIsolated
  engine pthreads (em-pthread workers)      • engine/<version>/* from the site (or Roblox's CDN), cached per version
        │ fetch/XHR to *.roblox.com ──────▶ • Roblox requests → MessagePort → net.worker.js
        │                                                                       │
        │                                                        cookie jar, CSRF, request fixes
        │                                                        └─▶ Wisp ─TLS (epoxy)─▶ *.roblox.com
        │ WebTransport (game): wt-shim.js decides the route
        ├─ direct ─▶ browser WebTransport ─▶ *.qdmux.roblox.com
        └─ Wisp ─▶ BroadcastChannel ─▶ tunnel.worker.js: QUIC + TLS 1.3 + HTTP/3 in JS
                                         └─▶ Wisp UDP stream (own WebSocket) ─▶ *.qdmux.roblox.com
```

- **Engine.** `scripts/vendor-engine.mjs pin` reads the current version from
  `clientsettings.roblox.com/v2/client-version/WebClientApp`. It snapshots the flag sets
  (`WebClientApp` plus the platform variants `WasmPlayer.js` asks for) into
  `engine/<version>/flags/`. Pinned flags are served to the engine instead of live ones, so a flag
  push cannot break an older engine. `fetch` downloads the core files and every file listed in
  `WebClient.fsindex.txt` (Roblox's prefix-compressed asset index, which replaced
  `WebClient.metadata.json`) from `setup.rbxcdn.com/webclient/<version>-RobloxWebClient/`.
  Roblox's files are never committed. `WebClient.wasm` is deployed in 32 MiB parts, which the
  service worker joins back together.
- **Host page.** `player/index.html` provides the element ids `WasmPlayer.js` looks up (canvas,
  text inputs, loading screen). `boot.js` replaces Roblox's `WasmLoader.js`/`stub.js`: it sets
  `window.__wasmLoaderContext = { engineBase, channel: null, server: "prod" }` and loads
  `WasmPlayer.js` from the same origin, so no worker stub is needed. Leaving a game returns to the
  launcher instead of closing the tab.
- **Networking.** The service worker catches the engine's requests to `*.roblox.com` and
  `*.rbxcdn.com`, from the page and from its workers, and hands them to `net.worker.js`. That
  worker sends them over Wisp, so a busy main thread never stalls network I/O. Synthetic responses
  carry CORP `cross-origin` and CORS headers that list every response header, so the engine can
  read `x-csrf-token`.
- **Join fixes** (`src/js/lib/robloxnet.js`):
  - Game joins go out first with the engine's own web-client identity (`Roblox/Web …`), so Roblox can
    fill in `joinScript.gameFqdn` itself. If Roblox refuses that, or the result has no usable
    address, the join is repeated as the macOS client (`rbx-user-agent: Roblox/Darwin`), and whichever
    worked is kept for the session. Other `Roblox/Web …` user agents become `Roblox/WinInet`.
  - A missing `joinScript.gameFqdn` is rebuilt as
    `<netstack token>-<MachineAddress>-<NetStackPort>.<UdmuxEndpoints[0] address, last octet +1>.qdmux.roblox.com`.
    Each part is the lowercase hex of its raw bytes, the way the engine's own generator writes it:
    32 digits for the 16-byte token, 8 for each IPv4 address (so `10.37.2.74` is `0a25024a`), and 4
    for the port.
  - To join a specific server, `/v1/join-game` becomes `/v1/join-game-instance` with `gameId`.
- **Session.** Scramjet 2's controller keeps its cookie jar in IndexedDB (`__scramjet_controller`,
  store `state`, key `cookies`). The player copies the roblox.com cookies, including
  `.ROBLOSECURITY`, into webblox's own jar whenever that jar is newer. webblox's jar lives in
  IndexedDB rather than localStorage, because the network worker can't use localStorage.
- **Game connection** (`src/js/lib/wt-shim.js`, `src/player/tunnel.worker.js`, `src/js/lib/quic/`).
  The service worker puts a WebTransport stand-in in front of `WebClient.js` in every engine
  thread, and `boot.js` installs it in the page. It routes each connection by the setting. The
  direct route hands over the browser's own WebTransport untouched. The Wisp route runs in the
  tunnel worker:
  - a QUIC v1 client (RFC 9000/9001/9002, with loss recovery, flow and congestion control, Retry
    and key updates);
  - TLS 1.3 on Web Crypto (X25519 or P-256, AES-128-GCM);
  - HTTP/3 with the WebTransport extended CONNECT.

  The packets travel over a Wisp UDP stream (Wisp v1 or v2) on a WebSocket of its own, so they
  never queue behind asset downloads. The server certificate is checked like Chromium checks it.
  When the engine passes `serverCertificateHashes`, the certificate must match one of the hashes.
  Otherwise the chain must verify for the host name against Mozilla's root store, which the build
  copies from Node's bundled roots. Either way the server has to prove it holds the key. The
  engine sees the standard WebTransport API either way.
- **Launch catching** (`src/js/lib/launch-plugin.js`). A Scramjet frame plugin catches four kinds of
  launch: `roblox-player:`/`roblox://` set as an iframe `src` (property or `setAttribute`),
  passed to `window.open`, or used as a link; and `/games/start?placeId=` reached by link,
  `window.open` or navigation. Follow-user launches carry a user id, which the player resolves
  through `presence.roblox.com`.

## Development

```bash
npm ci
```

```bash
npm test
```

```bash
npm run build
```

```bash
npm run serve -- --base /ro26/
```

`npm run build` downloads the pinned engine into `.cache/` on first use. Pass `-- --engine cdn` to
skip that, or `-- --engine none` for UI-only work. To pin the newest Roblox build, run
`npm run engine:pin`. Browsers allow service workers on `http://localhost`, so the served site
works locally as long as the Wisp server in Settings is reachable.

## Notes

- Roblox's client, assets and services belong to Roblox Corporation. This project is not
  affiliated with Roblox. Use of Roblox services is subject to Roblox's Terms of Use.
- The bundled Scramjet and epoxy are licensed AGPL-3.0.
