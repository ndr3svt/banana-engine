# Offset Me 3D in newsprint

[![Plate 4, with three printed people on three walls of an arena made of cubes](../../docs/media/newsprint.webp)](https://gamehunt.ch/en/g/offset-me-3d)

The [first port](../offset/README.md) draws its characters as paper figures.
This one plays the same sixteen plates with real people: bodies with clothes and hair, moving with motion capture, printed in one ink each like photographs in an old newspaper.
The cubes are concrete blocks under three suns, one for each ink, and go through the same press.

![The three of them up close: one stands, one walks and one lands from a fall](../../docs/media/newsprint-people.webp)

## Run

[Build the engine](../../README.md#install), then run this from the repository root.

```sh
node examples/newsprint/run.mjs
```

Open [the game](http://127.0.0.1:4174/?play&nocore) in a browser with WebGPU.

| Input | Action |
| --- | --- |
| **Q W E A S D**, the dial, or a flick | Move in one of six directions |
| A click or tap on a person | Come close, and go back again |
| Mouse wheel | Come closer or step away |
| Drag | Look around the corner |
| **Z**, or a tap with two fingers | Take a press back |
| **R**, or a tap with three fingers | Start the plate again |
| **Space** | Turn the sculpture by a third |
| **1 2 3** or a portrait, held | See the world of one ink |
| **Enter** | Go on without those left behind |
| **N** and **P** | Next and previous plate |
| **Home** | Play the opening again |

## Host it

```sh
node examples/newsprint/export.mjs /path/to/folder
```

The folder holds the game as static files, about 35 MB, for any web host.

## How it works

Luau in the [place](../newsprint.rbxlx) runs the rules, the camera, the controls and the ink drops, and prints one line of numbers for every frame.
The engine draws skinned meshes in their rest pose for now, so the add-on of the page reads those lines and draws the people and the blocks with its own WebGPU passes.
The rules, plates, dial and ink drops are the modules of the first port.

| Module | What it does |
| --- | --- |
| [Game](src/Game.client.luau) | Input, camera and the order of play |
| [Motion](src/Motion.luau) | Walks, climbs, drops and lifts each person along the path the rules give, and picks the recorded motion for it |
| [Room](src/Room.luau) | Unseen blocks for the ink drops to land on |
| [Reel](src/Reel.luau) | Prints each plate and each frame for the page |
| [newsprint.js](newsprint.js), [studio.js](studio.js) | Read those lines and draw them on a sheet above the canvas of the engine |
| [cast.js](cast.js), [skeleton.js](skeleton.js), [bodies.js](bodies.js) | Load and pose the people, and light their skin, cloth and hair |
| [arena.js](arena.js), [blocks.js](blocks.js) | Build the cubes of a plate with pores, worn edges and seams |
| [light.js](light.js) | Traces sunlight and skylight through the cubes, a few rays in every frame |
| [photo.js](photo.js), [lens.js](lens.js) | Photograph the cubes once for each ink, then the people and their portraits |
| [press.js](press.js) | Prints the photographs with three turned dot screens, a deeper second ink, slipped plates and paper |
| [figure.js](figure.js), [pencil.js](pencil.js), [rubber.js](rubber.js) | The numbers, the pencil lines and the eraser |

After a change in `src`, run `node examples/newsprint/build.mjs` to write the place again.

## Test

The test needs a built engine.

```sh
node --test examples/newsprint.test.mjs
```

## Credits

The engine is [Banana Engine](https://github.com/Xget7/banana-engine) by Xget7 and its contributors.
The plates, characters and look come from Offset Me 3D by [ndr3svt](https://github.com/ndr3svt), who keeps all rights to them.
The repository's Apache license covers the code of this port only.

The people are made of the base mesh, [clothes, hair and skins](https://static.makehumancommunity.org/assets/assetpacks/makehuman_system_assets.html) of MakeHuman and the skin weights of [MPFB](https://github.com/makehumancommunity/mpfb2), which their project [shares under CC0](https://static.makehumancommunity.org/about/license.html).
Their motion comes from the motion capture database of Carnegie Mellon University, in the [BVH conversion](https://github.com/una-dinosauria/cmu-mocap) by Bruce Hahne.
The data used in this project was obtained from [mocap.cs.cmu.edu](http://mocap.cs.cmu.edu).
The database was created with funding from NSF EIA-0196217.
The numbers trace [Anton](https://github.com/googlefonts/AntonFont) and the letters [DM Mono](https://github.com/googlefonts/dm-mono), both used under the SIL Open Font License.
