-- Hand-placed clusters on the user's native head. No generative resampling.
local root='C:/Users/novos/Projects/ember-godot/docs/art/characters/mira/drafts/'
local s=app.open(root..'mira_head_style_front.aseprite')
local pc=app.pixelColor
local function C(r,g,b) return pc.rgba(r,g,b,255) end
local function full(l)
 local i=Image(s.width,s.height,ColorMode.RGB);local c=l:cel(1)
 if c then i:drawImage(c.image,c.position) end
 return i
end
local function on(i,x,y)
 return x>=0 and y>=0 and x<i.width and y<i.height and pc.rgbaA(i:getPixel(x,y))>0
end
local original=Image(s);local snapshots={}
for _,g in ipairs(s.layers) do
 for _,l in ipairs(g.layers) do snapshots[l]=full(l) end
end
local face=s.layers[1];local hair=s.layers[2];local eyes=s.layers[3]
assert(face.name=='лицо' and hair.name=='Волосы' and eyes.name=='глаза')
local faceBase=full(face.layers[1]);local faceLine=full(face.layers[2])
local hairBase=full(hair.layers[1]);local hairLine=full(hair.layers[2])
local function painter(mask)
 local img=Image(s.width,s.height,ColorMode.RGB)
 local function run(y,a,b,color)
  for x=a,b do if on(mask,x,y) then img:drawPixel(x,y,color) end end
 end
 return img,run
end
local hs,shadeHair=painter(hairBase)
local hl,lightHair=painter(hairBase)
local honey=C(231,180,124)
local blondeLight=C(255,225,178)
local cream=C(255,238,201)
-- Turning tones at the outer clumps and underside of the fringe, not dark columns.
for _,r in ipairs({{13,18,19},{14,19,19},{15,20,20},{16,20,20},{17,20,21},{18,21,21},{19,21,21},{20,21,21},{21,20,21},{22,20,20},{23,20,20},{24,19,19},{25,19,19},{26,19,19},{16,9,10},{17,9,9},{18,9,9},{19,9,9},{20,10,10},{21,9,9},{22,10,10},{23,10,10},{24,10,10},{25,10,10},{26,11,11},{27,10,10},{17,16,16},{18,16,16},{19,16,16},{20,16,16}}) do
 shadeHair(r[1],r[2],r[3],honey)
end
-- Broad curved light masses with only a few cream pixels at the front.
for _,r in ipairs({{12,14,16},{13,12,16},{14,11,14},{15,11,13},{16,10,12},{17,10,12},{18,10,11},{19,10,11},{20,10,10},{21,10,11},{22,10,11},{23,11,11},{24,11,11},{25,11,11},{15,15,15},{16,14,15},{17,14,15},{18,14,15},{19,15,15},{14,17,18},{15,18,19},{16,18,19},{17,19,19},{18,19,20},{19,20,20},{20,20,20},{21,20,20},{22,19,19},{23,19,19},{24,19,19}}) do
 lightHair(r[1],r[2],r[3],blondeLight)
end
for _,r in ipairs({{13,13,15},{14,12,13},{15,12,12},{16,11,11},{17,11,11},{16,15,15},{17,15,15},{15,18,18},{16,19,19}}) do
 lightHair(r[1],r[2],r[3],cream)
end
local fs,shadeFace=painter(faceBase)
local fl,lightFace=painter(faceBase)
local peach=C(250,204,175);local pale=C(255,232,212)
for _,r in ipairs({{18,12,13},{18,17,18},{19,12,12},{19,17,18},{20,12,12},{20,18,18},{21,12,12},{21,18,18},{22,12,12},{22,18,18},{23,13,13},{23,17,17},{24,14,16}}) do
 shadeFace(r[1],r[2],r[3],peach)
end
for _,r in ipairs({{20,14,16},{21,14,16},{22,13,17},{23,14,16}}) do
 lightFace(r[1],r[2],r[3],pale)
end
-- The user's jaw line stays in place; only soften its color so it is not a beard-like bar.
for it in faceLine:pixels() do
 if pc.rgbaA(it())>0 and it.y>=22 then fl:drawPixel(it.x,it.y,C(222,167,139)) end
end
local function add(g,name,img)
 local l=s:newLayer();l.name=name;l.parent=g;l.blendMode=BlendMode.NORMAL;l.opacity=255
 s:newCel(l,1,img,Point(0,0))
 return l
end
add(face,'3 Тень',fs);add(face,'4 Свет',fl)
add(hair,'3 Тень',hs);add(hair,'4 Свет',hl)
local final=Image(s);local changed=0;local palette={}
for it in original:pixels() do
 local v=final:getPixel(it.x,it.y)
 assert(pc.rgbaA(it())==pc.rgbaA(v),'Silhouette or transparency changed')
 if it()~=v then changed=changed+1 end
 if pc.rgbaA(v)>0 then palette[v]=true end
end
for l,img in pairs(snapshots) do
 local actual=full(l)
 for it in img:pixels() do assert(it()==actual:getPixel(it.x,it.y),'User source layer changed') end
end
-- Visible eye pixels must remain exactly the same.
for _,l in ipairs(eyes.layers) do
 local img=full(l)
 for it in img:pixels() do
  if pc.rgbaA(it())>0 then assert(original:getPixel(it.x,it.y)==final:getPixel(it.x,it.y),'Eyes changed') end
 end
end
local out=root..'front_volume_v1/'
s:saveAs(out..'mira_head_front_volume_v1.aseprite')
final:saveAs(out..'mira_head_front_volume_v1.png')
local check=app.open(out..'mira_head_front_volume_v1.aseprite');local reopened=Image(check)
for it in final:pixels() do assert(it()==reopened:getPixel(it.x,it.y),'Reopen mismatch') end
local crop=Rectangle(7,10,18,19)
local board=Image(44,23,ColorMode.RGB);board:clear(C(203,211,216))
board:drawImage(Image(original,crop),Point(2,2));board:drawImage(Image(final,crop),Point(24,2))
board:resize(528,276);board:saveAs(out..'comparison_12x.png')
local head=Image(final,crop);head:resize(216,228);head:saveAs(out..'head_12x.png')
local count=0;for _ in pairs(palette) do count=count+1 end
local report={canvas='32x64',changedPixels=changed,visibleColors=count,sourceLayersUnchanged=true,silhouetteUnchanged=true,eyesUnchanged=true,reopenMatchesPNG=true}
local f=assert(io.open(out..'validation.json','w'));f:write(json.encode(report));f:close()
print(json.encode(report))
