-- Second, independent native costume study. v1 and all author pixels are preserved.
local root='C:/Users/novos/Projects/ember-godot/docs/art/characters/mira/drafts/'
local s=app.open(root..'mira_front_base_layers_v1.aseprite')
assert(s.width==32 and s.height==64)
local original=Image(s)
local author={}
local function remember(ls)
 for _,l in ipairs(ls) do if l.isGroup then remember(l.layers) else
  for _,c in ipairs(l.cels) do table.insert(author,{c=c,im=Image(c.image),x=c.position.x,y=c.position.y}) end
 end end
end
remember(s.layers)
local body
for _,g in ipairs(s.layers) do if g.name=='Тело' then body=g end end
assert(body and body.isVisible)
local function rgb(h)
 return app.pixelColor.rgba(tonumber(h:sub(1,2),16),tonumber(h:sub(3,4),16),tonumber(h:sub(5,6),16),255)
end
local c={cloth=rgb('216878'),edge=rgb('234B55'),rear=rgb('204957'),rearEdge=rgb('18363F'),cream=rgb('FFEDD3'),creamEdge=rgb('C59D7D'),gold=rgb('ECAE46'),amber=rgb('F69516'),leather=rgb('8E5939'),leatherEdge=rgb('583B2F'),sock=rgb('394048')}
local base=Image(32,64,ColorMode.RGB)
local line=Image(32,64,ColorMode.RGB)
local shadow=Image(32,64,ColorMode.RGB)
local light=Image(32,64,ColorMode.RGB)
local rearBase=Image(32,64,ColorMode.RGB)
local rearLine=Image(32,64,ColorMode.RGB)
local function span(im,y,a,b,col) for x=a,b do im:drawPixel(x,y,col) end end
local function patch(rows,col,edge,b,l)
 b=b or base;l=l or line
 local mask={}
 for _,r in ipairs(rows) do for x=r[2],r[3] do
  mask[x..','..r[1]]=true;b:drawPixel(x,r[1],col);l:drawPixel(x,r[1],0)
 end end
 for _,r in ipairs(rows) do for x=r[2],r[3] do local y=r[1]
  if not mask[(x-1)..','..y] or not mask[(x+1)..','..y] or not mask[x..','..(y+1)] then l:drawPixel(x,y,edge) end
 end end
end
local function mirrored(rows)
 local r={};for _,p in ipairs(rows) do table.insert(r,{p[1],30-p[3],30-p[2]}) end;return r
end
-- Cape tails stay behind the arms. Their points and trim follow oblique hems.
local tails={{30,10,12},{31,9,12},{32,9,12},{33,9,12},{34,8,12},{35,8,12},{36,8,12},{37,7,12},{38,7,12},{39,7,12},{40,6,12},{41,6,12},{42,5,12},{43,5,12},{44,4,12},{45,4,11},{46,4,11},{47,5,10},{48,5,9},{49,6,8},{50,7,7}}
patch(tails,c.rear,c.rearEdge,rearBase,rearLine)
patch(mirrored(tails),c.rear,c.rearEdge,rearBase,rearLine)
for _,p in ipairs({{5,44},{5,45},{5,46},{6,47},{6,48},{7,49}}) do
 rearLine:drawPixel(p[1],p[2],c.gold);rearLine:drawPixel(30-p[1],p[2],c.gold)
