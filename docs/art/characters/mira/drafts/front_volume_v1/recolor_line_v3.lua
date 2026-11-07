local out='C:/Users/novos/Projects/ember-godot/docs/art/characters/mira/drafts/front_volume_v1/'
local s=app.open(out..'mira_head_front_edges_v2.aseprite')
local pc=app.pixelColor
local function C(r,g,b) return pc.rgba(r,g,b,255) end
local function full(l)
 local im=Image(s.width,s.height,ColorMode.RGB);local c=l:cel(1)
 if c then im:drawImage(c.image,c.position) end
 return im
end
local original=Image(s);local snapshots={}
for _,g in ipairs(s.layers) do for _,l in ipairs(g.layers) do snapshots[l]=full(l) end end
local hair=s.layers[2];assert(hair.name=='Волосы')
local line=hair.layers[2];assert(line.name=='Лайн')
local originalLine=full(line)
local old=C(171,119,80);local warm=C(214,148,64)
local changedLine=0
for _,cel in ipairs(line.cels) do
 local img=Image(cel.image)
 for p in img:pixels() do
  if p()==old then p(warm);changedLine=changedLine+1 end
 end
 cel.image=img
end
assert(changedLine>0,'Original line color not found')
local final=Image(s);local changedVisible=0
for p in original:pixels() do
 local v=final:getPixel(p.x,p.y)
 assert(pc.rgbaA(v)==pc.rgbaA(p()),'Silhouette changed')
 if p()~=v then
  changedVisible=changedVisible+1
  assert(originalLine:getPixel(p.x,p.y)==old and v==warm,'Changed beyond hair line color')
 end
end
for l,img in pairs(snapshots) do
 local actual=full(l)
 for p in img:pixels() do
  local expected=(l.name=='Лайн' and p()==old) and warm or p()
  assert(actual:getPixel(p.x,p.y)==expected,'Unexpected layer edit')
 end
end
s:saveAs(out..'mira_head_front_goldline_v3.aseprite');final:saveAs(out..'mira_head_front_goldline_v3.png')
local reopened=Image(app.open(out..'mira_head_front_goldline_v3.aseprite'))
for p in final:pixels() do assert(p()==reopened:getPixel(p.x,p.y),'Reopen mismatch') end
local board=Image(44,23,ColorMode.RGB);board:clear(C(203,211,216))
local crop=Rectangle(7,10,18,19)
board:drawImage(Image(original,crop),Point(2,2));board:drawImage(Image(final,crop),Point(24,2))
board:resize(528,276);board:saveAs(out..'comparison_goldline_v3_12x.png')
local report={canvas='32x64',lineColor='#D69440',changedLinePixels=changedLine,changedVisiblePixels=changedVisible,onlyHairLineColorChanged=true,silhouetteUnchanged=true,reopenMatchesPNG=true}
local f=assert(io.open(out..'validation_goldline_v3.json','w'));f:write(json.encode(report));f:close()
print(json.encode(report))
