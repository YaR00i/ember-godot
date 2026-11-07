local dir = app.params['dir']
assert(dir)
local f = assert(io.open(dir .. '/layers.json', 'r'))
local manifest = json.decode(f:read('*a'))
f:close()
local s = Sprite(manifest.width, manifest.height, ColorMode.RGB)
s:deleteLayer(s.layers[1])
-- The bundled Aseprite cannot load this PSD. Construct its native authoring
-- copy from the same checked layer PNGs/positions, not a flattened image.
for i = #manifest.groups, 1, -1 do
  local info = manifest.groups[i]
  local group = s:newGroup()
  group.name = info.name
  for j = #info.layers, 1, -1 do
    local item = info.layers[j]
    local layer = s:newLayer()
    layer.name = item.name
    layer.parent = group
    local img = Image{fromFile = dir .. '/' .. item.file}
    assert(img.width == item.width and img.height == item.height)
    s:newCel(layer, 1, img, Point(item.x, item.y))
    layer.isVisible = item.visible
  end
  group.isVisible = info.visible
end
assert(#s.layers == 6, 'Native group construction mismatch')
local leaves = 0
local function count(layers)
  for _, l in ipairs(layers) do
    if l.isGroup then count(l.layers) else leaves = leaves + 1 end
  end
end
count(s.layers)
assert(leaves == 36, 'Unexpected pixel layer count: '..leaves)
s:saveCopyAs(dir .. '/aseprite_constructed_open.png')
s:saveAs(dir .. '/mira_chibi_layers_v2.aseprite')
s:close()
local reopened = app.open(dir .. '/mira_chibi_layers_v2.aseprite')
assert(reopened and #reopened.layers == 6)
reopened:saveCopyAs(dir .. '/aseprite_reopen_open.png')
local openFound, closedFound = false, false
for _, l in ipairs(reopened.layers) do
  if l.name == 'EyesOpen' then l.isVisible = false; openFound = true end
  if l.name == 'EyesClosed' then
    l.isVisible = true; closedFound = true
    for _, child in ipairs(l.layers) do child.isVisible = true end
  end
end
assert(openFound and closedFound)
reopened:saveCopyAs(dir .. '/aseprite_preview_closed.png')
reopened:close()
print('Native layer construction, groups, Aseprite save/reopen, blink toggle exported. Layers: '..leaves)
