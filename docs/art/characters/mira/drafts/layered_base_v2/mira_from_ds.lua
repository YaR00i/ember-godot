-- Reference-derived study. Native DS pixels are retained/adapted; not a production asset.
local out=assert(app.params.out);local pc=app.pixelColor
local src=app.open(assert(app.params.source))
if src.colorMode~=ColorMode.RGB then app.sprite=src;app.command.ChangePixelFormat{format='rgb'} end
local original=Image(src)
local function C(r,g,b) return pc.rgba(r,g,b,255) end
local palette={teal=C(44,104,117),edge=C(23,36,43),gold=C(235,166,67),leather=C(117,77,49),hair=C(248,205,150),hairEdge=C(171,119,80),skin=C(255,220,194),skinEdge=C(194,139,110),blouse=C(255,239,216),eye=C(250,170,46),lash=C(63,37,31),cape=C(36,77,88)}
local function blank() return Image(32,64,ColorMode.RGB) end
local function has(img,x,y) return x>=0 and x<32 and y>=0 and y<64 and pc.rgbaA(img:getPixel(x,y))>0 end
local parts={body={form=blank(),base=blank()},hair={form=blank(),base=blank()},face={form=blank(),base=blank()},eyes={form=blank(),base=blank()}}
local function put(part,x,y,color,isForm)
 local p=parts[part];p.form:drawPixel(x,y,0);p.base:drawPixel(x,y,0)
 local target=isForm and p.form or p.base
 target:drawPixel(x,y,color)
end
local function run(part,y,a,b,color,isForm) for x=a,b do put(part,x+1,y+10,color,isForm) end end
-- New back cape painted below the borrowed/adapted body. Source pose is unchanged.
local cape=blank()
for _,r in ipairs({{26,19,21},{27,19,22},{28,19,23},{29,19,24},{30,19,24},{31,19,25},{32,19,25},{33,19,26},{34,19,26},{35,19,27},{36,19,27},{37,19,27},{38,19,27},{39,20,27},{40,21,26},{41,22,26},{42,23,25},{43,24,25}}) do
 for x=r[2],r[3] do cape:drawPixel(x+1,r[1]+10,palette.cape) end
end
for it in cape:pixels() do if pc.rgbaA(it())>0 then
 local x,y=it.x,it.y;local edge=not has(cape,x-1,y) or not has(cape,x+1,y) or not has(cape,x,y-1) or not has(cape,x,y+1)
 put('body',x,y,edge and palette.gold or palette.cape,edge)
end end
local function rgb(c,r,g,b) return pc.rgbaR(c)==r and pc.rgbaG(c)==g and pc.rgbaB(c)==b end
for it in original:pixels() do if pc.rgbaA(it())>0 then
 local c,x,y=it(),it.x,it.y;local r,g,b=pc.rgbaR(c),pc.rgbaG(c),pc.rgbaB(c)
 local part,color,isForm='body',palette.teal,false
 local dark=rgb(c,23,7,7)
 local violet=rgb(c,123,109,127) or rgb(c,188,163,185) or rgb(c,238,205,195)
 local ivory=r>=250 and g>=230 and b>=220 or rgb(c,255,251,239)
 local skin=rgb(c,242,188,162) or rgb(c,255,233,225) or rgb(c,255,82,80) or rgb(c,138,67,33) or rgb(c,181,109,75)
 local blue=b>r+20 and b>g
 if y<=23 and (violet or ivory) then
  part='hair';color=rgb(c,123,109,127) and palette.hairEdge or palette.hair;isForm=rgb(c,123,109,127)
 elseif y>=16 and y<=21 and skin then
  part='face';color=(r<200) and palette.skinEdge or palette.skin;isForm=r<160
 elseif blue and y>=16 and y<=18 then
  part='eyes';color=palette.eye
 elseif blue then color=palette.gold
 elseif dark then color=palette.edge;isForm=true
 elseif skin then color=r<200 and palette.skinEdge or palette.skin;isForm=r<160
 elseif violet or ivory then color=palette.blouse
 elseif rgb(c,223,124,66) or rgb(c,255,194,106) then color=palette.gold
 elseif rgb(c,117,55,32) or rgb(c,65,38,29) or rgb(c,120,83,71) or rgb(c,92,60,50) then color=palette.leather;isForm=rgb(c,65,38,29)
 else color=(x>=15 and y>=25 and y<=39) and palette.cape or palette.teal end
 if y>=32 and y<=33 and x>=20 and skin then part='body';color=palette.blouse;isForm=false end
 if y>=47 then
  color=dark and palette.edge or (y==47 and palette.gold or palette.leather)
  isForm=dark
 elseif y>=43 and y<=46 and skin then color=palette.edge;isForm=false end
 put(part,x+1,y+10,color,isForm)
