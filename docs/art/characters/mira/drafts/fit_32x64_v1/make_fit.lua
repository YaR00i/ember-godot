-- Aseprite-only technical study. Does not update canonical/runtime assets.
-- Usage: aseprite -b --script-param source=... --script-param out=... --script make_fit.lua
local pc = app.pixelColor
local out = assert(app.params.out, "out directory required")
local source = Image{fromFile=assert(app.params.source, "source required")}
assert(source.width == 1536 and source.height == 1024, "unexpected source size")
local crop = Image(source, Rectangle(130, 37, 528, 923))
local w, h = crop.width, crop.height

-- Flood only light near-neutral background connected to the crop perimeter.
-- Unlike a global white removal, this preserves enclosed ivory highlights.
local neutral, outside, queue = {}, {}, {}
for it in crop:pixels() do
  local c = it()
  local r,g,b = pc.rgbaR(c),pc.rgbaG(c),pc.rgbaB(c)
  local hi,lo = math.max(r,g,b),math.min(r,g,b)
  neutral[it.y*w+it.x+1] = hi >= 180 and hi-lo < 15
end
local function enqueue(x,y)
  if x<0 or y<0 or x>=w or y>=h then return end
  local k=y*w+x+1
  if neutral[k] and not outside[k] then outside[k]=true; queue[#queue+1]=k end
end
for x=0,w-1 do enqueue(x,0); enqueue(x,h-1) end
for y=0,h-1 do enqueue(0,y); enqueue(w-1,y) end
local head=1
while head<=#queue do
  local k=queue[head]-1; head=head+1
  local x,y=k%w,math.floor(k/w)
  enqueue(x-1,y); enqueue(x+1,y); enqueue(x,y-1); enqueue(x,y+1)
end
for it in crop:pixels() do
  if outside[it.y*w+it.x+1] then it(0) end
end
crop:saveAs(out.."/mira_extracted_source.png")

-- Palette ramps sampled/selected for this reference, no dithering.
local hex = {
  "10171b","301c1c", -- outline and warm darkest shadow
  "102b34","19434e","245966","377281", -- cloth
  "352117","593726","83563b","ad794c", -- leather
  "9c571c","d88b29","ffb72c","ffda72", -- gold
  "b7684c","e99b78","ffc69f","ffe1bc", -- skin
  "936746","c49265","e8bb89","ffddaa", -- hair
  "ac8e78","d5b9a0","eee0cb","fff4df" -- ivory
}
local colors, rgb = {}, {}
for i,s in ipairs(hex) do
  local r,g,b=tonumber(s:sub(1,2),16),tonumber(s:sub(3,4),16),tonumber(s:sub(5,6),16)
  rgb[i]={r,g,b}; colors[i]=pc.rgba(r,g,b,255)
end
local cache={}
local function palette_index(c)
  if pc.rgbaA(c)==0 then return 0 end
  local r,g,b=pc.rgbaR(c),pc.rgbaG(c),pc.rgbaB(c)
  local key=(math.floor(r/8)*32+math.floor(g/8))*32+math.floor(b/8)
  if cache[key] then return cache[key] end
  local best,dist=1,math.huge
  for i,v in ipairs(rgb) do
    local dr,dg,db=r-v[1],g-v[2],b-v[3]
    local d=2*dr*dr+3*dg*dg+2*db*db
    if d<dist then best,dist=i,d end
  end
  cache[key]=best
  return best
end

local targetW,targetH=30,53
local nearest=Image(crop)
nearest:resize{width=targetW,height=targetH,method="nearest"}
local clustered=Image(targetW,targetH,ColorMode.RGB)
for y=0,targetH-1 do for x=0,targetW-1 do
  local weights={}; local covered=0; local total=0
  local x0,x1=x*w/targetW,(x+1)*w/targetW
  local y0,y1=y*h/targetH,(y+1)*h/targetH
  for sy=math.floor(y0),math.ceil(y1)-1 do
    local wy=math.min(sy+1,y1)-math.max(sy,y0)
    for sx=math.floor(x0),math.ceil(x1)-1 do
      local wx=math.min(sx+1,x1)-math.max(sx,x0)
      local weight=wx*wy; total=total+weight
      local c=crop:getPixel(sx,sy)
      if pc.rgbaA(c)>0 then
        local k=palette_index(c); covered=covered+weight
        weights[k]=(weights[k] or 0)+weight
      end
    end
  end
  if covered/total>=0.45 then
    local best,mass=1,-1
    for k,v in pairs(weights) do if v>mass or (v==mass and k<best) then best,mass=k,v end end
    clustered:drawPixel(x,y,colors[best])
  end
end end

local function canvas(image)
  local c=Image(32,64,ColorMode.RGB)
  c:drawImage(image,Point(1,10))
  return c
end
local a,b=canvas(nearest),canvas(clustered)
local function save(image,name,withPalette)
  image:saveAs(out.."/"..name..".png")
  local s=Sprite(32,64,ColorMode.RGB)
  s.layers[1].name="Mira / standing draft"
  s.cels[1].image=image
  if withPalette then
    local p=Palette(#colors+1)
    p:setColor(0,Color{r=0,g=0,b=0,a=0})
    for i,v in ipairs(rgb) do p:setColor(i,Color{r=v[1],g=v[2],b=v[3],a=255}) end
    s:setPalette(p)
  end
  s:saveAs(out.."/"..name..".aseprite")
  s:close()
  local big=Image(image); big:resize{width=384,height=768,method="nearest"}
  big:saveAs(out.."/"..name.."_12x.png")
end
save(a,"mira_nearest_32x64",false)
save(b,"mira_clustered_32x64",true)

-- Third study: preserve nearest shapes, unify ramps and repair critical landmarks.
local refined=Image(a)
for it in refined:pixels() do
  local c=it()
  if pc.rgbaA(c)>0 then
    local r,g,blue=pc.rgbaR(c),pc.rgbaG(c),pc.rgbaB(c)
    local hi,lo=math.max(r,g,blue),math.min(r,g,blue)
    local neighbors=0
    for dy=-1,1 do for dx=-1,1 do
      local nx,ny=it.x+dx,it.y+dy
      if (dx~=0 or dy~=0) and nx>=0 and ny>=0 and nx<32 and ny<64
        and pc.rgbaA(a:getPixel(nx,ny))>0 then neighbors=neighbors+1 end
    end end
    if hi>95 and hi-lo<20 and neighbors<7 then
      it(0) -- near-neutral edge remnants from the painted checkerboard
    else it(colors[palette_index(c)]) end
  end
end
local details=Image(32,64,ColorMode.RGB)
local function dot(x,y,index) details:drawPixel(x,y,colors[index]) end
dot(17,10,1);dot(18,10,1) -- recover the short hat-top outline lost to antialiasing
-- Preserve the original wide-eyed expression using two tiny, consistent eyes.
for _,x in ipairs{10,11,16,17} do dot(x,24,2) end
for _,y in ipairs{25,26} do
  dot(10,y,26);dot(11,y,13);dot(12,y,18)
  dot(16,y,26);dot(17,y,13);dot(18,y,18)
end
dot(9,25,21);dot(14,28,16) -- hair at temple; one understated mouth pixel
dot(27,18,13);dot(27,17,14) -- amber hat pendant and its single highlight
local combined=Image(refined);combined:drawImage(details)
save(combined,"mira_refined_32x64",true)
-- Save a layered editable master; the PNG above is the flattened composite.
local master=Sprite(32,64,ColorMode.RGB)
master.layers[1].name="Base / palette and silhouette"
master.cels[1].image=refined
local detailLayer=master:newLayer();detailLayer.name="Face and amber accents / pixel edits"
master:newCel(detailLayer,1,details,Point(0,0))
local masterPalette=Palette(#colors+1)
masterPalette:setColor(0,Color{r=0,g=0,b=0,a=0})
for i,v in ipairs(rgb) do masterPalette:setColor(i,Color{r=v[1],g=v[2],b=v[3],a=255}) end
master:setPalette(masterPalette)
master:saveAs(out.."/mira_refined_32x64.aseprite");master:close()

-- Side-by-side preview on a flat neutral background: nearest left, refined right.
local comparison=Image(72,64,ColorMode.RGB)
comparison:clear(pc.rgba(204,211,216,255))
comparison:drawImage(a,Point(0,0)); comparison:drawImage(combined,Point(40,0))
comparison:resize{width=864,height=768,method="nearest"}
comparison:saveAs(out.."/comparison_12x.png")

local function metrics(image)
  local used={};local n=0;local minX,minY,maxX,maxY=32,64,-1,-1;local count=0
  for it in image:pixels() do
    local c=it(); local alpha=pc.rgbaA(c)
    assert(alpha==0 or alpha==255,"unexpected partial alpha")
    if alpha>0 then
      count=count+1
      if not used[c] then used[c]=true; n=n+1 end
      minX=math.min(minX,it.x);minY=math.min(minY,it.y)
      maxX=math.max(maxX,it.x);maxY=math.max(maxY,it.y)
    end
  end
  return {width=image.width,height=image.height,colors=n,opaquePixels=count,
    bbox={x=minX,y=minY,width=maxX-minX+1,height=maxY-minY+1}}
end
local report={aseprite=tostring(app.version),status="DRAFT / requires visual approval",
  source={width=1536,height=1024,crop={x=130,y=37,width=w,height=h}},
  target={width=32,height=64,placement={x=1,y=10},nominalCharacter={width=targetW,height=targetH}},
  nearest=metrics(a),clustered=metrics(b),refined=metrics(combined),palette=hex}
local f=assert(io.open(out.."/metrics.json","w")); f:write(json.encode(report)); f:close()
print(json.encode(report))
