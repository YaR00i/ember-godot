-- Native 32x64 clothing study. Author's source cels remain untouched.
local dir='C:/Users/novos/Projects/ember-godot/docs/art/characters/mira/drafts/'
local s=app.open(dir..'mira_front_base_layers_v1.aseprite')
assert(s.width==32 and s.height==64)
local before=Image(s)
local saved={}
local function snapshot(ls)
 for _,l in ipairs(ls) do
  if l.isGroup then snapshot(l.layers) else
   for _,c in ipairs(l.cels) do table.insert(saved,{cel=c,image=Image(c.image),x=c.position.x,y=c.position.y}) end
  end
 end
end
snapshot(s.layers)
local body
for _,g in ipairs(s.layers) do if g.name=='Тело' then body=g end end
assert(body and body.isVisible)
local function color(hex)
 return app.pixelColor.rgba(tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5,6),16),255)
end
local C={teal=color('286474'),edge=color('183C48'),cream=color('FFF0D5'),creamEdge=color('BE987B'),gold=color('F3B44D'),leather=color('885536'),leatherEdge=color('4D3027'),sock=color('343D49')}
local base=Image(32,64,ColorMode.RGB)
local line=Image(32,64,ColorMode.RGB)
local shade=Image(32,64,ColorMode.RGB)
local light=Image(32,64,ColorMode.RGB)
local back=Image(32,64,ColorMode.RGB)
local function span(im,y,a,b,col) for x=a,b do im:drawPixel(x,y,col) end end
local function block(im,x1,y1,x2,y2,col) for y=y1,y2 do span(im,y,x1,x2,col) end end
local function garment(rows,col,edge)
 local occupied={}
 for _,r in ipairs(rows) do for x=r[2],r[3] do occupied[x..','..r[1]]=true; base:drawPixel(x,r[1],col);line:drawPixel(x,r[1],0) end end
 for _,r in ipairs(rows) do for x=r[2],r[3] do
  local y=r[1]
  if not occupied[(x-1)..','..y] or not occupied[(x+1)..','..y] or not occupied[x..','..(y-1)] or not occupied[x..','..(y+1)] then line:drawPixel(x,y,edge) end
 end end
end
-- Split rear cape: a narrow opening around the arms, broader tails below them.
local tails={{31,9,10},{32,9,10},{33,8,10},{34,8,10},{35,8,10},{36,7,10},{37,7,10},{38,7,10},{39,6,10},{40,6,10},{41,6,10},{42,5,10},{43,5,10},{44,5,10},{45,4,10},{46,4,10},{47,5,10},{48,6,9},{49,7,8}}
for _,r in ipairs(tails) do
 span(back,r[1],r[2],r[3],C.teal);back:drawPixel(r[2],r[1],C.edge)
 span(back,r[1],30-r[3],30-r[2],C.teal);back:drawPixel(30-r[2],r[1],C.edge)
 if r[1]>=43 then back:drawPixel(r[2]+1,r[1],C.gold);back:drawPixel(29-r[2],r[1],C.gold) end
end
-- Ivory blouse and sleeves; size follows the existing arms rather than a new skeleton.
local torso={}
for y=27,35 do table.insert(torso,{y,y==27 and 12 or 11,y==27 and 18 or 19}) end
garment(torso,C.cream,C.creamEdge)
local left={}
for y=29,40 do local a= y<32 and 8 or (y<38 and 7 or 6); table.insert(left,{y,a,a+3}) end
garment(left,C.cream,C.creamEdge)
local right={};for _,r in ipairs(left) do table.insert(right,{r[1],30-r[3],30-r[2]}) end
garment(right,C.cream,C.creamEdge)
-- Narrow leather waist with suspenders, no anatomical drawing on the fabric.
local waist={};for y=34,38 do table.insert(waist,{y,11,19}) end
garment(waist,C.leather,C.leatherEdge)
for y=30,33 do line:drawPixel(11,y,C.leatherEdge);line:drawPixel(19,y,C.leatherEdge) end
span(base,37,12,18,C.leather)
block(line,14,36,16,38,C.gold);line:drawPixel(15,37,C.leatherEdge)
-- Flared skirt, enough length to cover the base fully through the hips.
local skirt={{39,10,20},{40,10,20},{41,9,21},{42,9,21},{43,8,22},{44,8,22},{45,8,22},{46,9,21},{47,10,20}}
garment(skirt,C.teal,C.edge)
span(line,45,9,21,C.gold)
span(base,46,10,20,C.cream);span(line,47,10,20,C.creamEdge)
-- Compact belt pouch on viewer-right, deliberately only one clasp.
garment({{38,19,21},{39,19,22},{40,19,22},{41,19,22}},C.leather,C.leatherEdge)
line:drawPixel(20,39,C.gold)
-- Dark stockings and plain brown boots; gold fasteners are readable single accents.
for _,a in ipairs({8,19}) do
 local socks={};for y=50,54 do
  local x1=(a==19 and y<54) and 18 or a
  local x2=(a==8 and y<54) and 12 or a+3
  table.insert(socks,{y,x1,x2})
 end
 garment(socks,C.sock,C.edge)
 local boots={};for y=55,60 do table.insert(boots,{y,a,a+3}) end
 garment(boots,C.leather,C.leatherEdge)
 span(line,55,a,a+3,C.leatherEdge);line:drawPixel(a+1,56,C.gold)
