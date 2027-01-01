# Banana Engine

Open and play Roblox places in your browser, without Roblox Studio.
Banana Engine loads `.rbxl` and `.rbxlx` files, runs their server and client Luau, simulates physics and renders the world with WebGPU.
The same simulation runs from the command line, so a script or a coding agent can check a place without opening a window.

[![Super Heavy lands in the tower arms in the Starbase example](docs/media/starbase-catch.avif)](https://github.com/Xget7/banana-engine/releases/tag/starbase-v)

[Install](#install) | [Open your place](#open-your-place) | [Use it with an agent](docs/agents.md) | [Known differences](docs/differences.md)

## Install

You need Node.js 24.12 or newer, npm, Git, Python 3, rustup, a C++ compiler and a browser with WebGPU.
The [setup guide](docs/contributing/setup.md) lists the system dependencies.

```sh
git clone https://github.com/Xget7/banana-engine.git
cd banana-engine
npm ci
git clone https://github.com/emscripten-core/emsdk .tools/emsdk
.tools/emsdk/emsdk install 7.0.5
.tools/emsdk/emsdk activate 7.0.5
rustup target add wasm32-unknown-emscripten
cargo install wasm-bindgen-cli --locked --version 0.2.130
npm run fetch:build
npm run build
npm start
```

Open [the player](http://127.0.0.1:4173/?play).
It starts on an empty baseplate.

## Open your place

```sh
WORLD="/absolute/path/to/place.rbxlx" npm start
```

| Address | What opens |
| --- | --- |
| [`/?play`](http://127.0.0.1:4173/?play) | The place with the Roblox menus and touch controls |
| [`/?play&nocore`](http://127.0.0.1:4173/?play&nocore) | The place with the built-in controls only |

Scripts in the place run on your computer without a security sandbox, so open only places you trust.

Avatars, animations and some sounds come from the Roblox client packages, which this repository does not include.
Set `ROBLOX_PACKAGES` to the folder that holds them.
Without them, characters use a stand-in body.

## Check a place from the command line

A check is a Luau file that returns `true`.

```lua
local part = Instance.new("Part")
part.Position = Vector3.new(0, 20, 0)
part.Parent = workspace
task.wait(1)
assert(part.Position.Y < 20, "the part did not fall")
return true
```

```sh
node engine/probe.mjs banana-probe-v1 check.luau < place.rbxlx
```

The command exits with 0 when the check passes and 1 when it fails or a script in the place raises an error.
The [agent guide](docs/agents.md) also covers reading a place's contents and photographing it.

## How it works

```mermaid
flowchart LR
  Place[".rbxl or .rbxlx"] --> Sim["Simulation in a web worker"]
  Sim -->|scene changes| Draw["WebGPU renderer"]
  Draw --> Screen["Browser"]
  Screen -->|keys and pointer| Sim
  Place --> Probe["Command line check"]
```

1. The simulation reads the place and builds its instance tree.
2. It runs server and client scripts in Luau and advances physics in fixed steps.
3. After each step it sends the renderer only what changed.
4. The renderer draws the frame while the simulation works on the next one in its own thread.

| Part | Source |
| --- | --- |
| Simulation, written in Rust and compiled to WebAssembly | [engine/rook](engine/rook/), a version of [Rook](https://github.com/AsyncFinn/rook) |
| Bridge between the simulation and the browser | [web/browser.rs](web/browser.rs) |
| Renderer | [web/draw](web/draw/) |
| Editor | [player](player/README.md) |
| Command line check | [engine/probe.mjs](engine/probe.mjs) |

[Architecture](docs/architecture.md) describes the boundaries between them.

## What to expect

Banana Engine covers part of Roblox.
Some services, physics and assets behave differently from Studio, and [known differences](docs/differences.md) lists what has been measured.
Test in Roblox Studio before you publish a game.

## Examples

[Starbase](examples/starbase/README.md) launches a rocket and catches its booster with the tower, using ordinary Luau scripts and physics.

```sh
node examples/starbase/run.mjs
```

Open [the launch site](http://127.0.0.1:4173/?play&nocore&nativeResolution&sharp&covered=stage&prepare=on) and press **R**, or [watch the film](https://github.com/Xget7/banana-engine/releases/tag/starbase-v).

[Offset Me 3D](examples/offset/README.md) is a puzzle game in which three characters fall in three directions, printed in halftone inks by Luau.

```sh
node examples/offset/run.mjs
```

[Offset Me 3D in newsprint](examples/newsprint/README.md) plays the same plates with real people in motion, lit and printed like newspaper photographs by an add-on of the page.

```sh
node examples/newsprint/run.mjs
```

## Contribute

Follow the [contribution steps](CONTRIBUTING.md) to fix a difference with Studio, alone or with a coding agent.
The [task index](docs/README.md) leads to the guide for each part.

## License and credits

Banana Engine's original code and example scripts are licensed under [Apache 2.0](LICENSE).
Both stages adapt [SpaceX Starship Block 3](https://sketchfab.com/3d-models/spacex-starship-block-3-6f6c6f88a3eb4b4d822fdca66733fbb2) by [Clarence365](https://sketchfab.com/clarence365) under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
See [Starbase credits](examples/starbase/CREDITS.md) for the model changes and imagery sources.
The Starbase terrain contains modified Copernicus Sentinel data 2026 from [Sentinel-2](https://earth-search.aws.element84.com/v1/collections/sentinel-2-l2a/items/S2A_14RPP_20260313_0_L2A).
The pad area uses USDA National Agriculture Imagery Program aerial imagery from October 14, 2024, via [Planetary Computer](https://planetarycomputer.microsoft.com/dataset/naip).
Elevation comes from [USGS 3DEP](https://elevation.nationalmap.gov/arcgis/rest/services/3DEPElevation/ImageServer) and the Earth backdrop uses NASA EOSDIS GIBS imagery.
The facility layout, terrain heights and descent are approximations.
The simulation builds on the work of the [Rook contributors](engine/rook/NOTICE).
The [lagoon shader](examples/starbase/coast.js) adapts Infinite Ocean by KashTheKing under the [MIT license](examples/starbase/Infinite-Ocean-LICENSE.txt).
The [third-party notices](THIRD_PARTY_NOTICES.txt) list every package in the builds with its license.
The vendored sources retain their licenses for [Rook](engine/rook/LICENSE), [meshoptimizer](web/vendor/meshoptimizer/LICENSE.md) and [Rapier](web/vendor/rapier3d/LICENSE-APACHE).

Roblox is a trademark of Roblox Corporation.
Roblox Corporation does not sponsor or endorse Banana Engine.
