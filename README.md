# DrawingGame

## Run in Studio

With Rokit installed, run these commands from the project root.

```sh
rokit install
wally install
rojo serve
```

Open a Baseplate in Studio and connect the Rojo plugin to `localhost:34872`.
Alternatively, open `DrawingGame.rbxl` directly. Rebuild it after code changes
with `rojo build -o DrawingGame.rbxl`. The standalone place creates a practice
floor and spawn pad during Studio play.

Press **Play** to launch Sketchbook. **Run** does not start the player scripts.
The artwork stays on this device for the current play session. The starter
round service is disabled by `src/server/Main.meta.json`.

## Try the tools

1. Tap once for a dot, then drag quickly with the mouse or one finger.
2. Choose a color and one of the three brush sizes. Switching colors selects the pen.
3. Erase through two colors and switch back to the pen. Each tool remembers its size.
4. Try **Undo**, **Redo**, then **Clear** and **Undo**. History holds six actions.
5. Resize the Studio window or try the phone emulator. The same drawing should
   stay visible. Drag outside the paper and back to check for stray lines.
6. Use **Layers** directly under **Tools** to add, select, hide or delete layers.
   On a small screen, the Layers icon opens the sidebar with extra room for the list.

## Hold a cutout

1. Draw a shape, then choose **Create Tool**. Try a ring with a handle and a
   second color on just one side.
2. Tap or drag on the paper to move the grip marker, then press **Preview**.
   The sides follow the drawing's colors and transparency, including around
   holes. Tap a swatch to override the edge color while keeping the original
   transparency. Tap the same swatch again to restore the drawing's colors.
3. Use **Size** to cycle the longest side from 2 to 6 studs. Drag the **Turn**
   slider to rotate the drawing in its plane and **Side** to turn it sideways
   around the grip. Both sliders run from 0° to 360° and update the preview
   as you drag. The sword keeps both angles when equipped.
4. Choose **Equip**. Open **Sketchbook**, clear the paper, and press **Hold**
   to return to the last equipped snapshot. Backing out of a new preview
   also keeps that snapshot.

Each player can keep one local cutout until respawning or leaving. It has
no collisions. Other players cannot see it. Very detailed drawings that
exceed the mesh triangle limit need to be simplified. Published experiences
require Roblox's [Mesh / Image APIs setting](https://create.roblox.com/docs/reference/engine/classes/EditableMesh).

## Pixel FX

In Studio, select **Workspace → PixelFX** and press **F** to frame all 36
looping effects. The gallery is removed on live servers. Hide the GUI overlay if Sketchbook is visible. This gallery
uses smaller copies with continuous emission for comparison in Edit mode.

Use the original presets in **ReplicatedStorage → PixelFX** for movesets. Open the
[animated catalog](docs/PixelFX.html) locally to compare approximations of
their motion. The pack is idle until a client plays a preset. For a different
place, import [PixelFX.rbxm](PixelFX.rbxm) into ReplicatedStorage.

To preview in Studio, start **Play** and run this in the client Command Bar.
The last line brings Sketchbook back after the effect.

```lua
local fx = game.ReplicatedStorage.PixelFX
local gui = game.Players.LocalPlayer.PlayerGui.Sketchbook
local enabled = gui.Enabled
gui.Enabled = false
require(fx.Play)(fx.Impact.Critical, workspace.CurrentCamera.CFrame * CFrame.new(0, 0, -10))
task.delay(2, function() gui.Enabled = enabled end)
```

In a moveset LocalScript, use a CFrame for a fixed burst or a BasePart or
Attachment to follow a moving target. The optional third argument is a local
offset. Each call returns a clone that cleans itself up. Call `:Destroy()`
on the clone to cancel early.

```lua
local fx = game.ReplicatedStorage.PixelFX
local play = require(fx.Play)
play(fx.Blade.CrossCut, hitCFrame)
play(fx.Movement.DashTrail, humanoidRootPart, CFrame.new(0, 0, 1))
```

