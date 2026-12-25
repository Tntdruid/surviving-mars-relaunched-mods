# Changelog – Minimap

The newest entry is copied to `last_changes` in `metadata.lua` before upload; Mod Editor raises `version` itself.

## 1.00-003 – 2026-12-23
- New: hold Ctrl and drag the minimap to move it anywhere on the screen; Ctrl + middle click puts it back. The place is
  remembered for all games, stays on the screen in any resolution, and is dropped when a distance option is changed.
- New option "Distance from right" (it was always 20). Set it and "Distance from bottom" to 0 to put the minimap in the
  corner of the screen.

## 1.00-002 – 2026-12-22
- First version: a map in the bottom-right corner, turned like the game's overview (which differs from map to map).
- Shows terrain (from the ground's height, lit from the top left), sectors with names (unexplored ones darker), domes
  and buildings in their real size and coloured by kind, cables and pipes, rovers, rockets, drones, deposits,
  anomalies and the camera's view. Buildings that are broken or named in one of the game's warnings blink red.
- Left click or drag moves the camera. The wheel zooms from 200 m to all sectors, and the zoomed map glides with the
  camera; middle click resets. Hovering shows the name and sector, and right click flies there and selects it (the
  nearest within a few pixels).
- Shows the colony with 150 m around it and grows with it, or all sectors (option "Zoom to colony").
- Hides in overview mode and while an infopanel covers it (option "Hide under infopanels").
- Options for size, distance from the bottom and what is drawn.
- Light: one scan a second, spread over frames when it takes more than 1.5 ms; cables and pipes are read again only when
  their number changes; the finished drawing is shifted by the engine when the camera moves. Slow draws and scans are
  written to the log at most once a minute (option "Log drawing time": every 10 seconds).
