-- Native finishing study of the user's latest hat/cape construction, not AI downscaling.
local root='C:/Users/novos/Projects/ember-godot/docs/art/characters/mira/drafts/'
local s=app.open(root..'costume_hat_v1/mira_hat_original_lowered_fold_v2.aseprite')
assert(s.width==32 and s.height==64)
local original=Image(s)
local body,hat
for _,g in ipairs(s.layers) do if g.name=='Тело' then body=g elseif g.name=='Шляпа' then hat=g end end
assert(body and hat)
local userShape
for _,l in ipairs(hat.layers) do if l.name=='1 форма' then userShape=l end end
assert(userShape and userShape:cel(1),'User construction missing')
local construction=Image(32,64,ColorMode.RGB)
construction:drawImage(userShape:cel(1).image,userShape:cel(1).position)
local preserved={}
local function remember(ls)
 for _,l in ipairs(ls) do if l.isGroup then remember(l.layers) else
  if l~=userShape and not l.name:find('Наряд',1,true) then
   for _,c in ipairs(l.cels) do table.insert(preserved,{c=c,im=Image(c.image),x=c.position.x,y=c.position.y}) end
  end
 end end
end
remember(s.layers)
local function rgb(h) return app.pixelColor.rgba(tonumber(h:sub(1,2),16),tonumber(h:sub(3,4),16),tonumber(h:sub(5,6),16),255) end
local C={cloth=rgb('286878'),edge=rgb('224854'),rear=rgb('224B59'),rearEdge=rgb('1B3B46'),cream=rgb('FFF0D9'),creamEdge=rgb('CAA584'),leather=rgb('8B593B'),leatherEdge=rgb('61432F'),belt=rgb('A37043'),sock=rgb('39444C'),gold=rgb('EEB34D'),amber=rgb('F69820'),inside=rgb('1D3442')}
local function empty() return Image(32,64,ColorMode.RGB) end
local b,line,shadow,light=empty(),empty(),empty(),empty()
local rearB,rearL=empty(),empty()
local hatB,hatL,hatS,hatH=empty(),empty(),empty(),empty()
local function span(im,y,a,z,col) for x=a,z do im:drawPixel(x,y,col) end end
local function patch(rows,col,edge,base,l)
 base=base or b;l=l or line
 local mask={}
 for _,r in ipairs(rows) do for x=r[2],r[3] do
  mask[x..','..r[1]]=true;base:drawPixel(x,r[1],col);l:drawPixel(x,r[1],0)
 end end
 -- No automatic box outline: short side edges only, horizontal edges are authored separately.
 for _,r in ipairs(rows) do for x=r[2],r[3] do local y=r[1]
  if not mask[(x-1)..','..y] or not mask[(x+1)..','..y] then l:drawPixel(x,y,edge) end
 end end
