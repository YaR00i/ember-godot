-- New native pixel runs. DS-derived approved study is a visual guide only.
-- No game-image pixels are imported into this sprite.
local out=assert(app.params.out);local pc=app.pixelColor
local function C(r,g,b) return pc.rgba(r,g,b,255) end
local function blank() return Image(32,64,ColorMode.RGB) end
local colors={hair=C(249,206,154),hairEdge=C(166,116,79),skin=C(255,224,198),skinEdge=C(190,137,112),suit=C(47,77,85),suitEdge=C(26,44,52),eye=C(247,167,48),lash=C(62,37,30),white=C(255,241,221)}
local masks={body=blank(),hair=blank(),face=blank()}
local function row(img,y,a,b,c) for x=a,b do img:drawPixel(x,y,c) end end
local function rows(img,list,c) for _,r in ipairs(list) do row(img,r[1],r[2],r[3],c) end end
local function on(img,x,y) return x>=0 and x<32 and y>=0 and y<64 and pc.rgbaA(img:getPixel(x,y))>0 end
-- Light three-quarter turn: curved waist, weight over the left leg, other leg relaxed.
rows(masks.body,{{34,11,17},{35,10,18},{36,10,18},{37,11,18},{38,11,18},{39,11,17},{40,11,17},{41,11,17},{42,10,17},{43,10,17},{44,10,18},{45,10,18},{46,10,18},{47,10,18}},colors.suit)
rows(masks.body,{{48,10,13},{49,10,13},{50,10,13},{51,10,13},{52,10,13},{53,10,13},{54,10,13},{55,10,13},{56,10,13},{57,10,13},{58,10,13},{59,10,13},{60,10,13},{61,9,13},{62,9,13},{48,15,18},{49,16,19},{50,16,19},{51,17,20},{52,17,20},{53,18,21},{54,18,21},{55,19,22},{56,19,22},{57,20,23},{58,20,23},{59,20,23},{60,20,23},{61,19,23},{62,19,23}},colors.suit)
-- One forearm gently bends inward; the farther arm rests slightly away from the body.
rows(masks.body,{{34,9,11},{35,9,11},{36,8,11},{37,8,10},{38,8,10},{39,8,10},{40,8,10},{41,8,11},{42,8,12},{43,9,12},{35,18,19},{36,18,20},{37,18,20},{38,19,21},{39,19,21},{40,20,22},{41,20,22},{42,21,23}},colors.suit)
rows(masks.body,{{42,12,14},{43,12,14},{44,13,14},{43,22,24},{44,22,24},{45,22,23}},colors.skin)
-- Face slightly left of the rear hair mass. All underlying skin stays editable.
rows(masks.face,{{23,11,17},{24,10,18},{25,10,18},{26,10,18},{27,10,18},{28,10,18},{29,10,18},{30,10,18},{31,11,17},{32,12,16},{33,13,15},{34,13,15}},colors.skin)
-- Crown is newly drawn, front locks descend toward the cheeks; braid stays behind.
rows(masks.hair,{{19,11,17},{20,9,19},{21,8,20},{22,8,21},{23,8,21},{24,8,21},{25,8,21},{26,8,21},{27,8,21},{28,8,21},{29,8,21},{30,8,21},{31,8,20},{32,8,20},{33,9,19},{34,9,18},{35,10,10}},colors.hair)
rows(masks.hair,{{24,11,12},{25,11,12},{25,16,17},{26,11,12},{26,15,17},{27,11,17},{28,11,17},{29,11,17},{30,11,17},{31,11,17},{32,11,17},{33,11,17},{34,11,17}},0)
local parts={}
for name,img in pairs(masks) do
 local p={form=blank(),base=blank()};parts[name]=p
 for it in img:pixels() do if pc.rgbaA(it())>0 then
  local x,y,c=it.x,it.y,it()
  local edge=not on(img,x-1,y) or not on(img,x+1,y) or not on(img,x,y-1) or not on(img,x,y+1)
  local edgeColor=name=='hair' and colors.hairEdge or name=='face' and colors.skinEdge or c==colors.skin and colors.skinEdge or colors.suitEdge
  local target=edge and p.form or p.base
  target:drawPixel(x,y,edge and edgeColor or c)
 end end
