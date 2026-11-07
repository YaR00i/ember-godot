-- Painting study, not a universal generator. Hand-selected clusters on unchanged geometry.
local pc=app.pixelColor
local source=assert(app.params.source);local out=assert(app.params.out)
local function C(r,g,b,a) return pc.rgba(r,g,b,a or 255) end
local function full(l)
 local i=Image(48,96,ColorMode.RGB);local c=l:cel(1)
 if c then i:drawImage(c.image,c.position) end;return i
end
local function on(i,x,y) return x>=0 and x<48 and y>=0 and y<96 and pc.rgbaA(i:getPixel(x,y))>0 end
local function union(f,b) local i=Image(f);i:drawImage(b);return i end
local initial=app.open(source);local original=Image(initial)
local outputs={original};local report={geometryPreserved=true,baseLayersUnchanged=true,reopenEqualsPNG=true,variants={}}
for _,mode in ipairs({'blend','ramp'}) do
 local s=app.open(source);local snapshots={}
 for j,g in ipairs(s.layers) do snapshots[j]={full(g.layers[1]),full(g.layers[2])} end
 for idx=2,4 do
  local g=s.layers[idx];local form,base=snapshots[idx][1],snapshots[idx][2]
  local occupied=union(form,base)
  local shade=mode=='blend' and full(g.layers[3]) or Image(48,96,ColorMode.RGB)
  local light=Image(48,96,ColorMode.RGB)
  local function paint(img,x,y,c) if on(occupied,x,y) then img:drawPixel(x,y,c) end end
  local function run(img,y,a,b,c) for x=a,b do paint(img,x,y,c) end end
  if idx==3 then
   if mode=='ramp' then
    -- Color the contour without displacing or expanding a single pixel.
    for it in form:pixels() do if pc.rgbaA(it())>0 then
     local x,y=it.x,it.y
     local inner=on(occupied,x-1,y) and on(occupied,x+1,y)
     paint(shade,x,y,inner and C(189,126,81) or C(154,109,82))
    end end
    -- Thin turning tones: no automatic erosion of every internal contour.
    for it in base:pixels() do if pc.rgbaA(it())>0 then
     local x,y=it.x,it.y
     if (x<15 or x>27) and (on(form,x-1,y) or on(form,x+1,y)) then
      paint(shade,x,y,C(224,167,111))
     end
    end end
    for _,r in ipairs({{30,22,22},{31,22,22},{32,22,22},{33,23,23},{34,23,23},{35,24,24},{36,24,24},{37,24,25},{38,23,24},{39,21,23},{36,15,15},{37,15,15},{38,15,15},{39,15,15},{40,15,15},{41,15,15},{42,15,15},{43,15,15},{44,15,15},{36,28,28},{37,28,28},{38,28,28},{39,28,28},{40,28,28},{41,28,28},{42,28,28},{43,28,28}}) do
     run(shade,r[1],r[2],r[3],C(217,157,103))
    end
   end
   local mid=mode=='ramp' and C(255,223,170) or C(255,215,146,130)
   local bright=mode=='ramp' and C(255,242,211) or C(255,238,196,185)
   for _,r in ipairs({{28,18,21},{29,16,21},{30,15,20},{31,15,19},{32,15,18},{33,15,18},{34,15,18},{35,16,19},{36,17,20},{37,18,21},{38,20,21},{30,24,25},{31,24,26},{32,25,27},{33,25,27},{34,26,28},{35,27,29},{36,29,30},{37,29,30},{38,29,30},{39,29,30},{40,29,30},{41,29,30},{42,29,30},{43,29,29},{35,13,14},{36,12,14},{37,12,14},{38,12,14},{39,12,14},{40,13,14},{41,13,14},{42,13,14},{43,13,14},{44,13,14},{45,14,14}}) do
    run(light,r[1],r[2],r[3],mid)
   end
   for _,r in ipairs({{29,17,19},{30,16,18},{31,16,17},{32,16,17},{33,17,17},{34,17,17},{32,25,26},{33,26,26},{36,13,13},{37,13,13},{38,13,13},{39,13,13},{37,30,30},{38,30,30},{39,30,30}}) do
    run(light,r[1],r[2],r[3],bright)
   end
  elseif idx==2 then
   if mode=='ramp' then
    for it in form:pixels() do if pc.rgbaA(it())>0 then
     local x,y=it.x,it.y
     if y>=42 then paint(shade,x,y,C(207,151,122)) end
    end end
    for _,r in ipairs({{40,17,17},{40,26,26},{41,17,18},{41,25,26},{42,18,18},{42,25,25},{44,19,24},{46,19,23}}) do
     run(shade,r[1],r[2],r[3],C(247,198,170))
    end
    for _,r in ipairs({{41,18,18},{41,25,25},{42,18,19},{42,24,25}}) do run(shade,r[1],r[2],r[3],C(249,189,164)) end
   end
   local skin=mode=='ramp' and C(255,231,210) or C(255,229,213,120)
   for _,r in ipairs({{39,19,24},{40,19,24},{41,19,24},{42,20,23},{43,20,23}}) do
    for x=r[2],r[3] do if on(base,x,r[1]) then paint(light,x,r[1],skin) end end
   end
  else
   for it in occupied:pixels() do if pc.rgbaA(it())>0 then
    local c,x,y=it(),it.x,it.y
    local iris=pc.rgbaR(c)>pc.rgbaG(c)+30 and pc.rgbaG(c)>pc.rgbaB(c)+25
    if iris then
     if mode=='ramp' then paint(shade,x,y,y<=40 and C(228,137,35) or C(255,181,57)) end
     if y==41 then paint(light,x,y,mode=='ramp' and C(255,207,105) or C(255,214,149,170)) end
    elseif mode=='ramp' and pc.rgbaR(c)<110 then
     paint(shade,x,y,C(68,39,33))
    end
   end end
  end
  local old=g.layers[3];s:deleteLayer(old)
  local l=s:newLayer();l.name='3 Тень';l.parent=g;l.opacity=mode=='blend' and 64 or 255
  l.blendMode=mode=='blend' and BlendMode.MULTIPLY or BlendMode.NORMAL
  s:newCel(l,1,shade,Point(0,0))
  local h=s:newLayer();h.name='4 Свет';h.parent=g;h.opacity=mode=='blend' and 105 or 255
  h.blendMode=mode=='blend' and BlendMode.SCREEN or BlendMode.NORMAL
  s:newCel(h,1,light,Point(0,0))
  for _,img in ipairs({shade,light}) do for it in img:pixels() do
   if pc.rgbaA(it())>0 then assert(on(occupied,it.x,it.y),'Painting outside form') end
  end end
 end
 local final=Image(s);local changed=0
 for it in original:pixels() do
  assert(pc.rgbaA(it())==pc.rgbaA(final:getPixel(it.x,it.y)),'Silhouette changed')
  if it()~=final:getPixel(it.x,it.y) then changed=changed+1 end
 end
 assert(changed>0)
 local stem=out..'/mira_head_style_'..mode..'_48x96_v1'
 s:saveAs(stem..'.aseprite');final:saveAs(stem..'.png')
 local big=Image(final);big:resize(384,768);big:saveAs(stem..'_8x.png')
 local check=app.open(stem..'.aseprite');local reopened=Image(check)
 for it in final:pixels() do assert(it()==reopened:getPixel(it.x,it.y)) end
 for i,g in ipairs(check.layers) do
  for j,img in ipairs(snapshots[i]) do
   local actual=full(g.layers[j]);for it in img:pixels() do assert(it()==actual:getPixel(it.x,it.y),'Original layer changed') end
  end
 end
 outputs[#outputs+1]=final
 report.variants[#report.variants+1]={mode=mode,changedPixels=changed}
end
local board=Image(99,31,ColorMode.RGB);board:clear(C(203,211,216))
for i,img in ipairs(outputs) do
 local head=Image(img,Rectangle(7,24,29,27));board:drawImage(head,Point((i-1)*33+2,2))
end
board:resize(990,310);board:saveAs(out..'/mira_head_style_comparison_v1.png')
local f=assert(io.open(out..'/mira_head_style_validation_v1.json','w'));f:write(json.encode(report));f:close()
print(json.encode(report))