end
local function mirror(rows) local a={};for _,r in ipairs(rows) do table.insert(a,{r[1],30-r[3],30-r[2]}) end;return a end
-- Rear cape is separated from the sleeves, keeping both hands readable.
local tails={{31,9,11},{32,9,11},{33,8,11},{34,8,11},{35,8,11},{36,7,11},{37,7,11},{38,7,11},{39,6,11},{40,6,11},{41,6,11},{42,5,11},{43,5,11},{44,5,11},{45,4,10},{46,4,10},{47,5,9},{48,6,8},{49,7,7}}
patch(tails,C.rear,C.rearEdge,rearB,rearL);patch(mirror(tails),C.rear,C.rearEdge,rearB,rearL)
for _,p in ipairs({{5,43},{5,44},{5,45},{5,46},{6,47},{7,48}}) do rearL:drawPixel(p[1],p[2],C.gold);rearL:drawPixel(30-p[1],p[2],C.gold) end
-- Soft blouse and rounded puff sleeves, following the existing anatomy.
patch({{26,13,17},{27,12,18},{28,11,19},{29,11,19},{30,11,19},{31,11,19},{32,12,18},{33,12,18},{34,12,18},{35,12,18},{36,12,18},{37,12,18},{38,11,19}},C.cream,C.creamEdge)
local sleeves={{29,8,11},{30,8,11},{31,7,10},{32,7,10},{33,6,10},{34,6,10},{35,6,10},{36,5,9},{37,5,9},{38,5,9},{39,6,9},{40,6,8}}
patch(sleeves,C.cream,C.creamEdge);patch(mirror(sleeves),C.cream,C.creamEdge)
-- A few underside folds, not a contour around every sleeve segment.
span(line,39,7,8,C.creamEdge);span(line,39,22,23,C.creamEdge)
for _,a in ipairs({6,22}) do span(b,40,a,a+2,C.leather);span(line,40,a,a+2,0);line:drawPixel(a+1,40,C.gold);span(b,41,a,a+2,C.cream);span(line,41,a,a+2,C.creamEdge) end
-- The fitted waist remains narrow; straps and two belts read as leather, not armor.
for y=31,34 do line:drawPixel(11,y,C.leatherEdge);line:drawPixel(19,y,C.leatherEdge) end
for y=34,37 do span(b,y,12,18,C.leather);span(line,y,12,18,0) end
span(b,35,11,19,C.belt);span(line,35,11,19,0)
span(line,36,11,19,C.leatherEdge)
line:drawPixel(16,35,C.gold);line:drawPixel(17,35,C.gold);line:drawPixel(16,36,C.gold);line:drawPixel(17,36,C.leatherEdge)
-- Broad, restrained skirt folds, with a staggered curved hem and ivory underskirt.
patch({{38,11,19},{39,10,20},{40,10,21},{41,9,21},{42,8,22},{43,8,22},{44,7,23},{45,7,23},{46,8,22}},C.cloth,C.edge)
span(line,38,11,13,C.leatherEdge);span(b,39,12,16,C.belt);span(line,39,15,18,C.leatherEdge);span(line,40,18,20,C.leatherEdge)
line:drawPixel(12,38,C.gold)
span(line,44,8,11,C.gold);span(line,45,12,19,C.gold);span(line,44,20,22,C.gold)
span(b,45,8,11,C.cream);span(line,45,8,11,0);span(b,45,20,22,C.cream);span(line,45,20,22,0)
span(b,46,8,22,C.cream);span(line,46,8,22,0)
span(b,47,10,12,C.cream);span(b,47,15,17,C.cream);span(b,47,20,21,C.cream)
line:drawPixel(9,46,C.creamEdge);line:drawPixel(14,46,C.creamEdge);line:drawPixel(19,46,C.creamEdge)
line:drawPixel(16,43,C.gold);line:drawPixel(15,44,C.gold);line:drawPixel(17,44,C.gold)
-- Rounded pouch, a single bright clasp, no rectangular interior stroke.
patch({{38,20,21},{39,19,22},{40,19,22},{41,19,22},{42,20,21}},C.leather,C.leatherEdge)
line:drawPixel(21,40,C.gold);line:drawPixel(20,39,C.leatherEdge)
-- Clean stockings: no gray smudge or square shin highlight. Compact tall boots.
for _,a in ipairs({8,19}) do
 local rows={};for y=49,53 do
  local x1=(a==8 and y==49) and 9 or ((a==19) and 18 or a)
  local x2=(a==8) and 12 or ((y==49) and 21 or 22)
  table.insert(rows,{y,x1,x2})
 end
 patch(rows,C.sock,C.sock)
 local boots={};for y=54,60 do table.insert(boots,{y,a,a+3}) end
 patch(boots,C.leather,C.leatherEdge)
 span(b,54,a,a+3,C.belt);span(line,54,a,a+3,0)
 line:drawPixel(a+1,55,C.gold);line:drawPixel(a+2,55,C.leatherEdge)
 span(line,60,a,a+3,C.leatherEdge)
end
-- Preserve the user's cape construction, discretize only its soft brush boundary.
local capeMask={}
for p in construction:pixels() do local x,y=p.x,p.y;local v=p()
 if y>=24 and y<=34 and app.pixelColor.rgbaA(v)>=128 then
  local isCollar=app.pixelColor.rgbaR(v)>200
  b:drawPixel(x,y,isCollar and C.cream or C.cloth);line:drawPixel(x,y,0)
  if not isCollar then capeMask[x..','..y]=true end
 end
end
-- The inner opening is a sweeping gold edge; keep outer fabric mostly unoutlined.
for y=28,33 do
 local lx,rx
 for x=5,14 do if capeMask[x..','..y] then lx=x end end
 for x=25,16,-1 do if capeMask[x..','..y] then rx=x end end
 if lx then line:drawPixel(lx,y,C.gold) end
 if rx then line:drawPixel(rx,y,C.gold) end
end
-- Canonical gold clasp and amber diamond, small enough not to dominate the blouse.
line:drawPixel(15,28,C.gold);line:drawPixel(15,29,C.gold)
line:drawPixel(14,30,C.gold);line:drawPixel(15,30,C.amber);line:drawPixel(16,30,C.gold);line:drawPixel(15,31,C.amber)
local function effect(im,base,l,x,y,col)
 if app.pixelColor.rgbaA(base:getPixel(x,y))>0 and l:getPixel(x,y)==0 then im:drawPixel(x,y,col) end
