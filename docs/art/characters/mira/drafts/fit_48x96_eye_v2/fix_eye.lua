-- Minimal native pixel retouch: viewer-right iris moves one pixel right.
local out=assert(app.params.out)
local original=assert(app.params.original)
local pc=app.pixelColor
local s=Sprite{fromFile=original.."/mira_palette32_48x96.aseprite"}
assert(s.width==48 and s.height==96 and #s.frames==1 and #s.layers==2)
local before=Image(s)
local details=Image(48,96,ColorMode.RGB)
for y=39,41 do
  details:drawPixel(24,y,before:getPixel(23,y))
  details:drawPixel(25,y,before:getPixel(24,y))
  details:drawPixel(26,y,before:getPixel(25,y))
end
local layer=s.layers[2]
layer.name="Viewer-right eye / one-pixel iris alignment"
s:newCel(layer,1,details,Point(0,0))
local after=Image(s)
local changed={}
for y=0,95 do for x=0,47 do
  local a,b=before:getPixel(x,y),after:getPixel(x,y)
  assert(pc.rgbaA(a)==pc.rgbaA(b),"alpha changed")
  if a~=b then
    assert(x>=24 and x<=26 and y>=39 and y<=41,"unexpected change outside eye")
    changed[#changed+1]={x=x,y=y}
  end
end end
assert(#changed==9,"unexpected changed pixel count")
local stem="mira_eye_fixed_48x96_v2"
after:saveAs(out.."/"..stem..".png")
s:saveAs(out.."/"..stem..".aseprite");s:close()
local reopened=Sprite{fromFile=out.."/"..stem..".aseprite"}
assert(Image(reopened):isEqual(after),"reopen differs")
assert(Image{fromFile=out.."/"..stem..".png"}:isEqual(after),"PNG differs")
reopened:close()
local big=Image(after);big:resize{width=384,height=768,method="nearest"}
big:saveAs(out.."/"..stem.."_8x.png")
local full=Image(104,96,ColorMode.RGB)
full:clear(pc.rgba(204,211,216,255));full:drawImage(before,Point(0,0));full:drawImage(after,Point(56,0))
full:resize{width=832,height=768,method="nearest"};full:saveAs(out.."/comparison_8x.png")
local faceBefore=Image(before,Rectangle(12,34,19,11))
local faceAfter=Image(after,Rectangle(12,34,19,11))
local faces=Image(40,11,ColorMode.RGB)
faces:clear(pc.rgba(204,211,216,255));faces:drawImage(faceBefore,Point(0,0));faces:drawImage(faceAfter,Point(21,0))
faces:resize{width=640,height=176,method="nearest"};faces:saveAs(out.."/eye_comparison_16x.png")
local used={};local count=0
for it in after:pixels() do local c=it();if pc.rgbaA(c)>0 and not used[c] then used[c]=true;count=count+1 end end
local report={status="DRAFT / awaiting visual approval",width=48,height=96,
  eye="viewer-right / character-left",shift={x=1,y=0},changedPixels=changed,
  unchangedOutsideEye=true,unchangedAlpha=true,opaqueColors=count,reopenEqualsPNG=true,layers=2}
local f=assert(io.open(out.."/validation.json","w"));f:write(json.encode(report));f:close()
print(json.encode(report))
