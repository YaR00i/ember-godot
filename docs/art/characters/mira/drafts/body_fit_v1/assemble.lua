-- Fit the accepted native head to the author's body. No anatomy generation.
local root='C:/Users/novos/Projects/ember-godot/docs/art/characters/mira/drafts/'
local out=root..'body_fit_v1/'
local pc=app.pixelColor
local function C(r,g,b) return pc.rgba(r,g,b,255) end
local function full(l,w,h)
 local im=Image(w,h,ColorMode.RGB);local cel=l:cel(1)
 if cel then im:drawImage(cel.image,cel.position) end
 return im
end
local sourceBody=app.open(root..'mira_ds_reference_32x64_v1_red.aseprite')
assert(sourceBody.width==32 and sourceBody.height==64 and #sourceBody.frames==1)
local userLayer=sourceBody.layers[1].layers[1]
assert(userLayer.name=='Layer 1' and userLayer.isVisible and userLayer.opacity==255)
local body=full(userLayer,32,64)
local bodyOffset=Point(3,0);local headOffset=Point(0,7)
local line=Image(32,64,ColorMode.RGB);local base=Image(32,64,ColorMode.RGB)
local oldLine=C(194,139,110);local oldBase=C(255,220,194)
local suitLine=C(36,62,72);local suitBase=C(61,101,108)
local bodyPixels=0
for p in body:pixels() do if pc.rgbaA(p())>0 then
 local x,y=p.x+bodyOffset.x,p.y+bodyOffset.y
 assert(x>=0 and x<32 and y>=0 and y<64,'Body does not fit canvas')
 local target
 if p()==oldLine then target=line elseif p()==oldBase then target=base else error('Unexpected author body color') end
 target:drawPixel(x,y,p()==oldLine and suitLine or suitBase)
 bodyPixels=bodyPixels+1
end end
sourceBody:close()
local s=app.open(root..'head_workflow_v1/mira_head_front_layered_v1.aseprite')
assert(s.width==32 and s.height==64 and #s.frames==1 and #s.layers==4)
local head=Image(s);local snapshots={}
for _,g in ipairs(s.layers) do if g.name~='Тело' then
 for _,l in ipairs(g.layers) do
  local cel=l:cel(1)
  local r={group=g.name,name=l.name,opacity=l.opacity,blend=l.blendMode,visible=l.isVisible}
  if cel then
   r.image=Image(cel.image);r.position={cel.position.x,cel.position.y};r.celOpacity=cel.opacity
   for p in cel.image:pixels() do if pc.rgbaA(p())>0 then
    local x,y=cel.position.x+p.x+headOffset.x,cel.position.y+p.y+headOffset.y
    assert(x>=0 and x<32 and y>=0 and y<64,'Visible head pixel would exceed canvas')
   end end
   cel.position=Point(cel.position.x+headOffset.x,cel.position.y+headOffset.y)
  end
  snapshots[#snapshots+1]=r
 end
end end
local bodyGroup=s.layers[1];assert(bodyGroup.name=='Тело' and #bodyGroup.layers==4)
assert(bodyGroup.layers[1].name=='2 Цвет основа' and bodyGroup.layers[2].name=='1 Форма / лайн')
for _,l in ipairs(bodyGroup.layers) do assert(#l.cels==0,'Head file already contains body pixels') end
s:newCel(bodyGroup.layers[1],1,base,Point(0,0))
s:newCel(bodyGroup.layers[2],1,line,Point(0,0))
local final=Image(s)
for p in head:pixels() do if pc.rgbaA(p())>0 then
 assert(p()==final:getPixel(p.x+headOffset.x,p.y+headOffset.y),'Head appearance changed at attachment')
end end
local merged=Image(base);merged:drawImage(line)
local counted=0
for p in merged:pixels() do
 local x,y=p.x-bodyOffset.x,p.y-bodyOffset.y
 local sourceOccupied=x>=0 and x<32 and y>=0 and y<64 and pc.rgbaA(body:getPixel(x,y))>0
 assert((pc.rgbaA(p())>0)==sourceOccupied,'Author body silhouette altered')
 if sourceOccupied then counted=counted+1 end
end
assert(counted==bodyPixels)
local x0,y0,x1,y1=32,64,-1,-1;local palette={}
for p in final:pixels() do if pc.rgbaA(p())>0 then
 x0=math.min(x0,p.x);y0=math.min(y0,p.y);x1=math.max(x1,p.x);y1=math.max(y1,p.y)
 palette[p()]=true
end end
assert(x0>=0 and y0>=0 and x1<32 and y1<64)
local working=out..'mira_head_body_flat_32x64_v1.aseprite'
s:saveAs(working);final:saveAs(out..'mira_head_body_flat_32x64_v1.png')
local reopenedSprite=app.open(working);local reopened=Image(reopenedSprite)
for p in final:pixels() do assert(p()==reopened:getPixel(p.x,p.y),'Save/reopen differs') end
for _,r in ipairs(snapshots) do
 local found
 for _,g in ipairs(reopenedSprite.layers) do if g.name==r.group then
  for _,l in ipairs(g.layers) do if l.name==r.name then found=l end end
 end end
 assert(found and found.opacity==r.opacity and found.blendMode==r.blend and found.isVisible==r.visible)
 local cel=found:cel(1)
 if r.image then
  assert(cel and cel.image.width==r.image.width and cel.image.height==r.image.height and cel.opacity==r.celOpacity)
  assert(cel.position.x==r.position[1]+headOffset.x and cel.position.y==r.position[2]+headOffset.y)
  for p in r.image:pixels() do assert(p()==cel.image:getPixel(p.x,p.y),'Head source pixels changed') end
 else assert(not cel) end
end
local preview=Image(32,64,ColorMode.RGB);preview:clear(C(203,211,216));preview:drawImage(final)
preview:resize(320,640);preview:saveAs(out..'preview_full_10x.png')
local close=Image(26,49,ColorMode.RGB);close:clear(C(203,211,216))
close:drawImage(Image(final,Rectangle(4,15,26,49)),Point(0,0));close:resize(260,490)
close:saveAs(out..'preview_crop_10x.png')
local colors=0;for _ in pairs(palette) do colors=colors+1 end
local report={canvas='32x64',frameCount=1,silhouetteBounds={x=x0,y=y0,width=x1-x0+1,height=y1-y0+1},bodyOffset={x=bodyOffset.x,y=bodyOffset.y},headOffset={x=headOffset.x,y=headOffset.y},authorBodyPixels=bodyPixels,bodySilhouetteUnchangedAfterTranslation=true,headLayersPixelsModesOpacityUnchanged=true,headCompositeUnchangedAfterTranslation=true,bodyShadowLightEmpty=true,renderedColors=colors,reopenMatchesPNG=true,suitBase='#3D656C',suitLine='#243E48'}
local f=assert(io.open(out..'validation.json','w'));f:write(json.encode(report));f:close()
print(json.encode(report))
