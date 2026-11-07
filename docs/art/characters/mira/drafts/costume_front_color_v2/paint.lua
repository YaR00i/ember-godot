-- Color pass for the user's approved 32x64 Mira costume scaffold.
-- The source file is opened read-only in practice: output is always saved as a sibling v2 draft.
local source = app.params["source"]
local out = app.params["out"]
local sprite = assert(app.open(source), "Cannot open source sprite")
assert(sprite.width == 32 and sprite.height == 64 and #sprite.frames == 1)

local function rgba(hex)
  return app.pixelColor.rgba(
    tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16),
    tonumber(hex:sub(5, 6), 16), 255)
end

local raw = {
  teal = rgba("17242B"), deep = rgba("211414"), brown = rgba("3F251F"),
  amber = rgba("C64800"), gold_dark = rgba("C68309"),
  gold_light = rgba("FAAA2E"), cream = rgba("FFEFD8"), white = rgba("FFFFFF"),
}
local color = {
  teal = rgba("286878"), teal_line = rgba("1B3B46"), rear_teal = rgba("224B59"),
  cream = rgba("FFF0D9"), cream_light = rgba("FFF8EA"),
  leather = rgba("8B593B"), leather_line = rgba("61432F"), deep = rgba("4D3027"),
  stocking = rgba("39444C"), stocking_line = rgba("263038"),
  gold = rgba("EEB34D"), gold_shadow = rgba("D58B28"), amber = rgba("F69820"),
  shade_cool = rgba("BED0D5"), shade_warm = rgba("E2CBB0"), light = rgba("96998F"),
}

local function find_top(name)
  for _, layer in ipairs(sprite.layers) do if layer.name == name then return layer end end
end
local function find_group(name)
  local layer = find_top(name)
  assert(layer and layer.isGroup, "Missing group: " .. name)
  return layer
end
local function canvas_of(layer)
  local image = Image(sprite.width, sprite.height, ColorMode.RGB)
  local cel = assert(layer:cel(1), "Missing cel: " .. layer.name)
  image:drawImage(cel.image, cel.position)
  return image
end
local function alpha(pixel) return app.pixelColor.rgbaA(pixel) end
local function same_class(image, x, y, classes)
  if x < 0 or y < 0 or x >= image.width or y >= image.height then return false end
  local pixel = image:getPixel(x, y)
  for _, candidate in ipairs(classes) do if pixel == candidate then return true end end
  return false
end
local function is_boundary(image, x, y, classes)
  return not same_class(image, x - 1, y, classes)
    or not same_class(image, x + 1, y, classes)
    or not same_class(image, x, y - 1, classes)
    or not same_class(image, x, y + 1, classes)
end

local clothes_trial = assert(find_top("проба одежды 2"), "Missing clothing scaffold")
local hat_front_trial = assert(find_top("проба шляпы"), "Missing front hat scaffold")
local hat_rear = assert(find_top("проба шляпы задняя часть"), "Missing rear hat scaffold")
local body = find_group("Тело")
local clothes_raw = canvas_of(clothes_trial)
local hat_raw = canvas_of(hat_front_trial)
local rear_raw = canvas_of(hat_rear)
local before = Image(sprite)

-- Remove only obsolete generated clothing layers in the new copy. The user's source remains untouched.
local obsolete = {}
for _, layer in ipairs(body.layers) do
  if layer.name ~= "Наряд · плащ сзади" and layer.name:find("Наряд ·", 1, true) == 1 then
    table.insert(obsolete, layer)
  end
end
for _, layer in ipairs(obsolete) do sprite:deleteLayer(layer) end

-- Recolor the already approved rear cape without changing its pixels.
for _, layer in ipairs(body.layers) do
  if layer.name == "Наряд · плащ сзади" then
    local cel = assert(layer:cel(1))
    for pixel in cel.image:pixels() do
      local value = pixel()
      if value == rgba("286474") then pixel(color.rear_teal)
      elseif value == rgba("183C48") then pixel(color.teal_line)
      elseif value == rgba("F3B44D") then pixel(color.gold) end
    end
    layer.name = "Плащ сзади · основа"
  end
end

local clothes_base = Image(32, 64, ColorMode.RGB)
local clothes_line = Image(32, 64, ColorMode.RGB)
local clothes_shadow = Image(32, 64, ColorMode.RGB)
local clothes_light = Image(32, 64, ColorMode.RGB)

