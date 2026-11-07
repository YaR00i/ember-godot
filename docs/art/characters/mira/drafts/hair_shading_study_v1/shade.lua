-- One subjective native-pixel study, not a character generator.
local pc=app.pixelColor
local out=assert(app.params.out)
local input=app.open(assert(app.params.source))
assert(input.width==48 and input.height==96 and #input.frames==1)
local function full(layer)
 local cel=assert(layer:cel(1));local img=Image(48,96,ColorMode.RGB)
 img:drawImage(cel.image,cel.position);return img
end
local body,mask,userBody,userHair=full(input.layers[1]),full(input.layers[2]),full(input.layers[3]),full(input.layers[4])
local function C(h) return pc.rgba(tonumber(h:sub(1,2),16),tonumber(h:sub(3,4),16),tonumber(h:sub(5,6),16),255) end
local P={edge=C('84573F'),deep=C('B57D50'),shade=C('DFA96C'),base=C('F3C88A'),light=C('FFE5B4')}
local function inside(x,y) return x>=0 and x<48 and y>=0 and y<96 and pc.rgbaA(mask:getPixel(x,y))>0 end
local flat,shadows,lights=Image(48,96,ColorMode.RGB),Image(48,96,ColorMode.RGB),Image(48,96,ColorMode.RGB)
for it in mask:pixels() do if pc.rgbaA(it())>0 then
 local x,y=it.x,it.y
 local outer=not inside(x-1,y) or not inside(x+1,y) or not inside(x,y-1) or not inside(x,y+1)
 flat:drawPixel(x,y,outer and P.edge or P.base)
 -- Interior guide strokes separate locks gently, not with black striping.
 if not outer and pc.rgbaA(userHair:getPixel(x,y))>0 then shadows:drawPixel(x,y,P.shade) end
end end
local function run(img,y,l,r,c)
 for x=l,r do if inside(x,y) then img:drawPixel(x,y,c) end end
end
-- The far-right volume and the recessed side hair.
for y=30,45 do run(shadows,y,29,33,P.deep) end
for y=34,43 do run(shadows,y,9,12,P.deep) end
for _,r in ipairs({{28,23,24},{29,23,26},{30,24,27},{31,24,28},{32,23,28},{33,23,28},{34,23,28},{35,24,29},{36,24,29},{37,25,29},{38,25,29},{39,26,29},{40,27,29},{41,27,29},{42,27,29},{43,27,30},{44,28,30},{45,28,29},{46,28,29}}) do run(shadows,r[1],r[2],r[3],P.shade) end
-- Root/part shadows follow the central falling lock.
for _,r in ipairs({{29,21,21},{30,21,21},{31,21,21},{32,20,21},{33,20,21},{34,20,21},{35,21,22},{36,21,22},{37,22,23},{38,22,23},{39,21,22}}) do run(shadows,r[1],r[2],r[3],P.shade) end
for y=44,47 do run(shadows,y,13,15,P.shade);run(shadows,y,27,29,P.deep) end
-- Connected, stepped highlights; no gradient or dither.
for _,r in ipairs({{28,18,20},{29,17,20},{30,16,20},{31,15,19},{32,14,17},{33,14,16},{34,14,15},{33,18,19},{34,18,20},{35,19,20},{36,20,20},{38,14,14},{39,14,14},{40,14,14},{41,14,14},{42,14,14},{43,14,14},{44,14,14},{37,27,27},{38,27,27},{39,27,27}}) do run(lights,r[1],r[2],r[3],P.light) end
local result=Sprite(48,96,ColorMode.RGB)
local function layer(name,img,visible)
 local l=result:newLayer();l.name=name;result:newCel(l,1,img,Point(0,0));l.isVisible=visible~=false;return l
end
result.layers[1].name='Body / unchanged';result:newCel(result.layers[1],1,body,Point(0,0))
layer('Hair / flat color + boundary',flat)
local shadowLayer=layer('Hair / shadows / upper-left light',shadows)
local lightLayer=layer('Hair / highlights / stepped clusters',lights)
layer('USER body contour / untouched',userBody,false)
layer('USER hair contour / untouched',userHair,false)
local empty=result:newLayer();empty.name='Retouch / empty'
local shaded=Image(result)
shadowLayer.isVisible=false;lightLayer.isVisible=false
local flatComposite=Image(result)
shadowLayer.isVisible=true;lightLayer.isVisible=true
local stem=out..'/mira_hair_shading_48x96_v1'
shaded:saveAs(stem..'.png');result:saveAs(stem..'.aseprite')
flatComposite:saveAs(out..'/mira_hair_flat_48x96.png')
local zoom=Image(shaded);zoom:resize(384,768);zoom:saveAs(stem..'_8x.png')
local board=Image(58,27,ColorMode.RGB);board:clear(C('77737A'))
board:drawImage(Image(flatComposite,Rectangle(7,24,28,27)),Point(0,0))
board:drawImage(Image(shaded,Rectangle(7,24,28,27)),Point(30,0))
board:resize(696,324);board:saveAs(out..'/flat_vs_shaded_12x.png')
local check=app.open(stem..'.aseprite');local reopened=Image(check)
assert(check.width==48 and check.height==96 and #check.layers==7)
for it in shaded:pixels() do assert(it()==reopened:getPixel(it.x,it.y)) end
local originalBody=full(check.layers[1])
for it in body:pixels() do assert(it()==originalBody:getPixel(it.x,it.y)) end
for it in mask:pixels() do local x,y=it.x,it.y
 assert(pc.rgbaA(it())==pc.rgbaA(flat:getPixel(x,y)),'Hair silhouette changed')
 if not inside(x,y) then assert(shaded:getPixel(x,y)==flatComposite:getPixel(x,y),'Change outside hair') end
end
for i,original in ipairs({userBody,userHair}) do local saved=full(check.layers[i+4]);for it in original:pixels() do assert(it()==saved:getPixel(it.x,it.y)) end end
print('PASS: 48x96; 7 layers; body/face and hair silhouette unchanged; user contours preserved; reopen equals PNG')
