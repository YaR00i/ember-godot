-- Add the underside behind Mira's head; preserve the lowered front hat and all source cels.
local root='C:/Users/novos/Projects/ember-godot/docs/art/characters/mira/drafts/'
local s=app.open(root..'costume_hat_v1/mira_costume_hat_32x64_down3.aseprite')
local original=Image(s)
local source={}
local function remember(ls)
 for _,l in ipairs(ls) do if l.isGroup then remember(l.layers) else
  for _,cel in ipairs(l.cels) do table.insert(source,{c=cel,im=Image(cel.image),x=cel.position.x,y=cel.position.y}) end
 end end
end
remember(s.layers)
local face
for _,l in ipairs(s.layers) do if l.name=='лицо' or l.name=='Лицо' then face=l end end
assert(face and face.isGroup)
local faceIndex=face.stackIndex
local function rgb(h) return app.pixelColor.rgba(tonumber(h:sub(1,2),16),tonumber(h:sub(3,4),16),tonumber(h:sub(5,6),16),255) end
local base=Image(32,64,ColorMode.RGB)
local line=Image(32,64,ColorMode.RGB)
local shade=Image(32,64,ColorMode.RGB)
local fill=rgb('1D3442');local edge=rgb('182A35');local filter=rgb('BECBD1')
-- An oblique oval, mostly hidden by the head. Only its two side arcs remain visible.
local rows={{13,3,11},{14,3,15},{15,4,22},{16,5,25},{17,6,27},{18,7,28},{19,8,28},{20,12,27},{21,18,26},{22,22,25},{23,24,24}}
local mask={}
for _,r in ipairs(rows) do for x=r[2],r[3] do mask[x..','..r[1]]=true;base:drawPixel(x,r[1],fill) end end
for _,r in ipairs(rows) do for x=r[2],r[3] do local y=r[1]
 if not mask[(x-1)..','..y] or not mask[(x+1)..','..y] or not mask[x..','..(y+1)] then line:drawPixel(x,y,edge) end
end end
for _,p in ipairs({{5,15},{6,16},{7,17},{8,18},{25,19},{26,19},{25,20},{24,21}}) do
 if mask[p[1]..','..p[2]] and line:getPixel(p[1],p[2])==0 then shade:drawPixel(p[1],p[2],filter) end
end
local group=s:newGroup();group.name='Шляпа · задние поля';group.stackIndex=faceIndex
assert(group.stackIndex<face.stackIndex,'Rear brim must be behind face')
local function add(name,im,mode,opacity)
 local l=s:newLayer();l.parent=group;l.name=name;l.blendMode=mode;l.opacity=opacity;s:newCel(l,1,im,Point(0,0))
end
add('2 Цвет основа',base,BlendMode.NORMAL,255)
add('1 Форма / лайн',line,BlendMode.NORMAL,255)
add('3 Тень',shade,BlendMode.MULTIPLY,110)
for _,v in ipairs(source) do
 assert(v.c.position.x==v.x and v.c.position.y==v.y)
 for p in v.im:pixels() do assert(p()==v.c.image:getPixel(p.x,p.y),'Existing cel changed') end
end
local final=Image(s)
for y=24,63 do for x=0,31 do assert(original:getPixel(x,y)==final:getPixel(x,y),'Costume changed') end end
-- Rear pixels may appear only where the previous character had no visible pixel.
for p in final:pixels() do if p()~=original:getPixel(p.x,p.y) then
 assert(app.pixelColor.rgbaA(original:getPixel(p.x,p.y))==0,'Rear fields painted over head/front hat')
end end
group.isVisible=false;local off=Image(s);group.isVisible=true
for p in original:pixels() do assert(p()==off:getPixel(p.x,p.y),'Toggle does not restore lowered hat source') end
local out=root..'costume_hat_back_v1/'
s:saveAs(out..'mira_hat_rear_brim_32x64_v1.aseprite')
final:saveAs(out..'mira_hat_rear_brim_32x64_v1.png')
local zoom=Image(final);zoom:resize(320,640);zoom:saveAs(out..'preview_10x.png')
local compare=Image(68,64,ColorMode.RGB);compare:drawImage(original,Point(0,0));compare:drawImage(final,Point(36,0))
compare:resize(544,512);compare:saveAs(out..'before_after_8x.png')
local reopened=app.open(out..'mira_hat_rear_brim_32x64_v1.aseprite');local check=Image(reopened)
for p in final:pixels() do assert(p()==check:getPixel(p.x,p.y),'Save/reopen mismatch') end
print('PASS: source cels preserved; rear brim below face/hair; existing visible pixels unchanged; toggle exact; save/reopen exact; native 32x64.')
