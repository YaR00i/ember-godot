local root='C:/Users/novos/Projects/ember-godot/docs/art/characters/mira/drafts/'
local s=app.open(root..'mira_head_style_front.aseprite')
local pc=app.pixelColor
local function C(r,g,b) return pc.rgba(r,g,b,255) end
local function full(l)
 local i=Image(s.width,s.height,ColorMode.RGB);local c=l:cel(1)
 if c then i:drawImage(c.image,c.position) end
 return i
end
local original=Image(s);local snapshots={}
for _,g in ipairs(s.layers) do for _,l in ipairs(g.layers) do snapshots[l]=full(l) end end
local hair=s.layers[2];assert(hair.name=='Волосы')
local base=full(hair.layers[1]);local shade=Image(s.width,s.height,ColorMode.RGB)
local tone=C(238,187,98)
-- Only short edge and overlap accents. No highlight ribbons or contour recoloring.
local points={{10,16},{9,17},{9,18},{9,19},
 {20,16},{21,17},{21,18},{21,19},{21,20},{21,21},
 {16,18},{16,19},{16,20},
 {10,22},{10,23},{10,24},{10,25},
 {20,23},{19,24},{19,25},{19,26}}
for _,p in ipairs(points) do
 local x,y=p[1],p[2]
 if pc.rgbaA(base:getPixel(x,y))>0 then shade:drawPixel(x,y,tone) end
end
local l=s:newLayer();l.name='3 Тень';l.parent=hair;l.opacity=255;l.blendMode=BlendMode.NORMAL
s:newCel(l,1,shade,Point(0,0))
local final=Image(s);local changed=0
for it in original:pixels() do
 local v=final:getPixel(it.x,it.y)
 assert(pc.rgbaA(v)==pc.rgbaA(it()),'Silhouette changed')
 if v~=it() then
  changed=changed+1
  assert(pc.rgbaA(shade:getPixel(it.x,it.y))>0,'Changed outside hair shading')
 end
end
for src,img in pairs(snapshots) do
 local actual=full(src)
 for it in img:pixels() do assert(it()==actual:getPixel(it.x,it.y),'Original layer changed') end
end
local out=root..'front_volume_v1/'
s:saveAs(out..'mira_head_front_warmshadows_v4.aseprite');final:saveAs(out..'mira_head_front_warmshadows_v4.png')
local reopened=Image(app.open(out..'mira_head_front_warmshadows_v4.aseprite'))
for it in final:pixels() do assert(it()==reopened:getPixel(it.x,it.y),'Reopen mismatch') end
local board=Image(44,23,ColorMode.RGB);board:clear(C(203,211,216))
local crop=Rectangle(7,10,18,19)
board:drawImage(Image(original,crop),Point(2,2));board:drawImage(Image(final,crop),Point(24,2))
board:resize(528,276);board:saveAs(out..'comparison_warmshadows_v4_12x.png')
local report={canvas='32x64',changedPixels=changed,addedColors=1,sourceLayersUnchanged=true,silhouetteUnchanged=true,onlyHairShadowsChanged=true,reopenMatchesPNG=true}
local f=assert(io.open(out..'validation_warmshadows_v4.json','w'));f:write(json.encode(report));f:close()
print(json.encode(report))
