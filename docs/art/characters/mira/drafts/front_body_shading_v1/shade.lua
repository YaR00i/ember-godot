-- Native shading study on the user's actual FRONT body. No geometry generation.
local out='C:/Users/novos/Projects/ember-godot/docs/art/characters/mira/drafts/front_body_shading_v1/'
local s=app.open(out..'author_source_snapshot.aseprite')
local pc=app.pixelColor
local function C(r,g,b) return pc.rgba(r,g,b,255) end
local function full(l)
 local im=Image(s.width,s.height,ColorMode.RGB);local cel=l:cel(1)
 if cel then im:drawImage(cel.image,cel.position) end
 return im
end
local function on(im,x,y) return pc.rgbaA(im:getPixel(x,y))>0 end
local function nPixels(im)
 local n=0;for p in im:pixels() do if pc.rgbaA(p())>0 then n=n+1 end end;return n
end
assert(s.width==32 and s.height==64 and #s.frames==1)
local body=s.layers[2];assert(body.name=='Тело' and body.isVisible and #body.layers==2)
local line,base=body.layers[1],body.layers[2]
assert(line.name=='Каркас' and base.name=='Layer 2')
local originals={}
local function snapshot(l,path)
 local r={path=path,name=l.name,layer=l,opacity=l.opacity,blend=l.blendMode,visible=l.isVisible,image=full(l)}
 local c=l:cel(1)
 if c then r.celOpacity=c.opacity;r.position={c.position.x,c.position.y};r.size={c.image.width,c.image.height} end
 originals[#originals+1]=r
end
for _,l in ipairs(s.layers) do
 if l.isGroup then
  if l.name~='Тело' then
   for _,child in ipairs(l.layers) do snapshot(child,l.name) end
  end
 else snapshot(l,'') end
end
local original=Image(s)
body.isVisible=false;local headOnly=Image(s);body.isVisible=true
local originalBase,originalLine=full(base),full(line)
local bodyMask=Image(originalLine);bodyMask:drawImage(originalBase)
local suitBase=C(61,101,108);local suitLine=C(36,62,72)
for _,pair in ipairs({{base,suitBase},{line,suitLine}}) do
 local cel=pair[1]:cel(1);local img=Image(cel.image)
 for p in img:pixels() do if pc.rgbaA(p())>0 then p(pair[2]) end end
 cel.image=img
end
-- Put the visible contour above the base; occupancy is disjoint in this author source.
for p in originalLine:pixels() do if pc.rgbaA(p())>0 then assert(not on(originalBase,p.x,p.y),'Line overlaps base; needs separate ordering check') end end
base.stackIndex=1;line.stackIndex=2
base.name='2 Цвет основа';line.name='1 Форма / лайн'
local flat=Image(s)
local shadow=Image(32,64,ColorMode.RGB);local light=Image(32,64,ColorMode.RGB)
local shadowFilter=C(229,237,237);local lightFilter=C(136,141,142)
local function run(img,y,a,b,color)
 for x=a,b do if on(originalBase,x,y) and not on(headOnly,x,y) then img:drawPixel(x,y,color) end end
end
-- Short gentle turning accents, not continuous columns at every edge.
local shadows={{27,13,13},{27,17,17},{29,11,11},{29,19,19},
 {32,12,12},{32,18,18},{33,12,12},{33,18,18},
 {37,12,12},{37,18,18},{38,9,9},{38,21,21},
 {42,7,7},{42,23,23},{42,10,10},{42,20,20},
 {45,13,13},{45,17,17},{46,13,13},{46,17,17},
 {51,9,9},{51,21,21},{52,9,9},{52,21,21},
 {55,9,9},{55,21,21},{56,9,9},{56,21,21},{59,9,9},{59,21,21}}
for _,r in ipairs(shadows) do run(shadow,r[1],r[2],r[3],shadowFilter) end
local lights={{29,14,16},{35,14,16},{37,10,10},{37,20,20},
 {46,11,11},{46,19,19},{47,11,11},{47,19,19},{53,10,10},{53,20,20}}
for _,r in ipairs(lights) do run(light,r[1],r[2],r[3],lightFilter) end
local function add(name,img,blend)
 local l=s:newLayer();l.parent=body;l.name=name;l.opacity=255;l.blendMode=blend
 s:newCel(l,1,img,Point(0,0));return l
end
local sl=add('3 Тень',shadow,BlendMode.MULTIPLY)
local ll=add('4 Свет',light,BlendMode.HARD_LIGHT)
local final=Image(s)
local shadeChanged=0
for p in original:pixels() do
 local v=final:getPixel(p.x,p.y)
 assert(pc.rgbaA(p())==pc.rgbaA(v),'Silhouette changed')
 if on(headOnly,p.x,p.y) then assert(p()==v,'Head appearance changed') end
 if flat:getPixel(p.x,p.y)~=v then
  shadeChanged=shadeChanged+1
  assert(on(originalBase,p.x,p.y),'Shading is not on body base')
 end
end
for _,r in ipairs(originals) do
 local actual=full(r.layer)
 for p in r.image:pixels() do assert(p()==actual:getPixel(p.x,p.y),'Non-body source layer pixels changed') end
 assert(r.layer.opacity==r.opacity and r.layer.blendMode==r.blend and r.layer.isVisible==r.visible)
end
local newBase,newLine=full(base),full(line)
for _,pair in ipairs({{originalBase,newBase,suitBase},{originalLine,newLine,suitLine}}) do
 for p in pair[1]:pixels() do
  local v=pair[2]:getPixel(p.x,p.y)
  assert(pc.rgbaA(p())==pc.rgbaA(v),'Body layer geometry changed')
  if pc.rgbaA(p())>0 then assert(v==pair[3],'Unexpected base or line color') end
 end
end
local stem=out..'mira_front_body_shaded_32x64_v1'
s:saveAs(stem..'.aseprite');final:saveAs(stem..'.png');flat:saveAs(out..'flat_technical_base.png')
local check=app.open(stem..'.aseprite');local reopened=Image(check)
for p in final:pixels() do assert(p()==reopened:getPixel(p.x,p.y),'Save/reopen changed output') end
local function find(path,name)
 for _,l in ipairs(check.layers) do
  if path=='' and not l.isGroup and l.name==name then return l end
  if l.isGroup and l.name==path then for _,child in ipairs(l.layers) do if child.name==name then return child end end end
 end
 error('Missing retained layer '..path..'/'..name)
end
for _,r in ipairs(originals) do
 local l=find(r.path,r.name);local actual=full(l)
 for p in r.image:pixels() do assert(p()==actual:getPixel(p.x,p.y),'Reopened non-body pixels changed') end
 assert(l.opacity==r.opacity and l.blendMode==r.blend and l.isVisible==r.visible)
 if r.position then
  local cel=l:cel(1)
  assert(cel.position.x==r.position[1] and cel.position.y==r.position[2] and cel.opacity==r.celOpacity)
  assert(cel.image.width==r.size[1] and cel.image.height==r.size[2])
 end
end
local effects={}
for _,name in ipairs({'3 Тень','4 Свет'}) do
 local l=find('Тело',name);l.isVisible=false;local disabled=Image(check);local changed=0
 for p in final:pixels() do if p()~=disabled:getPixel(p.x,p.y) then
  changed=changed+1;assert(on(originalBase,p.x,p.y) and not on(headOnly,p.x,p.y),'Effect modifies head or non-body pixels')
 end end
 assert(changed>0);l.isVisible=true
 local restored=Image(check);for p in final:pixels() do assert(p()==restored:getPixel(p.x,p.y),'Effect restore differs') end
 effects[#effects+1]={layer=name,visiblePixels=changed,isolatedToBody=true,restoreExact=true}
end
local palette={}
for p in final:pixels() do if pc.rgbaA(p())>0 then
 local hex=string.format('#%02X%02X%02X',pc.rgbaR(p()),pc.rgbaG(p()),pc.rgbaB(p()))
 palette[hex]=(palette[hex] or 0)+1
end end
local board=Image(68,54,ColorMode.RGB);board:clear(C(203,211,216))
board:drawImage(Image(flat,Rectangle(0,9,32,54)),Point(1,0));board:drawImage(Image(final,Rectangle(0,9,32,54)),Point(35,0))
board:resize(544,432);board:saveAs(out..'flat_vs_shaded_8x.png')
local preview=Image(25,54,ColorMode.RGB);preview:clear(C(203,211,216))
preview:drawImage(Image(final,Rectangle(3,9,25,54)),Point(0,0));preview:resize(250,540)
preview:saveAs(out..'preview_10x.png')
local report={canvas='32x64',source='mira_head_style_front.aseprite 2026-09-13 22:06:58',bodyGroup='Тело',hiddenBodyTrialPreserved=true,bodyShapePreserved=true,headPixelsLayersModesPositionsUnchanged=true,basePixels=nPixels(originalBase),shadowPixels=nPixels(shadow),lightPixels=nPixels(light),changedShadingPixels=shadeChanged,baseColor='#3D656C',lineColor='#243E48',shadowFilter='#E5EDED',lightFilter='#888D8E',reopenMatchesPNG=true,effectToggleChecks=effects,renderedPalette=palette}
local f=assert(io.open(out..'validation.json','w'));f:write(json.encode(report));f:close()
print(json.encode(report))
