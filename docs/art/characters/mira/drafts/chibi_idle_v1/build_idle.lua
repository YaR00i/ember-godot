-- Native Aseprite paper-cut motion study of approved separated Mira artwork.
-- No painted pixels are edited, and no Cubism rig/deformation is implied.
local dir=assert(app.params['dir'])
local source=dir..'/../chibi_layers_v2'
local input=assert(io.open(source..'/layers.json','r'))
local manifest=json.decode(input:read('*a'));input:close()
local count=50
local duration=0.08
local s=Sprite(manifest.width,manifest.height,ColorMode.RGB)
s:deleteLayer(s.layers[1])
for i=2,count do s:newEmptyFrame() end
local tracks={}
for i=#manifest.groups,1,-1 do
  local g=manifest.groups[i]
  local group=s:newGroup();group.name=g.name;group.isVisible=true
  for j=#g.layers,1,-1 do
    local item=g.layers[j]
    local layer=s:newLayer();layer.name=item.name;layer.parent=group;layer.isVisible=true
    tracks[#tracks+1]={info=item,group=g.name,layer=layer,img=Image{fromFile=source..'/'..item.file}}
  end
end
local function has(text,part) return text:find(part,1,true)~=nil end
local function round(n) return math.floor(n+0.5) end
local states={}
for f=1,count do
  local phase=2*math.pi*(f-1)/count
  local headY=-round(2*(1-math.cos(phase)))
  local bodyY=-round(1-math.cos(phase))
  local closed=f==27 or f==28
  local state={frame=f,durationMs=80,closed=closed,parts={}}
  for _,t in ipairs(tracks) do
    local draw=(t.group~='EyesOpen' or not closed) and (t.group~='EyesClosed' or closed)
    local dx,dy=0,headY
    if t.group=='Costume' then
      dy=bodyY
      if has(t.info.name,'LegBoot') then dy=0 end
      if has(t.info.name,'Skirt') or has(t.info.name,'RearCape') then dy=-round((1-math.cos(phase))/2) end
    elseif has(t.info.name,'FrontLock') then
      -- Only one pixel of delayed motion; no broad gaps or hairstyle redesign.
      local lag=round(math.sin(phase)*0.9)
      dx=has(t.info.name,'ViewerLeft') and -lag or lag
    end
    state.parts[#state.parts+1]={name=t.info.name,group=t.group,visible=draw,dx=dx,dy=dy}
    if draw then s:newCel(t.layer,f,t.img,Point(t.info.x+dx,t.info.y+dy)) end
  end
  s.frames[f].duration=duration
  states[#states+1]=state
end
local tag=s:newTag(s.frames[1],s.frames[count]);tag.name='Idle_Blink_Study'
assert(#s.layers==6 and #s.frames==count)
local function exportKeys(sprite,prefix)
  for _,f in ipairs({1,13,27,28,50}) do
    local img=Image(sprite.spec);img:drawSprite(sprite,f)
    img:saveAs(dir..'/'..prefix..string.format('%02d',f)..'.png')
  end
end
exportKeys(s,'key_')
s:saveAs(dir..'/mira_chibi_idle_v1.aseprite')
s:saveCopyAs(dir..'/mira_chibi_idle_v1.gif')
s:close()
local reopened=assert(app.open(dir..'/mira_chibi_idle_v1.aseprite'))
assert(#reopened.layers==6 and #reopened.frames==count)
for _,frame in ipairs(reopened.frames) do assert(math.abs(frame.duration-duration)<0.0001) end
exportKeys(reopened,'reopen_key_')
reopened:close()
local out=assert(io.open(dir..'/motion.json','w'));out:write(json.encode({width=manifest.width,height=manifest.height,frames=states}));out:close()
print('Idle study: 50 frames, 80ms, 4 second loop, 2 closed frames; 6 groups, 36 source layers. Native save/reopen exported.')