Each preset's **Description** attribute suggests placement. Point the local
negative Z axis along the attack. Place ground effects at the feet. To tune
the sequence, edit each ParticleEmitter's **EmitCount**, **EmitDelay** and
**EmitDuration** attributes. Times are in seconds. A positive duration runs
the emitter at its **Rate** after the initial burst. Keep template emitters
disabled. To preserve Studio edits for Rojo, save the corresponding category
folder back to `src/PixelFX/<category>.rbxm`.

## Sword practice

Every equipped drawing uses the free Sword moveset. Preview is safe for
adjusting the grip. Choose **Equip** to start fighting. Face the target
before attacking. On touch devices, tap the three buttons on the right.

| Move | Mouse or keyboard | Gamepad | Effect | Cooldown |
| --- | --- | --- | --- | --- |
| Strike | Left click | R2 | 10 damage in front, 6 studs deep | 0.45 s |
| Sword Spin | Q | X | 50% faster for 2 s, three 8-damage pulses in a 7-stud radius | 6 s |
| Focused Slash | E | Y | 20 damage once per target, 8 studs wide, travels up to 72 studs | 4 s |

Change balance values in `src/shared/Sword.luau`. All three animation IDs
are empty. The spin uses physical rotation. The colored arcs are local
effects displayed to players after the server accepts an attack.

The server issues the Sword tool, checks equipment and cooldowns, and runs
EZ-Hitbox queries. Only the wearer sees the drawing. Changing its size or
shape has no effect on damage or reach. Opening Sketchbook cancels a spin
and keeps the remaining cooldowns. A launched slash continues traveling.

## Edit Sketchbook in Studio

Open **StarterGui → Sketchbook → Workspace** in Explorer. The header,
paper and toolbar are under **Header**, **PaperArea** and **Tools**.
Change a swatch through **Tools → Palette → Ink1 → Dot → BackgroundColor3**.
Brush buttons under **Tools → Controls** have a numeric **Radius** attribute.
Keep the instance names intact so the client can bind to them.

To include Studio edits in future Rojo builds, save the **Sketchbook**
ScreenGui as `src/gui/Sketchbook.rbxm` before reconnecting Rojo.

## Client drawing code

The modules live in `src/client/Services/DrawService/`.

| Module | Responsibility |
| --- | --- |
| `init.luau` | Rojo entry point for the DrawService ModuleScript. Owns input, previews and cleanup |
| `Outline.luau` | Crops ink, suggests a grip and builds side walls around the ink and holes |
| `Cutout.luau` | Creates the Tool, snapshots both faces and adjusts the grip, size and edge color |
| `View.luau` | Binds to the Sketchbook UI and adjusts it for screen size and drawing mode |
| `Painting.luau` | Stores ink in an EditableImage, fills gaps between samples and manages history |
| `Pen.luau` | Applies the selected color and radius |
| `Eraser.luau` | Removes ink using its own radius |

## Add a class

Follow the pattern in `src/client/Services/DrawService/init.luau`.
Keep shared types, constants and reusable classes in `src/shared`.

1. Construct the object with `.new(...)`. Pass dependencies in directly.
2. Connect events and start work in `:Start()`. Return promptly so the next
   object can start.
3. Release connections and owned resources in `:Destroy()`. This must also
   work if startup failed before the object started.
4. Register the instance in the list passed to `Application.start` in
   `src/client/Main.client.luau`. Place dependencies before their consumers.

The application starts objects in list order and destroys them in reverse
order, including on startup failure.

## Packages

The combat service uses [EZ-Hitbox](https://github.com/Breezy1214/EZ-Hitbox)
from Wally, pinned to `breezy1214/hitbox@4.1.3` for its `GetParts()` API.
Run `wally install` before starting Rojo. Add shared packages under
`[dependencies]` in `wally.toml` and server-only packages under
`[server-dependencies]`. Run `wally install` and restart Rojo when a package
folder first appears. Keep `wally.lock` in version control.

| Wally folder | Studio location |
| --- | --- |
| `Packages` | `ReplicatedStorage.Packages` |
| `ServerPackages` | `ServerScriptService.ServerPackages` |

To refresh the editor's project mapping, run
`rojo sourcemap --include-non-scripts --output sourcemap.json`.
