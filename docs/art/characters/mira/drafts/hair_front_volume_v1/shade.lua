local pc=app.pixelColor
local out=assert(app.params.out)
local src=app.open(assert(app.params.source))
assert(src.width==48 and src.height==96 and #src.frames==1)
local function full(l)
 local c=assert(l:cel(1));local img=Image(48,96,ColorMode.RGB)
 img:drawImage(c.image,c.position);return img
end
local body,mask,userBody,userHair=full(src.layers[1]),full(src.layers[2]),full(src.layers[3]),full(src.layers[4])
local function C(h) return pc.rgba(tonumber(h:sub(1,2),16),tonumber(h:sub(3,4),16),tonumber(h:sub(5,6),16),255) end
local P={edge=C('987451'),deep=C('C39365'),shade=C('DDB17E'),base=C('F2CB94'),light=C('FFDEAA')}
local function inside(x,y) return x>=0 and x<48 and y>=0 and y<96 and pc.rgbaA(mask:getPixel(x,y))>0 end
local flat,shadow,light=Image(48,96,ColorMode.RGB),Image(48,96,ColorMode.RGB),Image(48,96,ColorMode.RGB)
for it in mask:pixels() do if pc.rgbaA(it())>0 then
 local x,y=it.x,it.y
 local outer=not inside(x-1,y) or not inside(x+1,y) or not inside(x,y-1) or not inside(x,y+1)
 flat:drawPixel(x,y,outer and P.edge or P.base)
 if not outer then
  -- Narrow turning bands, not one large shaded half of the head.
  local turning=(not inside(x-2,y) or not inside(x+2,y)) and (x<=14 or x>=28)
  local guide=pc.rgbaA(userHair:getPixel(x,y))>0
  if turning or guide then shadow:drawPixel(x,y,P.shade) end
 end
end end
local function run(img,y,l,r,col)
 for x=l,r do if inside(x,y) then img:drawPixel(x,y,col) end end
end
-- Small recessed overlaps beneath locks, kept sparse.
for _,r in ipairs({{38,18,19},{39,20,22},{44,12,13},{45,13,13},{46,13,14},{45,29,30},{46,28,29},{47,28,28}}) do run(shadow,r[1],r[2],r[3],P.deep) end
-- A slightly lighter facing surface. Similar treatment on both sides.
for _,r in ipairs({{29,18,22},{30,17,23},{31,17,20},{31,22,24},{32,16,19},{32,23,25},{33,16,18},{33,23,24},{34,17,18},{35,18,19},{36,19,20},{37,20,21},{38,21,21},{36,14,14},{37,14,14},{38,14,14},{39,14,14},{40,14,14},{41,14,14},{42,14,14},{43,14,14},{44,14,14},{45,14,14},{36,28,28},{37,28,28},{38,28,28},{39,28,28},{40,28,28},{41,28,28},{42,28,28},{43,28,28},{44,28,28}}) do
 -- Do not erase a structural division to make a shine stripe.
 for x=r[2],r[3] do if inside(x,r[1]) and pc.rgbaA(userHair:getPixel(x,r[1]))==0 then light:drawPixel(x,r[1],P.light) end end
end
local s=Sprite(48,96,ColorMode.RGB)
local function layer(name,img,visible)
 local l=s:newLayer();l.name=name;s:newCel(l,1,img,Point(0,0));l.isVisible=visible~=false;return l
end
s.layers[1].name='Body / unchanged';s:newCel(s.layers[1],1,body,Point(0,0))
layer('Hair / flat warm blonde',flat)
local shadows=layer('Hair / small turning and overlap shadows',shadow)
local highlights=layer('Hair / subtle frontal volume',light)
layer('USER body contour / untouched',userBody,false)
layer('USER hair contour / untouched',userHair,false)
local retouch=s:newLayer();retouch.name='Retouch / empty'
local final=Image(s)
shadows.isVisible=false;highlights.isVisible=false;local simple=Image(s)
shadows.isVisible=true;highlights.isVisible=true
local stem=out..'/mira_hair_front_volume_48x96_v1'
final:saveAs(stem..'.png');s:saveAs(stem..'.aseprite')
local zoom=Image(final);zoom:resize(384,768);zoom:saveAs(stem..'_8x.png')
local board=Image(58,27,ColorMode.RGB);board:clear(C('77737A'))
board:drawImage(Image(simple,Rectangle(7,24,28,27)),Point(0,0))
board:drawImage(Image(final,Rectangle(7,24,28,27)),Point(30,0))
board:resize(696,324);board:saveAs(out..'/flat_vs_front_volume_12x.png')
local check=app.open(stem..'.aseprite');local saved=Image(check)
assert(check.width==48 and check.height==96 and #check.layers==7)
for it in final:pixels() do assert(it()==saved:getPixel(it.x,it.y)) end
for it in mask:pixels() do
 local x,y=it.x,it.y
 assert(pc.rgbaA(it())==pc.rgbaA(flat:getPixel(x,y)),'Hair mask changed')
 if not inside(x,y) then assert(final:getPixel(x,y)==simple:getPixel(x,y),'Changed outside hair') end
end
for i,original in ipairs({body,userBody,userHair}) do local l=({1,5,6})[i];local img=full(check.layers[l]);for it in original:pixels() do assert(it()==img:getPixel(it.x,it.y)) end end
print('PASS: 48x96; 7 layers; unchanged body and user contours; identical hair mask; reopened composite equals PNG')
