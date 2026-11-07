-- Native hat over accepted-as-promising costume v2, without editing source cels.
local root='C:/Users/novos/Projects/ember-godot/docs/art/characters/mira/drafts/'
local s=app.open(root..'costume_front_v2/mira_costume_front_32x64_v2.aseprite')
assert(s.width==32 and s.height==64)
local original=Image(s)
local source={}
local function remember(ls)
 for _,l in ipairs(ls) do if l.isGroup then remember(l.layers) else
  for _,cel in ipairs(l.cels) do table.insert(source,{c=cel,im=Image(cel.image),x=cel.position.x,y=cel.position.y}) end
 end end
end
remember(s.layers)
local function rgb(h) return app.pixelColor.rgba(tonumber(h:sub(1,2),16),tonumber(h:sub(3,4),16),tonumber(h:sub(5,6),16),255) end
local c={teal=rgb('216878'),edge=rgb('193E49'),inside=rgb('1D3442'),gold=rgb('ECAE46'),brown=rgb('99603B'),brownEdge=rgb('583B2F'),amber=rgb('F69516'),shine=rgb('FFE8AC')}
local base=Image(32,64,ColorMode.RGB)
local line=Image(32,64,ColorMode.RGB)
local shade=Image(32,64,ColorMode.RGB)
local light=Image(32,64,ColorMode.RGB)
local function span(im,y,a,b,col) for x=a,b do im:drawPixel(x,y,col) end end
local function shape(rows,col,edge)
 local mask={}
 for _,r in ipairs(rows) do for x=r[2],r[3] do
  mask[x..','..r[1]]=true;base:drawPixel(x,r[1],col);line:drawPixel(x,r[1],0)
 end end
 for _,r in ipairs(rows) do for x=r[2],r[3] do local y=r[1]
  if not mask[(x-1)..','..y] or not mask[(x+1)..','..y] or not mask[x..','..(y-1)] or not mask[x..','..(y+1)] then line:drawPixel(x,y,edge) end
 end end
end
-- Slouched crown and a bent fabric point, deliberately not a rigid cone.
shape({{2,15,18},{3,13,20},{4,12,22},{5,11,23},{6,11,24},{7,10,21},{8,10,20},{9,9,21},{10,9,22},{11,10,23}},c.teal,c.edge)
shape({{5,22,24},{6,22,25},{7,24,25},{8,25,26},{9,26,26}},c.teal,c.edge)
-- Leather/gold band follows the tilt rather than becoming a horizontal stripe.
span(base,7,10,13,c.gold);span(line,7,10,13,0)
span(base,8,10,13,c.brown);span(line,8,10,13,0)
span(base,8,14,17,c.gold);span(line,8,14,17,0)
span(base,9,14,17,c.brown);span(line,9,14,17,0)
span(base,9,18,21,c.gold);span(line,9,18,21,0)
span(base,10,18,21,c.brown);span(line,10,18,21,0)
-- Oversized brim: cool underside, thin golden leading edge and downward right tip.
shape({{9,1,8},{10,1,13},{11,3,18},{12,7,22},{13,13,26},{14,20,30},{15,25,29}},c.inside,c.edge)
for _,r in ipairs({{9,2,7},{10,8,12},{11,13,17},{12,18,21},{13,22,25},{14,26,29}}) do
 span(line,r[1],r[2],r[3],c.gold)
end
-- One compact round-ish buckle where crown and band meet.
line:drawPixel(20,9,c.gold);line:drawPixel(21,9,c.gold)
line:drawPixel(19,10,c.gold);line:drawPixel(22,10,c.gold)
line:drawPixel(20,10,c.brownEdge);line:drawPixel(21,10,c.brown)
line:drawPixel(20,11,c.gold);line:drawPixel(21,11,c.gold)
-- Suspended amber charm, visually separate from the brim.
line:drawPixel(26,9,c.gold);line:drawPixel(27,10,c.brownEdge)
base:drawPixel(27,11,c.gold);line:drawPixel(27,11,0)
span(base,12,26,28,c.gold);span(line,12,26,28,0)
line:drawPixel(27,12,c.amber);base:drawPixel(27,13,c.amber);line:drawPixel(27,13,0)
line:drawPixel(26,12,c.shine)
local function effect(im,x,y,col)
 if app.pixelColor.rgbaA(base:getPixel(x,y))>0 and app.pixelColor.rgbaA(line:getPixel(x,y))==0 then im:drawPixel(x,y,col) end