end
local warm=rgb('E2CBB0');local cool=rgb('BED0D5');local highlight=rgb('96998F')
for _,p in ipairs({{7,34},{7,35},{6,36},{6,37},{7,38},{8,38},{23,34},{23,35},{24,36},{24,37},{22,38},{23,38},{12,32},{18,32},{12,33},{18,33},{13,37},{18,37},{20,41},{9,56},{9,57},{20,56},{20,57}}) do effect(shadow,b,line,p[1],p[2],warm) end
for _,p in ipairs({{9,28},{10,28},{11,29},{10,30},{9,31},{8,32},{21,28},{20,28},{19,29},{20,30},{21,31},{22,32},{12,40},{12,41},{11,42},{11,43},{19,41},{19,42},{20,43},{17,42},{17,43}}) do effect(shadow,b,line,p[1],p[2],cool) end
for _,p in ipairs({{8,35},{9,35},{8,36},{21,35},{22,35},{22,36},{14,32},{14,40},{14,41},{15,41},{18,42},{10,57},{21,57},{10,27},{20,27}}) do effect(light,b,line,p[1],p[2],highlight) end
-- Exact opaque user hat outline, with consistent colors and small front-volume clusters.
local hatMask={};local brown=app.pixelColor.rgba(63,37,31,255)
for p in construction:pixels() do if p.y<=19 and app.pixelColor.rgbaA(p())>0 then
 hatMask[p.x..','..p.y]=true
 hatB:drawPixel(p.x,p.y,p()==brown and C.belt or (p.y>=12 and C.inside or C.cloth))
end end
for _,r in ipairs({{12,5,14},{13,2,17},{14,8,21},{15,17,23},{16,22,25},{17,24,26},{18,27,28},{19,29,29}}) do for x=r[2],r[3] do
 if hatMask[x..','..r[1]] and construction:getPixel(x,r[1])~=brown then hatB:drawPixel(x,r[1],C.cloth) end
end end
for p in hatB:pixels() do if app.pixelColor.rgbaA(p())>0 then local x,y=p.x,p.y
 if not hatMask[(x-1)..','..y] or not hatMask[(x+1)..','..y] or not hatMask[x..','..(y+1)] then hatL:drawPixel(x,y,C.rearEdge) end
end end
for _,r in ipairs({{13,2,7},{14,8,15},{15,16,21},{16,22,24},{17,25,26},{18,27,28},{19,29,29}}) do for x=r[2],r[3] do if hatMask[x..','..r[1]] then hatL:drawPixel(x,r[1],C.gold) end end end
for _,r in ipairs({{9,13,15},{10,16,18},{11,19,20}}) do span(hatL,r[1],r[2],r[3],C.gold) end
hatL:drawPixel(20,10,C.gold);hatL:drawPixel(19,11,C.gold);hatL:drawPixel(21,11,C.gold);hatL:drawPixel(20,12,C.gold)
hatL:drawPixel(20,11,C.leatherEdge)
-- Charm hangs independently from the folded fabric tip.
hatB:drawPixel(29,11,C.gold);hatB:drawPixel(29,12,C.leatherEdge);hatB:drawPixel(29,13,C.gold)
span(hatB,14,28,30,C.gold);hatL:drawPixel(29,14,C.amber);hatB:drawPixel(29,15,C.amber)
for _,p in ipairs({{16,7},{16,8},{17,8},{18,9},{22,6},{23,7},{24,8},{27,8},{28,9},{7,14},{8,15},{9,15},{23,18},{24,18},{25,19}}) do effect(hatS,hatB,hatL,p[1],p[2],cool) end
for _,p in ipairs({{19,6},{20,6},{18,7},{19,7},{18,8},{20,8},{14,12},{15,13}}) do effect(hatH,hatB,hatL,p[1],p[2],highlight) end
-- Replace only obsolete clothing and the mixed trial layer in this new working copy.
local obsolete={}
for _,l in ipairs(body.layers) do if l.name:find('Наряд',1,true) then table.insert(obsolete,l) end end
for _,l in ipairs(obsolete) do s:deleteLayer(l) end
s:deleteLayer(userShape)
local function add(group,name,im,mode,opacity,index)
 local l=s:newLayer();l.parent=group;l.name=name;l.blendMode=mode;l.opacity=opacity
 if index then l.stackIndex=index end
 s:newCel(l,1,im,Point(0,0));return l
