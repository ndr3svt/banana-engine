# Offset Me 3D

[![Plate 15, with three characters standing on three different floors](../../docs/media/offset-me.webp)](https://gamehunt.ch/en/g/offset-me-3d)

Three characters, one in each ink, each fall their own way: blue to the floor, rose to one wall and gold to the other.
Every press moves all three, and the goal is to bring them to the ringed cross.
This port of [Offset Me 3D](https://gamehunt.ch/en/g/offset-me-3d) plays the sixteen plates of its free demo without its story, hints and menus.

## Run

[Build the engine](../../README.md#install), then run this from the repository root.

```sh
node examples/offset/run.mjs
```

Open [the game](http://127.0.0.1:4173/?play&nocore&nativeResolution&sharp) in a browser with WebGPU.

| Input | Action |
| --- | --- |
| **Q W E A S D**, the dial, or a flick | Move in one of six directions |
| **Z**, or a tap with two fingers | Take a press back |
| **R**, or a tap with three fingers | Start the plate again |
| **Space** | Turn the sculpture by a third |
| **1 2 3** or a colored square, held | See the world of one ink |
| **Enter** | Go on without those left behind |
| **N** and **P** | Next and previous plate |
| Drag | Look around the corner |

## Host it

```sh
node examples/offset/export.mjs /path/to/folder
```

The folder holds the game as static files, about 32 MB, for any web host.

## How it works

Everything on the screen is made by Luau in the [place](../offset.rbxlx) while it runs, with no image or model files.

| Script | What it does |
| --- | --- |
| [Rules](src/Rules.luau) | Moves, falls, bridges, doors, curls and the eraser |
| [Plates](src/Plates.luau), [Shapes](src/Shapes.luau) | The sixteen plates |
| [Press](src/Press.luau) | Prints cube faces, backgrounds and numbers in three halftone inks with `EditableImage` |
| [Stage](src/Stage.luau) | Builds the sculpture from parts and textures |
| [Actor](src/Actor.luau) | Poses the characters and outlines them with `Highlight` |
| [Bodies](src/Bodies.luau) | Ink drops, which are physics bodies under three directions of gravity at once |
| [Dial](src/Dial.luau) | The controls on the screen, in the inks of the two who can walk each way |
| [View](src/View.luau) | The camera and the six directions as seen from it |
| [Game](src/Game.client.luau) | Input, animation and the order of play |

After a change in `src`, run `node examples/offset/build.mjs` to write the place again.

## Test

The test needs a built engine.

```sh
node --test examples/offset.test.mjs
```

## Credits

The engine is [Banana Engine](https://github.com/Xget7/banana-engine) by Xget7 and its contributors.
The plates, characters and look come from Offset Me 3D by [ndr3svt](https://github.com/ndr3svt), who keeps all rights to them.
The repository's Apache license covers the code of this port only.
The numbers trace [Anton](https://github.com/googlefonts/AntonFont) and the letters [DM Mono](https://github.com/googlefonts/dm-mono), both used under the SIL Open Font License.