end
-- Cream blouse with inflated sleeves. The bends follow the author's A-pose.
local torso={{27,12,18},{28,11,19},{29,11,19},{30,11,19},{31,11,19},{32,11,19},{33,11,19},{34,12,18},{35,12,18},{36,12,18},{37,12,18},{38,11,19},{39,11,19}}
patch(torso,c.cream,c.creamEdge)
local sleeve={{29,9,11},{30,8,11},{31,8,11},{32,7,10},{33,7,10},{34,6,10},{35,6,10},{36,6,9},{37,5,9},{38,5,9},{39,6,9},{40,6,8}}
patch(sleeve,c.cream,c.creamEdge)
patch(mirrored(sleeve),c.cream,c.creamEdge)
-- Soft cuff above each hand rather than a sleeve-shaped rectangle.
span(base,41,6,8,c.cream);span(line,41,6,8,c.creamEdge)
span(base,41,22,24,c.cream);span(line,41,22,24,c.creamEdge)
span(base,40,6,8,c.leather);span(line,40,6,8,c.leatherEdge)
span(base,40,22,24,c.leather);span(line,40,22,24,c.leatherEdge)
line:drawPixel(7,40,c.gold);line:drawPixel(23,40,c.gold)
-- Two thin shoulder straps and fitted under-belt, not a solid leather chest.
for y=30,34 do line:drawPixel(11,y,c.leatherEdge);line:drawPixel(19,y,c.leatherEdge) end
for y=35,38 do span(base,y,12,18,c.cloth);span(line,y,12,18,0) end
span(base,35,11,19,c.leather);span(line,35,11,19,c.leatherEdge)
span(base,36,12,18,c.leather)
line:drawPixel(16,35,c.gold);line:drawPixel(17,35,c.gold)
line:drawPixel(16,36,c.gold);line:drawPixel(17,36,c.leatherEdge)
-- Fuller, irregular skirt: skirt and ivory ruffle have gently staggered hems.
local skirt={{39,10,20},{40,9,21},{41,9,21},{42,8,22},{43,8,22},{44,7,23},{45,7,23},{46,8,22},{47,9,21}}
patch(skirt,c.cloth,c.edge)
for y=37,38 do span(base,y,12,18,c.cloth) end
-- A second belt runs diagonally into the pouch strap.
span(line,38,11,14,c.leatherEdge);span(base,39,12,16,c.leather)
span(line,39,15,18,c.leatherEdge);span(line,40,18,20,c.leatherEdge)
line:drawPixel(12,38,c.gold)
-- Gold follows folds, not one straight ruler-wide horizontal strip.
span(line,45,8,11,c.gold);span(line,46,12,18,c.gold);span(line,45,19,22,c.gold)
span(base,46,8,11,c.cream);span(line,46,8,11,0)
span(base,46,19,22,c.cream);span(line,46,19,22,0)
span(base,47,9,21,c.cream);span(line,47,9,21,c.creamEdge)
for _,p in ipairs({{10,47},{11,47},{14,47},{15,47},{18,47},{19,47}}) do line:drawPixel(p[1],p[2],0) end
-- One simplified gold motif; no carpet of tiny repeated runes.
line:drawPixel(15,43,c.gold);line:drawPixel(14,44,c.gold);line:drawPixel(16,44,c.gold)
-- Pouch shares the canonical diagonal hanging silhouette.
patch({{38,20,21},{39,19,22},{40,19,22},{41,19,22},{42,20,21}},c.leather,c.leatherEdge)
span(line,39,20,21,c.leatherEdge);line:drawPixel(21,40,c.gold)
-- Knee socks and boots fit the same legs, with understated cuff/ankle shaping.
for _,a in ipairs({8,19}) do
 local sockRows={};for y=50,54 do
  table.insert(sockRows,{y,(a==19 and y<54) and 18 or a,(a==8 and y<54) and 12 or a+3})
 end
 patch(sockRows,c.sock,c.edge)
 local bootRows={};for y=55,60 do table.insert(bootRows,{y,a,a+3}) end
 patch(bootRows,c.leather,c.leatherEdge)
 span(base,55,a,a+3,c.leather);span(line,55,a,a+3,c.leatherEdge)
 line:drawPixel(a+1,56,c.gold);line:drawPixel(a+2,56,c.leatherEdge)
 span(line,60,a,a+3,c.leatherEdge)
end
-- Cape is two diagonal wings over the blouse, opening into the front, not a bib.
local wing={{27,11,14},{28,10,14},{29,9,13},{30,8,12},{31,8,11},{32,9,10}}
patch(wing,c.cloth,c.edge);patch(mirrored(wing),c.cloth,c.edge)
for _,p in ipairs({{14,28},{13,29},{12,30},{11,31},{10,32}}) do
 line:drawPixel(p[1],p[2],c.gold);line:drawPixel(30-p[1],p[2],c.gold)
