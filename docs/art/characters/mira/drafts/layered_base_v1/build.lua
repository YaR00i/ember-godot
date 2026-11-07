-- Mira hair authoring template, scoped to the user-approved four roles.
-- Source geometry is read from current working layers, not old guides/shadows.
local pc=app.pixelColor
local out=assert(app.params.out)
local src=app.open(assert(app.params.source))
assert(src.width==48 and src.height==96 and #src.frames==1)
local function full(l)
 local c=assert(l:cel(1));local img=Image(48,96,ColorMode.RGB)
 img:drawImage(c.image,c.position);return img
end
local body,rearSource,frontSource=full(src.layers[2]),full(src.layers[1]),full(src.layers[3])
local function C(r,g,b,a) return pc.rgba(r,g,b,a or 255) end
local baseColor,edgeColor=C(242,197,145),C(137,96,75)
local screenColor,multiplyColor=C(255,226,177),C(181,143,119)
local function opaque(img,x,y)
 return x>=0 and x<48 and y>=0 and y<96 and pc.rgbaA(img:getPixel(x,y))>0
end
local function maskOf(img)
 local mask=Image(48,96,ColorMode.RGB)
 for it in img:pixels() do if pc.rgbaA(it())>0 then mask:drawPixel(it.x,it.y,C(255,255,255)) end end
 return mask
end
local rearMask,frontMask=maskOf(rearSource),maskOf(frontSource)
local s=Sprite(48,96,ColorMode.RGB)
s:deleteLayer(s.layers[1])
local groups={}
local function add(group,name,image,blend,opacity,visible)
 local l=s:newLayer();l.name=name;l.parent=group
 s:newCel(l,1,image,Point(0,0))
 l.blendMode=blend or BlendMode.NORMAL;l.opacity=opacity or 255
 l.isVisible=visible~=false
 return l
end
local function group(name,mask,reference,kind)
 local g=s:newGroup();g.name=name
 local flat,shadow,light=Image(48,96,ColorMode.RGB),Image(48,96,ColorMode.RGB),Image(48,96,ColorMode.RGB)
 for it in mask:pixels() do if pc.rgbaA(it())>0 then
  local x,y=it.x,it.y
  -- Preserve the current visible contour color, but remove baked rear shading.
  flat:drawPixel(x,y,reference:getPixel(x,y)==edgeColor and edgeColor or baseColor)
 end end
 local function paint(img,y,l,r,tint,strength)
  for x=l,r do if opaque(mask,x,y) then img:drawPixel(x,y,C(pc.rgbaR(tint),pc.rgbaG(tint),pc.rgbaB(tint),strength or 255)) end end
 end
 if kind=='rear' then
  -- Gentle volume behind the facing locks, with a narrow deeper overlap.
  for y=34,47 do paint(shadow,y,8,33,multiplyColor,110) end
  for y=36,43 do paint(shadow,y,12,12,multiplyColor,255);paint(shadow,y,30,30,multiplyColor,255) end
 else
  -- Rebuild small semantic masks; no opaque finished-shade pixels.
  for _,r in ipairs({{28,22,22},{29,22,22},{30,22,22},{31,21,22},{32,21,21},{33,21,21},{34,21,21},{35,21,22},{36,22,22},{37,22,23},{38,23,23},{39,21,22},{31,14,14},{32,14,14},{33,13,14},{34,13,13},{35,13,13},{36,14,14},{37,15,15},{38,15,15},{39,15,15},{40,15,15},{41,15,15},{42,15,15},{43,15,16},{44,15,16},{45,14,15},{46,14,14},{31,27,27},{32,27,27},{33,28,28},{34,29,29},{35,29,29},{36,28,29},{37,27,28},{38,27,27},{39,27,27},{40,27,27},{41,27,27},{42,27,27},{43,27,28}}) do paint(shadow,r[1],r[2],r[3],multiplyColor,180) end
  for _,r in ipairs({{28,18,20},{29,17,20},{30,16,19},{31,15,18},{32,15,17},{33,15,16},{33,18,19},{34,18,20},{35,19,20},{36,20,21},{37,21,21},{30,24,24},{31,24,25},{32,24,26},{33,25,26},{34,26,26},{36,13,13},{37,13,14},{38,13,14},{39,14,14},{42,14,14},{43,14,14},{44,14,14},{45,14,14},{36,29,29},{37,29,29},{38,28,29},{39,28,29},{40,28,28},{43,28,28},{44,28,28}}) do paint(light,r[1],r[2],r[3],screenColor,255) end
 end
 local form=add(g,'01 Форма · маска · скрыта',mask,BlendMode.NORMAL,255,false)
 local base=add(g,'02 Цвет основы · Normal',flat,BlendMode.NORMAL,255,true)
 local lighting=add(g,'03 Свет · Screen',light,BlendMode.SCREEN,64,true)
 local shading=add(g,'04 Тень · Multiply',shadow,BlendMode.MULTIPLY,72,true)
 -- Names denote roles; parameters remain real editable layer properties.
 local record={group=g,form=form,base=base,light=lighting,shadow=shading,mask=mask,flat=flat,kind=kind}
 groups[#groups+1]=record
 return record
end
group('01 Волосы сзади',rearMask,rearSource,'rear')
local b=s:newLayer();b.name='02 Тело и лицо · прежняя покраска';s:newCel(b,1,body,Point(0,0))
b.isEditable=false
group('03 Волосы спереди',frontMask,frontSource,'front')
local function effects(on)
 for _,g in ipairs(groups) do g.light.isVisible=on;g.shadow.isVisible=on end
end
local final=Image(s)
effects(false);local flatResult=Image(s);effects(true)
local stem=out..'/mira_layered_base_48x96_v1'
final:saveAs(stem..'.png');s:saveAs(stem..'.aseprite')
local zoom=Image(final);zoom:resize(384,768);zoom:saveAs(stem..'_8x.png')
flatResult:saveAs(out..'/mira_flat_48x96.png')
local board=Image(60,29,ColorMode.RGB);board:clear(C(119,115,122))
board:drawImage(Image(flatResult,Rectangle(7,23,29,29)),Point(0,0))
board:drawImage(Image(final,Rectangle(7,23,29,29)),Point(31,0))
board:resize(720,348);board:saveAs(out..'/flat_vs_layered_12x.png')
-- Parameter sweeps: geometry stays fixed; zero effect really is the flat base.
local function diff(a,b)
 local n=0;for it in a:pixels() do if it()~=b:getPixel(it.x,it.y) then n=n+1 end end;return n
end
local tests={}
for _,value in ipairs({0,32,128}) do
 for _,g in ipairs(groups) do g.light.opacity=value;g.shadow.opacity=value end
 local current=Image(s)
 for it in final:pixels() do assert(pc.rgbaA(it())==pc.rgbaA(current:getPixel(it.x,it.y)),'Opacity changed silhouette') end
 if value==0 then assert(diff(current,flatResult)==0,'Zero opacity not flat') end
 tests[#tests+1]={opacity=value,changedFromFlat=diff(current,flatResult)}
end
assert(tests[2].changedFromFlat>0 and tests[3].changedFromFlat>0)
for _,g in ipairs(groups) do g.light.opacity=64;g.shadow.opacity=72 end
-- Recolor without editing effect layers. Always restore the authored base.
local blue=C(80,140,190)
for _,g in ipairs(groups) do
 local recolor=Image(g.flat)
 for it in recolor:pixels() do if it()==baseColor then it(blue) end end
 g.base:cel(1).image=recolor
end
local recolored=Image(s);effects(false);local recoloredFlat=Image(s);effects(true)
assert(diff(recolored,recoloredFlat)>0,'Effects fail after base recolor')
for _,g in ipairs(groups) do g.base:cel(1).image=g.flat end
assert(diff(Image(s),final)==0,'Parameter checks changed final')
local check=app.open(stem..'.aseprite');assert(check.width==48 and check.height==96 and #check.layers==3)
assert(diff(Image(check),final)==0,'Reopened PNG mismatch')
local bodySaved=full(check.layers[2]);assert(diff(bodySaved,body)==0,'Body modified')
local report={width=48,height=96,sourceGeometry='current rear/front base layers only',bodyUnchanged=true,reopenEqualsPNG=true,opacityTests=tests,recolorEffectsWork=true,groups={}}
for i,index in ipairs({1,3}) do
 local savedGroup=check.layers[index];local original=groups[i]
 assert(savedGroup.isGroup and #savedGroup.layers==4)
 local layers=savedGroup.layers
 assert(not layers[1].isVisible and layers[2].blendMode==BlendMode.NORMAL)
 assert(layers[3].blendMode==BlendMode.SCREEN and layers[3].opacity==64)
 assert(layers[4].blendMode==BlendMode.MULTIPLY and layers[4].opacity==72)
 assert(diff(full(layers[1]),original.mask)==0,'Form mask changed')
 assert(diff(full(layers[2]),original.flat)==0,'Flat base changed')
 for _,l in ipairs({layers[2],layers[3],layers[4]}) do
  local img=full(l)
  for it in img:pixels() do if pc.rgbaA(it())>0 then assert(opaque(original.mask,it.x,it.y),'Pixel outside form') end end
 end
 report.groups[#report.groups+1]={name=savedGroup.name,roles=4,lightOpacity=64,shadowOpacity=72,clippedToForm=true}
end
-- The final silhouette is the union of current base geometry, not stale shading.
for it in final:pixels() do
 local expected=opaque(body,it.x,it.y) or opaque(rearMask,it.x,it.y) or opaque(frontMask,it.x,it.y)
 assert((pc.rgbaA(it())==255)==expected and (pc.rgbaA(it())==0 or pc.rgbaA(it())==255),'Invalid final alpha')
end
report.status='DRAFT / awaits visual and manual layer acceptance'
local f=assert(io.open(out..'/validation.json','w'));f:write(json.encode(report));f:close()
print(json.encode(report))
