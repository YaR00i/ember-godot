-- Exactly four folders, two visible Normal layers each. No shading or masks.
local pc=app.pixelColor
local out=assert(app.params.out)
local src=app.open(assert(app.params.source))
assert(src.width==48 and src.height==96 and #src.frames==1)
local function full(layer)
 local img=Image(48,96,ColorMode.RGB);local c=layer:cel(1)
 if c then img:drawImage(c.image,c.position) end;return img
end
local function empty() return Image(48,96,ColorMode.RGB) end
local parts={body={form=empty(),base=empty()},face={form=empty(),base=empty()},hair={form=empty(),base=empty()},eyes={form=empty(),base=empty()}}
local function paste(dst,img)
 for it in img:pixels() do if pc.rgbaA(it())>0 then dst:drawPixel(it.x,it.y,it()) end end
end
-- Hair is one logical part; rendered over face/body, under eyes.
for _,index in ipairs({1,6}) do
 local g=src.layers[index];assert(g.isGroup and #g.layers==4)
 paste(parts.hair.form,full(g.layers[1]));paste(parts.hair.base,full(g.layers[2]))
end
local suit=src.layers[2]
paste(parts.body.form,full(suit.layers[1]));paste(parts.body.base,full(suit.layers[2]))
local skin=src.layers[3]
for i,key in ipairs({'form','base'}) do
 local img=full(skin.layers[i])
 for it in img:pixels() do if pc.rgbaA(it())>0 then
  local target=it.y<=47 and parts.face or parts.body
  target[key]:drawPixel(it.x,it.y,it())
 end end
end
local eyes=src.layers[4]
paste(parts.eyes.form,full(eyes.layers[1]));paste(parts.eyes.base,full(eyes.layers[2]))
-- Mouth is a facial mark, not an extra folder or extra layer.
local mouth=full(src.layers[5])
for it in mouth:pixels() do if pc.rgbaA(it())>0 then
 parts.face.form:drawPixel(it.x,it.y,it());parts.face.base:drawPixel(it.x,it.y,0)
end end
local function opaque(img,x,y) return pc.rgbaA(img:getPixel(x,y))>0 end
-- Resolve any overlap into the visible contour; flat fill must not duplicate it.
for _,p in pairs(parts) do for it in p.form:pixels() do if pc.rgbaA(it())>0 then p.base:drawPixel(it.x,it.y,0) end end end
local s=Sprite(48,96,ColorMode.RGB);s:deleteLayer(s.layers[1])
local order={{'Тело','body'},{'Лицо','face'},{'Волосы','hair'},{'Глаза','eyes'}}
local function add(group,name,img)
 local l=s:newLayer();l.name=name;l.parent=group
 s:newCel(l,1,img,Point(0,0));l.blendMode=BlendMode.NORMAL;l.opacity=255;l.isVisible=true;return l
end
for _,item in ipairs(order) do
 local g=s:newGroup();g.name=item[1]
 add(g,'1 Форма',parts[item[2]].form);add(g,'2 Цвет основа',parts[item[2]].base)
end
local final=Image(s)
local stem=out..'/mira_base_clean_48x96'
final:saveAs(stem..'.png');s:saveAs(stem..'.aseprite')
local zoom=Image(final);zoom:resize(384,768);zoom:saveAs(stem..'_8x.png')
local check=app.open(stem..'.aseprite');local saved=Image(check)
assert(#check.layers==4 and check.layers[4].name=='Глаза' and check.layers[3].name=='Волосы')
local report={width=48,height=96,folders=4,layersPerFolder=2,eyeFolderAboveHair=true,noShadingLayers=true,foldersTopToBottom={'Глаза','Волосы','Лицо','Тело'},groups={}}
local function count(img) local n=0;for it in img:pixels() do if pc.rgbaA(it())>0 then n=n+1 end end;return n end
for i,item in ipairs(order) do
 local g=check.layers[i];assert(g.name==item[1] and #g.layers==2)
 local p=parts[item[2]]
 for j,img in ipairs({p.form,p.base}) do
  local l=g.layers[j];assert(l.isVisible and l.blendMode==BlendMode.NORMAL and l.opacity==255)
  local actual=full(l);for it in img:pixels() do assert(it()==actual:getPixel(it.x,it.y)) end
 end
 for it in p.form:pixels() do assert(not (pc.rgbaA(it())>0 and opaque(p.base,it.x,it.y))) end
 report.groups[#report.groups+1]={name=g.name,formPixels=count(p.form),basePixels=count(p.base)}
end
for it in final:pixels() do assert(it()==saved:getPixel(it.x,it.y)) end
-- Every exposed eyelash/iris pixel is rendered from the top eye folder.
for _,img in ipairs({parts.eyes.form,parts.eyes.base}) do for it in img:pixels() do if pc.rgbaA(it())>0 then
 assert(final:getPixel(it.x,it.y)==it(),'Eye hidden by another part')
 for _,other in ipairs({parts.body,parts.face,parts.hair}) do
  assert(other.form:getPixel(it.x,it.y)~=it() and other.base:getPixel(it.x,it.y)~=it(),'Eye detail duplicated outside eyes')
 end
end end end
-- The colored iris pixels remain at the original eye-layer positions.
local oldIris=full(eyes.layers[2])
for it in oldIris:pixels() do assert(it()==parts.eyes.base:getPixel(it.x,it.y)) end
report.allIrisPixelsInEyes=true;report.irisPixels=count(parts.eyes.base);report.reopenEqualsPNG=true
local f=assert(io.open(stem..'_validation.json','w'));f:write(json.encode(report));f:close()
print(json.encode(report))
