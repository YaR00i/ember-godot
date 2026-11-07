-- Native Aseprite subjective hair revision; user permits small form changes.
local pc=app.pixelColor
local out=assert(app.params.out)
local src=app.open(assert(app.params.source))
assert(src.width==48 and src.height==96 and #src.frames==1)
local function full(l)
 local cel=assert(l:cel(1));local img=Image(48,96,ColorMode.RGB)
 img:drawImage(cel.image,cel.position);return img
end
local old=Image(src)
local body,userBody,userHair=full(src.layers[1]),full(src.layers[5]),full(src.layers[6])
local oldMask=full(src.layers[2])
local shape=Image(oldMask)
local function C(h) return pc.rgba(tonumber(h:sub(1,2),16),tonumber(h:sub(3,4),16),tonumber(h:sub(5,6),16),255) end
local P={edge=C('89604B'),deep=C('AF7858'),shade=C('D8A074'),base=C('F2C591'),light=C('FFE2B5')}
-- A few curved loose tips, rather than a larger new hairstyle.
for _,p in ipairs({{21,25},{22,26},{17,27},{15,28},{10,35},{9,36},{10,43},{12,46},{12,47},{13,48},{14,48},{14,49},{30,46},{30,47},{29,48},{29,49},{33,40},{32,44}}) do shape:drawPixel(p[1],p[2],P.base) end
local function inside(x,y) return x>=0 and x<48 and y>=0 and y<96 and pc.rgbaA(shape:getPixel(x,y))>0 end
local rear,front,shadow,light=Image(48,96,ColorMode.RGB),Image(48,96,ColorMode.RGB),Image(48,96,ColorMode.RGB),Image(48,96,ColorMode.RGB)
for it in shape:pixels() do if pc.rgbaA(it())>0 then
 local x,y=it.x,it.y
 local outer=not inside(x-1,y) or not inside(x+1,y) or not inside(x,y-1) or not inside(x,y+1)
 local back=y>=34 and (x<=12 or x>=30)
 local target=back and rear or front
 target:drawPixel(x,y,outer and P.edge or (back and P.shade or P.base))
end end
local function run(img,y,l,r,col)
 for x=l,r do if inside(x,y) then img:drawPixel(x,y,col) end end
end
-- Recessed rear masses: narrow separation, not global side lighting.
for _,r in ipairs({{34,11,12},{35,11,12},{36,10,12},{37,10,12},{38,10,12},{39,10,12},{40,10,12},{41,10,12},{42,11,12},{43,11,12},{44,12,13},{45,12,13},{46,13,13},{47,13,13},{34,30,30},{35,30,31},{36,30,31},{37,30,31},{38,30,32},{39,30,32},{40,30,32},{41,30,32},{42,30,31},{43,30,31},{44,29,30},{45,29,30},{46,29,29},{47,29,29}}) do run(shadow,r[1],r[2],r[3],P.deep) end
-- Lock/root boundaries follow bent strands rather than every guide pixel.
for _,r in ipairs({{28,22,22},{29,22,22},{30,22,22},{31,21,22},{32,21,21},{33,21,21},{34,21,21},{35,21,22},{36,22,22},{37,22,23},{38,23,23},{39,21,22},{31,14,14},{32,14,14},{33,13,14},{34,13,13},{35,13,13},{36,14,14},{37,15,15},{38,15,15},{39,15,15},{40,15,15},{41,15,15},{42,15,15},{43,15,16},{44,15,16},{45,14,15},{46,14,14},{31,27,27},{32,27,27},{33,28,28},{34,29,29},{35,29,29},{36,28,29},{37,27,28},{38,27,27},{39,27,27},{40,27,27},{41,27,27},{42,27,27},{43,27,28}}) do run(shadow,r[1],r[2],r[3],P.shade) end
-- Soft cream clusters, shaped like the facing surfaces of distinct locks.
for _,r in ipairs({{28,18,20},{29,17,20},{30,16,19},{31,15,18},{32,15,17},{33,15,16},{33,18,19},{34,18,20},{35,19,20},{36,20,21},{37,21,21},{30,24,24},{31,24,25},{32,24,26},{33,25,26},{34,26,26},{36,13,13},{37,13,14},{38,13,14},{39,14,14},{42,14,14},{43,14,14},{44,14,14},{45,14,14},{36,29,29},{37,29,29},{38,28,29},{39,28,29},{40,28,28},{43,28,28},{44,28,28}}) do run(light,r[1],r[2],r[3],P.light) end
-- Warm connecting tones avoid isolated sparkle pixels and ruler-straight stripes.
run(light,40,14,14,P.base);run(light,41,14,14,P.base)
run(light,41,28,28,P.base);run(light,42,28,28,P.base)
local s=Sprite(48,96,ColorMode.RGB)
local function layer(name,img,visible)
 local l=s:newLayer();l.name=name;s:newCel(l,1,img,Point(0,0));l.isVisible=visible~=false;return l
end
s.layers[1].name='Hair / rear recessed mass';s:newCel(s.layers[1],1,rear,Point(0,0))
layer('Body and face / unchanged',body)
layer('Hair / front locks / revised shape',front)
layer('Hair / warm turning and overlap shadows',shadow)
layer('Hair / cream curved highlight clusters',light)
layer('USER body guide / untouched',userBody,false)
layer('USER hair guide / untouched',userHair,false)
local r=s:newLayer();r.name='Retouch / empty'
local final=Image(s)
local stem=out..'/mira_hair_refined_48x96_v2'
final:saveAs(stem..'.png');s:saveAs(stem..'.aseprite')
local zoom=Image(final);zoom:resize(384,768);zoom:saveAs(stem..'_8x.png')
local board=Image(60,29,ColorMode.RGB);board:clear(C('77737A'))
board:drawImage(Image(old,Rectangle(7,23,29,29)),Point(0,0))
board:drawImage(Image(final,Rectangle(7,23,29,29)),Point(31,0))
board:resize(720,348);board:saveAs(out..'/before_after_12x.png')
local check=app.open(stem..'.aseprite');local saved=Image(check)
assert(check.width==48 and check.height==96 and #check.layers==8)
for it in final:pixels() do assert(it()==saved:getPixel(it.x,it.y)) end
for i,img in ipairs({body,userBody,userHair}) do local savedLayer=full(check.layers[({2,6,7})[i]]);for it in img:pixels() do assert(it()==savedLayer:getPixel(it.x,it.y)) end end
-- No eye-anchor edits, and no revisions below the hairstyle.
for y=38,41 do for x=16,26 do
 -- The rectangle also contains fringe; only exposed eye pixels are anchors.
 if pc.rgbaA(userBody:getPixel(x,y))>0 and pc.rgbaA(oldMask:getPixel(x,y))==0 then
  assert(final:getPixel(x,y)==old:getPixel(x,y),'Exposed eye anchors changed')
 end
end end
for y=50,95 do for x=0,47 do assert(final:getPixel(x,y)==old:getPixel(x,y),'Body composite changed') end end
local added=0
for it in shape:pixels() do if pc.rgbaA(it())>0 and pc.rgbaA(oldMask:getPixel(it.x,it.y))==0 then added=added+1 end end
print('PASS: 48x96; 8 layers; body/face and user guides intact; eye anchors unchanged; reopen equals PNG; added hair pixels='..added)
