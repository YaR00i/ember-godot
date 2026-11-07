local out=assert(app.params.out)
local pc=app.pixelColor
local results={}
for _,name in ipairs{"mira_nearest_32x64","mira_clustered_32x64","mira_refined_32x64"} do
  local png=Image{fromFile=out.."/"..name..".png"}
  local s=Sprite{fromFile=out.."/"..name..".aseprite"}
  assert(png.width==32 and png.height==64,"PNG size")
  assert(s.width==32 and s.height==64 and #s.frames==1,"master dimensions/frame count")
  local composite=Image(s)
  assert(composite:isEqual(png),"reopened master differs from PNG")
  local used={};local count=0;local transparent=0
  for it in png:pixels() do
    local c=it();local a=pc.rgbaA(c)
    assert(a==0 or a==255,"partial alpha")
    if a==0 then transparent=transparent+1
    elseif not used[c] then used[c]=true;count=count+1 end
  end
  assert(transparent>0,"missing alpha")
  if name=="mira_refined_32x64" then
    assert(#s.layers==2,"expected separate detail layer")
    assert(count<=26,"palette limit")
  end
  results[#results+1]={file=name,width=s.width,height=s.height,layers=#s.layers,
    frames=#s.frames,opaqueColors=count,transparentPixels=transparent,
    reopenedCompositeEqualsPNG=true,binaryAlpha=true}
  s:close()
end
local f=assert(io.open(out.."/validation.json","w"));f:write(json.encode(results));f:close()
print(json.encode(results))