end
-- Small upper-eyelid shapes, amber iris, pale sclera. No glint or shading.
parts.eyes={form=blank(),base=blank()}
row(parts.eyes.form,26,10,12,colors.lash);row(parts.eyes.form,26,14,17,colors.lash)
for y=27,28 do
 parts.eyes.base:drawPixel(10,y,colors.white);parts.eyes.base:drawPixel(11,y,colors.eye)
 parts.eyes.base:drawPixel(14,y,colors.white);row(parts.eyes.base,y,15,16,colors.eye)
end
parts.face.base:drawPixel(13,30,0);parts.face.form:drawPixel(13,30,colors.skinEdge)
-- Internal garment boundary only: bent forearm and wrist. No volumetric tones.
for _,p in ipairs({{10,37},{10,38},{10,39},{10,40},{11,41},{12,41}}) do
 if on(masks.body,p[1],p[2]) then parts.body.base:drawPixel(p[1],p[2],0);parts.body.form:drawPixel(p[1],p[2],colors.suitEdge) end
end
local s=Sprite(32,64,ColorMode.RGB);s:deleteLayer(s.layers[1])
local order={{'Тело','body'},{'Лицо','face'},{'Волосы','hair'},{'Глаза','eyes'}}
for _,item in ipairs(order) do local g=s:newGroup();g.name=item[1]
 for j,role in ipairs({'form','base'}) do local l=s:newLayer();l.name=j==1 and '1 Форма' or '2 Цвет основа';l.parent=g
  l.blendMode=BlendMode.NORMAL;l.opacity=255;s:newCel(l,1,parts[item[2]][role],Point(0,0))
 end
end
local final=Image(s);local stem=out..'/mira_scaffold_ds_32x64_v1'
s:saveAs(stem..'.aseprite');final:saveAs(stem..'.png')
local zoom=Image(final);zoom:resize(256,512);zoom:saveAs(stem..'_8x.png')
local board=Image(76,64,ColorMode.RGB);board:clear(C(203,211,216))
local guide=app.open(assert(app.params.guide));board:drawImage(Image(guide),Point(4,0));board:drawImage(final,Point(42,0))
board:resize(608,512);board:saveAs(stem..'_comparison_8x.png')
local reopened=app.open(stem..'.aseprite');local check=Image(reopened)
assert(reopened.width==32 and reopened.height==64 and #reopened.frames==1 and #reopened.layers==4)
local x0,y0,x1,y1=32,64,-1,-1
for it in final:pixels() do
 assert(it()==check:getPixel(it.x,it.y));local a=pc.rgbaA(it());assert(a==0 or a==255)
 if a>0 then x0=math.min(x0,it.x);y0=math.min(y0,it.y);x1=math.max(x1,it.x);y1=math.max(y1,it.y) end
end
for i,item in ipairs(order) do
 local g=reopened.layers[i];assert(g.name==item[1] and #g.layers==2)
 local p=parts[item[2]]
 for it in p.form:pixels() do assert(not(on(p.form,it.x,it.y) and on(p.base,it.x,it.y))) end
 for _,l in ipairs(g.layers) do assert(l.blendMode==BlendMode.NORMAL and l.opacity==255) end
end
for _,img in ipairs({parts.eyes.form,parts.eyes.base}) do for it in img:pixels() do if pc.rgbaA(it())>0 then assert(final:getPixel(it.x,it.y)==it()) end end end
local report={canvas={32,64},bounds={x=x0,y=y0,width=x1-x0+1,height=y1-y0+1},groups=4,layersPerGroup=2,sourcePixelsImported=false,shading=false,glints=false,reopenEqualsPNG=true,status='DRAFT / visual approval pending'}
local f=assert(io.open(stem..'_validation.json','w'));f:write(json.encode(report));f:close();print(json.encode(report))