end end
-- Eyelids and irises follow DS positions, not the rejected head reconstruction.
for _,p in ipairs({{7,16},{10,16},{11,16},{12,16}}) do put('eyes',p[1]+1,p[2]+10,palette.lash,true) end
for _,x in ipairs({7,11}) do
 put('eyes',x+1,27,palette.eye,false);put('eyes',x+1,28,palette.eye,false)
end
put('eyes',13,28,palette.eye,false) -- no separate white glint
-- Front blonde locks, modest and downwards; no side-starting braid.
for y=19,24 do run('hair',y,6,6,palette.hair) end
for y=19,25 do run('hair',y,15,15,palette.hair) end
run('hair',25,7,7,palette.hair)
-- Mira's small ivory collar, shoulder cape, gold clasp and short pale sleeves.
run('body',23,10,13,palette.blouse)
run('body',24,9,14,palette.cape)
run('body',25,9,10,palette.gold);run('body',25,14,15,palette.gold)
run('body',25,12,12,palette.gold)
run('body',26,10,12,palette.blouse)
run('body',27,11,12,palette.blouse)
-- Replace the blue hat jewel with amber; the hat retains the DS shape guide.
for _,p in ipairs({{18,11},{19,11},{18,12},{19,12}}) do run('body',p[2],p[1],p[1],palette.gold) end
local s=Sprite(32,64,ColorMode.RGB);s:deleteLayer(s.layers[1])
local order={{'Тело','body'},{'Лицо','face'},{'Волосы','hair'},{'Глаза','eyes'}}
for _,item in ipairs(order) do local group=s:newGroup();group.name=item[1]
 for j,role in ipairs({'form','base'}) do local l=s:newLayer();l.name=j==1 and '1 Форма' or '2 Цвет основа';l.parent=group
  l.blendMode=BlendMode.NORMAL;l.opacity=255;s:newCel(l,1,parts[item[2]][role],Point(0,0))
 end
end
local final=Image(s);local stem=out..'/mira_ds_reference_32x64_v1'
s:saveAs(stem..'.aseprite');final:saveAs(stem..'.png')
local zoom=Image(final);zoom:resize(256,512);zoom:saveAs(stem..'_8x.png')
local board=Image(76,64,ColorMode.RGB);board:clear(C(203,211,216))
board:drawImage(original,Point(5,10));board:drawImage(final,Point(42,0))
board:resize(608,512);board:saveAs(stem..'_comparison_8x.png')
local check=app.open(stem..'.aseprite');local reopened=Image(check)
assert(check.width==32 and check.height==64 and #check.layers==4)
for it in final:pixels() do assert(it()==reopened:getPixel(it.x,it.y));local a=pc.rgbaA(it());assert(a==0 or a==255) end
for _,p in pairs(parts) do for it in p.form:pixels() do assert(not(has(p.form,it.x,it.y) and has(p.base,it.x,it.y))) end end
print('PASS 32x64; four groups/two layers; binary alpha; reopen equals PNG. REFERENCE-DERIVED STUDY ONLY.')