end
-- Short shoulder cape on top of blouse, cut away from the sleeves.
local cape={{27,11,19},{28,10,20},{29,9,21},{30,8,22},{31,8,22},{32,9,21}}
garment(cape,C.teal,C.edge)
-- Open front reveals the ivory collar and blouse.
for y=28,32 do
 local half=y>=31 and 2 or 1
 span(base,y,15-half,15+half,C.cream);span(line,y,15-half,15+half,0)
 line:drawPixel(14-half,y,C.gold);line:drawPixel(16+half,y,C.gold)
end
line:drawPixel(15,28,C.gold);line:drawPixel(15,29,C.leatherEdge);line:drawPixel(15,30,C.gold)
-- Effects are sparse, solid clusters and restricted to this clothing's own base.
local shadowColor=color('DFC9B0')
local function effect(im,x,y,col) if app.pixelColor.rgbaA(base:getPixel(x,y))>0 and app.pixelColor.rgbaA(line:getPixel(x,y))==0 then im:drawPixel(x,y,col) end end
for _,p in ipairs({{9,30},{9,31},{10,31},{20,30},{20,31},{19,31},{8,33},{8,34},{8,35},{22,33},{22,34},{22,35},{7,38},{7,39},{23,38},{23,39},{12,33},{18,33},{12,35},{18,35},{11,40},{11,41},{10,42},{10,43},{20,40},{20,41},{20,42},{20,43},{15,43},{15,44},{20,40},{9,57},{9,58},{20,57},{20,58}}) do effect(shade,p[1],p[2],shadowColor) end
local lightColor=color('9A9990')
for _,p in ipairs({{11,29},{12,29},{18,29},{19,29},{9,36},{21,36},{13,33},{15,40},{16,40},{14,41},{15,41},{10,57},{21,57}}) do effect(light,p[1],p[2],lightColor) end
local function layer(name,im,mode,opacity,index)
 local l=s:newLayer();l.parent=body;l.name=name;l.blendMode=mode or BlendMode.NORMAL;l.opacity=opacity or 255
 if index then l.stackIndex=index end
 s:newCel(l,1,im,Point(0,0));return l
end
layer('Наряд · плащ сзади',back,BlendMode.NORMAL,255,1)
layer('Наряд · 2 Цвет основа',base)
layer('Наряд · 1 Форма / лайн',line)
layer('Наряд · 3 Тень',shade,BlendMode.MULTIPLY,150)
layer('Наряд · 4 Свет',light,BlendMode.HARD_LIGHT,115)
for _,v in ipairs(saved) do
 assert(v.cel.position.x==v.x and v.cel.position.y==v.y)
 for p in v.image:pixels() do assert(p()==v.cel.image:getPixel(p.x,p.y),'Author cel changed') end
end
local after=Image(s)
for y=0,26 do for x=0,31 do assert(before:getPixel(x,y)==after:getPixel(x,y),'Head changed') end end
local out=dir..'costume_front_v1/'
s:saveAs(out..'mira_costume_front_32x64_v1.aseprite')
after:saveAs(out..'mira_costume_front_32x64_v1.png')
local zoom=Image(after);zoom:resize(320,640);zoom:saveAs(out..'preview_10x.png')
local reopened=app.open(out..'mira_costume_front_32x64_v1.aseprite');local check=Image(reopened)
for p in after:pixels() do assert(p()==check:getPixel(p.x,p.y),'Save/reopen mismatch') end
print('PASS: original cels preserved, head y0..26 exact, native 32x64, save/reopen exact.')
