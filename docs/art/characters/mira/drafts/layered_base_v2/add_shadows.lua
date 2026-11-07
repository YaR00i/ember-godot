-- Four existing folders; append one Multiply shadow layer to each.
local pc=app.pixelColor
local out=assert(app.params.out)
local src=app.open(assert(app.params.source))
assert(src.width==48 and src.height==96 and #src.frames==1 and #src.layers==4)
for _,group in ipairs(src.layers) do
 assert(#group.layers==2 or #group.layers==3)
 if #group.layers==3 then
  assert(group.layers[3].name=='3 Тень')
  src:deleteLayer(group.layers[3])
 end
end
local before=Image(src)
local function full(l)
 local img=Image(48,96,ColorMode.RGB);local c=l:cel(1)
 if c then img:drawImage(c.image,c.position) end;return img
end
local function C(r,g,b,a) return pc.rgba(r,g,b,a or 255) end
local function opaque(img,x,y)
 return x>=0 and x<48 and y>=0 and y<96 and pc.rgbaA(img:getPixel(x,y))>0
end
local expected={'Тело','Лицо','Волосы','Глаза'}
local records={}
for i,name in ipairs(expected) do
 local group=src.layers[i];assert(group.name==name and #group.layers==2)
 local form,base=full(group.layers[1]),full(group.layers[2])
 local shadow=Image(48,96,ColorMode.RGB)
 local function paint(x,y,tint,strength)
  if opaque(base,x,y) then shadow:drawPixel(x,y,C(tint[1],tint[2],tint[3],strength or 255)) end
 end
 local function run(y,l,r,tint,strength) for x=l,r do paint(x,y,tint,strength) end end
 local warm={181,143,119}
 if name=='Волосы' then
  -- Small turning bands only; no broad dark area behind the front locks.
  for y=34,47 do for x=8,33 do
   if (x<=13 or x>=29) and opaque(base,x,y) and
     (opaque(form,x-1,y) or opaque(form,x+1,y)) then paint(x,y,warm,95) end
  end end
  for _,r in ipairs({{28,22,22},{29,22,22},{30,22,22},{31,21,22},{32,21,21},{33,21,21},{34,21,21},{35,21,22},{36,22,22},{37,22,23},{38,23,23},{39,21,22},{33,13,14},{34,13,13},{35,13,13},{36,14,14},{37,15,15},{38,15,15},{39,15,15},{40,15,15},{41,15,15},{42,15,15},{43,15,16},{44,15,16},{45,14,15},{46,14,14},{33,28,28},{34,29,29},{35,29,29},{36,28,29},{37,27,28},{38,27,27},{39,27,27},{40,27,27},{41,27,27},{42,27,27},{43,27,28}}) do run(r[1],r[2],r[3],warm,170) end
  for y=36,43 do paint(12,y,warm,185);paint(30,y,warm,185) end
 elseif name=='Лицо' then
  local skinTint={210,172,157}
  for y=40,45 do for x=12,30 do
   if opaque(base,x,y) and (opaque(form,x-1,y) or opaque(form,x+1,y)) then paint(x,y,skinTint,130) end
  end end
  run(46,19,23,skinTint,220);run(47,19,23,skinTint,140)
 elseif name=='Тело' then
  local clothTint={170,178,190};local skinTint={210,172,157}
  for it in base:pixels() do if pc.rgbaA(it())>0 then
   local x,y,c=it.x,it.y,it()
   local skin=pc.rgbaR(c)>180 and pc.rgbaG(c)>120
   if opaque(form,x-1,y) or opaque(form,x+1,y) then paint(x,y,skin and skinTint or clothTint,skin and 140 or 110) end
  end end
  -- Follow the new collar, crotch and soles rather than the old leg positions.
  for it in base:pixels() do if pc.rgbaA(it())>0 then
   local x,y,c=it.x,it.y,it()
   local skin=pc.rgbaR(c)>180 and pc.rgbaG(c)>120
   if opaque(form,x,y+1) and not opaque(form,x-1,y) and not opaque(form,x+1,y) then
    paint(x,y,skin and skinTint or clothTint,140)
   elseif y<53 and opaque(form,x,y-1) then
    paint(x,y,skin and skinTint or clothTint,145)
   end
  end end
 else
  -- Only the colored iris immediately beneath the upper eyelid, not sclera.
  local irisTint={195,155,123}
  for it in base:pixels() do if pc.rgbaA(it())>0 then
   local c,x,y=it(),it.x,it.y
   local iris=pc.rgbaR(c)>pc.rgbaG(c)+30 and pc.rgbaG(c)>pc.rgbaB(c)+25
   local above=y>0 and base:getPixel(x,y-1) or 0
   local aboveIsIris=pc.rgbaA(above)>0 and pc.rgbaR(above)>pc.rgbaG(above)+30 and pc.rgbaG(above)>pc.rgbaB(above)+25
   if iris and not aboveIsIris then paint(x,y,irisTint,215) end
  end end
 end
 local layer=src:newLayer();layer.name='3 Тень';layer.parent=group
 src:newCel(layer,1,shadow,Point(0,0));layer.blendMode=BlendMode.MULTIPLY
 layer.opacity=64;layer.isVisible=true
 records[#records+1]={group=group,form=form,base=base,shadow=shadow,layer=layer}
end
local final=Image(src)
local stem=out..'/'..(app.params.stem or 'mira_base_shadows_48x96_v1')
final:saveAs(stem..'.png');src:saveAs(stem..'.aseprite')
local zoom=Image(final);zoom:resize(384,768);zoom:saveAs(stem..'_8x.png')
local board=Image(100,96,ColorMode.RGB);board:clear(C(203,211,216))
board:drawImage(before,Point(0,0));board:drawImage(final,Point(52,0))
board:resize(600,576);board:saveAs(stem..'_comparison_6x.png')
local report={width=48,height=96,folders=4,layersPerFolder=3,sourceUpdatedBase=true,eyesAboveHair=true,formAndBaseUnchanged=true,groups={}}
for _,r in ipairs(records) do
 local n=0
 for it in r.shadow:pixels() do if pc.rgbaA(it())>0 then
  assert(opaque(r.base,it.x,it.y),'Shadow outside its base');n=n+1
 end end
 assert(n>0,'Empty shadow layer')
 report.groups[#report.groups+1]={name=r.group.name,shadowPixels=n,mode='Multiply',opacity=64}
end
-- A zero multiplier recovers the user's drawing exactly; stronger values keep alpha.
for _,r in ipairs(records) do r.layer.opacity=0 end
local zero=Image(src)
for it in before:pixels() do assert(it()==zero:getPixel(it.x,it.y),'Zero shadow changed source') end
for _,r in ipairs(records) do r.layer.opacity=128 end
local strong=Image(src);local strongerChanged=0
for it in final:pixels() do
 assert(pc.rgbaA(it())==pc.rgbaA(strong:getPixel(it.x,it.y)))
 if it()~=strong:getPixel(it.x,it.y) then strongerChanged=strongerChanged+1 end
end
assert(strongerChanged>0)
for _,r in ipairs(records) do r.layer.opacity=64 end
local check=app.open(stem..'.aseprite');local reopened=Image(check)
assert(#check.layers==4 and check.layers[4].name=='Глаза')
for it in final:pixels() do assert(it()==reopened:getPixel(it.x,it.y)) end
for i,r in ipairs(records) do
 local g=check.layers[i];assert(g.name==r.group.name and #g.layers==3)
 assert(g.layers[3].blendMode==BlendMode.MULTIPLY and g.layers[3].opacity==64)
 for j,img in ipairs({r.form,r.base}) do local actual=full(g.layers[j]);for it in img:pixels() do assert(it()==actual:getPixel(it.x,it.y),'User base changed') end end
end
report.zeroShadowEqualsSource=true;report.strengthControlWorks=true;report.reopenEqualsPNG=true
report.status='DRAFT / visual and manual opacity approval pending'
local f=assert(io.open(stem..'_validation.json','w'));f:write(json.encode(report));f:close()
print(json.encode(report))
