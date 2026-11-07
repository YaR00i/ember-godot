-- Native pixel draft. The user's skeleton is copied, never overwritten.
local pc=app.pixelColor
local out=assert(app.params.out)
local source=app.open(assert(app.params.source))
assert(source.width==48 and source.height==96 and #source.frames==1)
local original=assert(source.layers[2]:cel(1))
local skeleton=Image(48,96,ColorMode.RGB)
skeleton:drawImage(original.image,original.position)
local function C(hex) return pc.rgba(tonumber(hex:sub(1,2),16),tonumber(hex:sub(3,4),16),tonumber(hex:sub(5,6),16),255) end
local P={outline=C('192C35'),dark=C('263C47'),mid=C('354F59'),light=C('4D6970'),seam=C('688087'),skin=C('FAD5B7'),skinLight=C('FFE7CE'),skinShade=C('DDA281'),skinOutline=C('85574D'),hairOutline=C('76513C'),hairDark=C('B78050'),hairShade=C('D9A365'),hair=C('F3C786'),hairLight=C('FFE3AE')}
local contour=skeleton:getPixel(21,29)
local barrier={}
for it in skeleton:pixels() do if it()==contour then barrier[it.y*48+it.x]=true end end
-- Close only the neck opening for region filling, not the original contour.
for x=19,23 do barrier[47*48+x]=true end
local exterior,queue={},{}
local function add(x,y)
 if x<0 or x>=48 or y<0 or y>=96 then return end
 local k=y*48+x
 if not barrier[k] and not exterior[k] then exterior[k]=true;queue[#queue+1]=k end
end
for x=0,47 do add(x,0);add(x,95) end
for y=0,95 do add(0,y);add(47,y) end
local n=1
while n<=#queue do local k=queue[n];n=n+1;local x,y=k%48,math.floor(k/48);add(x-1,y);add(x+1,y);add(x,y-1);add(x,y+1) end
local body=Image(48,96,ColorMode.RGB)
for y=29,93 do for x=0,47 do
 local k=y*48+x
 if barrier[k] or not exterior[k] then
  local skin=y<=45 or (y>=65 and y<=69 and (x<=12 or x>=30))
  local edge=barrier[k]
  local color
  if skin then color=edge and P.skinOutline or (x<21 and P.skinLight or P.skin)
  else color=edge and P.outline or P.mid
   if not edge then
    if exterior[k-1] or exterior[k+1] or barrier[k-1] or barrier[k+1] then color=P.dark
    elseif x<21 and (x%5<=2) then color=P.light end
   end
  end
  body:drawPixel(x,y,color)
 end
end end
-- Preserve the user's eye and mouth pixels exactly.
for it in skeleton:pixels() do local c=it();if pc.rgbaA(c)>0 and c~=contour then body:drawPixel(it.x,it.y,c) end end
for y=46,47 do for x=19,23 do body:drawPixel(x,y,y==46 and P.skinShade or P.dark) end end
-- Restrained material shading, no anatomy/costume embellishment.
local function line(img,x1,y1,x2,y2,col)
 local steps=math.max(math.abs(x2-x1),math.abs(y2-y1))
 for i=0,steps do local t=steps==0 and 0 or i/steps;local x=math.floor(x1+(x2-x1)*t+.5);local y=math.floor(y1+(y2-y1)*t+.5);if pc.rgbaA(img:getPixel(x,y))>0 then img:drawPixel(x,y,col) end end
end
line(body,17,50,16,55,P.seam);line(body,25,50,26,55,P.dark)
line(body,17,62,16,67,P.dark);line(body,25,62,26,67,P.dark)
line(body,14,77,15,79,P.light);line(body,27,77,28,79,P.mid)
line(body,12,88,14,88,P.seam);line(body,28,88,30,88,P.dark)
local hair=Image(48,96,ColorMode.RGB)
local function run(y,l,r)
 for x=l,r do
  local c=(x==l or x==r) and P.hairOutline or P.hair
  if x~=l and x~=r then if x<=l+2 or x>=r-2 then c=P.hairShade elseif x<21 then c=P.hairLight end end
  hair:drawPixel(x,y,c)
 end
end
local crown={{18,23},{16,25},{15,27},{14,28},{13,29},{12,30},{12,30},{11,30},{11,31},{11,31},{11,31}}
for i,b in ipairs(crown) do run(26+i,b[1],b[2]) end
-- Fringe follows soft asymmetrical clusters; do not cover the eye anchors.
run(38,11,13);run(38,29,31)
run(37,15,17);run(37,20,22);run(37,25,27)
run(38,20,22);hair:drawPixel(22,39,P.hairShade)
for y=39,41 do run(y,11,13);run(y,29,31) end
run(42,11,14);run(42,28,31)
run(43,11,16);run(43,26,31)
run(44,12,17);run(44,25,30)
run(45,12,18);run(45,24,30)
run(46,13,17);run(46,25,29)
run(47,14,16);run(47,26,28)
run(48,14,15);run(48,27,28)
line(hair,20,28,18,34,P.hairShade)
line(hair,23,29,25,34,P.hairShade)
line(hair,15,32,14,39,P.hairLight)
line(hair,28,33,29,40,P.hairDark)
-- Rear braid remains occluded in this frontal neutral stance.
local result=Sprite(48,96,ColorMode.RGB)
result.layers[1].name='Body / closed technical suit'
result:newCel(result.layers[1],1,body,Point(0,0))
local h=result:newLayer();h.name='Hair / rear braid hidden';result:newCel(h,1,hair,Point(0,0))
local ref=result:newLayer();ref.name='USER skeleton / untouched / hidden';result:newCel(ref,1,skeleton,Point(0,0));ref.isVisible=false
local retouch=result:newLayer();retouch.name='Retouch / empty'
local composite=Image(result)
local png=out..'/mira_body_hair_48x96_v1.png'
composite:saveAs(png)
result:saveAs(out..'/mira_body_hair_48x96_v1.aseprite')
local zoom=Image(composite);zoom:resize(384,768);zoom:saveAs(out..'/mira_body_hair_48x96_v1_8x.png')
local check=app.open(out..'/mira_body_hair_48x96_v1.aseprite')
assert(check.width==48 and check.height==96 and #check.layers==4)
local again=Image(check)
for it in composite:pixels() do assert(it()==again:getPixel(it.x,it.y)) end
local preserved=check.layers[3]:cel(1).image
for it in skeleton:pixels() do assert(it()==preserved:getPixel(it.x,it.y)) end
print('PASS: 48x96, 4 layers, untouched user skeleton, reopen equals PNG; draft awaiting approval')
