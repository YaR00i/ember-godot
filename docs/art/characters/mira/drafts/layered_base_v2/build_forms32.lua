-- Native 32x64 hand-selected pixel runs, based on the user's corrected 48x96 scaffold.
-- No resampling, shading, highlights, costume or visible rear braid.
local out=assert(app.params.out)
local pc=app.pixelColor
local function C(r,g,b) return pc.rgba(r,g,b,255) end
local function image() return Image(32,64,ColorMode.RGB) end
local colors={hair=C(239,195,143),hairEdge=C(160,113,83),skin=C(255,221,194),skinEdge=C(189,139,114),suit=C(43,68,78),suitEdge=C(26,45,53),eye=C(247,164,44),lash=C(55,32,29),white=C(255,240,222)}
local masks={body=image(),face=image(),hair=image()}
local function row(img,y,a,b,c) for x=a,b do img:drawPixel(x,y,c) end end
local function has(img,x,y) return x>=0 and x<32 and y>=0 and y<64 and pc.rgbaA(img:getPixel(x,y))>0 end
local function symmetric(img,y,a,b,c)
 row(img,y,a,b,c);row(img,y,30-b,30-a,c)
end
-- Torso and legs preserve a single central axis x15, a narrow waist and level feet.
for _,r in ipairs({{30,13,17},{31,11,19},{32,11,19},{33,11,19},{34,11,19},{35,12,18},{36,12,18},{37,12,18},{38,12,18},{39,12,18},{40,12,18},{41,12,18},{42,11,19},{43,11,19},{44,11,19},{45,11,19},{46,11,19}}) do row(masks.body,r[1],r[2],r[3],colors.suit) end
for y=47,59 do symmetric(masks.body,y,11,14,colors.suit) end
for y=60,61 do symmetric(masks.body,y,10,14,colors.suit) end
for _,r in ipairs({{32,10,12},{33,9,12},{34,9,11},{35,9,11},{36,8,11},{37,8,10},{38,8,10},{39,7,10},{40,7,9},{41,7,9},{42,6,9},{43,6,8}}) do symmetric(masks.body,r[1],r[2],r[3],colors.suit) end
for y=44,45 do symmetric(masks.body,y,5,8,colors.skin) end
symmetric(masks.body,44,9,9,colors.skin)
symmetric(masks.body,46,6,7,colors.skin)
-- Rounded facial mass is a separate editable part, partially covered by the locks.
for _,r in ipairs({{18,12,18},{19,11,19},{20,10,20},{21,10,20},{22,10,20},{23,10,20},{24,10,20},{25,10,20},{26,11,19},{27,12,18},{28,13,17},{29,14,16},{30,14,16}}) do row(masks.face,r[1],r[2],r[3],colors.skin) end
for _,r in ipairs({{13,13,17},{14,11,19},{15,10,20},{16,9,21},{17,8,22},{18,8,22},{19,7,23},{20,7,23},{21,8,22},{22,8,22},{23,8,22},{24,8,22},{25,8,22},{26,8,22},{27,8,22},{28,9,21},{29,10,20}}) do row(masks.hair,r[1],r[2],r[3],colors.hair) end
-- Face opening and modest overlapping bangs; cheeks remain framed by front locks.
for _,r in ipairs({{20,11,12},{20,18,19},{21,10,13},{21,18,20},{22,10,13},{22,17,20},{23,10,20},{24,10,20},{25,10,20},{26,11,19},{27,11,19},{28,11,19},{29,11,19}}) do row(masks.hair,r[1],r[2],r[3],0) end
local parts={}
for name,mask in pairs(masks) do
 local p={form=image(),base=image()};parts[name]=p
 for it in mask:pixels() do if pc.rgbaA(it())>0 then
  local x,y,c=it.x,it.y,it()
  local boundary=not has(mask,x-1,y) or not has(mask,x+1,y) or not has(mask,x,y-1) or not has(mask,x,y+1)
  if boundary then
   local edge=name=='hair' and colors.hairEdge or name=='face' and colors.skinEdge or c==colors.skin and colors.skinEdge or colors.suitEdge
   p.form:drawPixel(x,y,edge)
  else p.base:drawPixel(x,y,c) end
 end end