end
-- Tiny cream collar and amber diamond keep the canonical visual anchors.
span(base,27,13,17,c.cream);span(line,27,13,17,0)
line:drawPixel(13,28,c.creamEdge);line:drawPixel(17,28,c.creamEdge)
line:drawPixel(15,28,c.gold)
line:drawPixel(15,29,c.gold);line:drawPixel(14,30,c.gold)
line:drawPixel(15,30,c.amber);line:drawPixel(16,30,c.gold);line:drawPixel(15,31,c.amber)
-- Short volume clusters at seams, overlaps and a few broad skirt folds.
local filter=rgb('DDC5AE')
local function effect(im,x,y,col)
 if app.pixelColor.rgbaA(base:getPixel(x,y))>0 and app.pixelColor.rgbaA(line:getPixel(x,y))==0 then im:drawPixel(x,y,col) end
end
for _,p in ipairs({{10,30},{9,31},{10,31},{20,30},{21,31},{20,31},{8,33},{8,34},{7,35},{7,36},{22,33},{22,34},{23,35},{23,36},{6,38},{7,39},{24,38},{23,39},{12,32},{18,32},{12,33},{18,33},{12,40},{12,41},{11,42},{11,43},{18,41},{19,42},{19,43},{17,44},{20,41},{9,57},{9,58},{20,57},{20,58}}) do effect(shadow,p[1],p[2],filter) end
local highlight=rgb('96998F')
for _,p in ipairs({{11,28},{19,28},{8,35},{9,35},{21,35},{22,35},{13,32},{14,33},{14,40},{14,41},{16,42},{17,42},{10,57},{21,57}}) do effect(light,p[1],p[2],highlight) end
local function add(name,im,mode,opacity,index)
 local l=s:newLayer();l.parent=body;l.name=name;l.blendMode=mode or BlendMode.NORMAL;l.opacity=opacity or 255
 if index then l.stackIndex=index end
 s:newCel(l,1,im,Point(0,0));return l
end
add('Наряд · плащ · 2 Основа',rearBase,BlendMode.NORMAL,255,1)
add('Наряд · плащ · 1 Лайн',rearLine,BlendMode.NORMAL,255,2)
add('Наряд · 2 Цвет основа',base)
add('Наряд · 1 Форма / лайн',line)
local sl=add('Наряд · 3 Тень',shadow,BlendMode.MULTIPLY,140)
local hl=add('Наряд · 4 Свет',light,BlendMode.HARD_LIGHT,105)
for _,v in ipairs(author) do
 assert(v.c.position.x==v.x and v.c.position.y==v.y)
 for p in v.im:pixels() do assert(p()==v.c.image:getPixel(p.x,p.y),'Author cel changed') end
end
local final=Image(s)
for y=0,26 do for x=0,31 do assert(original:getPixel(x,y)==final:getPixel(x,y),'Head changed') end end
for _,im in ipairs({shadow,light}) do for p in im:pixels() do
 if app.pixelColor.rgbaA(p())>0 then assert(app.pixelColor.rgbaA(base:getPixel(p.x,p.y))>0,'Effect outside clothes') end
end end
for _,l in ipairs({sl,hl}) do
 l.isVisible=false;local toggled=Image(s);l.isVisible=true
 for p in final:pixels() do if p()~=toggled:getPixel(p.x,p.y) then
  assert(app.pixelColor.rgbaA(base:getPixel(p.x,p.y))>0,'Effect leaked to body/head')
 end end
end
local out=root..'costume_front_v2/'
s:saveAs(out..'mira_costume_front_32x64_v2.aseprite')
final:saveAs(out..'mira_costume_front_32x64_v2.png')
local zoom=Image(final);zoom:resize(320,640);zoom:saveAs(out..'preview_10x.png')
local old=app.open(root..'costume_front_v1/mira_costume_front_32x64_v1.aseprite')
local compare=Image(68,64,ColorMode.RGB)
compare:drawImage(Image(old),Point(0,0));compare:drawImage(final,Point(36,0))
compare:resize(544,512);compare:saveAs(out..'v1_vs_v2_8x.png')
local reopened=app.open(out..'mira_costume_front_32x64_v2.aseprite');local check=Image(reopened)
for p in final:pixels() do assert(p()==check:getPixel(p.x,p.y),'Save/reopen mismatch') end
print('PASS: author cels and head preserved; native 32x64; effect masks/toggles isolated; save/reopen exact.')
