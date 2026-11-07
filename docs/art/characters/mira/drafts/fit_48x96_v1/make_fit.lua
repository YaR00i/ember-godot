-- Native Aseprite study: reconstruct the reference's approximately 12px grid.
-- Not an exact inverse, a runtime asset or an approved character redesign.
local pc=app.pixelColor
local out=assert(app.params.out)
local source=Image{fromFile=assert(app.params.source)}
assert(source.width==1536 and source.height==1024)
local crop=Image(source,Rectangle(120,24,552,948))
local w,h=crop.width,crop.height
local neutral,outside,queue={},{},{}
for it in crop:pixels() do
  local c=it();local r,g,b=pc.rgbaR(c),pc.rgbaG(c),pc.rgbaB(c)
  neutral[it.y*w+it.x+1]=math.max(r,g,b)>=145 and math.max(r,g,b)-math.min(r,g,b)<18
end
local function enqueue(x,y)
  if x<0 or y<0 or x>=w or y>=h then return end
  local k=y*w+x+1
  if neutral[k] and not outside[k] then outside[k]=true;queue[#queue+1]=k end
end
for x=0,w-1 do enqueue(x,0);enqueue(x,h-1) end
for y=0,h-1 do enqueue(0,y);enqueue(w-1,y) end
local head=1
while head<=#queue do
  local k=queue[head]-1;head=head+1;local x,y=k%w,math.floor(k/w)
  enqueue(x-1,y);enqueue(x+1,y);enqueue(x,y-1);enqueue(x,y+1)
end
for it in crop:pixels() do if outside[it.y*w+it.x+1] then it(0) end end

local sampled=Image(44,77,ColorMode.RGB)
local function median(v) table.sort(v);return v[math.floor((#v+1)/2)] end
for y=0,76 do for x=0,43 do
  -- Source grid origin (132,36), step 12. Median of the central 5x5 patch
  -- avoids edge antialiasing; no averaging across distinct pixel clusters.
  local cx,cy=18+x*12,18+y*12
  local rs,gs,bs={},{},{}
  for dy=-2,2 do for dx=-2,2 do
    local c=crop:getPixel(cx+dx,cy+dy)
    if pc.rgbaA(c)>0 then
      rs[#rs+1]=pc.rgbaR(c);gs[#gs+1]=pc.rgbaG(c);bs[#bs+1]=pc.rgbaB(c)
    end
  end end
  if #rs>=13 then sampled:drawPixel(x,y,pc.rgba(median(rs),median(gs),median(bs),255)) end
end end
-- Remove only light near-neutral, sparsely connected matte remnants.
local cleaned=Image(sampled)
for it in cleaned:pixels() do
  local c=it();local r,g,b=pc.rgbaR(c),pc.rgbaG(c),pc.rgbaB(c)
  if pc.rgbaA(c)>0 and math.max(r,g,b)>95 and math.max(r,g,b)-math.min(r,g,b)<20 then
    local n=0
    for dy=-1,1 do for dx=-1,1 do
      local nx,ny=it.x+dx,it.y+dy
      if (dx~=0 or dy~=0) and nx>=0 and ny>=0 and nx<44 and ny<77
        and pc.rgbaA(sampled:getPixel(nx,ny))>0 then n=n+1 end
    end end
    if n<6 then it(0) end
  end
end

-- Weighted median-cut seeds, then deterministic RGB k-means refinement.
-- Derive ramps from THIS reference rather than repainting it with another palette.
local hist={}
for it in cleaned:pixels() do
  local c=it()
  if pc.rgbaA(c)>0 then hist[c]=(hist[c] or 0)+1 end
end
local points={}
for c,n in pairs(hist) do points[#points+1]={pc.rgbaR(c),pc.rgbaG(c),pc.rgbaB(c),n,c} end
table.sort(points,function(a,b)return a[5]<b[5] end)
local function box_info(p)
  local lo,hi={255,255,255},{0,0,0};local n=0
  for _,v in ipairs(p) do n=n+v[4];for j=1,3 do lo[j]=math.min(lo[j],v[j]);hi[j]=math.max(hi[j],v[j]) end end
  local axis=1;for j=2,3 do if hi[j]-lo[j]>hi[axis]-lo[axis] then axis=j end end
  return {p=p,axis=axis,score=(hi[axis]-lo[axis])^2*n}
end
local boxes={box_info(points)}
while #boxes<32 do
  local bi,score=nil,-1
  for i,b in ipairs(boxes) do if #b.p>1 and b.score>score then bi,score=i,b.score end end
  if not bi then break end
  local b=table.remove(boxes,bi);local axis=b.axis
  table.sort(b.p,function(a,c)if a[axis]==c[axis] then return a[5]<c[5] end return a[axis]<c[axis] end)
  local total=0;for _,v in ipairs(b.p) do total=total+v[4] end
  local mass,split=0,1
  for i=1,#b.p-1 do mass=mass+b.p[i][4];split=i;if mass>=total/2 then break end end
  local a,c={},{};for i,v in ipairs(b.p) do if i<=split then a[#a+1]=v else c[#c+1]=v end end
  boxes[#boxes+1]=box_info(a);boxes[#boxes+1]=box_info(c)
end
local palette={}
for _,b in ipairs(boxes) do
  local s={0,0,0,0};for _,v in ipairs(b.p) do for j=1,3 do s[j]=s[j]+v[j]*v[4] end;s[4]=s[4]+v[4] end
  palette[#palette+1]={s[1]/s[4],s[2]/s[4],s[3]/s[4]}
end
local function closest(v)
  local best,dist=1,math.huge
  for i,p in ipairs(palette) do
    local d=2*(v[1]-p[1])^2+3*(v[2]-p[2])^2+2*(v[3]-p[3])^2
    if d<dist then best,dist=i,d end
  end
  return best
end
for iter=1,10 do
  local sums={};for i=1,#palette do sums[i]={0,0,0,0} end
  for _,v in ipairs(points) do local s=sums[closest(v)];for j=1,3 do s[j]=s[j]+v[j]*v[4] end;s[4]=s[4]+v[4] end
  for i,s in ipairs(sums) do if s[4]>0 then palette[i]={s[1]/s[4],s[2]/s[4],s[3]/s[4]} end end
end
local paletteColors={};local mapped={}
for i,v in ipairs(palette) do
  for j=1,3 do v[j]=math.floor(v[j]+0.5) end
  paletteColors[i]=pc.rgba(v[1],v[2],v[3],255)
end
for _,v in ipairs(points) do mapped[v[5]]=paletteColors[closest(v)] end
local limited=Image(cleaned)
for it in limited:pixels() do if pc.rgbaA(it())>0 then it(mapped[it()]) end end
local function canvas(img)
  local c=Image(48,96,ColorMode.RGB);c:drawImage(img,Point(2,17));return c
end
local a,b=canvas(cleaned),canvas(limited)
local function save(img,name,usePalette)
  img:saveAs(out.."/"..name..".png")
  local s=Sprite(48,96,ColorMode.RGB)
  s.layers[1].name="Mira / recovered standing base";s.cels[1].image=img
  local retouch=s:newLayer();retouch.name="Retouch / empty for drawing"
  if usePalette then
    local p=Palette(#palette+1);p:setColor(0,Color{r=0,g=0,b=0,a=0})
    for i,v in ipairs(palette) do p:setColor(i,Color{r=v[1],g=v[2],b=v[3],a=255}) end
    s:setPalette(p)
  end
  s:saveAs(out.."/"..name..".aseprite");s:close()
  local big=Image(img);big:resize{width=384,height=768,method="nearest"}
  big:saveAs(out.."/"..name.."_8x.png")
end
save(a,"mira_source_colors_48x96",false)
save(b,"mira_palette32_48x96",true)
local comparison=Image(104,96,ColorMode.RGB)
comparison:clear(pc.rgba(204,211,216,255))
comparison:drawImage(a,Point(0,0));comparison:drawImage(b,Point(56,0))
comparison:resize{width=832,height=768,method="nearest"}
comparison:saveAs(out.."/comparison_8x.png")
local function metrics(img)
  local used={};local count,colors=0,0;local x0,y0,x1,y1=48,96,-1,-1
  for it in img:pixels() do local c=it();local alpha=pc.rgbaA(c)
    assert(alpha==0 or alpha==255)
    if alpha>0 then
      count=count+1;if not used[c] then used[c]=true;colors=colors+1 end
      x0=math.min(x0,it.x);x1=math.max(x1,it.x);y0=math.min(y0,it.y);y1=math.max(y1,it.y)
    end
  end
  return {width=img.width,height=img.height,colors=colors,opaquePixels=count,
    bbox={x=x0,y=y0,width=x1-x0+1,height=y1-y0+1},binaryAlpha=true}
end
local validation={}
for _,v in ipairs{{"mira_source_colors_48x96",a},{"mira_palette32_48x96",b}} do
  local s=Sprite{fromFile=out.."/"..v[1]..".aseprite"}
  assert(s.width==48 and s.height==96 and #s.frames==1 and #s.layers==2)
  assert(Image(s):isEqual(v[2]),"reopened composite differs")
  local png=Image{fromFile=out.."/"..v[1]..".png"};assert(png:isEqual(v[2]))
  validation[#validation+1]={file=v[1],reopenEqualsPNG=true,layers=#s.layers,frames=#s.frames}
  s:close()
end
local report={status="DRAFT / awaiting visual approval",aseprite=tostring(app.version),
  grid={sourceOrigin={x=132,y=36},sourceStep=12,nominalCharacter={width=44,height=77},
    sample="median of center 5x5; not an exact inverse"},
  sourceColors=metrics(a),palette32=metrics(b),validation=validation,palette=palette}
assert(report.palette32.colors<=32)
local f=assert(io.open(out.."/metrics.json","w"));f:write(json.encode(report));f:close()
print(json.encode(report))
