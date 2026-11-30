<img width="1920" height="480" alt="Banner" src="https://github.com/user-attachments/assets/d662f4dc-5ba7-4d09-aaa1-4e7d676de4c8" />

# PlacingService

A Roblox module for placing objects: previewing, grid snapping, surface snapping, rotation, and placement validation on both the client and the server

---

## Quick Start

```lua
local PlacingService = require(script.PlacingService)

-- // Start a preview
local part: Part = workspace.SomePart
PlacingService.SetPreview(part)

-- // Cancel it
PlacingService.Cancel()

-- // Rotate on Y axis
PlacingService.Rotate(Vector3.yAxis)
```

---

## API

### `PlacingService.SetPreview(instance: BasePart | Model)`
Starts a live preview bound to `RenderStep`. Automatically cancels any existing preview

### `PlacingService.GetPreview(): Instance?`
Returns the current preview instance, or `nil` if none is active

### `PlacingService.Rotate(axis: Vector3)`
Rotates the preview by `RotationUnit` degrees around the given axis. Any axis works, tilted objects still sit flat on the surface and snap by their real footprint

### `PlacingService.GetTargetCFrame(): CFrame?`
Returns the snapped `CFrame` the preview would be placed at based on the current mouse position. `GetTargetCF` still works too, it's the same function

### `PlacingService.Cancel()`
Cancels and destroys the current preview, resetting all internal state

### Fields
- `PlacingService.CFrame` - the last snapped `CFrame`, this is what you send to the server
- `PlacingService.CanPlace` - whether the preview passed validation on the last frame
- `PlacingService.GridUnit` - set this to override `Settings.GridUnit` for the current preview (goes back to `nil` on cancel)

---

## Snapping

- **Grid** - on floors (any upward face that isn't a placed object) objects snap to the grid by their footprint, so odd sizes land on half units and even sizes land on whole units. Rotated and tilted objects use the footprint they actually take up after the rotation, not their unrotated size
- **Surfaces** - you can place on top of other objects or against the side of any part, not just the floor. On a box face the object snaps across the face in even steps and stays inside its edges
- If the mouse isn't over anything the preview stays where it was

---

## Validation

`Shared/Modules/Validation` runs the same checks on the client (to color the preview) and on the server (to actually place it)

| Function | Description |
| --- | --- |
| `HasValidPlacement(toCheck)` | Runs the overlap check below. Takes an instance or a list of instances |
| `HasValidOverlap(toCheck)` | Fails if any part overlaps something in `workspace.Objects` or `workspace.Other`. Parts tagged `Object_IgnoreCollision` are skipped |
| `ReadPlaceInfo(arguments: any): PlaceInfo?` | Checks a place request from a client, returns `{ Object, CFrame }` or `nil` |

### Server
Never trust what the client sends. The server reads the request with `ReadPlaceInfo`, which checks that:
- the request is a table
- `ObjectName` is a string between 1 and 100 characters and an object with that name exists in `Shared.Assets` (and is a `BasePart` or `Model`)
- `CFrame` is a `CFrame` with no NaN or infinite numbers

Then it clones the object, moves it there and runs `HasValidPlacement` on it. If that fails the clone gets destroyed. Bad requests are just ignored, they don't throw errors anymore

```lua
-- // Client
placeRemote:FireServer({
	ObjectName = object.Name,
	CFrame = PlacingService.CFrame
})
```

The request field used to be `CF`, it's `CFrame` now

---

## Signals

| Signal | Args | Description |
| --- | --- | --- |
| `PlacementStarted` | — | Fires when a preview begins |
| `PlacementEnded` | — | Fires when a preview is cancelled |
| `Rendered` | `preview: Instance, targetCFrame: CFrame, canPlace: boolean` | Fires every `RenderStep` while a preview is active |

---

## Settings

Settings get read once when the modules load, so change them before requiring anything

| Property | Type | Description | Default |
| --- | --- | --- | --- |
| `CanOverlapWithOtherParts` | `boolean` | Allow placement when colliding with other parts | `false` |
| `CanPlaceColor` | `Color3` | Highlight color when placement is valid | `Color3.fromRGB(255, 255, 255)` |
| `CannotPlaceColor` | `Color3` | Highlight color when placement is invalid | `Color3.fromRGB(255, 165, 0)` |
| `GridUnit` | `number` | Grid snapping size | `1` |
| `RotationUnit` | `number` | Degrees per rotation step | `15` |
| `LerpSpeed` | `number` | How smoothly the preview follows the cursor | `25` |
| `RotateY` | `Enum.KeyCode` | Key to rotate the preview | `Enum.KeyCode.R` |
| `Cancel` | `Enum.KeyCode` | Key to cancel the preview | `Enum.KeyCode.X` |
