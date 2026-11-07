-- Strict separation: visible contour / flat fill / Screen / Multiply.
-- Preserve current artwork; no hidden silhouette masquerading as line art.
local pc=app.pixelColor
local out=assert(app.params.out)
local src=app.open(assert(app.params.source))
assert(src.width==48 and src.height==96 and #src.frames==1)
local sourceComposite=Image(src)
local function full(l)
 local c=l:cel(1);local img=Image(48,96,ColorMode.RGB)
 if c then img:drawImage(c.image,c.position) end;return img
end
local function C(h)
 return pc.rgba(tonumber(h:sub(1,2),16),tonumber(h:sub(3,4),16),tonumber(h:sub(5,6),16),255)
end
local colors={hair=C('F2C591'),hairEdge=C('89604B'),suit=C('354F59'),suitEdge=C('192C35'),skin=C('FAD5B7'),skinEdge=C('85574D'),eye=C('F69D37'),eyeEdge=C('0E1117'),mouth=C('DA9976')}
local s=Sprite(48,96,ColorMode.RGB);s:deleteLayer(s.layers[1])
local records={}
local function create(name)
 local r={name=name,group=s:newGroup(),form=Image(48,96,ColorMode.RGB),base=Image(48,96,ColorMode.RGB),light=Image(48,96,ColorMode.RGB),shadow=Image(48,96,ColorMode.RGB)}
 r.group.name=name;records[#records+1]=r;return r
end
local function add(r,name,img,blend,opacity)
 local l=s:newLayer();l.name=name;l.parent=r.group
 s:newCel(l,1,img,Point(0,0));l.blendMode=blend;l.opacity=opacity or 255;return l
end
local function finish(r,lightOpacity,shadowOpacity)
 r.formLayer=add(r,'01 Форма · видимый контур',r.form,BlendMode.NORMAL)
 r.baseLayer=add(r,'02 Цвет основы · плоская заливка',r.base,BlendMode.NORMAL)
 r.lightLayer=add(r,'03 Свет · Screen',r.light,BlendMode.SCREEN,lightOpacity)
 r.shadowLayer=add(r,'04 Тень · Multiply',r.shadow,BlendMode.MULTIPLY,shadowOpacity)
end
local function hair(name,oldGroup)
 assert(oldGroup.isGroup and #oldGroup.layers==4)
 local r=create(name);local flat=full(oldGroup.layers[2])
 for it in flat:pixels() do local c=it();if pc.rgbaA(c)>0 then
  if c==colors.hairEdge then r.form:drawPixel(it.x,it.y,c)
  else assert(c==colors.hair,'Unexpected edited flat hair color');r.base:drawPixel(it.x,it.y,c) end
 end end
 r.light=full(oldGroup.layers[3]);r.shadow=full(oldGroup.layers[4])
 finish(r,oldGroup.layers[3].opacity,oldGroup.layers[4].opacity)
 return r
end
hair('01 Волосы сзади',src.layers[1])
local suit=create('02 Технический костюм')
local skin=create('03 Кожа · лицо и кисти')
local eyes=create('04 Глаза · ресницы и радужки')
local mouth=Image(48,96,ColorMode.RGB)
local oldBody=full(src.layers[2])
local suitPixels={}
for _,h in ipairs({'263C47','354F59','4D6970','688087'}) do suitPixels[C(h)]=true end
local skinPixels={}
for _,h in ipairs({'FAD5B7','FFE7CE','DDA281'}) do skinPixels[C(h)]=true end
local eyePixels={}
for _,h in ipairs({'E88C2F','F69D37','F8A644'}) do eyePixels[C(h)]=true end
-- Encode a target as channel-wise blend factors, not opaque replacement paint.
local function volume(r,x,y,base,target)
 local channels={pc.rgbaR,pc.rgbaG,pc.rgbaB}
 local screen,multiply={0,0,0},{255,255,255}
 local hasLight,hasShadow=false,false
 for i,get in ipairs(channels) do
  local b,t=get(base),get(target)
  if t>b then screen[i]=math.floor(255*(t-b)/(255-b)+.5);hasLight=true
  elseif t<b then multiply[i]=math.floor(255*t/b+.5);hasShadow=true end
 end
 if hasLight then r.light:drawPixel(x,y,pc.rgba(screen[1],screen[2],screen[3],255)) end
 if hasShadow then r.shadow:drawPixel(x,y,pc.rgba(multiply[1],multiply[2],multiply[3],255)) end
end
local function fill(r,x,y,base,target)
 r.base:drawPixel(x,y,base);volume(r,x,y,base,target)
end
for it in oldBody:pixels() do local c=it();if pc.rgbaA(c)>0 then
 local x,y=it.x,it.y
 if c==colors.suitEdge then suit.form:drawPixel(x,y,c)
 elseif suitPixels[c] then fill(suit,x,y,colors.suit,c)
 elseif c==colors.skinEdge then skin.form:drawPixel(x,y,c)
 elseif skinPixels[c] then fill(skin,x,y,colors.skin,c)
 elseif c==colors.eyeEdge or eyePixels[c] then
  -- Neutral skin continues underneath: hiding eyes does not punch holes.
  skin.base:drawPixel(x,y,colors.skin)
  if c==colors.eyeEdge then eyes.form:drawPixel(x,y,c)
  else fill(eyes,x,y,colors.eye,c) end
 elseif c==colors.mouth then
  skin.base:drawPixel(x,y,colors.skin);mouth:drawPixel(x,y,c)
 else error('Unclassified body color at '..x..','..y..': '..c) end
end end
finish(suit);finish(skin);finish(eyes)
local m=s:newLayer();m.name='05 Рот · отдельная деталь';s:newCel(m,1,mouth,Point(0,0))
hair('06 Волосы спереди',src.layers[3])
local final=Image(s)
local function count(img) local n=0;for it in img:pixels() do if pc.rgbaA(it())>0 then n=n+1 end end;return n end
local report={width=48,height=96,groups={},status='DRAFT / manual layer acceptance pending'}
for _,r in ipairs(records) do
 local palette={};local n=0
 for it in r.base:pixels() do if pc.rgbaA(it())>0 then
  assert(pc.rgbaA(r.form:getPixel(it.x,it.y))==0,'Contour duplicated in flat fill')
  if not palette[it()] then palette[it()]=true;n=n+1 end
 end end
 assert(n==1,'Shading baked into flat fill')
 for _,effect in ipairs({r.light,r.shadow}) do for it in effect:pixels() do if pc.rgbaA(it())>0 then
  assert(pc.rgbaA(r.form:getPixel(it.x,it.y))>0 or pc.rgbaA(r.base:getPixel(it.x,it.y))>0,'Effect outside contour + fill')
 end end end
 report.groups[#report.groups+1]={name=r.name,flatColors=n,contourPixels=count(r.form),fillPixels=count(r.base),lightPixels=count(r.light),shadowPixels=count(r.shadow)}
end
-- Allow only integer RGB blending rounding, not artwork/geometry drift.
local maxError,different=0,0
for it in final:pixels() do local c=it();local old=sourceComposite:getPixel(it.x,it.y)
 assert(pc.rgbaA(c)==pc.rgbaA(old),'Final alpha changed')
 if c~=old then different=different+1 end
 for _,get in ipairs({pc.rgbaR,pc.rgbaG,pc.rgbaB}) do maxError=math.max(maxError,math.abs(get(c)-get(old))) end
end
assert(maxError<=2,'Artwork changed beyond blend rounding: '..maxError)
report.maxChannelErrorVsSource=maxError;report.differentPixelsVsSource=different
local stem=out..'/mira_layers_separated_48x96_v2'
final:saveAs(stem..'.png');s:saveAs(stem..'.aseprite')
local function effects(on)
 for _,r in ipairs(records) do r.lightLayer.isVisible=on;r.shadowLayer.isVisible=on end
end
effects(false);local flatComposite=Image(s);effects(true)
flatComposite:saveAs(out..'/mira_all_materials_flat_48x96.png')
local zoom=Image(final);zoom:resize(384,768);zoom:saveAs(stem..'_8x.png')
-- Show what contour and fill actually contain, not just the composed result.
local contourOnly,fillOnly=Image(48,96,ColorMode.RGB),Image(48,96,ColorMode.RGB)
for _,r in ipairs(records) do contourOnly:drawImage(r.form);fillOnly:drawImage(r.base) end
local board=Image(91,29,ColorMode.RGB);board:clear(C('77737A'))
board:drawImage(Image(contourOnly,Rectangle(7,23,29,29)),Point(0,0))
board:drawImage(Image(fillOnly,Rectangle(7,23,29,29)),Point(31,0))
board:drawImage(Image(final,Rectangle(7,23,29,29)),Point(62,0))
board:resize(1092,348);board:saveAs(out..'/contour_fill_result_12x.png')
local check=app.open(stem..'.aseprite');local saved=Image(check)
assert(check.width==48 and check.height==96 and #check.layers==6)
for it in final:pixels() do assert(it()==saved:getPixel(it.x,it.y),'Reopened artwork differs') end
for i,index in ipairs({1,2,3,4,6}) do
 local g=check.layers[index];local r=records[i]
 assert(g.isGroup and #g.layers==4)
 assert(g.layers[1].isVisible and g.layers[1].blendMode==BlendMode.NORMAL)
 assert(g.layers[2].blendMode==BlendMode.NORMAL)
 assert(g.layers[3].blendMode==BlendMode.SCREEN)
 assert(g.layers[4].blendMode==BlendMode.MULTIPLY)
 for j,image in ipairs({r.form,r.base,r.light,r.shadow}) do
  local actual=full(g.layers[j]);for it in image:pixels() do assert(it()==actual:getPixel(it.x,it.y)) end
 end
end
report.reopenEqualsPNG=true;report.contourSeparateFromFill=true;report.flatColorPerMaterial=true
report.neutralSkinUnderEyes=true;report.sourceGeometryPreserved=true
local f=assert(io.open(out..'/validation.json','w'));f:write(json.encode(report));f:close()
print(json.encode(report))
