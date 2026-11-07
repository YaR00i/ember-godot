-- One approved authoring cleanup, not a procedural character generator.
local out='C:/Users/novos/Projects/ember-godot/docs/art/characters/mira/drafts/head_workflow_v1/'
local s=app.open(out..'mira_head_author_snapshot.aseprite')
local pc=app.pixelColor
local function C(r,g,b) return pc.rgba(r,g,b,255) end
local function full(l)
 local im=Image(s.width,s.height,ColorMode.RGB);local c=l:cel(1)
 if c then im:drawImage(c.image,c.position) end
 return im
end
local function on(im,x,y) return pc.rgbaA(im:getPixel(x,y))>0 end
local function union(g)
 local im=Image(s.width,s.height,ColorMode.RGB)
 for _,l in ipairs(g.layers) do if l.isVisible then im:drawImage(full(l)) end end
 return im
end
local function count(im)
 local n=0;for p in im:pixels() do if pc.rgbaA(p())>0 then n=n+1 end end
 return n
end
local before=Image(s)
assert(s.width==32 and s.height==64 and #s.frames==1 and #s.layers==5,'Unexpected authoring source structure')
local face,hair,eyes,globalShadow,globalLight=s.layers[1],s.layers[2],s.layers[3],s.layers[4],s.layers[5]
assert(face.name=='лицо' and hair.name=='Волосы' and eyes.name=='глаза')
assert(globalShadow.blendMode==BlendMode.MULTIPLY and globalLight.blendMode==BlendMode.HARD_LIGHT)
assert(globalShadow.opacity==255 and globalLight.opacity==255)
local shadow,light=full(globalShadow),full(globalLight)
local masks={face=union(face),hair=union(hair),eyes=union(eyes)}
local retained={
 {group='Лицо',name='2 Цвет основа',layer=face.layers[1]},
 {group='Лицо',name='1 Форма / лайн',layer=face.layers[2]},
 {group='Волосы',name='2 Цвет основа',layer=hair.layers[1]},
 {group='Волосы',name='1 Форма / лайн',layer=hair.layers[2]},
 {group='Глаза',name='Основа и ресницы',layer=eyes.layers[1]},
 {group='Глаза',name='Зрачки',layer=eyes.layers[2]},
 {group='Глаза',name='Брови',layer=eyes.layers[3]}
}
for _,r in ipairs(retained) do
 r.image=full(r.layer);r.opacity=r.layer.opacity;r.blend=r.layer.blendMode;r.visible=r.layer.isVisible
 local cel=r.layer:cel(1);r.position={cel.position.x,cel.position.y};r.celOpacity=cel.opacity;r.dimensions={cel.image.width,cel.image.height}
end
local skinShadow=face.layers[4];assert(skinShadow.name=='тень кожа' and skinShadow.blendMode==BlendMode.MULTIPLY)
local skin=full(skinShadow)
local split={face=Image(s.width,s.height,ColorMode.RGB),hair=Image(s.width,s.height,ColorMode.RGB)}
local splitLights={face=Image(s.width,s.height,ColorMode.RGB),hair=Image(s.width,s.height,ColorMode.RGB)}
local function owner(x,y)
 if on(masks.eyes,x,y) then return 'eyes' end
 if on(masks.hair,x,y) then return 'hair' end
 if on(masks.face,x,y) then return 'face' end
 error('Effect pixel outside all material shapes at '..x..','..y)
end
for _,pair in ipairs({{shadow,split},{light,splitLights}}) do
 for p in pair[1]:pixels() do if pc.rgbaA(p())>0 then
  local key=owner(p.x,p.y);assert(key~='eyes','Source effect reaches eyes; requires explicit handling')
  pair[2][key]:drawPixel(p.x,p.y,p())
 end end
end
local faceShadow=Image(skin)
for p in split.face:pixels() do if pc.rgbaA(p())>0 then
 assert(not on(faceShadow,p.x,p.y),'Two Multiply operations overlap; cannot simply merge')
 faceShadow:drawPixel(p.x,p.y,p())
end end
-- Remove only from the new working copy. Complete author source stays in snapshot.
local hiddenTest=face.layers[3];assert(not hiddenTest.isVisible)
s:deleteLayer(globalLight);s:deleteLayer(globalShadow)
s:deleteLayer(skinShadow);s:deleteLayer(hiddenTest)
face.name='Лицо';eyes.name='Глаза'
for _,r in ipairs(retained) do r.layer.name=r.name end
local function add(g,name,img,blend)
 local l=s:newLayer();l.parent=g;l.name=name;l.blendMode=blend;l.opacity=255
 if count(img)>0 then s:newCel(l,1,img,Point(0,0)) end
 return l
end
add(face,'3 Тень',faceShadow,BlendMode.MULTIPLY)
add(face,'4 Свет',splitLights.face,BlendMode.HARD_LIGHT)
add(hair,'3 Тень',split.hair,BlendMode.MULTIPLY)
add(hair,'4 Свет',splitLights.hair,BlendMode.HARD_LIGHT)
-- The fourth folder is an empty reserved authoring location, not an invented body.
local body=s:newGroup();body.name='Тело';body.stackIndex=1
local empty=Image(s.width,s.height,ColorMode.RGB)
add(body,'2 Цвет основа',empty,BlendMode.NORMAL)
add(body,'1 Форма / лайн',empty,BlendMode.NORMAL)
add(body,'3 Тень',empty,BlendMode.MULTIPLY)
add(body,'4 Свет',empty,BlendMode.HARD_LIGHT)
assert(#s.layers==4)
local after=Image(s);local mismatch=0
for p in before:pixels() do if p()~=after:getPixel(p.x,p.y) then mismatch=mismatch+1 end end
assert(mismatch==0,'Redistribution changed '..mismatch..' visible pixels')
for _,r in ipairs(retained) do
 local actual=full(r.layer)
 for p in r.image:pixels() do assert(p()==actual:getPixel(p.x,p.y),'Retained pixel data changed') end
 assert(r.layer.opacity==r.opacity and r.layer.blendMode==r.blend and r.layer.isVisible==r.visible)
 local cel=r.layer:cel(1);assert(cel.opacity==r.celOpacity and cel.position.x==r.position[1] and cel.position.y==r.position[2])
end
local working=out..'mira_head_front_layered_v1.aseprite'
s:saveAs(working)
before:saveAs(out..'before_native.png');after:saveAs(out..'mira_head_front_layered_v1.png')
local reopenedSprite=app.open(working);local reopened=Image(reopenedSprite)
for p in after:pixels() do assert(p()==reopened:getPixel(p.x,p.y),'Saved/reopened composite changed') end
local function find(gname,lname)
 for _,g in ipairs(reopenedSprite.layers) do if g.name==gname then
  for _,l in ipairs(g.layers) do if l.name==lname then return l end end
 end end
 error('Missing retained layer '..gname..'/'..lname)
end
for _,r in ipairs(retained) do
 local l=find(r.group,r.name);local actual=full(l)
 for p in r.image:pixels() do assert(p()==actual:getPixel(p.x,p.y),'Reopened layer data changed') end
 assert(l.opacity==r.opacity and l.blendMode==r.blend and l.isVisible==r.visible)
 local cel=l:cel(1);assert(cel.opacity==r.celOpacity and cel.position.x==r.position[1] and cel.position.y==r.position[2])
 assert(cel.image.width==r.dimensions[1] and cel.image.height==r.dimensions[2],'Reopened source cel dimensions changed')
end
local structure={}
local expectedGroups={'Тело','Лицо','Волосы','Глаза'}
for index,g in ipairs(reopenedSprite.layers) do
 assert(g.isGroup,'Loose root layer remains')
 assert(g.name==expectedGroups[index],'Wrong folder ordering')
 if index<4 then
  assert(#g.layers==4)
  assert(g.layers[1].name=='2 Цвет основа' and g.layers[2].name=='1 Форма / лайн' and g.layers[3].name=='3 Тень' and g.layers[4].name=='4 Свет')
  assert(g.layers[1].blendMode==BlendMode.NORMAL and g.layers[2].blendMode==BlendMode.NORMAL and g.layers[3].blendMode==BlendMode.MULTIPLY and g.layers[4].blendMode==BlendMode.HARD_LIGHT)
 end
 local entry={name=g.name,layers={}}
 for _,l in ipairs(g.layers) do
  entry.layers[#entry.layers+1]={name=l.name,opacity=l.opacity,blend=tostring(l.blendMode),pixels=count(full(l))}
 end
 structure[#structure+1]=entry
end
local toggles={}
for _,spec in ipairs({{'Волосы','3 Тень','hair'},{'Волосы','4 Свет','hair'},{'Лицо','3 Тень','face'}}) do
 local l=find(spec[1],spec[2]);l.isVisible=false
 local disabled=Image(reopenedSprite);local changed=0
 for p in reopened:pixels() do if p()~=disabled:getPixel(p.x,p.y) then
  changed=changed+1
  assert(owner(p.x,p.y)==spec[3],'Effect toggle changes another visible material')
  assert(pc.rgbaA(p())==pc.rgbaA(disabled:getPixel(p.x,p.y)),'Effect toggle changes silhouette')
 end end
 assert(changed>0,'Nonempty effect had no visible impact')
 l.isVisible=true
 local restored=Image(reopenedSprite)
 for p in reopened:pixels() do assert(p()==restored:getPixel(p.x,p.y),'Toggle restore changed output') end
 toggles[#toggles+1]={group=spec[1],layer=spec[2],affectedPixels=changed,onlyOwnMaterial=true,restoreExact=true}
end
-- Test every material effect mask against its own material occupancy.
for _,entry in ipairs({{faceShadow,masks.face},{split.hair,masks.hair},{splitLights.face,masks.face},{splitLights.hair,masks.hair}}) do
 for p in entry[1]:pixels() do if pc.rgbaA(p())>0 then assert(on(entry[2],p.x,p.y),'Effect mask spills beyond material') end end
end
local board=Image(44,23,ColorMode.RGB);board:clear(C(203,211,216))
local crop=Rectangle(7,10,18,19)
board:drawImage(Image(before,crop),Point(2,2));board:drawImage(Image(after,crop),Point(24,2))
board:resize(528,276);board:saveAs(out..'before_after_12x.png')
local head=Image(after,crop);head:resize(288,304);head:saveAs(out..'mira_head_16x.png')
local palette={}
for p in after:pixels() do if pc.rgbaA(p())>0 then
 local hex=string.format('#%02X%02X%02X',pc.rgbaR(p()),pc.rgbaG(p()),pc.rgbaB(p()))
 palette[hex]=(palette[hex] or 0)+1
end end
local report={canvas='32x64',frames=1,changedVisiblePixels=mismatch,retainedSourceLayers=7,retainedSourceLayersExact=true,reopenMatchesPNG=true,effectMasksContained=true,effectToggleChecks=toggles,rootFolders=4,sourceGlobalShadowPixels=count(shadow),hairShadowPixels=count(split.hair),faceTransferredShadowPixels=count(split.face),faceOriginalShadowPixels=count(skin),hairLightPixels=count(splitLights.hair),faceLightPixels=count(splitLights.face),structureBottomToTop=structure,renderedPalette=palette}
local f=assert(io.open(out..'validation.json','w'));f:write(json.encode(report));f:close()
print(json.encode(report))