end
add(body,'Плащ сзади · 2 Основа',rearB,BlendMode.NORMAL,255,1)
add(body,'Плащ сзади · 1 Лайн',rearL,BlendMode.NORMAL,255,2)
add(body,'Одежда · 2 Цвет основа',b,BlendMode.NORMAL,255)
add(body,'Одежда · 1 Форма / лайн',line,BlendMode.NORMAL,255)
local bs=add(body,'Одежда · 3 Тень',shadow,BlendMode.MULTIPLY,135)
local bh=add(body,'Одежда · 4 Свет',light,BlendMode.HARD_LIGHT,105)
-- Reuse empty hat layers rather than piling new folders over the user's setup.
local hatBase,hatShadow
for _,l in ipairs(hat.layers) do if l.name=='2 Цвет основа' then hatBase=l elseif l.name=='3 Тень' then hatShadow=l end end
assert(hatBase and hatShadow)
s:newCel(hatBase,1,hatB,Point(0,0));s:newCel(hatShadow,1,hatS,Point(0,0));hatShadow.opacity=140
local hatLine=add(hat,'1 Форма / лайн',hatL,BlendMode.NORMAL,255);hatLine.stackIndex=hatBase.stackIndex+1
local hh=add(hat,'4 Свет',hatH,BlendMode.HARD_LIGHT,105)
hatShadow.stackIndex=hatLine.stackIndex+1
for _,v in ipairs(preserved) do
 assert(v.c.position.x==v.x and v.c.position.y==v.y)
 for p in v.im:pixels() do assert(p()==v.c.image:getPixel(p.x,p.y),'Author base/head cel changed') end
end
local final=Image(s)
for y=18,23 do for x=10,21 do
 assert(original:getPixel(x,y)==final:getPixel(x,y),'Visible face changed')
end end
for _,t in ipairs({{shadow,b},{light,b},{hatS,hatB},{hatH,hatB}}) do for p in t[1]:pixels() do
 if app.pixelColor.rgbaA(p())>0 then assert(app.pixelColor.rgbaA(t[2]:getPixel(p.x,p.y))>0,'Effect outside its shape') end
end end
for _,t in ipairs({{bs,b},{bh,b},{hatShadow,hatB},{hh,hatB}}) do
 t[1].isVisible=false;local off=Image(s);t[1].isVisible=true
 for p in final:pixels() do if p()~=off:getPixel(p.x,p.y) then assert(app.pixelColor.rgbaA(t[2]:getPixel(p.x,p.y))>0,'Effect toggle leaked outside material') end end
end
local out=root..'user_costume_finish_v1/'
s:saveAs(out..'mira_user_costume_finished_32x64_v1.aseprite')
final:saveAs(out..'mira_user_costume_finished_32x64_v1.png')
local zoom=Image(36,68,ColorMode.RGB)
for p in zoom:pixels() do p(rgb('C7D1D5')) end
zoom:drawImage(final,Point(2,2));zoom:resize(360,680);zoom:saveAs(out..'preview_10x.png')
local compare=Image(68,64,ColorMode.RGB)
for p in compare:pixels() do p(rgb('C7D1D5')) end
compare:drawImage(original,Point(0,0));compare:drawImage(final,Point(36,0))
compare:resize(544,512);compare:saveAs(out..'before_after_8x.png')
local r=app.open(out..'mira_user_costume_finished_32x64_v1.aseprite');local reopened=Image(r)
for p in final:pixels() do assert(p()==reopened:getPixel(p.x,p.y),'Save/reopen mismatch') end
local colors={};local minX,minY,maxX,maxY=32,64,-1,-1;local n=0
for p in final:pixels() do local a=app.pixelColor.rgbaA(p());assert(a==0 or a==255,'Soft silhouette alpha remains')
 if a>0 then colors[p()]=true;minX=math.min(minX,p.x);minY=math.min(minY,p.y);maxX=math.max(maxX,p.x);maxY=math.max(maxY,p.y) end
end
for _ in pairs(colors) do n=n+1 end
print('PASS: author base/head cels and visible face preserved; native32x64; effects masked; save/reopen exact; alpha=binary')
print('bbox='..minX..','..minY..','..(maxX-minX+1)..','..(maxY-minY+1)..' colors='..n)
local function number(im) local count=0;for p in im:pixels() do if app.pixelColor.rgbaA(p())>0 then count=count+1 end end;return count end
print('clothes_shadow='..number(shadow)..' clothes_light='..number(light)..' hat_shadow='..number(hatS)..' hat_light='..number(hatH))
