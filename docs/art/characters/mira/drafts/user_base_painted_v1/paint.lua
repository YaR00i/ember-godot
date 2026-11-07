local pc=app.pixelColor
local out=assert(app.params.out)
local src=app.open(assert(app.params.source))
assert(src.width==48 and src.height==96 and #src.frames==1)
local function full(layer)
 local cel=assert(layer:cel(1));local img=Image(48,96,ColorMode.RGB)
 img:drawImage(cel.image,cel.position);return img
end
local userBody=full(src.layers[2])
local userHair=full(src.layers[3])
local previous=app.open(assert(app.params.body))
local reference=full(previous.layers[3])
for it in userBody:pixels() do assert(it()==reference:getPixel(it.x,it.y),'User body changed; repaint required') end
local body=full(previous.layers[1])
local function C(h) return pc.rgba(tonumber(h:sub(1,2),16),tonumber(h:sub(3,4),16),tonumber(h:sub(5,6),16),255) end
local P={edge=C('89604B'),dark=C('B78355'),shade=C('D8A16A'),mid=C('F2C58A'),light=C('FFE0AC')}
local barrier,outside,queue={},{},{}
for it in userHair:pixels() do if pc.rgbaA(it())>0 then barrier[it.y*48+it.x]=true end end
local function add(x,y)
 if x<0 or x>=48 or y<0 or y>=96 then return end
 local k=y*48+x;if not barrier[k] and not outside[k] then outside[k]=true;queue[#queue+1]=k end
end
for x=0,47 do add(x,0);add(x,95) end
for y=0,95 do add(0,y);add(47,y) end
local n=1
while n<=#queue do local k=queue[n];n=n+1;local x,y=k%48,math.floor(k/48);add(x-1,y);add(x+1,y);add(x,y-1);add(x,y+1) end
local painted=Image(48,96,ColorMode.RGB)
local pixels=0
for y=0,95 do for x=0,47 do
 local k=y*48+x
 if barrier[k] or not outside[k] then
  local color=P.mid
  if barrier[k] then
   local outer=outside[k-1] or outside[k+1] or outside[k-48] or outside[k+48]
   color=outer and P.edge or P.shade
  elseif x<=12 or x>=29 then color=P.dark
  elseif x<=14 or x>=27 then color=P.shade
  elseif x==15 or x==16 or (y<=32 and x>=18 and x<=21) then color=P.light
  elseif y>=34 and x>=23 then color=P.shade end
  painted:drawPixel(x,y,color);pixels=pixels+1
 end
end end
-- Small highlights stay within the supplied shape, no silhouette expansion.
for _,p in ipairs({{17,30},{17,31},{16,32},{16,33},{15,34},{15,35},{15,36},{14,39},{14,40},{14,41},{14,42},{28,38},{28,39},{28,40}}) do
 if pc.rgbaA(painted:getPixel(p[1],p[2]))>0 then painted:drawPixel(p[1],p[2],P.light) end
end
local s=Sprite(48,96,ColorMode.RGB)
s.layers[1].name='Body / closed technical suit';s:newCel(s.layers[1],1,body,Point(0,0))
local hair=s:newLayer();hair.name='Hair / USER shape / warm blonde';s:newCel(hair,1,painted,Point(0,0))
local skeleton=s:newLayer();skeleton.name='USER body contour / untouched';s:newCel(skeleton,1,userBody,Point(0,0));skeleton.isVisible=false
local outline=s:newLayer();outline.name='USER hair contour / untouched';s:newCel(outline,1,userHair,Point(0,0));outline.isVisible=false
local retouch=s:newLayer();retouch.name='Retouch / empty'
local final=Image(s)
local stem=out..'/mira_user_base_painted_48x96_v1'
final:saveAs(stem..'.png');s:saveAs(stem..'.aseprite')
local zoom=Image(final);zoom:resize(384,768);zoom:saveAs(stem..'_8x.png')
local check=app.open(stem..'.aseprite');local again=Image(check)
assert(check.width==48 and check.height==96 and #check.layers==5)
for it in final:pixels() do assert(it()==again:getPixel(it.x,it.y)) end
for i,original in ipairs({userBody,userHair}) do local reopened=full(check.layers[i+2]);for it in original:pixels() do assert(it()==reopened:getPixel(it.x,it.y)) end end
print('PASS: 48x96; five layers; user body and hair contours preserved; reopen equals PNG; painted hair pixels='..pixels)
