# Eze UI

The UI library used by the Eze Hub scripts.

## Loader

```lua
local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()
```

## Example

```lua
local Library = loadstring(game:HttpGet("https://raw.githubusercontent.com/mechupacristopher-creator/lua/main/lib/eze_ui.lua"))()

local win = Library:window({ name = "Eze Hub" })

local main = win:Tab({ name = "Main", icon = "lucide:home" })
local farm = main:Section({ name = "Farming", side = "left" })

farm:Toggle({ name = "Auto Farm", default = false, Callback = function(on) end })
farm:Slider({ name = "Range", min = 10, max = 100, default = 50, decimals = 0, Callback = function(v) end })
farm:Dropdown({ name = "Mode", items = { "Fast", "Safe" }, default = "Fast", Callback = function(v) end })
farm:Button({ name = "Do it", Callback = function() end })
farm:Label({ name = "Some text" })

Library:create_notification({ name = "Loaded", duration = 3 })
```

- Black and blue glass look. Toggle the window with **RightControl**; on phones a draggable **EH** button opens and hides it.
- Works on phones: the window fits the screen, and narrow screens get an icon sidebar and one column.
- The built-in **UI Settings** tab has accent colors, glass opacity, background blur, UI scale, the toggle key and floating buttons for any toggle. These settings are saved.
- The subtitle under the title shows the current game's name; pass `watermark = "..."` to `window` to set your own.
- `win:Tab({ ..., wide = true })` makes a tab one full-width column. `win:SetSize(w, h)` sets the window size.
- `Library:Unload()` removes the UI and its input connections.

Elements: `Toggle`, `Slider`, `Dropdown` (`multi = true` for multi-select), `Button`, `Textbox`, `Keybind`, `Colorpicker`, `Label`, `Status`, `List`, plus `tab:ViewportSection` for a 3D preview. Every element takes a `Callback`.