for y = 0, 63 do for x = 0, 31 do
  local value = clothes_raw:getPixel(x, y)
  if value == raw.teal then
    local is_stocking = y >= 54 and x >= 7 and x <= 23
    if is_boundary(clothes_raw, x, y, {raw.teal}) then
      clothes_line:drawPixel(x, y, is_stocking and color.stocking_line or color.teal_line)
    else
      clothes_base:drawPixel(x, y, is_stocking and color.stocking or color.teal)
    end
  elseif value == raw.brown then
    if is_boundary(clothes_raw, x, y, {raw.brown, raw.deep}) then
      clothes_line:drawPixel(x, y, color.leather_line)
    else
      clothes_base:drawPixel(x, y, color.leather)
    end
  elseif value == raw.deep then
    clothes_line:drawPixel(x, y, color.deep)
  elseif value == raw.cream then
    clothes_base:drawPixel(x, y, color.cream)
  elseif value == raw.white then
    clothes_base:drawPixel(x, y, color.cream_light)
  elseif value == raw.gold_dark then
    clothes_base:drawPixel(x, y, color.gold_shadow)
  elseif value == raw.gold_light then
    clothes_base:drawPixel(x, y, color.gold)
  elseif value == raw.amber then
    clothes_base:drawPixel(x, y, color.amber)
  end
end end

local function effect_if_base(image, base, x, y, value)
  if x >= 0 and y >= 0 and x < 32 and y < 64 and alpha(base:getPixel(x, y)) > 0 then
    image:drawPixel(x, y, value)
  end
end

-- Small overlap shadows: these describe volume instead of a directional side light.
for _, p in ipairs({
  {12,26},{18,26},{11,37},{12,38},{18,38},{19,39},
  {10,43},{11,44},{20,43},{21,44},{9,50},{21,50}
}) do effect_if_base(clothes_shadow, clothes_base, p[1], p[2], color.shade_cool) end
for _, p in ipairs({
  {12,31},{18,31},{9,34},{21,34},{8,39},{22,39},
  {9,58},{20,58},{9,60},{20,60}
}) do effect_if_base(clothes_shadow, clothes_base, p[1], p[2], color.shade_warm) end
for _, p in ipairs({
  {14,32},{16,32},{14,40},{15,40},{16,40},{10,35},{20,35},{10,57},{20,57}
}) do effect_if_base(clothes_light, clothes_base, p[1], p[2], color.light) end

local function add_layer(parent, name, image, mode, opacity, stack)
  local layer = sprite:newLayer()
  layer.parent = parent
  layer.name = name
  layer.blendMode = mode or BlendMode.NORMAL
  layer.opacity = opacity or 255
  if stack then layer.stackIndex = stack end
  sprite:newCel(layer, 1, image, Point(0, 0))
  return layer
end

sprite:deleteLayer(clothes_trial)
local body_top = #body.layers + 1
add_layer(body, "Одежда · 2 Цвет основа", clothes_base, BlendMode.NORMAL, 255, body_top)
add_layer(body, "Одежда · 1 Форма / лайн", clothes_line, BlendMode.NORMAL, 255, body_top + 1)
add_layer(body, "Одежда · 3 Тень", clothes_shadow, BlendMode.MULTIPLY, 125, body_top + 2)
add_layer(body, "Одежда · 4 Свет", clothes_light, BlendMode.HARD_LIGHT, 90, body_top + 3)

-- Rear brim remains behind the hair, now as a quiet dark underside.
local rear_cel = assert(hat_rear:cel(1))
local rear_final = Image(32, 64, ColorMode.RGB)
for y = 0, 63 do for x = 0, 31 do
  local value = rear_raw:getPixel(x, y)
  if value == raw.teal then rear_final:drawPixel(x, y, color.teal_line)
  elseif value == raw.gold_light then rear_final:drawPixel(x, y, color.gold)
  elseif value == raw.gold_dark then rear_final:drawPixel(x, y, color.gold_shadow) end
end end
rear_cel.image = rear_final
rear_cel.position = Point(0, 0)
hat_rear.name = "Шляпа · задняя сторона полей"
hat_rear.blendMode = BlendMode.NORMAL
hat_rear.opacity = 255

