local pc=app.pixelColor
local out=assert(app.params.out)
local s=app.open(assert(app.params.source))
assert(s.width==48 and s.height==96 and #s.layers==8)
local before=Image(s)
local function full(l)
 local c=assert(l:cel(1));local img=Image(48,96,ColorMode.RGB)
 img:drawImage(c.image,c.position);return img
end
local body=full(s.layers[2])
local shadow=full(s.layers[4])
local function C(h) return pc.rgba(tonumber(h:sub(1,2),16),tonumber(h:sub(3,4),16),tonumber(h:sub(5,6),16),255) end
local deep,soft,overlap=C('AF7858'),C('D8A074'),C('C99573')
local edits=0
for it in shadow:pixels() do if it()==deep then
 local x,y=it.x,it.y
 -- Only one narrow turning band remains at the front/back overlap.
 local seam=(x==12 or x==30) and y>=36 and y<=43
 it(seam and overlap or soft);edits=edits+1
end end
s.layers[4]:cel(1).image=shadow
s.layers[4]:cel(1).position=Point(0,0)
s.layers[4].name='Hair / softened rear shadows and narrow overlaps'
local after=Image(s)
local stem=out..'/mira_hair_refined_48x96_v3'
after:saveAs(stem..'.png');s:saveAs(stem..'.aseprite')
local zoom=Image(after);zoom:resize(384,768);zoom:saveAs(stem..'_8x.png')
local board=Image(60,29,ColorMode.RGB);board:clear(C('77737A'))
board:drawImage(Image(before,Rectangle(7,23,29,29)),Point(0,0))
board:drawImage(Image(after,Rectangle(7,23,29,29)),Point(31,0))
board:resize(720,348);board:saveAs(out..'/before_after_12x.png')
local check=app.open(stem..'.aseprite');local reopened=Image(check)
for it in after:pixels() do assert(it()==reopened:getPixel(it.x,it.y)) end
for it in before:pixels() do assert(pc.rgbaA(it())==pc.rgbaA(after:getPixel(it.x,it.y))) end
for it in body:pixels() do assert(it()==full(check.layers[2]):getPixel(it.x,it.y)) end
for y=50,95 do for x=0,47 do assert(before:getPixel(x,y)==after:getPixel(x,y)) end end
assert(edits>0)
print('PASS: shadow-only edit; unchanged silhouette and body; reopen equals PNG; softened pixels='..edits)
