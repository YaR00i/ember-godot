local pc=app.pixelColor
local out=assert(app.params.out)
local s=app.open(assert(app.params.source))
local before=Image(s)
local cel=assert(s.layers[2]:cel(1))
local hair=Image(48,96,ColorMode.RGB)
hair:drawImage(cel.image,cel.position)
local function C(hex) return pc.rgba(tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5,6),16),255) end
local P={outline=C('76513C'),dark=C('B78050'),shade=C('D9A365'),mid=C('F3C786'),light=C('FFE3AE')}
for y=38,49 do for x=0,47 do if x<=18 or x>=24 then hair:drawPixel(x,y,0) end end end
local function run(y,l,r,left)
 for x=l,r do
  local c=P.mid
  if x==l or x==r then c=P.outline
  elseif left and x<=l+2 or not left and x>=r-2 then c=P.dark
  elseif left and x==r-1 or not left and x==l+1 then c=P.light
  elseif left and x==l+3 or not left and x==r-3 then c=P.shade end
  hair:drawPixel(x,y,c)
 end
end
local sides={
 {38,9,14,28,33},{39,9,15,27,33},{40,9,15,27,33},
 {41,9,15,27,33},{42,9,15,27,33},{43,10,16,26,32},
 {44,10,17,25,32},{45,11,17,25,31},{46,12,16,26,30},
 {47,12,15,27,30},{48,13,15,27,29},{49,14,15,27,28}
}
for _,r in ipairs(sides) do run(r[1],r[2],r[3],true);run(r[1],r[4],r[5],false) end
-- Broaden the upper side locks, retaining the crown and fringe.
for y=35,37 do
 for x=10,12 do hair:drawPixel(x,y,x==10 and P.outline or P.shade) end
 for x=30,32 do hair:drawPixel(x,y,x==32 and P.outline or P.dark) end
end
cel.image=hair;cel.position=Point(0,0)
s.layers[2].name='Hair / fuller cheek-covering locks / rear braid hidden'
local after=Image(s)
for y=38,41 do for x=16,26 do assert(before:getPixel(x,y)==after:getPixel(x,y),'Eye anchors changed') end end
for y=50,95 do for x=0,47 do assert(before:getPixel(x,y)==after:getPixel(x,y),'Body changed') end end
local stem=out..'/mira_body_hair_48x96_v2'
after:saveAs(stem..'.png');s:saveAs(stem..'.aseprite')
local zoom=Image(after);zoom:resize(384,768);zoom:saveAs(stem..'_8x.png')
local check=app.open(stem..'.aseprite');local reopened=Image(check)
for it in after:pixels() do assert(it()==reopened:getPixel(it.x,it.y)) end
print('PASS: 48x96; hair-only revision; body and eye anchors unchanged; reopen equals PNG')