end
local filter=rgb('BECBD1')
for _,p in ipairs({{13,4},{12,5},{12,6},{11,7},{12,7},{17,4},{18,5},{19,6},{20,6},{23,6},{25,8},{6,11},{7,12},{8,12},{10,13},{11,14},{22,15},{23,15},{26,16}}) do effect(shade,p[1],p[2],filter) end
local shine=rgb('919990')
for _,p in ipairs({{15,4},{16,4},{14,5},{15,5},{14,6},{17,7},{18,7},{10,9}}) do effect(light,p[1],p[2],shine) end
local hat=s:newGroup();hat.name='Шляпа'
local function add(name,im,mode,opacity)
 local l=s:newLayer();l.parent=hat;l.name=name;l.blendMode=mode;l.opacity=opacity
 s:newCel(l,1,im,Point(0,0));return l
end
add('2 Цвет основа',base,BlendMode.NORMAL,255)
add('1 Форма / лайн',line,BlendMode.NORMAL,255)
local sh=add('3 Тень',shade,BlendMode.MULTIPLY,135)
local hi=add('4 Свет',light,BlendMode.HARD_LIGHT,110)
for _,v in ipairs(source) do
 assert(v.c.position.x==v.x and v.c.position.y==v.y)
 for p in v.im:pixels() do assert(p()==v.c.image:getPixel(p.x,p.y),'Existing cel changed') end
end
local final=Image(s)
for y=18,63 do for x=0,31 do assert(original:getPixel(x,y)==final:getPixel(x,y),'Face/costume changed') end end
hat.isVisible=false;local off=Image(s);hat.isVisible=true
for p in original:pixels() do assert(p()==off:getPixel(p.x,p.y),'Hat toggle does not restore source') end
for _,l in ipairs({sh,hi}) do
 l.isVisible=false;local toggled=Image(s);l.isVisible=true
 for p in final:pixels() do if p()~=toggled:getPixel(p.x,p.y) then assert(app.pixelColor.rgbaA(base:getPixel(p.x,p.y))>0,'Hat effect leaked') end end
end
local out=root..'costume_hat_v1/'
s:saveAs(out..'mira_costume_hat_32x64_v1.aseprite')
final:saveAs(out..'mira_costume_hat_32x64_v1.png')
local zoom=Image(final);zoom:resize(320,640);zoom:saveAs(out..'preview_10x.png')
local reopened=app.open(out..'mira_costume_hat_32x64_v1.aseprite');local check=Image(reopened)
for p in final:pixels() do assert(p()==check:getPixel(p.x,p.y),'Save/reopen mismatch') end
local reopenedHat
for _,l in ipairs(reopened.layers) do if l.name=='Шляпа' then reopenedHat=l end end
assert(reopenedHat and reopenedHat.isGroup)
reopenedHat.isVisible=false;local restored=Image(reopened)
for p in original:pixels() do assert(p()==restored:getPixel(p.x,p.y),'Reopened hat toggle mismatch') end
local minX,minY,maxX,maxY=32,64,-1,-1;local colors={};local n=0
for p in final:pixels() do
 local a=app.pixelColor.rgbaA(p());assert(a==0 or a==255,'Nonbinary alpha')
 if a>0 then colors[p()]=true;minX=math.min(minX,p.x);minY=math.min(minY,p.y);maxX=math.max(maxX,p.x);maxY=math.max(maxY,p.y) end
end
for _ in pairs(colors) do n=n+1 end
local ns,nl=0,0
for p in shade:pixels() do if app.pixelColor.rgbaA(p())>0 then ns=ns+1 end end
for p in light:pixels() do if app.pixelColor.rgbaA(p())>0 then nl=nl+1 end end
print('bbox='..minX..','..minY..','..(maxX-minX+1)..','..(maxY-minY+1)..' colors='..n..' hat_shadow='..ns..' hat_light='..nl..' alpha=binary')
print('PASS: source cels preserved; face/costume y18..63 exact; hat toggle restores v2; effects isolated; native 32x64; save/reopen exact.')