end
-- No nose or highlights at this stage. Two identical eye constructions, amber irises.
parts.eyes={form=image(),base=image()}
for _,x in ipairs({11,17}) do
 row(parts.eyes.form,22,x,x+2,colors.lash)
 for y=23,24 do
  parts.eyes.base:drawPixel(x,y,colors.white)
  row(parts.eyes.base,y,x+1,x+2,colors.eye)
 end
end
parts.face.base:drawPixel(15,26,0);parts.face.form:drawPixel(15,26,colors.skinEdge)
local s=Sprite(32,64,ColorMode.RGB);s:deleteLayer(s.layers[1])
local order={{'Тело','body'},{'Лицо','face'},{'Волосы','hair'},{'Глаза','eyes'}}
for _,item in ipairs(order) do
 local group=s:newGroup();group.name=item[1]
 for j,role in ipairs({'form','base'}) do
  local l=s:newLayer();l.name=j==1 and '1 Форма' or '2 Цвет основа';l.parent=group
  l.blendMode=BlendMode.NORMAL;l.opacity=255;l.isVisible=true
  s:newCel(l,1,parts[item[2]][role],Point(0,0))
 end
end
local final=Image(s);local stem=out..'/mira_forms_32x64_v1'
s:saveAs(stem..'.aseprite');final:saveAs(stem..'.png')
local zoom=Image(final);zoom:resize(256,512);zoom:saveAs(stem..'_8x.png')
local board=Image(80,64,ColorMode.RGB);board:clear(C(203,211,216))
board:drawImage(final,Point(4,0))
local silhouette=image();local count=0;local x0,y0,x1,y1=32,64,-1,-1
for it in final:pixels() do
 local a=pc.rgbaA(it());assert(a==0 or a==255)
 if a>0 then
  silhouette:drawPixel(it.x,it.y,C(38,45,54));count=count+1
  x0=math.min(x0,it.x);y0=math.min(y0,it.y);x1=math.max(x1,it.x);y1=math.max(y1,it.y)
 end
end
board:drawImage(silhouette,Point(44,0));board:resize(640,512);board:saveAs(stem..'_forms_comparison_8x.png')
local reopened=app.open(stem..'.aseprite');local check=Image(reopened)
assert(reopened.width==32 and reopened.height==64 and #reopened.layers==4 and #reopened.frames==1)
for it in final:pixels() do assert(it()==check:getPixel(it.x,it.y)) end
for i,item in ipairs(order) do
 local g=reopened.layers[i];assert(g.name==item[1] and #g.layers==2)
 for _,l in ipairs(g.layers) do assert(l.blendMode==BlendMode.NORMAL and l.opacity==255 and l.isVisible) end
 local p=parts[item[2]]
 for it in p.form:pixels() do assert(not(has(p.form,it.x,it.y) and has(p.base,it.x,it.y))) end
end
for y=0,63 do for x=0,30 do assert(has(masks.body,x,y)==has(masks.body,30-x,y),'Body symmetry lost') end end
for _,img in ipairs({parts.eyes.form,parts.eyes.base}) do for it in img:pixels() do if pc.rgbaA(it())>0 then assert(final:getPixel(it.x,it.y)==it(),'Eye hidden') end end end
local report={canvas={32,64},visibleBounds={x=x0,y=y0,width=x1-x0+1,height=y1-y0+1},pixels=count,bodyAxisX=15,bodySymmetric=true,groups=4,layersPerGroup=2,shading=false,highlights=false,resampled=false,reopenEqualsPNG=true,status='DRAFT / form approval pending'}
local f=assert(io.open(stem..'_validation.json','w'));f:write(json.encode(report));f:close()
print(json.encode(report))