local hat_base = Image(32, 64, ColorMode.RGB)
local hat_line = Image(32, 64, ColorMode.RGB)
local hat_shadow = Image(32, 64, ColorMode.RGB)
local hat_light = Image(32, 64, ColorMode.RGB)
for y = 0, 63 do for x = 0, 31 do
  local value = hat_raw:getPixel(x, y)
  if value == raw.teal then
    if is_boundary(hat_raw, x, y, {raw.teal}) then
      hat_line:drawPixel(x, y, color.teal_line)
    else
      hat_base:drawPixel(x, y, color.teal)
    end
  elseif value == raw.gold_dark then
    hat_base:drawPixel(x, y, color.gold_shadow)
  elseif value == raw.gold_light then
    hat_base:drawPixel(x, y, color.gold)
  elseif value == raw.amber then
    hat_base:drawPixel(x, y, color.amber)
  end
end end
for _, p in ipairs({{24,7},{25,8},{25,9},{26,10},{22,11},{23,12},{24,14},{25,15}}) do
  effect_if_base(hat_shadow, hat_base, p[1], p[2], color.shade_cool)
end
for _, p in ipairs({{18,6},{19,6},{16,7},{17,7},{18,7},{20,8}}) do
  effect_if_base(hat_light, hat_base, p[1], p[2], color.light)
end

local hat_index = hat_front_trial.stackIndex
sprite:deleteLayer(hat_front_trial)
local hat_group = sprite:newGroup()
hat_group.name = "Шляпа · передняя часть"
hat_group.stackIndex = hat_index
add_layer(hat_group, "2 Цвет основа", hat_base, BlendMode.NORMAL, 255, 1)
add_layer(hat_group, "1 Форма / лайн", hat_line, BlendMode.NORMAL, 255, 2)
add_layer(hat_group, "3 Тень", hat_shadow, BlendMode.MULTIPLY, 125, 3)
add_layer(hat_group, "4 Свет", hat_light, BlendMode.HARD_LIGHT, 90, 4)

-- Geometry gates: every scaffold pixel is represented exactly once by base or line.
local function assert_same_mask(original, base, line, label)
  for y = 0, 63 do for x = 0, 31 do
    local expected = alpha(original:getPixel(x, y)) > 0
    local actual = alpha(base:getPixel(x, y)) > 0 or alpha(line:getPixel(x, y)) > 0
    assert(expected == actual, label .. " mask changed at " .. x .. "," .. y)
  end end
end
assert_same_mask(clothes_raw, clothes_base, clothes_line, "Clothing")
assert_same_mask(hat_raw, hat_base, hat_line, "Hat front")

local output_file = out .. "/mira_costume_front_32x64_v2_color.aseprite"
sprite:saveAs(output_file)
local rendered = Image(sprite)
rendered:saveAs(out .. "/mira_costume_front_32x64_v2_color.png")

local zoom = Image(rendered)
zoom:resize(320, 640)
local preview = Image(320, 640, ColorMode.RGB)
preview:clear(rgba("C6D0D5"))
preview:drawImage(zoom, Point(0, 0))
preview:saveAs(out .. "/preview_10x.png")

local before_zoom = Image(before)
before_zoom:resize(320, 640)
local compare = Image(640, 640, ColorMode.RGB)
compare:clear(rgba("C6D0D5"))
compare:drawImage(before_zoom, Point(0, 0))
compare:drawImage(zoom, Point(320, 0))
compare:saveAs(out .. "/before_after_10x.png")

local reopened = assert(app.open(output_file))
local reopened_image = Image(reopened)
for pixel in rendered:pixels() do
  assert(pixel() == reopened_image:getPixel(pixel.x, pixel.y), "Save/reopen mismatch")
end
reopened:close()

local colors = {}
local opaque = 0
for pixel in rendered:pixels() do
  local value = pixel()
  local a = alpha(value)
  assert(a == 0 or a == 255, "Non-binary alpha")
  if a > 0 then colors[value] = true; opaque = opaque + 1 end
end
local color_count = 0
for _ in pairs(colors) do color_count = color_count + 1 end
print("PASS: source scaffold masks preserved; 32x64, one frame, binary alpha, save/reopen exact; opaque="
  .. opaque .. ", rendered colors=" .. color_count)
