-- Lua presentation engine for bundled, data-only layouts.
-- No XML reader and no interception of ui.window or plugin registrations.
local B = dofile("lib/pack_bindings.lua")
local R = {}
local instances = {} -- private to this renderer module/environment; never write a plugin's inherited globals
local unpack = table.unpack
local EMPTY = {} -- read-only default for missing source tables
local WHITE = {1, 1, 1, 1}
-- Inventory captions in the classic client share this neutral ink, even
-- on skins with a saturated default label color. Explicit colors still win.
local classicTitle={192/255,192/255,192/255,1}
local retainedGroups=setmetatable({},{__mode="k"})
local DEFAULT = {text={0.92,0.92,0.9,1}, disabled={0.5,0.5,0.5,1}, background={0.08,0.08,0.09,0.96},
                 border={0.42,0.42,0.4,1}, hp={0.68,0.13,0.1,1}, mana={0.12,0.25,0.72,1}}
local supported = {Screen=true, Page=true, TabBox=true, Label=true, StaticText=true, Button=true, Gauge=true,
  InvSlot=true, SpellGem=true, HotButton=true, Editbox=true, Slider=true, Listbox=true, Combobox=true,
  STMLbox=true, StaticAnimation=true, StaticTintedBlendAnimation=true, StaticFrame=true, StaticHeader=true,
  LayoutBox=true, HorizontalLayoutBox=true, VerticalLayoutBox=true, TileLayoutBox=true, TemplateContainer=true}

-- Placement entries are private to a traversal. A synchronous presenter may
-- borrow its draw rectangles. General draws and visitors still own theirs.
local placementPool,activePlacements={},{}
local activeFrame,paintFilter,paintProvider,borrowDrawRects
local underlayPrefix,cullClipped,passiveHotbar
local clipLeft,clipTop,clipRight,clipBottom
local drawClipDepth=0
local function borrowPlacements()
  local depth=#activePlacements+1
  local scratch=placementPool[depth]
  if not scratch then
    scratch={items={},flow={},flexible={},ordered={},records={}}
    if depth<=16 then placementPool[depth]=scratch end
  end
  activePlacements[depth]=scratch
  return scratch
end
local function clearList(list)
  for i=#list,1,-1 do list[i]=nil end
end
local function releasePlacements()
  local depth=#activePlacements
  local scratch=activePlacements[depth]
  activePlacements[depth]=nil
  if #scratch.items>512 then
    placementPool[depth]=nil
    return -- do not retain unusually large scratch arrays
  end
  for i=#scratch.items,1,-1 do
    local entry=scratch.items[i]
    if entry.rect and entry.rect==entry.scratchRect then entry.rect.paintedChromeNode=nil end
    entry.node,entry.rect,entry.under=nil,nil,nil
    scratch.items[i]=nil
  end
  clearList(scratch.flow);clearList(scratch.flexible);clearList(scratch.ordered)
end
local function presenterCall(screen,fn,...)
  local placementDepth=#activePlacements
  local clipDepth=drawClipDepth
  local left,top,right,bottom=clipLeft,clipTop,clipRight,clipBottom
  local previousScreen,previousOwner=B.PushPresenter(screen)
  local outerFrame=activeFrame
  if not outerFrame then
    local getFrameCount=rawget(ui,"MemoFrame") or rawget(ui,"GetFrameCount")
    if getFrameCount then activeFrame=getFrameCount() end
  end
  local ok,result=pcall(fn,...)
  activeFrame=outerFrame
  clipLeft,clipTop,clipRight,clipBottom=left,top,right,bottom
  B.PopPresenter(previousScreen,previousOwner)
  -- Restore only clips and traversal storage acquired by this scope. A
  -- presenter can catch a nested draw failure and continue its own draw.
  while drawClipDepth>clipDepth do
    ui.PopClipRect();drawClipDepth=drawClipDepth-1
  end
  while #activePlacements>placementDepth do releasePlacements() end
  return ok,result
end

local infinity=math.huge
local function number(value, default)
  if value==nil then return default or 0 end
  if value==0 or value==1 then return value end
  local n = tonumber(value)
  if n and n<infinity and n>-infinity then return n end
  return default or 0
end
local function clamp(value, low, high) return math.max(low, math.min(high, value)) end
local function truth(value) return value == true or value == 1 or value == "true" end
-- Source tints frequently share the same channels. Checked scalar keys
-- let repeated live tints keep their exact numeric values without converting
-- all four channels across the C boundary for each label and sprite.
local unitChannels={[0]=true,[1]=true}
local extraUnitTints=0
local function components(value)
  local r,g,b,a=value.r or value.R or value[1],value.g or value.G or value[2],
    value.b or value.B or value[3],value.a or value.Alpha or value[4]
  -- Source and host colors are normally already four unit floats. Keep the
  -- byte, sparse, string and non-finite forms available to other callers.
  if unitChannels[r] and unitChannels[g] and unitChannels[b] and unitChannels[a] then return r,g,b,a end
  if type(r)=="number" and type(g)=="number" and type(b)=="number" and type(a)=="number"
      and r>=0 and r<=1 and g>=0 and g<=1 and b>=0 and b<=1 and a>=0 and a<=1 then
    if extraUnitTints<64 then
      unitChannels[r],unitChannels[g],unitChannels[b],unitChannels[a]=true,true,true,true
      extraUnitTints=extraUnitTints+1
    end
    return r,g,b,a
  end
  r,g,b=number(r),number(g),number(b)
  if a~=nil then a=number(a) end
  local unit = math.max(r,g,b, a or 0) > 1 and 255 or 1
  return r/unit,g/unit,b/unit,(a == nil and unit or a)/unit
end
local function color(value, default)
  if type(value) ~= "table" then return default or WHITE end
  return {components(value)}
end
local function flag(group, member) return ui[group] and ui[group][member] or 0 end
local function emit(instance, key, message)
  if not instance.messages[key] then instance.messages[key] = message end
end
local function find(instance, category, name)
  if type(name) ~= "string" or name == "" then return nil end
  local entries = instance.index and instance.index[category]
  if not entries then return nil end
  if entries[name] then return entries[name] end
  local folded = instance.folded[category]
  if not folded then
    folded = {}; instance.folded[category] = folded
    for key, value in pairs(entries) do folded[key:lower()] = value end
  end
  return folded[name:lower()]
end
local function load(instance, path, baseOnly)
  local root=instance.dataRoot or "lib/compiled"
  if type(path) ~= "string" or path:sub(1,#root+1)~=root.."/"
      or not path:match("^lib/[%w_./-]+%.lua$")
      or path:find("..",1,true) or path:find("//",1,true) then
    return nil, "Invalid layout-data path"
  end
  local ok,data
  if root=="lib/layouts" then
    if baseOnly then ok,data=pcall(B.Call,"interfaces","LoadBase",path)
    else ok,data=pcall(dofile,path) end
  else
    -- Explicit developer profiles can still use the optional local data service.
    -- Shipped profiles always use lib/layouts and never inspect stale ui-data.
    ok,data=pcall(B.Call,"interfaces","LoadData",path,baseOnly==true)
  end
  if not ok or type(data) ~= "table" then return nil, "Cannot load packaged layout: " .. path end
  return data
end
local function inflate(node,depth)
  if type(node)~="table" or (depth or 0)>64 then return nil end
  if node.type then return node end
  if type(node[1])~="string" then return nil end
  local r,a,art=node[5] or {},node[6] or {},node[10] or {}
  local mask=number(a[9])
  local result={type=node[1],item=node[2],name=node[3] or node[2],source=node[4],
    rect={x=r[1],y=r[2],w=r[3],h=r[4]},
    anchors={topToTop=a[1],bottomToTop=a[2],leftToLeft=a[3],rightToLeft=a[4],
      top=a[5],bottom=a[6],left=a[7],right=a[8],
      explicit={top=mask&1~=0,bottom=mask&2~=0,left=mask&4~=0,right=mask&8~=0}},
    text=node[7],font=node[8],colors=node[9] or {},
    art={animation=art[1],background=art[2],template=art[3],drawTemplate=art[4]},
    eqType=node[11],fields=node[12] or {},children={},slot=node[14],gaugeEqType=node[15]}
  for _,child in ipairs(node[13] or {}) do
    local expanded=inflate(child,(depth or 0)+1);if not expanded then return nil end
    result.children[#result.children+1]=expanded
  end
  return result
end

-- A prepared plan may register after its final layout changes. Retained
-- geometry is relative to the parent. Visibility and input stay live.
function R.RetainLayout(node)
  local source=node.children
  if not source or #source==0 then return end
  if retainedGroups[node] and retainedGroups[node].source==source then return end
  local kind=node.type
  local layout=(node.fields or EMPTY).Layout
  local flow=layout and layout~="" or kind=="HorizontalLayoutBox" or kind=="VerticalLayoutBox" or kind=="TileLayoutBox"
  local leaves=true
  for _,child in ipairs(source)do
    if child.type=="Screen" or child.type=="Page" or child.children and #child.children>0 then leaves=false end
    R.RetainLayout(child)
  end
  if #source<=512 then retainedGroups[node]={source=source,flow=flow,leaves=leaves} end
end

local function inheritFields(instance,node)
  local defaults=(instance.index.defaults or EMPTY)[node.type]
  if not defaults then return end
  local meta=instance.fieldDefaults[defaults]
  if not meta then meta={__index=defaults};instance.fieldDefaults[defaults]=meta end
  node.fields=setmetatable(node.fields or {},meta)
end

local function hudPage(instance,index)
  if index.portable~=1 or instance.dataRoot~="lib/layouts" or not index.skin
      or B.Function("assets","InterfaceImageByHash") or not B.Function("assets","InterfaceImage") then return end
  local page=load(instance,"lib/layouts/hud-page.lua")
  if not page or type(page.skin)~="string" or page.skin:lower()~=index.skin:lower() or type(page.path)~="string" or #page.path~=75
      or not page.path:match("^assets/[0-9a-f]+%.png$") or type(page.cells)~="table" then return end
  local function dimension(n)return math.type(n)=="integer" and n>=1 and n<=2048 end
  if not dimension(page.w) or not dimension(page.h) then return end
  for _,cell in pairs(page.cells) do
    if type(cell)~="table" or not dimension(cell[1]) or not dimension(cell[2])
        or not dimension(cell[3]) or not dimension(cell[4])
        or cell[1]+cell[3]>=page.w or cell[2]+cell[4]>=page.h then return end
  end
  return {path=page.path,w=page.w,h=page.h,cells=page.cells}
end

function R.New(profile)
  profile = profile or {}
  local key = tostring(profile.id or profile.source or profile) .. "\n" .. tostring(profile.index)
    .. "\n" .. tostring(profile.revision or profile.generation or "")
  if instances[key] then return instances[key] end
  local instance = {profile=profile, messages={}, folded={}, plans={}, textures={}, spriteFrames={}, controls={}, preflight={},buckets={},baseBuckets={},
    chromeMetrics=setmetatable({},{__mode="k"}),mergedTemplates={},controlTint={},fieldDefaults={}}
  instance.dataRoot=type(profile.index)=="string" and profile.index:match("^(lib/layouts)/") or "lib/compiled"
  local index, why = load(instance, profile.index or "lib/compiled/index.lua")
  if index and profile.source~=nil and (type(profile.source)~="string" or type(index.skin)~="string"
      or index.skin:lower()~=profile.source:lower()) then
    why="Packaged layout data does not match the selected interface: "..tostring(profile.source)
    index=nil -- inherited Default data cannot stand in for an uncompiled selected skin
  end
  if index and (index.version == 1 or index.version == 2) then
    if profile.id~="default" and B.Function("interfaces",instance.dataRoot=="lib/layouts" and "LoadBase" or "LoadData") then
      local parent=load(instance,profile.index or "lib/compiled/index.lua",true)
      if type(parent)=="table" and (parent.version==1 or parent.version==2) then
        for _,category in ipairs({"windows","images","animations","templates","defaults","sources"}) do
          local merged,keys={},{}
          for name,value in pairs(parent[category] or {}) do merged[name]=value;keys[name:lower()]=name end
          for name,value in pairs(index[category] or {}) do
            local previous=keys[name:lower()];if previous then merged[previous]=nil end
            merged[name]=value;keys[name:lower()]=name
          end
          index[category]=merged
        end
      end
    end
    instance.index = index
    instance.hudPage=hudPage(instance,index)
    for n, item in ipairs(index.diagnostics or {}) do
      emit(instance,"compile:"..n, tostring(item.kind or "source") .. ": " .. tostring(item.name or item.message or item.file or ""))
    end
  else
    instance.index = {windows={},images={},animations={},templates={},style={}}
    emit(instance,"layout",why or "Unsupported layout-data version; reinstall the UI pack in Add-ons")
  end
  instance.style = instance.index.style or {}
  for _,entry in pairs(instance.index.templates or {}) do
    inheritFields(instance,entry)
  end
  instance.palette = {}
  for name, value in pairs(DEFAULT) do instance.palette[name] = value end
  for name, value in pairs(instance.style.palette or {}) do instance.palette[name] = color(value) end
  instances[key] = instance
  return instance
end

function R.Resolve(screen, instance)
  if not instance then return nil end
  local alias = (instance.profile.screenAliases or EMPTY)[screen]
    or (find(instance,"windows",screen) and screen) or B.Template(screen)
  if instance.plans[alias] ~= nil then return instance.plans[alias] or nil end
  local path = find(instance, "windows", alias)
  if not path then
    emit(instance,"screen:"..alias,"No authored layout for "..alias.."; using the themed functional presentation")
    instance.plans[alias] = false; return nil
  end
  local plan,why
  if instance.index.storage=="buckets-v1" then
    local hash=path:match("/([%x]+)%.lua$")
    if hash then
      local bucket=string.format(instance.dataRoot.."/buckets/%02x.lua",tonumber(hash:sub(1,2),16)%32)
      if instance.buckets[bucket]==nil then instance.buckets[bucket]=load(instance,bucket) or false end
      plan=instance.buckets[bucket] and instance.buckets[bucket][path]
      if not plan then
        if instance.baseBuckets[bucket]==nil then
          instance.baseBuckets[bucket]=load(instance,bucket,true) or false
        end
        plan=instance.baseBuckets[bucket] and instance.baseBuckets[bucket][path]
      end
    end
    why="Cannot find compiled window in its own or inherited bucket: "..tostring(alias)
  else plan,why=load(instance,path) end
  if not plan then emit(instance,"plan:"..alias,why); instance.plans[alias]=false; return nil end
  if instance.index.encoding=="node-tuples-v1" then
    plan=inflate(plan,0)
    if not plan then emit(instance,"plan:"..alias,"Malformed compact control graph: "..alias);instance.plans[alias]=false;return nil end
  end
  local function hydrate(node)
    inheritFields(instance,node)
    if not node._packColorsNormalized then
      for name,c in pairs(node.colors or {}) do
        node.colors[name]={number(c.r or c.R or c[1])/255,number(c.g or c.G or c[2])/255,
          number(c.b or c.B or c[3])/255,number(c.a or c.Alpha or c[4],255)/255}
      end
      node._packColorsNormalized=true
    end
    for _,child in ipairs(node.children or {}) do hydrate(child) end
  end
  hydrate(plan)
  if instance.index.encoding=="node-tuples-v1" and instance.index.portable==1 then R.RetainLayout(plan) end
  -- These are the renderer's stable authored plans. Prepared presenter copies
  -- can change size, artwork and fields and must use live measurements.
  instance.chromeMetrics[plan]={}
  instance.plans[alias] = plan
  return plan
end

function R.Diagnostics(instance)
  if not instance or not instance.messages then instance = R.New(instance) end
  local out = {}
  for _, message in pairs(instance.messages) do out[#out+1] = message end
  table.sort(out)
  return out
end

local function selector(instance, role)
  local chosen = instance.style[role]
  return type(chosen)=="table" and chosen.template or chosen
end
local function gaugeRole(name)
  name=tostring(name):lower()
  if name:find("target",1,true) then return "target" end
  if name:find("mana",1,true) then return "mana" end
  if name:find("endur",1,true) or name:find("stamina",1,true) or name:find("fatigue",1,true)
      or name:find("stagauge",1,true) then return "endurance" end
  if name:find("cast",1,true) then return "casting" end
  if name:find("experience",1,true) or name:find("xp",1,true) or name:find("altadv",1,true)
      or name=="aa" or name:find(".aa",1,true) then return "experience" end
  return "hp"
end
local function template(instance, reference, depth)
  if not reference or reference=="" then return nil end
  if type(reference)=="table" then return reference.fields or reference end
  local cache=not depth and instance.index.portable==1 and instance.mergedTemplates
  if cache and cache[reference] then return cache[reference] end
  depth = depth or 0
  if depth > 8 then emit(instance,"template-cycle:"..reference,"Cyclic artwork template: "..reference); return nil end
  local entry = find(instance,"templates",reference)
  if not entry then return nil end
  local fields = entry.fields or entry
  if fields.Template and fields.Template~="" and fields.Template~=reference then
    local base = template(instance,fields.Template,depth+1)
    if base then
      local merged={}
      for k,v in pairs(base) do merged[k]=v end
      for k,v in pairs(fields) do merged[k]=v end
      if cache then cache[reference]=merged end
      return merged
    end
  end
  return fields
end
local function nodeTemplate(instance, node, role)
  local a,f = node.art or EMPTY, node.fields or EMPTY
  -- SIDL Control.DrawTemplate is window chrome. A Button can additionally
  -- declare its own state sprites, either inline or via Template. Do not let
  -- the surrounding window hide those sprites (including currency decals).
  if role=="Button" and node.type=="Button" then
    local ref=a.drawTemplate
    if not ref or ref=="" then ref=f.DrawTemplate end
    local draw=ref and ref~="" and find(instance,"templates",ref)
    if draw and draw.type=="WindowDrawTemplate" then
      return template(instance,f.ButtonDrawTemplate) or template(instance,a.template),template(instance,ref)
    end
    -- A runtime-populated decal with no authored base (combat state, target
    -- buffs) must not acquire the skin's generic text-button background.
    if f.DecalSize and not f.ButtonDrawTemplate and (not a.template or a.template=="")
        and (not ref or ref=="") then return EMPTY end
  end
  local selected=template(instance,a.drawTemplate) or template(instance,f[role.."DrawTemplate"])
    or template(instance,a.template)
  if selected then return selected end
  local chosen
  if role=="Gauge" then
    local entry=(instance.style.gauges or {})[gaugeRole(node.name)]
    chosen=type(entry)=="table" and entry.template or entry
  end
  return template(instance,chosen) or template(instance,selector(instance,role:lower()))
end
local function frame(entry, at)
  if not entry then return nil end
  local frames = entry.frames or {}
  if #frames==0 then return nil end
  if at then return frames[clamp(math.floor(at)+1,1,#frames)] end
  if not truth(entry.cycle) or #frames==1 then return frames[1] end
  local total=0; for _, part in ipairs(frames) do total=total+math.max(1,number(part.duration,1000)) end
  local schedule=rawget(ui,"Clock") and rawget(ui,"RedrawIn")
  local clock=((schedule and ui.Clock() or ui.GetTime())*1000)%total
  for _, part in ipairs(frames) do
    clock=clock-math.max(1,number(part.duration,1000))
    if clock<0 then
      if schedule then schedule(-clock/1000) end
      return part
    end
  end
  return frames[#frames]
end
-- These local resources share the selected source's exact animation crops and
-- dimensions. They are compatible artwork fallbacks, not recovered originals.
-- Keep unrelated same-name atlases out: their cells can have different meanings.
local sharedImages={
  ["uifiles/qqcustom-stock/cs_buttons.bmp"]={path="uifiles/qqui-stock/CS_Buttons.bmp",w=256,h=256},
  ["uifiles/qqui-stock/buff_background.tga"]={path="uifiles/DuxaUI-stock/Buff_Background.tga",w=64,h=128},
}
local function image(instance, name, clock, entry)
  if entry==nil then entry=find(instance,"images",name) end
  if not entry or not (entry.path or entry.interface_path) then
    emit(instance,"image:"..tostring(name),"Missing compiled image reference: "..tostring(name)); return nil
  end
  local page=instance.hudPage
  local cell=page and page.cells[entry.interface_path]
  if cell then
    if page.frame~=clock then
      local texture,w,h=B.Call("assets","InterfaceImage",page.path)
      page.frame=clock
      page.texture=w==page.w and h==page.h and texture or nil
    end
    if page.texture then return page.texture,cell[3],cell[4],cell end
  end
  local cacheKey=entry.interface_path or entry.path
  local cached=instance.textures[cacheKey]
  if cached and cached.frame==clock then
    return cached.texture,cached.w,cached.h
  end
  local texture,w,h
  if entry.interface_path then
    -- The packager hashes each PNG's dimensions and decoded RGBA. A supporting client
    -- can reacquire a resident atlas without repeating a filesystem lookup.
    if instance.hasImageByHash==nil then
      instance.hasImageByHash=B.Function("assets","InterfaceImageByHash")~=nil
    end
    if instance.hasImageByHash then texture,w,h=B.Call("assets","InterfaceImageByHash",entry.interface_path) end
    if not texture then texture,w,h=B.Call("assets","InterfaceImage",entry.interface_path) end
  end
  if not texture and entry.path then texture,w,h=B.Call("assets","Image",entry.path) end
  if not cached then
    cached={shared=entry.path and sharedImages[entry.path:lower()]}
    instance.textures[cacheKey]=cached
  end
  local shared=not texture and cached.shared
  if shared then
    local fallback,fw,fh=B.Call("assets","Image",shared.path)
    if fallback and fw==shared.w and fh==shared.h then
      texture,w,h=fallback,fw,fh
      if not cached.reportedFallback then
        emit(instance,"shared-image:"..name,"Missing original artwork: "..entry.path
          .."; using compatible shared artwork: "..shared.path)
        cached.reportedFallback=true
      end
    end
  end
  cached.frame,cached.texture,cached.w,cached.h=clock,texture,w,h
  if not texture and not cached.reportedMissing then
    emit(instance,"image:"..name,"Missing artwork: "..tostring(entry.path or entry.interface_path))
    cached.reportedMissing=true
  end
  return texture,w,h
end

-- Duxa names the four book panels differently from its inherited Default
-- layout. Permit only those exact single-frame pairs whose sheet and crop
-- still agree. Never remap the missing file itself or an unrelated sprite.
local function bookPanel(instance,name,part,clock,entry)
  local panel=name:match("^A_Book([1-4])$")
  if not panel then return end
  entry=entry or find(instance,"images",part.image)
  if not entry or not entry.path or entry.path:lower()~="uifiles/duxaui-stock/default_book0"..panel..".tga" then return end
  local source=find(instance,"animations",name)
  local donor=find(instance,"animations","Default_SpellBook"..panel)
  if not source or #(source.frames or EMPTY)~=1 or not donor or #(donor.frames or EMPTY)~=1
      or truth(donor.grid) then return end
  local frame=donor.frames[1]
  local a,b=part.rect,frame.rect
  if not a or not b or a.x~=b.x or a.y~=b.y or a.w~=b.w or a.h~=b.h then return end
  local sheet=find(instance,"images",frame.image)
  if not sheet or not sheet.interface_path or not sheet.path
      or sheet.path:lower()~="uifiles/default/default_spellbook0"..panel..".tga"
      or sheet.width~=entry.width or sheet.height~=entry.height then return end
  local texture,w,h,cell=image(instance,frame.image,clock,sheet)
  if texture and w==sheet.width and h==sheet.height then
    emit(instance,"book-panel:"..name,"Using compatible Default artwork for "..name..": "..sheet.path)
    return texture,w,h,cell
  end
end

local function finite(value)
  local n=tonumber(value)
  return n and n==n and n~=math.huge and n~=-math.huge and n or nil
end
local function spriteUV(instance,name,part,tw,th,cell)
  local crop=part and part.rect
  local x,y,w,h=0,0,tw,th
  if crop then
    local cx,cy=finite(crop.x),finite(crop.y)
    local cw,ch=finite(crop.w),finite(crop.h)
    if not cx or not cy or not cw or not ch or cx<0 or cy<0 or cw<=0 or ch<=0 or cx+cw>tw or cy+ch>th then
      emit(instance,"crop:"..name,"Artwork crop is outside its actual texture: "..name);return false
    end
    x,y,w,h=cx,cy,cw,ch
  end
  if cell then
    x,y=cell[1]+x,cell[2]+y
    tw,th=instance.hudPage.w,instance.hudPage.h
  end
  return x/tw,y/th,(x+w)/tw,(y+h)/th
end
local function resolveAnimation(instance,name,at,clock)
  local animation=find(instance,"animations",name)
  if animation and truth(animation.grid) then
    emit(instance,"grid:"..name,"Grid artwork requires a resolved host cell: "..name)
    return false -- ItemIcon/ChildArt/GemInfo provide actual cells; never paint a whole item atlas.
  end
  local part=frame(animation,at)
  local texture,tw,th,cell=image(instance,part and part.image or name,clock)
  if not texture and part then texture,tw,th,cell=bookPanel(instance,name,part,clock) end
  if not texture or not tw or not th or tw<=0 or th<=0 then return false end
  local u0,v0,u1,v1=spriteUV(instance,name,part,tw,th,cell)
  if u0==false then return false end
  return texture,u0,v0,u1,v1
end
local function packagedSprite(instance,name)
  local sprite=instance.spriteFrames[name]
  if not sprite then
    sprite={name=name}
    local animation=find(instance,"animations",name)
    if animation and truth(animation.grid) then
      sprite.grid=true
      emit(instance,"grid:"..name,"Grid artwork requires a resolved host cell: "..name)
    elseif animation and truth(animation.cycle) and #(animation.frames or EMPTY)>1 then
      sprite.cycle=animation
    else sprite.still=animation and (animation.frames or EMPTY)[1] end
    instance.spriteFrames[name]=sprite
  end
  return sprite
end

local function refreshSprite(instance,sprite,clock)
  sprite.clock=clock
  if sprite.grid then return end
  local part=sprite.still or sprite.cycle and frame(sprite.cycle)
  local name=part and part.image or sprite.name
  if sprite.imageName~=name then
    sprite.imageName=name
    sprite.atlas=find(instance,"images",name) or false
    if not sprite.atlas then emit(instance,"image:"..name,"Missing compiled image reference: "..name) end
  end
  if not sprite.atlas then sprite.texture=nil;return end
  local texture,w,h,cell=image(instance,name,clock,sprite.atlas)
  if not texture and part then texture,w,h,cell=bookPanel(instance,sprite.name,part,clock,sprite.atlas) end
  if not texture or not w or not h or w<=0 or h<=0 then sprite.texture=nil;return end
  -- Only the texture lease is frame-local. A crop remains valid while both
  -- its selected animation frame and the current atlas dimensions match.
  if sprite.part~=part or sprite.width~=w or sprite.height~=h or sprite.cell~=cell then
    sprite.u0,sprite.v0,sprite.u1,sprite.v1=spriteUV(instance,sprite.name,part,w,h,cell)
    sprite.uvRevision=(sprite.uvRevision or 0)+1
    sprite.part,sprite.width,sprite.height,sprite.cell=part,w,h,cell
  end
  sprite.texture=sprite.u0~=false and texture or nil
end

local function drawTint(tint)
  if tint~=WHITE and type(tint)=="table" then return components(tint) end
  return 1,1,1,1
end

local function drawAnimation(instance, name, x, y, w, h, tint, at, fill, vertical, opacity)
  if not name or name=="" or w<=0 or h<=0 then return false end
  local sprite=not at and instance.spriteFrames and instance.spriteFrames[name]
  if not sprite and type(name)~="string" then return false end
  local clock=activeFrame or (rawget(ui,"MemoFrame") or ui.GetFrameCount)()
  local texture,u0,v0,u1,v1
  if not sprite then
    if not at and instance.index.portable==1 then sprite=packagedSprite(instance,name)
    else texture,u0,v0,u1,v1=resolveAnimation(instance,name,at,clock) end
  end
  if sprite then
    -- The image belongs to this frame, the deadline to each window using it.
    if sprite.clock~=clock or sprite.cycle then refreshSprite(instance,sprite,clock) end
    texture,u0,v0,u1,v1=sprite.texture,sprite.u0,sprite.v0,sprite.u1,sprite.v1
  end
  if not texture then return false end
  if fill and fill<1 then
    if vertical then
      y,h=y+h*(1-fill),h*fill
      v0=v1-(v1-v0)*fill
    else
      w=w*fill
      u1=u0+(u1-u0)*fill
    end
  end
  local r,g,b,a=1,1,1,1
  if tint and tint~=WHITE and type(tint)=="table" then r,g,b,a=components(tint) end
  ui.DrawImage(texture,x,y,x+w,y+h,u0,v0,u1,v1,r,g,b,a*(opacity or 1))
  return true
end
function R.Animation(instance, name, area, tint, at)
  if type(name)~="string" or name=="" then return false end
  return drawAnimation(instance,name,area.x,area.y,area.w,area.h,tint,at)
end
local function naturalSize(instance, animation)
  local part=frame(find(instance,"animations",animation),0)
  if part then return math.max(0,number(part.rect.w)),math.max(0,number(part.rect.h)) end
  local entry=find(instance,"images",animation)
  return entry and math.max(0,number(entry.width or entry.declaredWidth)) or 0,
    entry and math.max(0,number(entry.height or entry.declaredHeight)) or 0
end
local function natural(instance,animation)
  if type(animation)~="string" or animation=="" then return 0,0 end
  if instance.index.portable~=1 then return naturalSize(instance,animation) end
  local sizes=instance.naturalSizes
  if not sizes then sizes={};instance.naturalSizes=sizes end
  local size=sizes[animation]
  if not size then
    size={naturalSize(instance,animation)}
    sizes[animation]=size
  end
  return size[1],size[2]
end
local function rect(x,y,w,h) return {x=x,y=y,w=math.max(0,w),h=math.max(0,h)} end

local function framePieces(instance,f,x,y,w,h,scale,edgesOnly,piece)
  local function size(name) local a,b=natural(instance,name);return a*scale,b*scale end
  local tl,tr,bl,br=f.TopLeft,f.TopRight,f.BottomLeft,f.BottomRight
  local ol,ot=number(f.OverlapLeft)*scale,number(f.OverlapTop)*scale
  local oright,ob=number(f.OverlapRight)*scale,number(f.OverlapBottom)*scale
  local center=f.Middle or f.Center
  local noCaps=not tl and not tr and not bl and not br
    and not f.LeftTop and not f.LeftBottom and not f.RightTop and not f.RightBottom
  -- Three-piece horizontal/vertical templates use the full destination cross
  -- axis, while retaining the end pieces' natural length on the stretch axis.
  if noCaps and not f.Top and not f.Bottom then
    local lw,rw=size(f.Left),size(f.Right)
    piece(f.Left,x,y,lw,h)
    if not edgesOnly then piece(center,x+lw-ol,y,w-lw-rw+ol+oright,h) end
    piece(f.Right,x+w-rw,y,rw,h)
    return
  end
  if noCaps and not f.Left and not f.Right then
    local _,th=size(f.Top);local _,bh=size(f.Bottom)
    piece(f.Top,x,y,w,th)
    if not edgesOnly then piece(center,x,y+th-ot,w,h-th-bh+ot+ob) end
    piece(f.Bottom,x,y+h-bh,w,bh)
    return
  end

  local tlw,tlh=size(tl);local trw,trh=size(tr)
  local blw,blh=size(bl);local brw,brh=size(br)
  local lw,rw=size(f.Left),size(f.Right)
  local _,th=size(f.Top);local _,bh=size(f.Bottom)
  local ltw,lth=size(f.LeftTop);local lbw,lbh=size(f.LeftBottom)
  local rtw,rth=size(f.RightTop);local rbw,rbh=size(f.RightBottom)
  -- Caps are independent artwork. Only the middle strips stretch.
  local leftTop,leftBottom=tlh+lth,blh+lbh
  local rightTop,rightBottom=trh+rth,brh+rbh
  piece(tl,x,y,tlw,tlh)
  piece(f.Top,x+tlw-ol,y,w-tlw-trw+ol+oright,th)
  piece(tr,x+w-trw,y,trw,trh)
  piece(f.Left,x,y+leftTop-ot,lw,h-leftTop-leftBottom+ot+ob)
  if not edgesOnly then piece(center,x+lw-ol,y+th-ot,w-lw-rw+ol+oright,h-th-bh+ot+ob) end
  piece(f.Right,x+w-rw,y+rightTop-ot,rw,h-rightTop-rightBottom+ot+ob)
  piece(bl,x,y+h-blh,blw,blh)
  piece(f.Bottom,x+blw-ol,y+h-bh,w-blw-brw+ol+oright,bh)
  piece(br,x+w-brw,y+h-brh,brw,brh)
  piece(f.LeftTop,x,y+tlh,ltw,lth)
  piece(f.LeftBottom,x,y+h-blh-lbh,lbw,lbh)
  piece(f.RightTop,x+w-rtw,y+trh,rtw,rth)
  piece(f.RightBottom,x+w-rbw,y+h-brh-rbh,rbw,rbh)
end
local function frameInstructions(instance,reference,f,width,height,scale,edgesOnly,cacheInline)
  -- Bundled frames can share geometry wherever a window of the same size is
  -- placed. Ad hoc templates keep their live table semantics.
  if instance.dataRoot~="lib/layouts" or instance.index.portable~=1 then return nil end
  local key=type(reference)=="string" and reference or cacheInline and f
  if not key then return nil end
  local all=instance.frameInstructions
  if not all then all=setmetatable({},{__mode="k"});instance.frameInstructions=all end
  local variants=all[key]
  if not variants then variants={};all[key]=variants end
  edgesOnly=not not edgesOnly
  for _,entry in ipairs(variants) do
    if entry.w==width and entry.h==height and entry.scale==scale and entry.edges==edgesOnly then
      return entry.quads
    end
  end
  local quads={contained=true}
  framePieces(instance,f,0,0,width,height,scale,edgesOnly,function(name,x,y,w,h)
    if type(name)=="string" and name~="" and w>0 and h>0 then
      if x<0 or y<0 or x+w>width or y+h>height then quads.contained=false end
      quads[#quads+1]={packagedSprite(instance,name),x,y,x+w,y+h}
    end
  end)
  -- Bound the cache when a window is continuously resized.
  local nextSlot=variants.nextSlot or 1
  variants[nextSlot]={w=width,h=height,scale=scale,edges=edgesOnly,quads=quads}
  variants.nextSlot=nextSlot%16+1
  return quads
end

-- The native layout owns geometry and UVs only. Every texture slot, including
-- a hole after an eviction, is rewritten before a draw. Keep one small lease
-- array per variant so the steady path needs no Lua tables or callbacks.
local function paintLayout(instance,quads,clock,x,y,r,g,b,a)
  local compile,draw=rawget(ui,"CompileImageLayout"),rawget(ui,"DrawImageLayout")
  if not compile or not draw then return end
  local textures=quads.textures
  if not textures then textures={};quads.textures=textures end
  local dirty,any=quads.compiler~=compile,false
  for i,q in ipairs(quads) do
    local sprite=q[1]
    if sprite.clock~=clock or sprite.cycle then refreshSprite(instance,sprite,clock) end
    textures[i]=sprite.texture
    if sprite.texture then
      any=true
      if q[6]~=sprite.uvRevision then dirty=true end
    end
  end
  if not any then return false end
  if dirty then
    local records={}
    for i,q in ipairs(quads) do
      local s=q[1]
      if s.texture then
        records[i]={q[2],q[3],q[4],q[5],s.u0,s.v0,s.u1,s.v1}
        q[6]=s.uvRevision
      else
        -- A later recovery must replace the placeholder UVs even if the
        -- recovered texture has exactly the same dimensions as the old one.
        records[i]={q[2],q[3],q[4],q[5],0,0,1,1}
        q[6]=nil
      end
    end
    local ok,layout=pcall(compile,records)
    quads.layout,quads.compiler=ok and layout or nil,compile
  end
  if quads.layout then return draw(quads.layout,textures,x,y,r,g,b,a) end
end

local function paintFrame(instance,f,x,y,w,h,tint,scale,edgesOnly,quads)
  local any=false
  if quads then
    local clock=activeFrame or (rawget(ui,"MemoFrame") or ui.GetFrameCount)()
    local r,g,b,a=drawTint(tint)
    if #quads>=3 then
      local drawn=paintLayout(instance,quads,clock,x,y,r,g,b,a)
      if drawn~=nil then return drawn end
    end
    local draw=ui.DrawImage
    for _,q in ipairs(quads) do
      local sprite=q[1]
      -- The cached instructions own relative geometry, never a lease that
      -- can be used on a later frame. Animation and atlas changes stay live.
      if sprite.clock~=clock or sprite.cycle then refreshSprite(instance,sprite,clock) end
      if sprite.texture then
        draw(sprite.texture,x+q[2],y+q[3],x+q[4],y+q[5],
          sprite.u0,sprite.v0,sprite.u1,sprite.v1,r,g,b,a)
        any=true
      end
    end
  else
    framePieces(instance,f,x,y,w,h,scale,edgesOnly,function(name,px,py,pw,ph)
      if drawAnimation(instance,name,px,py,pw,ph,tint) then any=true end
    end)
  end
  return any
end

local function drawFrame(instance,reference,x,y,w,h,tint,scale,edgesOnly,cacheInline)
  local f=template(instance,reference)
  if not f or w<=0 or h<=0 then return false end
  scale=math.max(0,number(scale,1))
  local quads=frameInstructions(instance,reference,f,w,h,scale,edgesOnly,cacheInline)
  -- Changing the scissor between adjacent sprites splits the host draw list.
  -- Reuse its current clip only when every cap and overlap fits this frame.
  if quads and quads.contained then
    return paintFrame(instance,f,x,y,w,h,tint,scale,edgesOnly,quads)
  end
  ui.PushClipRect(x,y,x+w,y+h,true)
  local ok,result=pcall(paintFrame,instance,f,x,y,w,h,tint,scale,edgesOnly,quads)
  ui.PopClipRect()
  if not ok then error(result,0) end
  return result
end

function R.Frame(instance, reference, box, tint, scale, edgesOnly, cacheInline)
  return drawFrame(instance,reference,box.x,box.y,box.w,box.h,tint,scale,edgesOnly,cacheInline)
end

local function filled(box,c) if box.w>0 and box.h>0 then ui.DrawRectFilled(box.x,box.y,box.x+box.w,box.y+box.h,unpack(c)) end end
local function border(box,c,alpha) ui.DrawRect(box.x,box.y,box.x+box.w,box.y+box.h,c[1],c[2],c[3],c[4]*(alpha or 1),0,1) end

local function cooldown(box,top,r,g,b,a)
  local bottom=box.y+box.h
  if top<bottom and box.w>0 then ui.DrawRectFilled(box.x,math.max(top,box.y),box.x+box.w,bottom,r,g,b,a) end
end

local healthLow = {0.82, 0.22, 0.18, 1}
local healthMid = {0.82, 0.57, 0.16, 1}
local healthHigh = {0.24, 0.69, 0.35, 1}

local function mixColor(r,g,b,a,amount,tr,tg,tb,ta)
  local rest=1-amount
  return r*rest+tr*amount,g*rest+tg*amount,b*rest+tb*amount,a*rest+ta*amount
end

-- A status box shades from light to dark vertically. The overlaid HP gauge
-- still owns the exact fraction, so the box can encode severity without moving text.
function R.PaintHealthBox(instance, box, fraction, statusTint)
  if box.w <= 0 or box.h <= 0 then return end
  local r,g,b,a=components(instance.palette.background)
  local tr,tg,tb,ta=r,g,b,a
  if statusTint then
    tr,tg,tb,ta=drawTint(statusTint)
  elseif fraction ~= nil then
    local health = clamp(number(fraction), 0, 1)
    local low,high,amount=healthLow,healthMid,health*2
    if health>=0.5 then low,high,amount=healthMid,healthHigh,(health-0.5)*2 end
    tr,tg,tb,ta=mixColor(low[1],low[2],low[3],1,amount,high[1],high[2],high[3],1)
  end
  local r0,g0,b0,a0=mixColor(r,g,b,a,0.65,tr,tg,tb,ta)
  local r1,g1,b1,a1=mixColor(r,g,b,a,0.24,tr,tg,tb,ta)
  if ui.DrawRectGradient then
    ui.DrawRectGradient(box.x, box.y, box.x + box.w, box.y + box.h,
      r0,g0,b0,a0,r1,g1,b1,a1)
  else
    ui.DrawRectFilled(box.x,box.y,box.x+box.w,box.y+box.h,mixColor(r0,g0,b0,a0,0.5,r1,g1,b1,a1))
  end
  r,g,b,a=components(instance.palette.border)
  r,g,b,a=mixColor(r,g,b,a,0.32,tr,tg,tb,ta)
  ui.DrawRect(box.x,box.y,box.x+box.w,box.y+box.h,r,g,b,a,0,1)
end

-- The classic window backdrop repeats from the client origin. Crop each
-- partial tile inside its own atlas cell. Repeating sampler UVs would pick
-- up adjacent pictures when the packer puts a backdrop on a shared page.
local function backdrop(instance,f,x,y,w,h,scale,tint,tile)
  local name=f.Background
  if type(name)~="string" or name=="" or w<=0 or h<=0 then return false end
  local entry=find(instance,"images",name)
  if not entry or number(f.BackgroundDrawType)~=0 or find(instance,"animations",name) then
    return drawAnimation(instance,name,x,y,w,h,tint)
  end
  local clock=activeFrame or (rawget(ui,"MemoFrame") or ui.GetFrameCount)()
  local texture,tw,th,cell=image(instance,name,clock,entry)
  if not texture or not tw or not th or tw<=0 or th<=0 then return false end
  local u0,v0,u1,v1=spriteUV(instance,name,nil,tw,th,cell)
  local r,g,b,a=drawTint(tint)
  -- In the bundled templates small backdrops are flat fills or horizontal
  -- scanlines. Both are constant across a row. Only the latter need repeats.
  local dx,dy=tw*scale,th*scale
  if not tile and tw<=32 and th<=32 then
    dx=w
    if name~="Background.tga" and name~="lines.tga" then dy=h end
  end
  if dx<=0 or dy<=0 or math.ceil(w/dx)*math.ceil(h/dy)>1024 then
    dx,dy=w,h
  end
  -- A long scrollbar repeats a small gutter many times. The per-transcript
  -- descriptor owns just its latest geometry. Never retain a texture lease
  -- as proof that this frame's texture is still valid.
  if tile and dx>=w and h>2*dy and h<=256*dy then
    local compile,draw=rawget(ui,"CompileImageLayout"),rawget(ui,"DrawImageLayout")
    if compile and draw then
      local batch=f.batch
      if not batch or batch.w~=w or batch.h~=h or batch.dx~=dx or batch.dy~=dy
          or batch.u0~=u0 or batch.u1~=u1 or batch.v0~=v0 or batch.v1~=v1 or batch.compiler~=compile then
        local records={}
        for i=1,math.ceil(h/dy) do
          local y0=(i-1)*dy
          local length=math.min(h-y0,dy)
          records[i]={0,y0,w,y0+length,u0,v0,u0+(u1-u0)*w/dx,v0+(v1-v0)*length/dy}
        end
        local ok,layout=pcall(compile,records)
        batch={w=w,h=h,dx=dx,dy=dy,u0=u0,u1=u1,v0=v0,v1=v1,compiler=compile,
          layout=ok and layout or nil,textures={},count=#records}
        f.batch=batch
      end
      if batch.layout then
        for i=1,batch.count do batch.textures[i]=texture end
        return draw(batch.layout,batch.textures,x,y,r,g,b,a)
      end
    end
  end
  for row=0,math.ceil(h/dy)-1 do
    local top,dh=y+row*dy,math.min(dy,h-row*dy)
    local bottomV=v0+(v1-v0)*dh/dy
    for col=0,math.ceil(w/dx)-1 do
      local left,dw=x+col*dx,math.min(dx,w-col*dx)
      ui.DrawImage(texture,left,top,left+dw,top+dh,u0,v0,u0+(u1-u0)*dw/dx,bottomV,r,g,b,a)
    end
  end
  return true
end

local function paintChrome(instance,box,f,scale,tint,alpha,background,opaque,frameOnly,backgroundOnly,drawBorder,
                           titleHeight,cacheInline,sourceBackground,insets)
  local x,y,w,h=box.x,box.y,box.w,box.h
  local any,framed=false,false
  -- Authored backdrops carry their own alpha. A palette underneath an actual
  -- source image makes clear and translucent windows opaque.
  if sourceBackground and not frameOnly and f then
    any=backdrop(instance,f,x+insets.left,y+insets.top,w-insets.left-insets.right,
      h-insets.top-insets.bottom,scale,tint)
  end
  if not any and not frameOnly and w>0 and h>0 then
    local r,g,b,a
    if type(background)=="table" then r,g,b,a=components(background)
    else r,g,b,a=unpack(instance.palette.background) end
    ui.DrawRectFilled(x,y,x+w,y+h,r,g,b,(opaque and 0.97 or a)*alpha)
  end
  if f then
    if not sourceBackground and not frameOnly then any=backdrop(instance,f,x,y,w,h,scale,tint) end
    if not backgroundOnly and drawBorder then
      framed=drawFrame(instance,f.Border,x,y,w,h,tint,scale,frameOnly,cacheInline)
      any=framed or any
    end
    if not frameOnly and not backgroundOnly and titleHeight and f.Titlebar then
      any=drawFrame(instance,f.Titlebar,x,y,w,math.max(0,titleHeight),tint,scale,nil,cacheInline) or any
    end
  end
  if not framed and not backgroundOnly and drawBorder then
    border(box,instance.palette.border,alpha)
    emit(instance,"frame-art","The selected frame has incomplete artwork; using a coherent border fallback")
  end
  return any
end

function R.Chrome(instance, box, opts)
  opts=opts or EMPTY
  local scale=opts.s or box.s or 1
  local alpha=opts.alpha or 1
  local tint=alpha==1 and WHITE or {1,1,1,alpha}
  local selected=opts.template or selector(instance,"frame")
  local f=template(instance,selected)
  local any=paintChrome(instance,box,f,scale,tint,alpha,opts.color,opts.opaque,opts.frameOnly,opts.backgroundOnly,
    opts.border~=false,opts.titleHeight,opts.cacheInline or type(selected)=="string")
  if opts.glow and not opts.backgroundOnly then
    local glow=color(opts.glow);local width=(opts.glowWidth or 1.5)*scale
    ui.DrawRect(box.x-width/2,box.y-width/2,box.x+box.w+width/2,box.y+box.h+width/2,
      glow[1],glow[2],glow[3],glow[4]*alpha,(opts.radius or 0)*scale,width)
  end
  return any
end

local function windowTemplate(plan,instance)
  local art=plan and plan.art or {};local fields=plan and plan.fields or {}
  return template(instance,art.drawTemplate) or template(instance,fields.DrawTemplate)
    or template(instance,art.template) or template(instance,selector(instance,"frame"))
end
local function windowFlag(plan,name,default)
  local value=plan and plan.fields and plan.fields[name]
  if value==nil then return default end
  return truth(value)
end
-- Nominal pixel heights of the host's public ui1..ui6 font indices. Keeping
-- these in design pixels avoids measuring a previous window's font scale.
local chromeFontHeights={10,12,13,14,16,20}
local titleParts={"Left","Middle","Right","TopLeft","Top","TopRight"}
local fixedCaption={GroupWindow=true,ExtendedTargetWnd=true,BuffWindow=true,ShortDurationBuffWindow=true,
  CastSpellWnd=true,HotButtonWnd=true,InventoryWindow=true}
local function chromeFont(plan,instance,override)
  local selected=number(override or (plan or {}).font,0)
  if not chromeFontHeights[selected] then selected=number((instance.style.fonts or {}).title,3) end
  if not chromeFontHeights[selected] then selected=3 end
  return selected,chromeFontHeights[selected]
end

-- Physical pixels, relative to a complete source window's outer rectangle.
-- Decorative corner widths do not become client padding: the native edge
-- strips define the left/right margins, while the title reserves its height.
local function measureChrome(plan,instance,scale,override)
  local f=windowTemplate(plan,instance) or {}
  local b=windowFlag(plan,"Style_Border",true) and template(instance,f.Border) or nil
  local t=windowFlag(plan,"Style_Titlebar",false) and template(instance,f.Titlebar) or nil
  local function size(name) local w,h=natural(instance,name);return w*scale,h*scale end
  local left,right,top,bottom=0,0,0,0
  if b then
    left=size(b.Left or b.LeftTop or b.LeftBottom)
    right=size(b.Right or b.RightTop or b.RightBottom)
    local _,a=size(b.Top);local _,c=size(b.TopLeft);local _,d=size(b.TopRight);top=math.max(a,c,d)
    local _,e=size(b.Bottom);local _,g=size(b.BottomLeft);local _,h=size(b.BottomRight);bottom=math.max(e,g,h)
  end
  local titleHeight,titleLeft,titleRight=0,0,0
  if t then
    for _,name in ipairs(titleParts) do
      local _,h=size(t[name]);titleHeight=math.max(titleHeight,h)
    end
    titleLeft=size(t.Left or t.TopLeft);titleRight=size(t.Right or t.TopRight)
  end
  local titleArtHeight=titleHeight
  local captions=instance.profile and instance.profile.emptyHudCaptions
  local emptyCaption=captions and plan and plan.text=="" and captions[plan.item]
  local selectedFont,fontHeight=chromeFont(plan,instance,override)
  -- A short strip is ornament, not a request for seven-pixel text. Reserve a
  -- readable selected-font band; never enlarge or squash the strip itself.
  if titleArtHeight>0 and titleArtHeight<fontHeight*scale and not emptyCaption then titleHeight=(fontHeight+4)*scale end
  -- The cap starts alongside the top side pieces, inside the border. In the
  -- classic captures the close sprite has the same inset on wide and narrow
  -- caps, independent of the length of the ornament.
  local titleY=top
  local result={left=left,right=right,top=titleY+titleHeight,bottom=bottom,titleY=titleY,
    titleHeight=titleHeight,titleArtHeight=titleArtHeight,titleFont=selectedFont,
    titleLeft=titleLeft,titleRight=titleRight,emptyCaption=emptyCaption}
  local close=windowFlag(plan,"Style_Closebox",false) and template(instance,f.CloseBox) or nil
  if close and titleHeight>0 then
    local w,h=size(close.Normal)
    if w>0 and h>0 then
      if emptyCaption then
        titleHeight=math.max(titleHeight,h)
        result.titleHeight=titleHeight
        result.top=titleY+titleHeight
      end
      result.close={width=w,height=h,right=right+7*scale,top=titleY+scale}
    end
  end
  if plan and (plan.item=="InventoryWindow" or plan.item=="ChatWindow") and result.close then
    -- The title buttons use the inside of the side strips as their origin.
    -- Classic Inventory places help two pixels before the close button.
    local help=plan.item=="InventoryWindow" and windowFlag(plan,"Style_Qmarkbox",false) and template(instance,f.QMarkBox)
    local minimize=windowFlag(plan,"Style_Minimizebox",false) and template(instance,f.MinimizeBox)
    if help then
      local w,h=size(help.Normal)
      if w>0 and h>0 then
        result.help={width=w,height=h,right=result.close.right+result.close.width+2*scale,top=result.close.top}
      end
    end
    if minimize then
      local w,h=size(minimize.Normal)
      if w>0 and h>0 then result.minimize={width=w,height=h,left=left+8*scale,top=titleY+2*scale} end
    end
  end
  return result
end
function R.ChromeInsets(plan,instance,scale,opts)
  scale=math.max(0,number(scale,1))
  local override=opts and opts.font
  local memo=instance.chromeMetrics and instance.chromeMetrics[plan]
  if not memo then return measureChrome(plan,instance,scale,override) end
  -- These metrics depend on authored frame rectangles and font indices. The
  -- portable resource index is replaced on reload; scale/font are live inputs.
  local frame=instance.index.portable~=1 and (rawget(ui,"MemoFrame") or ui.GetFrameCount)() or nil
  -- Keep the normal design size and the effective screen scale separately.
  local key=scale==1 and "design" or "scaled"
  local entry=memo[key]
  if entry and entry.frame==frame and entry.scale==scale and entry.font==override then return entry.metrics end
  if not entry then entry={};memo[key]=entry end
  entry.metrics=measureChrome(plan,instance,scale,override)
  entry.frame,entry.scale,entry.font=frame,scale,override
  return entry.metrics
end

local function paintCaption(title,outer,metrics,plan,opts,palette,alpha)
  title=tostring(title)
  local tw,th=ui.CalcTextSize(title)
  local container=plan and plan.item=="ContainerWindow"
  local l=metrics.left+(container and 0 or metrics.titleLeft)
  local close=opts.close~=false and metrics.close
  local r=math.max(metrics.right+metrics.titleRight,close and close.right+close.width or 0)
  if opts.help and metrics.help then r=math.max(r,metrics.help.right+metrics.help.width) end
  if opts.minimize and metrics.minimize then l=math.max(l,metrics.minimize.left+metrics.minimize.width) end
  local x=outer.x+l;local width=math.max(0,outer.w-l-r)
  local y=outer.y+metrics.titleY
  -- In Classic the close button shifts Inventory's caption left, except
  -- when a minimize button balances it on the opposite side.
  local inventory=plan and plan.item=="InventoryWindow"
  local reserve=(inventory or container) and close and not metrics.minimize
    and close.right+close.width-metrics.right or 0
  local colors=plan and plan.colors or EMPTY
  local sourceTitle=inventory or container or plan and plan.item=="ChatWindow"
  local captionColor=opts.titleColor or colors.TextColor or colors.Text or sourceTitle and classicTitle
  -- The host face puts the baseline two design pixels lower in the same
  -- strip. Preserve the user's actual font size, including the text floor.
  local lift=inventory and metrics.titleFont==3 and 2*(opts.s or outer.s or 1) or 0
  local cr,cg,cb,ca
  if type(captionColor)=="table" then cr,cg,cb,ca=components(captionColor)
  else cr,cg,cb,ca=unpack(palette.text) end
  ui.PushClipRect(x,y,x+width,y+metrics.titleHeight,true)
  local ok,why=pcall(ui.DrawText,math.max(x,outer.x+(outer.w-tw-reserve)/2),
    y+math.max(0,(metrics.titleHeight-th)/2-lift),cr,cg,cb,ca*alpha,title)
  ui.PopClipRect()
  if not ok then error(why,0) end
end

local function titleButton(instance,ref,outer,box,enabled,hover,pressed,tint)
  local c=template(instance,ref) or EMPTY
  local state=enabled==false and c.Disabled
    or pressed and (hover and c.PressedFlyby or c.Pressed)
    or hover and c.Flyby or c.Normal
  local x=box.left or outer.w-box.right-box.width
  drawAnimation(instance,state or c.Normal,outer.x+x,outer.y+box.top,box.width,box.height,tint)
end

-- Pure drawing only. The owner registers movement/close inputs before calling
-- this, then places its content inside ChromeInsets. No native title is covered.
function R.WindowChrome(plan,title,outer,instance,opts)
  opts=opts or EMPTY;local s=opts.s or outer.s or 1
  local f=windowTemplate(plan,instance) or EMPTY
  local metrics=R.ChromeInsets(plan,instance,s,opts)
  local alpha=opts.alpha or 1
  local tint=alpha==1 and WHITE or {1,1,1,alpha}
  paintChrome(instance,outer,f,s,tint,alpha,opts.color,opts.opaque,windowFlag(plan,"Style_Transparent",false),false,
    windowFlag(plan,"Style_Border",true),nil,true,not opts.color and not opts.opaque,metrics)
  if metrics.titleHeight>0 then
    drawFrame(instance,f.Titlebar,outer.x+metrics.left,outer.y+metrics.titleY,
      math.max(0,outer.w-metrics.left-metrics.right),metrics.titleArtHeight,tint,s,nil,true)
    local close=metrics.close
    if close and opts.close~=false then
      titleButton(instance,f.CloseBox,outer,close,opts.closeEnabled,opts.closeHovered,opts.closePressed,tint)
    end
    if metrics.help and opts.help then
      titleButton(instance,f.QMarkBox,outer,metrics.help,true,opts.helpHovered,opts.helpPressed,tint)
    end
    if metrics.minimize and opts.minimize then
      titleButton(instance,f.MinimizeBox,outer,metrics.minimize,true,opts.minimizeHovered,opts.minimizePressed,tint)
    end
    if plan and plan.text and plan.text~="" and
      (fixedCaption[plan.item] or (plan.item=="TargetWindow" and title=="Target")) then title=plan.text end
    if not metrics.emptyCaption and title and title~="" then
      ui.PushFont(metrics.titleFont)
      local ok,why=pcall(paintCaption,title,outer,metrics,plan,opts,instance.palette,alpha)
      ui.PopFont()
      if not ok then error(why,0) end
    end
  end
  return metrics
end

local function specified(explicit,fields,side,field)
  return explicit[side]==true or (explicit[side]==nil and number(fields[field])~=0)
end
function R.Geometry(node,parent,measured)
  local n,a,f=node.rect or EMPTY,node.anchors or EMPTY,node.fields or EMPTY
  local s=parent.s or 1
  local x,y,w,h=number(n.x)*s,number(n.y)*s,number(n.w)*s,number(n.h)*s
  local e=a.explicit or EMPTY
  -- Some skins keep stale offsets alongside a fixed Location/Size. Applying
  -- those anchors to a non-stretching axis collapses entire rows (Vert songs)
  -- or puts them outside the window (Sparxx gauges). Keep the previous anchor
  -- fallback for unsized axes and 1x1 placeholders such as Nemesis TargetHP.
  local fixed=f.AutoStretch==false and not (w==s and h==s)
  if not fixed or w<=0 or truth(f.AutoStretchHorizontal) then
    if specified(e,f,"left","LeftAnchorOffset") then x=(a.leftToLeft==false and parent.w or 0)+number(a.left)*(a.leftToLeft==false and -s or s)
    elseif a.leftToLeft==false then x=parent.w+x end
    if specified(e,f,"right","RightAnchorOffset") or a.rightToLeft==false then
      local right=(a.rightToLeft==false and parent.w or 0)+number(a.right)*(a.rightToLeft==false and -s or s)
      w=right-x
    end
  end
  if not fixed or h<=0 or truth(f.AutoStretchVertical) then
    if specified(e,f,"top","TopAnchorOffset") then y=(a.topToTop==false and parent.h or 0)+number(a.top)*(a.topToTop==false and -s or s)
    elseif a.topToTop==false then y=parent.h+y end
    if specified(e,f,"bottom","BottomAnchorOffset") or a.bottomToTop==false then
      local bottom=(a.bottomToTop==false and parent.h or 0)+number(a.bottom)*(a.bottomToTop==false and -s or s)
      h=bottom-y
    end
  end
  if (w==0 or h==0) and node.children and #node.children>0
      and (node.type=="Page" or node.type=="LayoutBox" or node.type=="TemplateContainer"
      or node.type=="HorizontalLayoutBox" or node.type=="VerticalLayoutBox" or node.type=="TileLayoutBox") then
    if w==0 then w=math.max(0,parent.w-x) end
    if h==0 then h=math.max(0,parent.h-y) end
  end
  if measured then
    measured.x,measured.y,measured.w,measured.h,measured.s=parent.x+x,parent.y+y,math.max(0,w),math.max(0,h),s
    return measured
  end
  return {x=parent.x+x,y=parent.y+y,w=math.max(0,w),h=math.max(0,h),s=s}
end

local sourceGeometry,sourceHostRect,sourceId,sourceShown=R.Geometry,B.UseHostRect,B.Id,B.Shown
local sourceDraw,sourceAfter=B.DrawControl,B.AfterControl
local function layoutReader(screen,method)
  local reader=paintProvider and paintProvider[method]
  if reader and B.Shown==sourceShown and B.Id==sourceId and B.DrawControl==sourceDraw and B.AfterControl==sourceAfter
      and B.Presenter(screen)==paintProvider then return reader end
end

local function font(instance, node)
  local value=number(node.font,3)
  if value<1 or value>6 then emit(instance,"font:"..value,"Unsupported source font "..value.."; using host font 3"); return 3 end
  return math.floor(value)
end
local drawTextInRect=rawget(ui,"DrawTextInRect")
local textLayouts=setmetatable({},{__mode="k"})
local function textLayout(instance,node)
  local f=node.fields or EMPTY
  local retained=node._packColorsNormalized and instance.index.portable==1
  local cached=retained and textLayouts[node]
  if cached and cached.fields==f and cached.font==node.font and cached.kind==node.type then
    return cached.face,cached.align,cached.middle,cached.dx,cached.dy
  end
  local button=node.type=="Button"
  local buttonRight=button and truth(f.TextAlignRight)
  local center=truth(f.Style_HCenter) or truth(f.AlignCenter) or f.Align=="Center" or button and truth(f.TextAlignCenter)
  local right=truth(f.Style_RightJustify) or truth(f.AlignRight) or f.Align=="Right"
  local middle=truth(f.Style_VCenter) or button and truth(f.TextAlignVCenter)
  local face=font(instance,node)
  local align=buttonRight and 2 or center and 1 or right and 2 or 0
  local dx=button and number(f.TextOffsetX) or 0
  local dy=button and number(f.TextOffsetY) or 0
  if retained then
    textLayouts[node]={fields=f,font=node.font,kind=node.type,face=face,align=align,middle=middle,dx=dx,dy=dy}
  end
  return face,align,middle,dx,dy
end
local function text(instance, node, box, value, tint, fitHeight, offsetX, offsetY)
  value=tostring(value or ""); if value=="" then return end
  local face,align,middle,dx,dy=textLayout(instance,node)
  local r,g,b,a=components(type(tint)=="table" and tint or instance.palette.text)
  local x,y=box.x+(offsetX or 0),box.y+(offsetY or 0)
  local scale=box.s or 1
  dx,dy=dx*scale,dy*scale
  if drawTextInRect then
    drawTextInRect(face,value,x,y,box.w,box.h,align,middle,fitHeight,dx,dy,r,g,b,a)
    return
  end
  ui.PushFont(face)
  -- HUD helpers already apply the window's font scale; multiplying it by layout scale repeats that scale.
  local tw,th
  if fitHeight or align~=0 or middle then tw,th=ui.CalcTextSize(value) end
  local size
  if fitHeight and box.h>0 and th>box.h then
    size=box.h;tw=tw*box.h/th;th=box.h
  end
  if align==1 then x=x+(box.w-tw)/2
  elseif align==2 then x=x+box.w-tw end
  if middle then y=y+(box.h-th)/2 end
  ui.DrawText(x+dx,y+dy,r,g,b,a,value,size)
  ui.PopFont()
end
function R.MeasureText(instance,node,value)
  ui.PushFont(font(instance,node))
  local ok,w,h=pcall(ui.CalcTextSize,tostring(value or ""))
  ui.PopFont()
  if not ok then error(w,0) end
  return w,h -- physical pixels, including the host's current window font scale
end
function R.PaintText(screen,node,box,instance,value)
  local caption,tint=B.Text(screen,node,true)
  local enabled=B.State(screen,node)
  text(instance,node,box,value~=nil and value or caption,enabled==false and instance.palette.disabled
    or B.Color(screen,node,nil,instance.controlTint) or tint or (node.colors or EMPTY).TextColor)
  -- Pointer coordinates make a cached window repaint continuously. Only the
  -- frontmost hovered window can own this label's tooltip.
  local hovered=rawget(ui,"IsWindowHovered")
  if hovered and not hovered(flag("HoveredFlags","ChildWindows")) then return end
  local mx,my=ui.GetMousePos()
  if mx>=box.x and mx<box.x+box.w and my>=box.y and my<box.y+box.h then
    local tip=B.Tooltip(screen,node);if tip~="" then ui.SetTooltip(tip) end
  end
end
local function decalRect(node,box)
  local f=node.fields or EMPTY;local offset,size=f.DecalOffset,f.DecalSize
  if not offset and not size then return box.x,box.y,math.max(0,box.w),math.max(0,box.h) end
  local s=box.s or 1
  local x=type(offset)=="table" and number(offset.X or offset.x or offset[1])*s or 0
  local y=type(offset)=="table" and number(offset.Y or offset.y or offset[2])*s or 0
  local w=type(size)=="table" and number(size.CX or size.cx or size[1])*s or box.w
  local h=type(size)=="table" and number(size.CY or size.cy or size[2])*s or box.h
  return box.x+x,box.y+y,math.max(0,w),math.max(0,h)
end
R.DecalRect=decalRect
local function point(box) ui.SetCursorScreenPos(box.x,box.y) end
local hitRect=rawget(ui,"HitRect")
local function hit(id,box,enabled)
  if hitRect then return hitRect(id,box.x,box.y,box.w,box.h,enabled~=false) end
  point(box); ui.BeginDisabled(enabled==false)
  local clicked=ui.InvisibleButton(id,math.max(1,box.w),math.max(1,box.h))
  local hover,active=ui.IsItemHovered(),ui.IsItemActive()
  ui.EndDisabled()
  return clicked,hover,active
end
local function tooltip(screen,node)
  if ui.IsItemHovered(flag("HoveredFlags","AllowWhenDisabled")) then
    local tip=B.Tooltip(screen,node);if tip~="" then ui.SetTooltip(tip) end
  end
end
local function state(instance,screen,node)
  local controls=instance.controls[screen]
  if not controls then controls={};instance.controls[screen]=controls end
  local key=B.Id(node);local record=controls[key]
  if not record then record={};controls[key]=record end
  return record
end
local visibilityNode={name="/visibility"}
function R.TrackWindow(screen,shown,instance)
  if not screen then return end
  local record=state(instance,screen,visibilityNode)
  -- A kept window can go many frames between callbacks. Its edit control
  -- checks ImGui's actual opening transition inside Begin. Only older clients
  -- without that signal need the gap check for presenters that skip hidden HUDs.
  local frame=not rawget(ui,"IsWindowAppearing") and ui.GetFrameCount() or nil
  if shown and (not record.shown or frame and record.frame and frame>record.frame+1) then record.focusPending=true end
  if not shown then record.focusPending=false end
  record.shown=shown and true or false
  record.frame=frame
end
local function consumeRight(instance)
  local theme=instance.theme
  if theme then
    local fn=ui.GetIO().alt and theme.TakeAltRightClick or theme.TakeRightClick
    if fn then fn() end
  end
end

local function buttonPart(f,state,suffix)
  local value=f[state..suffix]
  return type(value)=="string" and value~="" and value or nil
end
local function buttonStateArt(f,suffix,down,hover,enabled)
  if not f then return nil end
  if not enabled then
    return down and buttonPart(f,"PressedDisabled",suffix) or buttonPart(f,"Disabled",suffix)
      or buttonPart(f,"Normal",suffix)
  end
  return down and (hover and buttonPart(f,"PressedFlyby",suffix) or buttonPart(f,"Pressed",suffix))
    or hover and buttonPart(f,"Flyby",suffix) or buttonPart(f,"Normal",suffix)
end
local function buttonArt(instance,node,box,hover,pressed,checked,enabled,tint,skipBackground,skipDecal,liveIcon)
  local f,chrome=nodeTemplate(instance,node,"Button")
  local down=pressed or checked
  local normal=enabled and not down and not hover
  local fields=node.fields or EMPTY
  local frame,scale=chrome and truth(fields.Style_Border) and chrome.Border,box.s or 1
  if not skipBackground then
    local base
    if normal then
      base=f and f.Normal
      if type(base)~="string" or base=="" then base=nil end
    else base=buttonStateArt(f,"",down,hover,enabled) end
    if liveIcon and base then
      local name=base:lower()
      if name=="rediconbackground" or name=="blueiconbackground" then
        -- A live item over an empty buff prototype uses a neutral item well.
        local placeholder=find(instance,"animations",f.NormalDecal)
        if placeholder and truth(placeholder.grid) then base="A_InvSlot" end
      end
    end
    local x,y,w,h=box.x,box.y,box.w,box.h
    if chrome then
      if not truth(fields.Style_Transparent) then
        drawAnimation(instance,chrome.Background,x,y,w,h,tint)
      end
      local edges=frame and template(instance,frame)
      if edges then
        local l,r=natural(instance,edges.Left),natural(instance,edges.Right)
        local _,t=natural(instance,edges.Top)
        local _,b=natural(instance,edges.Bottom)
        x,y=x+l*scale,y+t*scale
        w,h=w-(l+r)*scale,h-(t+b)*scale
      end
    end
    -- Decal-only and deliberately empty templates have no fill. Keep
    -- fallbacks for missing assets, and for unskinned inherited widgets.
    if w>0 and h>0 and (not f and not chrome or base and not drawAnimation(instance,base,x,y,w,h,tint)) then
      filled(box,pressed and instance.palette.border or instance.palette.background);border(box,instance.palette.border)
    end
  end
  if frame then drawFrame(instance,frame,box.x,box.y,box.w,box.h,tint,scale,true,true) end
  if not skipDecal then
    local decal
    if normal then decal=f and f.NormalDecal
    else decal=buttonStateArt(f,"Decal",down,hover,enabled) end
    if type(decal)=="string" and decal~="" then
      local x,y,w,h=decalRect(node,box)
      drawAnimation(instance,decal,x,y,w,h,tint)
    end
  end
end

local function sliderArt(instance,node,box,fraction,hover,pressed,enabled)
  local t=nodeTemplate(instance,node,"Slider") or EMPTY
  local vertical=truth((node.fields or EMPTY).Vertical)
  local left,right=t.EndCapLeft,t.EndCapRight
  local s=box.s or 1
  local x,y,w,h=box.x,box.y,box.w,box.h
  local tx,tw=x,w
  if not vertical then
    local lw=math.min(natural(instance,left)*s,w/2)
    local rw=math.min(natural(instance,right)*s,w-lw)
    tx,tw=x+lw,math.max(0,w-lw-rw)
    drawAnimation(instance,left,x,y,lw,h)
    drawAnimation(instance,right,x+w-rw,y,rw,h)
  end
  if not drawAnimation(instance,t.Background or t.Middle,tx,y,tw,h) then
    if tw>0 and h>0 then ui.DrawRectFilled(tx,y,tx+tw,y+h,unpack(instance.palette.background)) end
    local line=instance.palette.border
    ui.DrawRect(tx,y,tx+math.max(0,tw),y+math.max(0,h),line[1],line[2],line[3],line[4],0,1)
  end
  local thumb=t.Thumb
  local art=thumb or t.Normal
  if type(thumb)=="table" then
    art=(enabled==false and thumb.Disabled) or pressed and (hover and thumb.PressedFlyby or thumb.Pressed)
      or hover and thumb.Flyby or thumb.Normal
  end
  local nw,nh=natural(instance,art)
  local knob=math.min(vertical and box.h or box.w,math.max(8*s,(vertical and nh or nw)*s))
  if nw==0 and nh==0 then knob=math.min(vertical and box.h or box.w,math.max(8*s,vertical and box.w or box.h)) end
  fraction=clamp(number(fraction),0,1)
  if vertical then y,h=y+(h-knob)*fraction,knob else x,w=x+(w-knob)*fraction,knob end
  if not drawAnimation(instance,art,x,y,w,h) and w>0 and h>0 then
    ui.DrawRectFilled(x,y,x+w,y+h,unpack(instance.palette.border))
  end
end
local dynamicArt,paintDynamicArt,phases
local function buttonCaptionColor(instance,screen,node,enabled,hover,pressed)
  local colors,fields=node.colors or EMPTY,node.fields or EMPTY
  if not enabled then
    return truth(fields.UseCustomDisabledColor) and colors.DisabledColor or instance.palette.disabled
  end
  local live=B.Color(screen,node,hover and not pressed and "hover" or "",instance.controlTint)
  if live then return live end
  if pressed and truth(fields.UseCustomPressedColor) and colors.PressedColor then return colors.PressedColor end
  if hover and truth(fields.UseCustomMouseoverColor) and colors.MouseoverColor then return colors.MouseoverColor end
  return colors.TextColor or instance.palette.text
end
local function drawButton(instance,screen,node,box,captionOverride)
  local enabled,checked,_,_,action=B.State(screen,node)
  local clicked,hover,pressed=hit("##pack:"..B.Id(node),box,enabled or action)
  local background=dynamicArt(instance,screen,node,box,"background")
  local decal,u0,v0,u1,v1=B.Call("windows","ChildArt",screen,B.Id(node),"decal")
  local hasDecal=decal~=nil
  local liveIcon=hasDecal and decal~=false and type(decal)~="string"
  buttonArt(instance,node,box,hover,pressed,checked,enabled,nil,background,hasDecal,liveIcon)
  paintDynamicArt(instance,screen,node,box,"decal",decal,u0,v0,u1,v1)
  local top,r,g,b,a=B.Call("spells","ButtonCoolDown",screen,B.Id(node),box.y,box.y+box.h)
  if top then cooldown(box,top,r or 0,g or 0,b or 0,a or 0.6) end
  local caption=captionOverride
  if caption==nil then caption=B.Text(screen,node) end
  if caption~=nil and caption~="" then
    text(instance,node,box,caption,buttonCaptionColor(instance,screen,node,enabled,hover,pressed))
  end
  local rec=state(instance,screen,node)
  if ui.IsItemClicked(ui.Mouse.Left) then rec.dragged=false end
  if enabled and B.Drag(screen,node) then rec.dragged=true end
  local events=B.Events(screen,node)
  if events and events.phases then
    phases(instance,screen,node,box,function(phase,outside)
      if phase:sub(1,4)=="left" and not enabled then return false end
      if phase:sub(1,5)=="right" and not (enabled or action) then return false end
      return B.Click(screen,node,phase,outside)
    end)
  else
    if clicked and enabled and not rec.dragged then
      if B.Click(screen,node,"left")==false then emit(instance,"action:"..screen..B.Id(node),"No host action for "..screen.."/"..B.Id(node)) end
    end
    if (enabled or action) and ui.IsItemClicked(ui.Mouse.Right) then B.Click(screen,node,"right");consumeRight(instance) end
  end
  tooltip(screen,node)
end
function R.DrawButton(screen,node,box,instance,caption)
  return drawButton(instance,screen,node,box,caption)
end

local function gaugeArt(instance,node,x,y,w,h,s,fraction,tint,alpha,f,sections)
  if w <= 0 or h <= 0 then return end
  if alpha~=1 then alpha=number(alpha,1) end
  if f==nil then f=nodeTemplate(instance,node,"Gauge") end
  local center,width=x,w
  local left,right
  if sections then
    -- Keep the caps at authored size while the track stretches. At sizes
    -- narrower than the two caps, fit them without overlap or a negative fill.
    local capScale=math.min(s,w/(sections.left+sections.right))
    left,right=sections.left*capScale,sections.right*capScale
    center,width=x+left,math.max(0,w-left-right)
  end
  local background = f and f.Background
  -- A fill-only gauge can overlay a different track. A lines-only template
  -- may be just a frame. Missing parts in either must remain transparent.
  if width>0 and (not f or (background and background ~= "" and not drawAnimation(instance,background,center,y,width,h,WHITE,nil,nil,nil,alpha))) then
    local r,g,b,a=components(instance.palette.background)
    ui.DrawRectFilled(center,y,center+width,y+h,r,g,b,a*alpha)
  end
  fraction=clamp(number(fraction),0,1)
  if fraction > 0 then
    local vertical=truth((node.fields or EMPTY).Vertical)
    local fill=tint or instance.palette[gaugeRole(node.name)] or instance.palette.hp
    if type(fill)~="table" then fill=WHITE end
    local fillArt = f and (f.Fill or f.Gauge)
    if width>0 and (not f or fillArt and fillArt~="") then
      if not f or not drawAnimation(instance,fillArt,center,y,width,h,fill,nil,fraction,vertical,alpha) then
        local x1=center+width*(vertical and 1 or fraction)
        local y0=y+(vertical and h*(1-fraction) or 0)
        local r,g,b,a=components(fill)
        ui.DrawRectFilled(center,y0,x1,y+h,r,g,b,a*alpha)
      end
    end
    if f and truth((node.fields or EMPTY).DrawLinesFill) then
      local ink=(node.colors or EMPTY).LinesFillTint
      local inset=sections and sections.linesFill
      drawAnimation(instance,f.LinesFill,inset and center or x,y,inset and width or w,h,
        type(ink)=="table" and ink or tint,nil,fraction,vertical,alpha)
    end
  end
  if f then
    if f.Lines then
      local inset=sections and sections.lines
      drawAnimation(instance,f.Lines,inset and center or x,y,inset and width or w,h,WHITE,nil,nil,nil,alpha)
    end
    if f.Border then drawFrame(instance,f.Border,x,y,w,h,alpha==1 and WHITE or {1,1,1,alpha},s) end
    if f.EndCapLeft then
      local lw=left or math.min(w,natural(instance,f.EndCapLeft)*s)
      drawAnimation(instance,f.EndCapLeft,x,y,lw,h,WHITE,nil,nil,nil,alpha)
    end
    if f.EndCapRight then
      local rw=right or math.min(w,natural(instance,f.EndCapRight)*s)
      drawAnimation(instance,f.EndCapRight,x+(w-rw),y,rw,h,WHITE,nil,nil,nil,alpha)
    end
  end
end
local gaugeLayouts=setmetatable({},{__mode="k"})
-- A compiled, horizontal gauge uses the same atlas crops on every repaint.
-- Bind the named pieces once per template; the sprite still renews its
-- texture lease and animation frame on the current ImGui frame.
local function gaugeSprites(instance,art)
  if not art or art.Border then return end
  -- A malformed ink reference still takes the generic missing-art fallback.
  local fill=art.Fill or art.Gauge
  if art.Background and type(art.Background)~="string" or fill and type(fill)~="string" then return end
  local cache=instance.gaugeSprites
  if not cache then cache={};instance.gaugeSprites=cache end
  local sprites=cache[art]
  if not sprites then
    local function sprite(name)
      if type(name)=="string" and name~="" then return packagedSprite(instance,name) end
    end
    sprites={background=sprite(art.Background),fill=sprite(fill),
      lines=sprite(art.Lines),left=sprite(art.EndCapLeft),right=sprite(art.EndCapRight),
      leftWidth=natural(instance,art.EndCapLeft),rightWidth=natural(instance,art.EndCapRight)}
    cache[art]=sprites
  end
  return sprites
end
local function gaugeImage(instance,sprite,clock,x,y,width,height,r,g,b,a,fraction)
  if sprite.clock~=clock or sprite.cycle then refreshSprite(instance,sprite,clock) end
  if not sprite.texture then return false end
  local u1=sprite.u1
  if fraction and fraction<1 then
    width=width*fraction
    u1=sprite.u0+(u1-sprite.u0)*fraction
  end
  ui.DrawImage(sprite.texture,x,y,x+width,y+height,sprite.u0,sprite.v0,u1,sprite.v1,r,g,b,a)
  return true
end
local function horizontalGauge(instance,sprites,x,y,w,h,scale,fraction,tint,alpha,sections)
  if w<=0 or h<=0 then return end
  local clock=activeFrame or (rawget(ui,"MemoFrame") or ui.GetFrameCount)()
  local center,width=x,w
  local left,right
  if sections then
    local capScale=math.min(scale,w/(sections.left+sections.right))
    left,right=sections.left*capScale,sections.right*capScale
    center,width=x+left,math.max(0,w-left-right)
  end
  if width>0 then
    if sprites.background and not gaugeImage(instance,sprites.background,clock,center,y,width,h,1,1,1,alpha) then
      local r,g,b,a=components(instance.palette.background)
      ui.DrawRectFilled(center,y,center+width,y+h,r,g,b,a*alpha)
    end
    if sprites.fill then
      if type(fraction)~="number" then fraction=number(fraction) end
      if fraction>0 and fraction<infinity then
        if fraction>1 then fraction=1 end
        local r,g,b,a=drawTint(tint)
        if not gaugeImage(instance,sprites.fill,clock,center,y,width,h,r,g,b,a*alpha,fraction) then
          ui.DrawRectFilled(center,y,center+width*fraction,y+h,r,g,b,a*alpha)
        end
      end
    end
  end
  if sprites.lines then
    local inset=sections and sections.lines
    if not inset or width>0 then
      gaugeImage(instance,sprites.lines,clock,inset and center or x,y,inset and width or w,h,1,1,1,alpha)
    end
  end
  if sprites.left then
    left=left or math.min(w,sprites.leftWidth*scale)
    if left>0 then gaugeImage(instance,sprites.left,clock,x,y,left,h,1,1,1,alpha) end
  end
  if sprites.right then
    right=right or math.min(w,sprites.rightWidth*scale)
    if right>0 then gaugeImage(instance,sprites.right,clock,x+(w-right),y,right,h,1,1,1,alpha) end
  end
end
local function gaugeSections(instance,node,art,sourceWidth)
  if not art or not art.EndCapLeft or not art.EndCapRight or truth((node.fields or EMPTY).Vertical) then return end
  local left,lh=natural(instance,art.EndCapLeft)
  local right,rh=natural(instance,art.EndCapRight)
  local center,height=natural(instance,art.Background)
  local fill,fh=natural(instance,art.Fill or art.Gauge)
  -- A full-width background with overlaid decorations is a different source
  -- template. Reserve caps only when the four authored crops fit exactly.
  if left<=0 or right<=0 or center<=0 or center~=fill or left+center+right~=sourceWidth
      or height<=0 or lh~=height or rh~=height or fh~=height then return end
  return {left=left,right=right,lines=art.Lines and natural(instance,art.Lines)==center,
    linesFill=art.LinesFill and natural(instance,art.LinesFill)==center}
end
local function gaugeLayout(instance,node)
  local fields = node.fields or EMPTY
  local retained=node._packColorsNormalized and instance.index.portable==1
  local cached=retained and gaugeLayouts[node]
  local width=(node.rect or EMPTY).w
  if cached and cached.instance==instance and cached.fields==fields and cached.art==node.art and cached.width==width then
    return cached.template,cached.height,cached.x,cached.y,cached.sections,cached.sprites
  end
  local art=nodeTemplate(instance,node,"Gauge")
  local sprites=art or EMPTY
  local _,height=natural(instance,sprites.Background)
  if height==0 then _,height=natural(instance,sprites.Fill or sprites.Gauge or sprites.Lines) end
  local x,y=number(fields.GaugeOffsetX),number(fields.GaugeOffsetY)
  local sections=gaugeSections(instance,node,art,number(width)-x)
  local bound=retained and gaugeSprites(instance,art)
  if retained then
    gaugeLayouts[node]={instance=instance,fields=fields,art=node.art,template=art,height=height,x=x,y=y,
      width=width,sections=sections,sprites=bound}
  end
  return art,height,x,y,sections,bound
end
local function gaugeTrack(box,height,x,y)
  local scale=box.s or 1
  x,y=x*scale,y*scale
  local w,h=box.w-x,box.h-y
  if w<0 then w=0 end
  if h<0 then h=0 end
  if height>0 and h>height*scale then h=height*scale end
  return box.x+x,box.y+y,w,h,scale
end
function R.GaugeTrackRect(node,box,instance)
  local _,height,offsetX,offsetY=gaugeLayout(instance,node)
  local x,y,w,h,s=gaugeTrack(box,height,offsetX,offsetY)
  return {x=x,y=y,w=w,h=h,s=s}
end

local function drawGauge(instance,screen,node,box,options,live)
  options=options or EMPTY
  local fraction,caption,tint
  if live then fraction,caption,tint=live.fraction,live.caption,live.tint
  else fraction,caption,tint=B.Gauge(screen,node,true) end
  if options.fraction~=nil then fraction=options.fraction end
  if options.caption~=nil then caption=options.caption
  elseif node.sourceGaugeCaption~=nil then caption=node.sourceGaugeCaption end
  if fraction==nil and not options.textOnly then return end
  tint=options.tint or tint
  local alpha=1
  if screen=="BreathWindow" and tonumber(node.gaugeEqType or node.eqType)==8 then
    local danger=(instance.theme and instance.theme.color or EMPTY).danger or instance.palette.hp
    local remaining=clamp(number(fraction),0,1);local blend=clamp(remaining*2,0,1)
    local paint=instance.breathPaint
    if not paint then paint={};instance.breathPaint=paint end
    if paint.blend~=blend or paint.r~=danger[1] or paint.g~=danger[2] or paint.b~=danger[3] then
      paint.blend,paint.r,paint.g,paint.b=blend,danger[1],danger[2],danger[3]
      paint.tint={danger[1]*(1-blend)+0.3*blend,danger[2]*(1-blend)+0.85*blend,danger[3]*(1-blend)+0.95*blend,1}
    end
    tint=paint.tint
    if remaining<0.25 then alpha=0.825+0.175*math.cos(ui.GetTime()*10) end
    local percent=math.floor(remaining*100+0.5)
    if paint.percent~=percent then paint.percent,paint.caption=percent,string.format("%d%%",percent) end
    caption=paint.caption
  end
  local f=node.fields or EMPTY;local s=box.s or 1
  if not options.textOnly then
    local art,height,offsetX,offsetY,sections,sprites=gaugeLayout(instance,node)
    local x,y,w,h=gaugeTrack(box,height,offsetX,offsetY)
    if not tint then
      local tintColor=(node.colors or EMPTY).FillTint
      tint=type(tintColor)=="table" and tintColor or instance.palette[gaugeRole(node.name)] or instance.palette.hp
    end
    if sprites and not truth(f.Vertical) and not truth(f.DrawLinesFill) then
      horizontalGauge(instance,sprites,x,y,w,h,s,fraction,tint,alpha,sections)
    else
      gaugeArt(instance,node,x,y,w,h,s,fraction,tint,alpha,art or false,sections)
    end
  end
  if caption~=nil and caption~="" then
    text(instance,node,box,caption,B.Color(screen,node,"text",instance.controlTint) or (node.colors or EMPTY).TextColor,
      screen=="BreathWindow",number(f.TextOffsetX)*s,number(f.TextOffsetY)*s)
  end
end
function R.PaintGauge(screen,node,box,instance,live,options)
  drawGauge(instance,screen,node,box,options,live)
end

phases=function(instance,screen,node,box,click)
  local rec=state(instance,screen,node)
  local left,right=ui.IsItemClicked(ui.Mouse.Left),ui.IsItemClicked(ui.Mouse.Right)
  if not (left or right or rec.left or rec.right) then return end
  local now=ui.GetTime()
  local hovered=ui.IsItemHovered()
  if left then rec.left={start=now,tried=false} end
  if rec.left then
    if not rec.left.tried and ui.IsMouseDown(ui.Mouse.Left) and now-rec.left.start>=0.35 then
      rec.left.tried=true;rec.left.made=click("leftheld",not hovered)==true
    end
    if ui.IsMouseReleased(ui.Mouse.Left) then
      if hovered and not rec.left.made then click("left",false) end
      rec.left=nil
    elseif not ui.IsMouseDown(ui.Mouse.Left) then rec.left=nil end
  end
  if right then rec.right={start=now,held=false};click("rightdown",false);consumeRight(instance) end
  if rec.right then
    if ui.IsMouseDown(ui.Mouse.Right) and not rec.right.held and now-rec.right.start>=0.5 then
      rec.right.held=true;click("rightheld",not hovered)
    end
    if ui.IsMouseReleased(ui.Mouse.Right) then
      click(rec.right.held and "rightupheld" or "rightup",not hovered);rec.right=nil
    elseif not ui.IsMouseDown(ui.Mouse.Right) then rec.right=nil end
  end
end
local function drawSlot(instance,screen,node,box)
  local enabled=B.State(screen,node)
  local rec=state(instance,screen,node)
  if not rec.slotHit then rec.slotHit="##slot:"..B.Id(node) end
  local _,hover,active=hit(rec.slotHit,box,enabled)
  local f=nodeTemplate(instance,node,"Button")
  local art=(node.art or EMPTY).background
  if not art or art=="" then art=f and f.Normal end
  if not R.Animation(instance,art,box) then filled(box,instance.palette.background);border(box,instance.palette.border) end
  local item=B.Item(screen,node)
  local texture,u0,v0,u1,v1=B.Icon(item)
  if texture then ui.DrawImage(texture,box.x,box.y,box.x+box.w,box.y+box.h,u0,v0,u1,v1,1,1,1,1) end
  if item and item.cooldown then cooldown(box,box.y+box.h*item.cooldown,0,0,0,0.6) end
  if item and item.stackable and item.count then
    rec.countNode=rec.countNode or {fields={Style_RightJustify=true}}
    rec.countNode.font=node.font
    local at=rec.countRect or {};rec.countRect=at
    at.x,at.y,at.w,at.h=box.x,box.y+math.max(0,box.h-16*box.s),box.w,16*box.s
    text(instance,rec.countNode,at,item.count)
  end
  -- An existing hold still receives releases after the pointer leaves the
  -- slot. An untouched slot has no gesture to advance.
  if enabled and (hover or active or rec.left or rec.right) then
    phases(instance,screen,node,box,function(phase,outside) return B.ItemClick(screen,node,phase,outside) end)
  end
  if hover then
    if item and item.name then ui.SetTooltip(item.name) else tooltip(screen,node) end
  end
end
local function drawGem(instance,screen,node,box)
  local child=B.Id(node)
  local enabled=B.State(screen,node)
  local clicked,hover=hit("##gem:"..child,box,enabled)
  local rec=state(instance,screen,node)
  if not rec.gemInfo then rec.gemInfo={} end
  local info=B.Call("spells","GemInfo",screen,child,rec.gemInfo,box.y,box.y+box.h) or EMPTY
  buttonArt(instance,node,box,hover,ui.IsItemActive(),false,enabled)
  if type(info.tex)=="string" then R.Animation(instance,info.tex,box,{info.tintR or 1,info.tintG or 1,info.tintB or 1,info.tintA or 1})
  elseif info.tex then ui.DrawImage(info.tex,box.x,box.y,box.x+box.w,box.y+box.h,info.u0 or 0,info.v0 or 0,info.u1 or 1,info.v1 or 1,
      info.tintR or 1,info.tintG or 1,info.tintB or 1,info.tintA or 1) end
  local top,r,g,b,a=info.top,info.coolR,info.coolG,info.coolB,info.coolA
  if not top and (info~=rec.gemInfo or info.overlay~=nil) then
    top,r,g,b,a=B.Call("spells","GemOverlay",screen,child,box.y,box.y+box.h)
  end
  if top then cooldown(box,top,r or 0,g or 0,b or 0,a or 0.65) end
  local tip=info.tooltip
  local dragged=B.Drag(screen,node)
  if clicked and enabled and not dragged then B.Call("spells","GemClick",child,"left") end
  if enabled then
    if ui.IsItemClicked(ui.Mouse.Right) then rec.right={start=ui.GetTime(),held=false};B.Call("spells","GemClick",child,"rightdown");consumeRight(instance) end
    if rec.right then
      if ui.IsMouseDown(ui.Mouse.Right) and not rec.right.held and ui.GetTime()-rec.right.start>=0.5 then
        rec.right.held=true;B.Call("spells","GemClick",child,"rightheld")
      end
      if ui.IsMouseReleased(ui.Mouse.Right) then B.Call("spells","GemClick",child,rec.right.held and "rightupheld" or "rightup",not hover);rec.right=nil
      elseif not ui.IsMouseDown(ui.Mouse.Right) then rec.right=nil end
    end
  end
  if hover then tip=tip or B.Tooltip(screen,node);if tip~="" then ui.SetTooltip(tip) end end
end

local hotCountLabel={font=1,fields={Style_RightJustify=true}}
-- Classic centres each line separately. Cache the break between words for
-- the current caption and font metrics, never the live button's state.
local function hotCaption(instance,node,box,rec,label,tint)
  if not label or label=="" then return end
  ui.PushFont(font(instance,node))
  local w,h=ui.CalcTextSize(label)
  local r,g,b,a=components(tint or WHITE)
  if w<=box.w or h*2>box.h or not label:find(" ",1,true) then
    ui.DrawText(box.x+math.max(0,(box.w-w)/2),box.y+(box.h-h)/2,r,g,b,a,label)
  else
    if rec.caption~=label or rec.captionWidth~=w or rec.cellWidth~=box.w or rec.captionHeight~=h then
      local split
      for pos in label:gmatch("() +") do
        if ui.CalcTextSize(label:sub(1,pos-1))>box.w then break end
        split=pos
      end
      rec.caption,rec.captionWidth,rec.cellWidth,rec.captionHeight=label,w,box.w,h
      rec.firstLine=split and label:sub(1,split-1) or label
      rec.secondLine=split and label:sub(split+1):gsub("^ +","") or ""
      rec.firstWidth=ui.CalcTextSize(rec.firstLine)
      rec.secondWidth=ui.CalcTextSize(rec.secondLine)
    end
    local two=rec.secondLine~=""
    local y=box.y+(box.h-(two and 2*h or h))/2
    ui.DrawText(box.x+math.max(0,(box.w-rec.firstWidth)/2),y,r,g,b,a,rec.firstLine)
    if two then ui.DrawText(box.x+math.max(0,(box.w-rec.secondWidth)/2),y+h,r,g,b,a,rec.secondLine) end
  end
  ui.PopFont()
end
local function drawHot(instance,screen,node,box)
  local child=B.Id(node)
  local rec=state(instance,screen,node)
  if not rec.hotInfo or rec.hotNode~=node or rec.eqType~=node.eqType or rec.targetResolver~=B.HotTarget then
    local targetScreen,targetId
    if B.HotTarget then targetScreen,targetId=B.HotTarget(screen,node) end
    rec.targetScreen,rec.targetId=targetScreen or screen,targetId or child
    rec.hotNode,rec.eqType,rec.targetResolver=node,node.eqType,B.HotTarget
    rec.hotInfo=rec.hotInfo or {}
    rec.hotHit="##hot:"..child
    rec.dragNode=rec.targetScreen==screen and rec.targetId==child and node or {name=rec.targetId}
  end
  local targetScreen,targetId=rec.targetScreen,rec.targetId
  local info=B.Call("hotbars","Info",targetScreen,targetId,rec.hotInfo) or EMPTY
  local enabled=info.enabled~=false
  local interactive=not passiveHotbar or rec.right or rec.hotActive
  local clicked,hover,pressed=false,false,false
  if interactive then
    clicked,hover,pressed=hit(rec.hotHit,box,enabled)
    rec.hotActive=pressed
  end
  buttonArt(instance,node,box,hover,pressed,info.checked,enabled)
  local tint=info.tint
  if type(info.tex)=="string" then R.Animation(instance,info.tex,box,tint or (info.iconAlpha and {1,1,1,info.iconAlpha} or WHITE))
  elseif info.tex then
    local r,g,b,a=1,1,1,info.iconAlpha or 1
    if tint then r,g,b,a=unpack(tint) end
    ui.DrawImage(info.tex,box.x,box.y,box.x+box.w,box.y+box.h,info.u0 or 0,info.v0 or 0,info.u1 or 1,info.v1 or 1,r,g,b,a)
  else hotCaption(instance,node,box,rec,info.label,info.social and info.color or nil) end
  if info.cooldown~=nil then
    local top=box.y+box.h*clamp(info.cooldown,0,1)
    cooldown(box,top,0,0,0,0.6)
  end
  if info.social and info.faceCooldown and info.faceCooldown>0 then
    local top=box.y+box.h*(1-clamp(info.faceCooldown,0,1))
    cooldown(box,top,0,0,0,0.5)
  end
  local overlay=info.overlay
  if (not overlay or overlay=="") and info.stackCount then overlay=tostring(info.stackCount) end
  if overlay and overlay~="" then
    text(instance,hotCountLabel,
      rect(box.x,box.y+math.max(0,box.h-14*box.s),box.w,14*box.s),overlay,WHITE)
  end
  local key=B.Call("windows","Text",targetScreen,targetId)
  if key and key~="" then text(instance,hotCountLabel,box,key,WHITE,nil,-4*box.s,box.s) end
  if not interactive then return end
  local tip=info.tooltip or info.label
  if ui.IsItemClicked(ui.Mouse.Left) then rec.dragged=false end
  if enabled and pressed and B.Drag(targetScreen,rec.dragNode) then rec.dragged=true end
  if clicked and enabled and not rec.dragged then B.Call("hotbars","Click",targetScreen,targetId,"left")
  elseif enabled and hover and ui.IsMouseReleased(ui.Mouse.Left) and B.Call("cursor","HoldingButton") then
    B.Call("hotbars","Click",targetScreen,targetId,"left")
  end
  if enabled and ui.IsItemClicked(ui.Mouse.Right) and not ui.GetIO().alt then
    rec.right={start=ui.GetTime(),held=false};consumeRight(instance)
  end
  if rec.right then
    if not enabled then rec.right=nil
    elseif ui.IsMouseDown(ui.Mouse.Right) and not rec.right.held and ui.GetTime()-rec.right.start>=0.5 then
      rec.right.held=true;B.Call("hotbars","Click",targetScreen,targetId,"rightheld")
    elseif ui.IsMouseReleased(ui.Mouse.Right) then
      if not rec.right.held and hover then B.Call("hotbars","Click",targetScreen,targetId,"right") end
      rec.right=nil
    elseif not ui.IsMouseDown(ui.Mouse.Right) then rec.right=nil end
  end
  if hover and not ui.IsMouseDown(ui.Mouse.Right) then
    tip=tip or B.Tooltip(screen,node)
    if tip and tip~="" then ui.SetTooltip(tip) end
  end
end

local styleColors={
  {"Text","text"},{"TextDisabled","disabled"},{"FrameBg","field"},{"Button","background"},
  {"ButtonHovered","border"},{"ButtonActive","border"},{"Header","border"},{"HeaderHovered","border"},
  {"HeaderActive","border"},{"Border","outline"},
  {"FrameBgHovered","hover"},{"FrameBgActive","outline"},{"PopupBg","popup"},
  {"ScrollbarBg","field"},{"ScrollbarGrab","outline"},{"ScrollbarGrabHovered","grabHover"},
  {"ScrollbarGrabActive","grabActive"},
}
local fieldInk={field=.1,outline=.32,hover=.2,grabHover=.48,grabActive=.64,popup=0}
local roundingVars={"FrameRounding","WindowRounding","ChildRounding","PopupRounding","TabRounding","GrabRounding","ScrollbarRounding"}
local paletteRoles={"text","disabled","background","border"}
local styleTokens={}
local function currentStyle(batch,p)
  if not batch or batch.col~=ui.Col or batch.var~=ui.StyleVar then return false end
  for i,role in ipairs(paletteRoles) do
    local c,at=p[role],(i-1)*4
    if c[1]~=batch.palette[at+1] or c[2]~=batch.palette[at+2] or c[3]~=batch.palette[at+3]
        or c[4]~=batch.palette[at+4] then return false end
  end
  return true
end
local function buildStyle(instance)
  local p=instance.palette
  local batch={colors={},vars={},palette={},col=ui.Col,var=ui.StyleVar}
  for i,role in ipairs(paletteRoles) do
    local c,at=p[role],(i-1)*4
    batch.palette[at+1],batch.palette[at+2],batch.palette[at+3],batch.palette[at+4]=c[1],c[2],c[3],c[4]
  end
  local colors,vars=batch.colors,batch.vars
  for _,entry in ipairs(styleColors) do
    local name,role=entry[1],entry[2]
    if ui.Col and ui.Col[name] then
      local at=#colors+1
      colors[at]=ui.Col[name]
      local ink=fieldInk[role]
      if ink then
        local bg,text=p.background,p.text
        local base=1-ink
        colors[at+1],colors[at+2],colors[at+3],colors[at+4]=bg[1]*base+text[1]*ink,
          bg[2]*base+text[2]*ink,bg[3]*base+text[3]*ink,1
      else
        local c=p[role]
        colors[at+1],colors[at+2],colors[at+3],colors[at+4]=c[1],c[2],c[3],c[4] or 1
      end
    end
  end
  for _,name in ipairs(roundingVars) do
    if ui.StyleVar and ui.StyleVar[name] then
      local at=#vars+1
      vars[at],vars[at+1],vars[at+2]=ui.StyleVar[name],0,false
    end
  end
  instance.styleBatch=batch
  return batch
end
function R.PushStyle(instance)
  local batch=instance.styleBatch
  if not currentStyle(batch,instance.palette) then batch=buildStyle(instance) end
  local colors,vars
  local pushColors,pushVars=rawget(ui,"PushStyleColors"),rawget(ui,"PushStyleVars")
  if pushColors and pushVars then
    colors=pushColors(batch.colors)
    vars=pushVars(batch.vars)
  else
    local list=batch.colors
    for i=1,#list,5 do ui.PushStyleColor(list[i],list[i+1],list[i+2],list[i+3],list[i+4]) end
    list=batch.vars
    for i=1,#list,3 do ui.PushStyleVar(list[i],0) end
    colors,vars=#batch.colors//5,#list//3
  end
  local key=colors*(#roundingVars+1)+vars
  local token=styleTokens[key]
  if not token then token={colors=colors,vars=vars};styleTokens[key]=token end
  return token
end
function R.PopStyle(token)
  if token and token.vars>0 then ui.PopStyleVar(token.vars) end
  if token and token.colors>0 then ui.PopStyleColor(token.colors) end
end

-- Keep host-owned cursor, IME, popup and table scrolling behavior. The
-- selected XML supplies font, control height and vertical scroll rail size.
local function pushField(instance,node,box,singleLine)
  local token=R.PushStyle(instance)
  ui.PushFont(font(instance,node))
  local fields=node.fields or EMPTY
  local draw=template(instance,fields.DrawTemplate) or template(instance,(node.art or EMPTY).drawTemplate)
  local vars,line=0
  if singleLine and ui.StyleVar.FramePadding then
    local _,height=ui.CalcTextSize("Ag")
    line=height
    ui.PushStyleVar(ui.StyleVar.FramePadding,2*box.s,math.max(0,(box.h-height)/2))
    vars=1
  end
  if draw and ui.StyleVar.ScrollbarSize then
    local rail=template(instance,draw.VSBTemplate)
    local up=rail and template(instance,rail.UpButton)
    local width=up and natural(instance,up.Normal)
    if width and width>0 and width<=box.w/box.s then
      ui.PushStyleVar(ui.StyleVar.ScrollbarSize,width*box.s)
      vars=vars+1
    end
  end
  return token,vars,draw,line
end
local function popField(token,vars)
  if vars>0 then ui.PopStyleVar(vars) end
  ui.PopFont()
  R.PopStyle(token)
end

-- Chat retains the host's text editor (IME, history and link insertion).
-- The XML supplies the field face and outline around that same editor.
function R.BeginChatInput(instance,node,box)
  local token,vars,draw=pushField(instance,node,box,true)
  -- The standard chat editor has its inner outline even when the generic
  -- control default is false. Honor an explicit opt-out on the editbox.
  local border=rawget(node.fields or EMPTY,"Style_Border")
  if draw and (border==nil or truth(border)) then
    drawFrame(instance,draw.Border,box.x,box.y,box.w,box.h,WHITE,box.s,true,true)
  end
  local clear=draw and windowFlag(node,"Style_Transparent",false) and ui.Col.FrameBg
  if clear then ui.PushStyleColor(clear,0,0,0,0) end
  return token,vars,clear
end
function R.EndChatInput(token,vars,clear)
  if clear then ui.PopStyleColor(1) end
  popField(token,vars)
end

-- The child window is still the scroll model. Keep wheel, paging, links
-- and follow-tail there. Only replace the rail when its authored buttons
-- and thumb are available and the child can hide its own scrollbar.
function R.ChatRegion(instance,node,box,record)
  local x,y,w,h,s=box.x,box.y,box.w,box.h,box.s or 1
  local fields=node.fields or EMPTY
  local f=template(instance,fields.DrawTemplate) or template(instance,(node.art or EMPTY).drawTemplate)
  if not f then return x,y,w,h,0 end
  if truth(fields.Style_Border) and drawFrame(instance,f.Border,x,y,w,h,WHITE,s,true,true) then
    local m=R.ChromeInsets(node,instance,s)
    x,y=x+m.left,y+m.top
    w,h=math.max(1,w-m.left-m.right),math.max(1,h-m.top-m.bottom)
  end
  local flags=rawget(ui,"WindowFlags")
  local rail=truth(fields.Style_VScroll) and flags and flags.NoScrollbar and template(instance,f.VSBTemplate)
  if not rail then return x,y,w,h,0 end
  local up,down,thumb=template(instance,rail.UpButton),template(instance,rail.DownButton),template(instance,rail.Thumb)
  if not up or not down or not thumb or not thumb.Middle then return x,y,w,h,0 end
  local uw,uh=natural(instance,up.Normal)
  local dw,dh=natural(instance,down.Normal)
  local _,top=natural(instance,thumb.Top)
  local _,bottom=natural(instance,thumb.Bottom)
  local _,middle=natural(instance,thumb.Middle)
  local width=math.max(uw,dw)*s
  local track=h-(uh+dh)*s
  local minSize=(top+bottom+middle)*s
  if uw<=0 or dw<=0 or uh<=0 or dh<=0 or middle<=0 or w<=width or track<=minSize then return x,y,w,h,0 end
  local clock=activeFrame or (rawget(ui,"MemoFrame") or ui.GetFrameCount)()
  if not resolveAnimation(instance,up.Normal,nil,clock) or not resolveAnimation(instance,down.Normal,nil,clock)
      or not resolveAnimation(instance,thumb.Middle,nil,clock) then return x,y,w,h,0 end
  local rx,ry=x+w-width,y+uh*s
  local maximum=record.scrollMax or 0
  local current=clamp(record.scrollY or 0,0,maximum)
  local size=math.max(minSize,track*h/(h+maximum))
  local thumbY=ry+(maximum>0 and current/maximum*(track-size) or 0)
  local hover,active,mouse,nextY=false,false,0
  if maximum>0 then
    ui.SetCursorScreenPos(rx,y)
    ui.InvisibleButton("##source-chat-scroll",width,h)
    hover,active=ui.IsItemHovered(),ui.IsItemActive()
    if hover or active then
      local _,my=ui.GetMousePos();mouse=my
      if hover and ui.IsMouseClicked(ui.Mouse.Left) then
        record.grab=nil
        local step=record.fontHeight or 1
        if mouse<ry then nextY=current-step
        elseif mouse>=ry+track then nextY=current+step
        elseif mouse<thumbY then nextY=current-h
        elseif mouse>=thumbY+size then nextY=current+h
        else record.grab=mouse-thumbY end
      end
      if active and record.grab and track>size then nextY=maximum*(mouse-record.grab-ry)/(track-size) end
    end
  end
  if not active then record.grab=nil end
  if nextY then nextY=clamp(nextY,0,maximum) end
  if record.rail~=rail then
    record.rail=rail
    record.gutter={Background=rail.MiddleTextureInfo}
  end
  backdrop(instance,record.gutter,rx,ry,width,track,s,rail.MiddleTint or WHITE,true)
  local overUp,overDown=hover and mouse<ry,hover and mouse>=ry+track
  local u=buttonStateArt(up,"",active and overUp,overUp,maximum>0)
  local d=buttonStateArt(down,"",active and overDown,overDown,maximum>0)
  if not drawAnimation(instance,u,rx,y,width,uh*s) then drawAnimation(instance,up.Normal,rx,y,width,uh*s) end
  if not drawAnimation(instance,d,rx,ry+track,width,dh*s) then drawAnimation(instance,down.Normal,rx,ry+track,width,dh*s) end
  if maximum>0 then drawFrame(instance,thumb,rx,thumbY,width,size,WHITE,s,false,true) end
  return x,y,w-width,h,flags.NoScrollbar,nextY
end

local function drawEdit(instance,screen,node,box)
  local enabled=B.State(screen,node);local f=node.fields or {};point(box);ui.SetNextItemWidth(box.w)
  local multiline=truth(f.Style_Multiline) or truth(f.Multiline)
  local token,vars=pushField(instance,node,box,not multiline);ui.BeginDisabled(not enabled)
  local value,changed
  local current=B.Text(screen,node)
  local capacity=number(f.MaxChars,4096);if capacity<=0 then capacity=4096 end;capacity=clamp(capacity,1,65535)
  local behavior=B.Input(screen,node)
  if behavior and behavior.capacity then capacity=behavior.capacity end
  if behavior and behavior.focusOnOpen then
    local window=state(instance,screen,visibilityNode)
    if window.shown==nil then window.shown=true;window.focusPending=true end
    if window.focusPending or rawget(ui,"IsWindowAppearing") and ui.IsWindowAppearing() then
      ui.SetKeyboardFocusHere();window.focusPending=false
    end
  end
  if multiline then
    value,changed=ui.InputTextMultiline("##edit:"..B.Id(node),current,capacity,box.w,box.h,
      truth(f.Style_ReadOnly) and flag("InputTextFlags","ReadOnly") or 0)
  else
    local flags=truth(f.Style_Password) and flag("InputTextFlags","Password") or 0
    if truth(f.Style_ReadOnly) then flags=flags|flag("InputTextFlags","ReadOnly") end
    if behavior and behavior.enter then flags=flags|flag("InputTextFlags","EnterReturnsTrue") end
    value,changed=ui.InputText("##edit:"..B.Id(node),current,capacity,flags)
  end
  if value~=current and enabled then B.Call("windows","SetText",screen,B.Id(node),value) end
  if behavior and behavior.enter and changed and enabled then B.Click(screen,node,"left") end
  ui.EndDisabled();popField(token,vars);tooltip(screen,node)
end
local function drawSlider(instance,screen,node,box)
  local enabled,_,value,count=B.State(screen,node)
  local f=node.fields or {};value=value or number(f.Value);count=count or number(f.NumTicks,101)
  local chosen=clamp(number(value),0,math.max(0,count-1))
  local _,hover,active=hit("##slider:"..B.Id(node),box,enabled)
  local vertical=truth(f.Vertical)
  local fraction=count>1 and chosen/(count-1) or 0
  sliderArt(instance,node,box,fraction,hover,active,enabled)
  if enabled and (ui.IsItemActive() or hover and ui.IsMouseClicked(ui.Mouse.Left)) then
    local x,y=ui.GetMousePos();local distance=vertical and box.h or box.w
    local position=vertical and y-box.y or x-box.x
    local nextValue=math.floor(clamp(position/math.max(1,distance),0,1)*math.max(0,count-1)+0.5)
    if nextValue~=chosen then B.Call("windows","SetSlider",screen,B.Id(node),nextValue) end
  end
  tooltip(screen,node)
end

local function drawCombo(instance,screen,node,box)
  local choices,picked=B.Call("windows","ComboInfo",screen,B.Id(node));choices=choices or {};picked=picked or -1
  local enabled=B.State(screen,node);point(box);ui.SetNextItemWidth(box.w)
  local token,vars,draw,line=pushField(instance,node,box,true)
  local fields=node.fields or EMPTY
  local preview=tostring(choices[picked+1] or B.Text(screen,node) or "")
  local button=template(instance,fields.Button)
  local normal=buttonPart(button or EMPTY,"Normal","")
  local flags=rawget(ui,"ComboFlags")
  local w,h=natural(instance,normal)
  w,h=w*box.s,h*box.s
  local custom=normal and flags and flags.NoArrowButton and w>0 and w<=box.w and h>0
      and resolveAnimation(instance,normal,nil,activeFrame or (rawget(ui,"MemoFrame") or ui.GetFrameCount)())
  local limit=number(fields.ListHeight)*box.s
  if limit>0 and rawget(ui,"SetNextWindowSizeConstraints") then
    ui.SetNextWindowSizeConstraints(box.w,0,math.max(box.w,65535),math.max(limit,box.h))
  end
  ui.BeginDisabled(not enabled)
  local open=ui.BeginCombo("##combo:"..B.Id(node),custom and "" or preview,custom and flags.NoArrowButton or 0)
  if open then
    for i,caption in ipairs(choices) do
      if ui.Selectable(tostring(caption).."##"..i,i-1==picked) and enabled then B.Call("windows","ComboSelect",screen,B.Id(node),i-1) end
    end
    ui.EndCombo()
  end
  ui.EndDisabled()
  if custom then
    local hover=not open and ui.IsItemHovered()
    local arrow=buttonStateArt(button,"",open or ui.IsItemActive(),hover,enabled)
    if draw then
      paintChrome(instance,box,draw,box.s,WHITE,1,nil,false,false,false,truth(fields.Style_Border),nil,true)
    end
    local x=box.x+box.w-w
    local y=box.y+(box.h-h)/2
    if not drawAnimation(instance,arrow,x,y,w,h) then drawAnimation(instance,normal,x,y,w,h) end
    local left=box.x+2*box.s
    if preview~="" and left<x then
      if not line then local _,height=ui.CalcTextSize("Ag");line=height end
      local r,g,b,a=components(enabled and ((node.colors or EMPTY).TextColor or instance.palette.text) or instance.palette.disabled)
      ui.PushClipRect(left,box.y,x,box.y+box.h,true)
      ui.DrawText(left,box.y+(box.h-line)/2,r,g,b,a,preview)
      ui.PopClipRect()
    end
  end
  popField(token,vars)
  if not open then tooltip(screen,node) end
end
local function listRow(instance,screen,node,row,selected,multi,columns,box,height)
  local texts,r,g,b,texture,u0,v0,u1,v1=B.Call("windows","ListRow",screen,B.Id(node),row)
  if not texts then return end
  ui.TableNextRow()
  ui.TableNextColumn()
  local on=multi and multi[row] or row==selected
  ui.BeginDisabled(texts.disabled==true)
  local clicked=ui.Selectable("##row:"..row,on,flag("SelectableFlags","SpanAllColumns")|flag("SelectableFlags","AllowDoubleClick"),0,height)
  local hover=ui.IsItemHovered();local column=ui.TableGetHoveredColumn()
  local drag=state(instance,screen,{name=B.Id(node)..":row:"..row})
  if ui.IsItemClicked(ui.Mouse.Left) then drag.made=false end
  if not texts.disabled and B.Drag(screen,node,row) then drag.made=true end
  if clicked and not texts.disabled and not drag.made then
    local io=ui.GetIO();local modifiers=(io.shift and 1 or 0)|(io.ctrl and 2 or 0)
    B.Call("windows","ListClick",screen,B.Id(node),row,"left",column,modifiers)
    if ui.IsMouseDoubleClicked(ui.Mouse.Left) then B.Call("windows","ListClick",screen,B.Id(node),row,"double",column,modifiers) end
  end
  if hover and not texts.disabled and ui.IsItemClicked(ui.Mouse.Right) and (not ui.GetIO().alt or texts.altRight) then
    B.Call("windows","ListClick",screen,B.Id(node),row,"right",column);consumeRight(instance)
  end
  if hover and screen=="AuraWindow" and B.Id(node)=="AuraList" then ui.SetTooltip(tostring(texts[1] or "").."\nRemove with right click") end
  for c=1,columns do
    if c>1 then ui.TableNextColumn() end
    if texture and (texts.iconColumn or 0)==c-1 then ui.Image(texture,height,height,u0,v0,u1,v1);ui.SameLine() end
    if texts.comboColumn==c-1 then
      local child=B.Id(node)..":"..row;local choices,picked=B.Call("windows","ComboInfo",screen,child)
      if choices and ui.BeginCombo("##cellcombo:"..row,choices[(picked or -1)+1] or "") then
        for i,caption in ipairs(choices) do if ui.Selectable(tostring(caption),i-1==picked) and not texts.disabled then B.Call("windows","ComboSelect",screen,child,i-1) end end
        ui.EndCombo()
      end
    else
      local tint=texts.colors and texts.colors[c] or r and {r,g,b,1} or instance.palette.text
      ui.TextColored(tint[1],tint[2],tint[3],tint[4] or 1,tostring(texts[c] or ""))
    end
  end
  ui.EndDisabled()
end
local function drawList(instance,screen,node,box)
  local rows,columns,selected,labels,widths,multi=B.Call("windows","ListInfo",screen,B.Id(node))
  rows=number(rows);columns=math.max(1,number(columns,1));labels=labels or {};widths=widths or {}
  local token,vars=pushField(instance,node,box,false);point(box);ui.BeginDisabled(B.State(screen,node)==false)
  local flags=flag("TableFlags","ScrollY")|flag("TableFlags","RowBg")|flag("TableFlags","Resizable")
  if ui.BeginTable("##list:"..B.Id(node),columns,flags,box.w,box.h) then
    for c=1,columns do
      local width=number(widths[c])*box.s
      ui.TableSetupColumn(tostring(labels[c] or ""),width>0 and flag("TableColumnFlags","WidthFixed") or 0,width)
    end
    local header,wantHeader
    for _,value in ipairs(labels)do if value~="" then wantHeader=true;break end end
    if wantHeader then if ui.TableHeadersRowClicked then header=ui.TableHeadersRowClicked() else ui.TableHeadersRow() end end
    if type(header)=="number" and header>=0 then B.Call("windows","ListHeaderClick",screen,B.Id(node),header) end
    local _,lineHeight=ui.CalcTextSize("Ag");local height=lineHeight+4*box.s
    -- Exact visible rows only; large merchants/markets never rebuild every row in Lua.
    local first=math.min(math.max(0,rows-1),math.max(0,math.floor(ui.GetScrollY()/math.max(1,height))-1))
    local last=math.min(rows-1,first+math.ceil(box.h/math.max(1,height))+3)
    if first>0 then ui.TableNextRow();ui.TableNextColumn();ui.Dummy(0,first*height) end
    for row=first,last do listRow(instance,screen,node,row,selected,multi,columns,box,height) end
    if last<rows-1 then ui.TableNextRow();ui.TableNextColumn();ui.Dummy(0,(rows-last-1)*height) end
    ui.EndTable()
  end
  ui.EndDisabled();popField(token,vars)
end
local function drawStml(instance,screen,node,box)
  -- This helper is loaded only while drawing, after the host theme finished initializing.
  if not instance.stml then local ok,lib=pcall(dofile,"lib/stml.lua");if ok then instance.stml=lib end end
  if not instance.stml or not instance.stml.DrawLines then
    emit(instance,"stml","The functional STML helper is unavailable; use the inherited presentation")
    error("STML helper unavailable",0)
  end
  local record=state(instance,screen,node);local raw=B.Text(screen,node)
  local changed=record.raw~=raw
  if record.raw~=raw then record.raw=raw;record.lines=instance.stml.Lines(raw,instance.palette.text);record.cum=nil;record.cumKey=nil end
  point(box)
  ui.PushFont(font(instance,node))
  local padding=ui.StyleVar and ui.StyleVar.WindowPadding
  if padding then ui.PushStyleVar(padding,0,0) end -- source rectangles already reserve their own text padding
  local visible=ui.BeginChild("##stml:"..B.Id(node),box.w,box.h,false,0)
  local ok,why=pcall(function()
    if visible then
      if changed then ui.SetScrollY(0) end
      local width,height=ui.GetContentRegionAvail()
      width,height=math.max(0,number(width)),math.max(0,number(height))
      local fw,fh=ui.CalcTextSize("Wg il")
      if record.stmlWidth~=width or record.stmlFontW~=fw or record.stmlFontH~=fh then
        record.stmlWidth,record.stmlFontW,record.stmlFontH=width,fw,fh
        record.stmlKey=(record.stmlKey or 0)+1 -- invalidate wrapped heights on width as well as font changes
      end
      if width>0 and height>0 then
        instance.stml.DrawLines(record,width,height,record.stmlKey,function(link)
          B.Call("windows","StmlLink",screen,B.Id(node),link[1],link[2])
        end)
      end
    end
  end)
  ui.EndChild()
  if padding then ui.PopStyleVar(1) end
  ui.PopFont()
  if not ok then error(why,0) end
end

local drawNode
local function childGeometry(screen,child,box,scale,measured)
  -- Model rectangles describe the built-in presentation, not the selected
  -- author's layout. Only an explicit dynamic adapter may borrow them.
  if B.UseHostRect and B.UseHostRect(screen,child)==true then
    local x,y,w,h,_,anchorRight,anchorBottom=B.Call("windows","ChildRect",screen,B.Id(child))
    if x~=nil then
      local dx,dy=number(x)*scale,number(y)*scale
      local width=anchorRight~=nil and math.max(0,box.w-dx-number(anchorRight)*scale) or number(w)*scale
      local height=anchorBottom~=nil and math.max(0,box.h-dy-number(anchorBottom)*scale) or number(h)*scale
      if measured then
        measured.x,measured.y,measured.w,measured.h,measured.s=box.x+dx,box.y+dy,width,height,scale
        return measured,true
      end
      return {x=box.x+dx,y=box.y+dy,w=width,h=height,s=scale},true
    end
  end
  return R.Geometry(child,box,measured),false
end
local function appendPlacement(scratch,screen,child,box,scale,measure,spot)
  local index=#scratch.items+1
  local pooled=index<=512
  local item=scratch.records[index]
  if not item then
    item={}
    if pooled then scratch.records[index]=item end
  end
  local measured
  if measure and pooled then
    measured=item.scratchRect
    if not measured then measured={};item.scratchRect=measured end
  end
  local at,live
  if spot then
    at=measured or {}
    at.x,at.y,at.w,at.h,at.s=box.x+spot.x,box.y+spot.y,spot.w,spot.h,scale
  else at,live=childGeometry(screen,child,box,scale,measured) end
  item.node,item.rect=child,at
  scratch.items[index]=item
  return item,at,live
end
local function pastTileEdge(value,edge,n)
  -- Repeated additions and the independently scaled client edge can differ
  -- by a few double-precision ulps at an exact fit. This error bound stays
  -- far below a physical pixel and does not admit a genuinely wider piece.
  local epsilon=8*2.220446049250313e-16*(n+2)*math.max(1,math.abs(value),math.abs(edge))
  return value>edge+epsilon
end
local function resolvePlacements(instance,screen,node,box,measure,visibility,only)
  local source=node.children
  if not source or #source==0 then return EMPTY end
  local scratch=borrowPlacements()
  local all=scratch.items;local s=box.s or 1;local f=node.fields or EMPTY
  local resource=find(instance,"templates",f.Layout);local strategy=resource and resource.fields or EMPTY
  local horizontal=node.type=="HorizontalLayoutBox" or resource and resource.type=="LayoutHorizontal"
  local vertical=node.type=="VerticalLayoutBox" or resource and resource.type=="LayoutVertical"
  local tile=node.type=="TileLayoutBox"
  if not horizontal and not vertical and not tile then
    for i,child in ipairs(source) do
      if (not only or only[child]) and (visibility and visibility[i] or not visibility and B.Shown(screen,child)) then
        appendPlacement(scratch,screen,child,box,s,measure)
      end
    end
    return all,nil,nil,nil,scratch
  end
  local linear=node.type=="HorizontalLayoutBox" or node.type=="VerticalLayoutBox"
  local strategyFlow=resource and (resource.type=="LayoutHorizontal" or resource.type=="LayoutVertical") and not linear
  local padding=number(strategy.Padding)*s
  local left,right=number(f.PaddingLeft)*s+padding,number(f.PaddingRight)*s+padding
  local top,bottom=number(f.PaddingTop)*s+padding,number(f.PaddingBottom)*s+padding
  local gap=number(f.Spacing,5)*s;local secondary=number(f.SecondarySpacing,5)*s
  local horizontalFirst=f.HorizontalFirst~=false
  local record=state(instance,screen,node);record.flowSizes=record.flowSizes or {}
  local flow=scratch.flow
  local sizePiece=tile and truth(f.FirstPieceTemplate) and source[1]
  local first=sizePiece and {w=number((sizePiece.rect or EMPTY).w)*s,h=number((sizePiece.rect or EMPTY).h)*s}
  for i,child in ipairs(source) do
    -- FirstPieceTemplate is also a real first gem/buff in many layouts. Only
    -- a model's explicit visibility rule may hide a nonsemantic prototype.
    if visibility and visibility[i] or not visibility and B.Shown(screen,child) then
      local item,at,live=appendPlacement(scratch,screen,child,box,s,measure)
      local cf=child.fields or EMPTY
      if not live and (tile or horizontal and cf.UseInLayoutHorizontal~=false or vertical and cf.UseInLayoutVertical~=false) then
        -- A named layout strategy positions existing child windows. Their
        -- anchors may supply the entire size (a spell-gem tile has no Size).
        -- Concrete layout boxes instead start with their pieces' natural sizes.
        local natural=child.rect or EMPTY
        if not strategyFlow then at.w=math.max(0,number(natural.w)*s);at.h=math.max(0,number(natural.h)*s) end
        local saved=record.flowSizes[B.Id(child)]
        if saved then if vertical then at.h=saved*s else at.w=saved*s end end
        flow[#flow+1]=item
      end
    end
  end
  local x,y,rowHeight,columnWidth=left,top,0,0
  local availableW,availableH=math.max(0,box.w-left-right),math.max(0,box.h-top-bottom)
  if strategyFlow then
    local flexible,fixed=scratch.flexible,0
    for _,item in ipairs(flow)do
      local at,cf=item.rect,item.node.fields or EMPTY
      local natural=item.node.rect or EMPTY
      local resizeMain=vertical and truth(strategy.ResizeVertical)or horizontal and truth(strategy.ResizeHorizontal)
      local stretchMain=truth(cf.AutoStretch)or vertical and truth(cf.AutoStretchVertical)or horizontal and truth(cf.AutoStretchHorizontal)
      local naturalMain=number(vertical and natural.h or horizontal and natural.w)
      local resolvedMain=vertical and at.h or at.w
      local fillMain=resizeMain and (stretchMain or naturalMain<=0 and resolvedMain>0)
      if fillMain then flexible[#flexible+1]=item else fixed=fixed+resolvedMain end
      -- Resize permission does not turn every fixed-size caption/icon into a
      -- full-width/height item; the child must request stretching or have none.
      if vertical and truth(strategy.ResizeHorizontal)
        and (truth(cf.AutoStretch)or truth(cf.AutoStretchHorizontal)or at.w<=0)then at.w=availableW
      elseif horizontal and truth(strategy.ResizeVertical)
        and (truth(cf.AutoStretch)or truth(cf.AutoStretchVertical)or at.h<=0)then at.h=availableH end
    end
    if #flexible>0 then
      local available=vertical and availableH or availableW
      local share=math.max(0,available-fixed-gap*math.max(0,#flow-1))/#flexible
      for _,item in ipairs(flexible)do
        local cf=item.node.fields or EMPTY
        local minimum=number(vertical and cf.MinVSize or horizontal and cf.MinHSize)*s
        local maximum=number(vertical and cf.MaxVSize or horizontal and cf.MaxHSize)*s
        local value=math.max(minimum,share)
        if maximum>0 then value=math.min(value,maximum)end
        if vertical then item.rect.h=value else item.rect.w=value end
      end
    end
  end
  for n,item in ipairs(flow) do
    local at=item.rect
    if tile and truth(f.FirstPieceTemplate) and first then at.w,at.h=first.w,first.h end
    if linear then
      if vertical then
        at.w=availableW
        if n==#flow and f.ResizeLast~=false then at.h=math.max(0,box.h-bottom-y) end
      else
        at.h=availableH
        if n==#flow and f.ResizeLast~=false then at.w=math.max(0,box.w-right-x) end
      end
    elseif tile then
      if horizontalFirst and pastTileEdge(x+at.w,box.w-right,n) and x>left then x=left;y=y+rowHeight+secondary;rowHeight=0
      elseif not horizontalFirst and pastTileEdge(y+at.h,box.h-bottom,n) and y>top then y=top;x=x+columnWidth+secondary;columnWidth=0 end
    end
    local px,py=x,y
    if tile and f.AnchorToLeft==false then px=box.w-right-(x-left)-at.w end
    if tile and f.AnchorToTop==false then py=box.h-bottom-(y-top)-at.h end
    at.x,at.y=box.x+px,box.y+py
    if vertical or tile and not horizontalFirst then y=y+at.h+gap else x=x+at.w+gap end
    rowHeight=math.max(rowHeight,at.h);columnWidth=math.max(columnWidth,at.w)
  end
  return all,linear and f.Style_Dividers~=false and flow or nil,vertical,record,scratch
end

local function retainedGroup(node)
  local group=retainedGroups[node]
  if group and group.source==node.children and B.UseHostRect==sourceHostRect and R.Geometry==sourceGeometry then
    return group
  end
end

local function relativePlacements(group,instance,screen,node,box)
  local scale=box.s or 1
  local current=group.current
  if not current or current.instance~=instance or current.w~=box.w or current.h~=box.h or current.s~=scale then
    -- A HUD can measure in design pixels and then paint in screen pixels.
    -- Keep both sizes warm, with the same live flow and visibility checks.
    local other=group.previous
    group.previous=current
    if other and other.instance==instance and other.w==box.w and other.h==box.h and other.s==scale then
      current=other
    else
      current={instance=instance,w=box.w,h=box.h,s=scale,positions={}}
      if not group.flow then
        local origin={x=0,y=0,w=box.w,h=box.h,s=scale}
        for i,child in ipairs(group.source)do
          local spot=sourceGeometry(child,origin)
          spot.node=child;current.positions[i]=spot
        end
      end
    end
    group.current=current
  end
  if not group.flow then return current end

  local record=state(instance,screen,node)
  local changed=current.dirty or current.record~=record or current.revision~=record.flowRevision
  local shown=current.shown or {}
  local readVisibility=layoutReader(screen,"UpdateFlowVisibility")
  local handled
  if readVisibility then
    -- If a live provider fails partway through its writes, the next draw
    -- must recompute positions even if the remaining values match.
    current.dirty=true
    local updated
    handled,updated=readVisibility(screen,group.source,shown)
    changed=changed or handled and updated
    current.dirty=changed or nil
  end
  if not handled then
    for i,child in ipairs(group.source)do
      local visible=B.Shown(screen,child)
      if shown[i]~=visible then current.dirty=true;shown[i]=visible;changed=true end
    end
  end
  if changed then
    local origin={x=0,y=0,w=box.w,h=box.h,s=scale}
    local entries,flow,vertical,_,scratch=resolvePlacements(instance,screen,node,origin,true,shown)
    local positions={}
    local byItem=flow and {}
    for i,item in ipairs(entries)do
      local at=item.rect
      local spot={node=item.node,x=at.x,y=at.y,w=at.w,h=at.h}
      positions[i]=spot
      if byItem then byItem[item]=spot end
    end
    if flow then
      for i,item in ipairs(flow)do byItem[item].divider=i end
    end
    if scratch then releasePlacements() end
    current.positions,current.shown,current.record,current.revision=positions,shown,record,record.flowRevision
    current.vertical,current.dividers=vertical,flow~=nil
    current.dirty=nil
  end
  return current
end

local function placements(instance,screen,node,box,measure,only,borrowed)
  local group=retainedGroup(node)
  if not group then return resolvePlacements(instance,screen,node,box,measure or borrowed,nil,only) end
  local layout=relativePlacements(group,instance,screen,node,box)
  local scratch=borrowPlacements()
  local scale=box.s or 1
  local flow=layout.dividers and not measure and not only and scratch.flow
  for _,spot in ipairs(layout.positions)do
    local child=spot.node
    if (not only or only[child]) and (group.flow or B.Shown(screen,child)) then
      local item=appendPlacement(scratch,screen,child,box,scale,measure or borrowed,spot)
      if flow and spot.divider then flow[spot.divider]=item end
    end
  end
  return scratch.items,flow,layout.vertical,layout.record,scratch
end

function R.MeasureChildren(screen,plan,instance,box)
  box=box or {x=0,y=0,w=number((plan.rect or {}).w),h=number((plan.rect or {}).h),s=1}
  local right,bottom=box.x,box.y
  local function visit(node,parent,depth)
    if depth>64 then error("Source measurement exceeds the depth limit",0) end
    local entries,_,_,_,scratch=placements(instance,screen,node,parent,true)
    for _,entry in ipairs(entries) do
      local at=entry.rect
      right=math.max(right,at.x+at.w);bottom=math.max(bottom,at.y+at.h)
      if entry.node.children and #entry.node.children>0 then visit(entry.node,at,depth+1) end
    end
    if scratch then releasePlacements() end
  end
  local ok,why=presenterCall(screen,visit,plan,box,0)
  if not ok then error(why,0) end
  return math.max(0,right-box.x),math.max(0,bottom-box.y)
end
local function dividers(instance,screen,node,box,flow,vertical,record)
  if not flow then return end
  local s=box.s or 1
  for n=1,#flow-1 do
    local before,after=flow[n],flow[n+1];local a,b=before.rect,after.rect
    local thickness=math.max(3*s,(vertical and b.y-a.y-a.h or b.x-a.x-a.w))
    local at=vertical and rect(a.x,a.y+a.h,a.w,thickness) or rect(a.x+a.w,a.y,thickness,a.h)
    local _,hover,active=hit("##divider:"..B.Id(node)..":"..n,at,true)
    filled(at,instance.palette.border)
    if active then
      local mx,my=ui.GetMousePos();local position=vertical and my or mx
      local drag=record.divider
      if not drag or drag.index~=n then
        drag={index=n,start=position,first=vertical and a.h or a.w,second=vertical and b.h or b.w};record.divider=drag
      end
      local af,bf=before.node.fields or {},after.node.fields or {}
      local minA=number(vertical and af.MinVSize or af.MinHSize,1)*s
      local minB=number(vertical and bf.MinVSize or bf.MinHSize,1)*s
      local delta=clamp(position-drag.start,minA-drag.first,math.max(minA-drag.first,drag.second-minB))
      local firstId,secondId=B.Id(before.node),B.Id(after.node)
      local first,second=(drag.first+delta)/s,(drag.second-delta)/s
      if record.flowSizes[firstId]~=first or record.flowSizes[secondId]~=second then
        record.flowSizes[firstId],record.flowSizes[secondId]=first,second
        record.flowRevision=(record.flowRevision or 0)+1
      end
    elseif record.divider and record.divider.index==n and not ui.IsMouseDown(ui.Mouse.Left) then record.divider=nil end
  end
end
local function tabHeader(node,s)
  local f=node.fields or EMPTY
  if f.ShowTabs~=nil and not truth(f.ShowTabs) then return 0 end
  return math.max(0,number(f.TabHeight,22)*s)
end

-- The active inventory page starts two design pixels below the tab strip.
-- Its side strips move left and right anchors inward by their own widths.
-- QQ's empty frame only defines a dummy left edge. Graphite replaces the
-- border with a full nested pane starting at the raised tab seam instead.
-- Share these coordinates with the slot coverage and hit-test traversal.
local function inventoryContent(instance,node,box,out)
  local fields=node.fields or EMPTY
  local s=box.s or 1
  local left,right,top,bottom=0,0,0,0
  if node.type=="TabBox" and B.Id(node)=="IW_Subwindows" and tabHeader(node,s)>0 then
    local page=template(instance,fields.PageBorderTemplate) or EMPTY
    left,right=natural(instance,page.Left)*s,natural(instance,page.Right)*s
    if left==0 or right==0 then left,right=0,0 end
    top=fields.PageBorderTemplate=="Page_Border_Null" and -2*s or 2*s
  elseif node.type=="Screen" and truth(fields.Style_Border) then
    local window=template(instance,fields.DrawTemplate or (node.art or EMPTY).drawTemplate)
    if not window or not window.Border then return box end
    local m=R.ChromeInsets(node,instance,s)
    left,right,top,bottom=m.left,m.right,m.top,m.bottom
  else return box end
  local client=out or {}
  client.x,client.y,client.s=box.x+left,box.y+top,s
  client.w,client.h=math.max(0,box.w-left-right),math.max(0,box.h-top-bottom)
  return client
end

-- Private presenter traversal: use actual flow/anchors and ancestor clipping,
-- without painting, creating input items, or dispatching control actions.
function R.VisitChildren(screen,plan,instance,box,visit,opts)
  opts=opts or{}
  -- When requested, project onto a set of controls and their ancestors. A
  -- flow group still positions every visible sibling before projection.
  local only,nodesOnly=opts.nodes,opts.nodesOnly
  local count=0
  local function walk(parent,at,clip,depth)
    if depth>64 then return end
    local group=nodesOnly and retainedGroup(parent)
    if group and group.leaves then
      if clip.w<=0 or clip.h<=0 then return end
      local current=relativePlacements(group,instance,screen,parent,at)
      local left,top=clip.x,clip.y
      local right,bottom=left+clip.w,top+clip.h
      for _,spot in ipairs(current.positions)do
        local n=spot.node
        -- Relative flow positions already contain only shown children. Fixed
        -- groups retain every sibling and still need the model's live answer.
        if (not only or only[n]) and (group.flow or B.Shown(screen,n)) then
          count=count+1;if count>8192 then break end
          local x,y=at.x+spot.x,at.y+spot.y
          if spot.w>0 and spot.h>0 and x<right and x+spot.w>left and y<bottom and y+spot.h>top then visit(n) end
        end
      end
      return
    end
    -- A node-only visitor cannot hold a rectangle, so the traversal can
    -- borrow the same private rectangles used by measurement.
    local entries,_,_,_,scratch=placements(instance,screen,parent,at,nodesOnly,only)
    for _,entry in ipairs(entries)do
      count=count+1;if count>8192 then break end
      local n,r=entry.node,entry.rect
      local x,y=math.max(clip.x,r.x),math.max(clip.y,r.y)
      local right,bottom=math.min(clip.x+clip.w,r.x+r.w),math.min(clip.y+clip.h,r.y+r.h)
      if (not only or only[n]) and r.w>0 and r.h>0 and right>x and bottom>y then
        local tab=n.type=="TabBox"
        local nested=n.children and #n.children>0
        local visible
        if not nodesOnly then
          visible={x=x,y=y,w=right-x,h=bottom-y,s=r.s}
        elseif tab or nested then
          visible=scratch.clip
          if not visible then visible={};scratch.clip=visible end
          visible.x,visible.y,visible.w,visible.h,visible.s=x,y,right-x,bottom-y,r.s
        end
        if nodesOnly then visit(n) else visit(n,r,visible) end
        if tab then
          local pages=n.children or{}
          local function pageChildren(page)
            if only and not only[page] then return end
            local header=tabHeader(n,r.s)
            local body={x=r.x,y=r.y+header,w=r.w,h=math.max(0,r.h-header),s=r.s}
            if screen=="InventoryWindow" then inventoryContent(instance,n,body,body) end
            local cy=math.max(visible.y,body.y)
            local bottomEdge=math.min(visible.y+visible.h,body.y+body.h)
            if bottomEdge>cy then walk(page,body,{x=visible.x,y=cy,w=visible.w,h=bottomEdge-cy,s=r.s},depth+1)end
          end
          if opts.allPages then
            for _,page in ipairs(pages)do pageChildren(page)end
          else
            local picked=B.Call("windows","TabPage",screen,B.Id(n))
            if picked==nil then picked=state(instance,screen,n).page or 0 end
            local page=pages[picked+1] or pages[1]
            if page then pageChildren(page) end
          end
        elseif nested then
          local inner=screen=="InventoryWindow" and inventoryContent(instance,n,r) or r
          walk(n,inner,visible,depth+1)
        end
      end
    end
    if scratch then releasePlacements() end
  end
  -- A scrollable root's content may extend past its viewport. Geometry still
  -- uses the authored client box; nested containers retain their own clips.
  local ok,why=presenterCall(screen,walk,plan,box,opts.clip or box,0)
  if not ok then error(why,0) end
end
local function clipBounds(node,x,y,w,h,s)
  local right,bottom=x+w,y+h
  if node.type=="Gauge" then
    -- The authored caption may lie outside its gauge's own track.
    local fields=node.fields or EMPTY
    local dx,dy=fields.TextOffsetX,fields.TextOffsetY
    if dx and dx~=0 then
      dx=number(dx)*s
      if dx<0 then x=x+dx else right=right+dx end
    end
    if dy and dy~=0 then
      dy=number(dy)*s
      if dy<0 then y=y+dy else bottom=bottom+dy end
    end
  end
  return x,y,right,bottom
end

local function clippedControl(screen,node,x,y,w,h,s)
  if not cullClipped or x<clipRight and x+w>clipLeft and y<clipBottom and y+h>clipTop then return false end
  if node.type~="Gauge" then return cullClipped(screen,node) end
  local left,top,right,bottom=clipBounds(node,x,y,w,h,s)
  return (left>=clipRight or right<=clipLeft or top>=clipBottom or bottom<=clipTop)
    and cullClipped(screen,node)
end

local function underlay(screen,node)
  if underlayPrefix==false then return false end
  local id=B.Id(node)
  if underlayPrefix and id:find(underlayPrefix,1,true)~=1 then return false end
  return B.Call("windows","ChildUnder",screen,id)
end

local function noUnderlayCandidates(group)
  if not borrowDrawRects or underlayPrefix==nil then return false end
  if underlayPrefix==false then return true end
  if B.Id~=sourceId then return false end
  if group.underlayPrefix~=underlayPrefix then
    group.underlayPrefix,group.sourceOrder=underlayPrefix,true
    for _,child in ipairs(group.source)do
      if sourceId(child):find(underlayPrefix,1,true)==1 then group.sourceOrder=false;break end
    end
  end
  return group.sourceOrder
end

local function fixedChildren(instance,screen,node,group,box)
  local scale=box.s or 1
  local current=relativePlacements(group,instance,screen,node,box)
  local positions=current.positions
  local filter=layoutReader(screen,"FilterPaintPositions")
  if filter then positions=filter(screen,positions) or positions end
  local scratch=borrowPlacements()
  -- Only the scoped pack painters borrow this rectangle. Nested draws take
  -- another scratch depth; ordinary adapters can keep their own rectangle.
  local borrowed=borrowDrawRects and scratch.paintRect
  if borrowDrawRects and not borrowed then borrowed={};scratch.paintRect=borrowed end
  -- Absolute siblings cannot reflow when one is hidden. In a stock model
  -- without underlays, resolve visibility just before submitting each piece,
  -- including changes made by the preceding sibling's input.
  if underlayPrefix==false then
    for _,spot in ipairs(positions)do
      local x,y=box.x+spot.x,box.y+spot.y
      if spot.w>0 and spot.h>0 and not clippedControl(screen,spot.node,x,y,spot.w,spot.h,scale)
          and (not paintFilter or not paintFilter(screen,spot.node)) then
        local at=borrowed or {}
        at.x,at.y,at.w,at.h,at.s=x,y,spot.w,spot.h,scale
        drawNode(instance,screen,spot.node,at,true)
      end
    end
    releasePlacements()
    return
  end
  local visible,under=scratch.flow,scratch.ordered
  for _,spot in ipairs(positions)do
    if not clippedControl(screen,spot.node,box.x+spot.x,box.y+spot.y,spot.w,spot.h,scale)
        and B.Shown(screen,spot.node) then visible[#visible+1]=spot end
  end
  if noUnderlayCandidates(group) then under=visible
  else
    for i,spot in ipairs(visible)do
      if underlay(screen,spot.node) then
        under[#under+1]=spot
        visible[i]=false
      end
    end
    if #under>0 then
      for _,spot in ipairs(visible)do if spot then under[#under+1]=spot end end
    else under=visible end
  end
  for _,spot in ipairs(under)do
    if spot.w>0 and spot.h>0 and (not paintFilter or not paintFilter(screen,spot.node)) then
      local at=borrowed or {}
      at.x,at.y,at.w,at.h,at.s=box.x+spot.x,box.y+spot.y,spot.w,spot.h,scale
      drawNode(instance,screen,spot.node,at,true)
    end
  end
  releasePlacements()
end

local function orderedFlow(node,group)
  if node.type~="TileLayoutBox" and (node.fields or EMPTY).Style_Dividers~=false then return false end
  return noUnderlayCandidates(group)
end

local function drawOrderedFlow(instance,screen,node,group,box)
  -- The layout pass samples every sibling for flow membership. Each draw
  -- still runs the ordinary filter, clip and live visibility checks because
  -- an earlier sibling can change the model while handling input.
  local layout=relativePlacements(group,instance,screen,node,box)
  local positions=layout.positions
  local filter=layoutReader(screen,"FilterPaintPositions")
  if filter then positions=filter(screen,positions) or positions end
  local scratch=borrowPlacements()
  local at=scratch.paintRect
  if not at then at={};scratch.paintRect=at end
  local s=box.s or 1
  for _,spot in ipairs(positions)do
    at.x,at.y,at.w,at.h,at.s=box.x+spot.x,box.y+spot.y,spot.w,spot.h,s
    drawNode(instance,screen,spot.node,at)
  end
  releasePlacements()
end

local function children(instance,screen,node,box)
  local group=retainedGroup(node)
  if group and group.leaves then
    if not group.flow then return fixedChildren(instance,screen,node,group,box) end
    if orderedFlow(node,group) then return drawOrderedFlow(instance,screen,node,group,box) end
  end
  local entries,flow,vertical,record,scratch=placements(instance,screen,node,box,false,nil,borrowDrawRects)
  if not scratch then return end
  local ordered
  for _,entry in ipairs(entries) do
    if underlay(screen,entry.node) then
      ordered=scratch.ordered
      entry.under=true
      ordered[#ordered+1]=entry
    end
  end
  if ordered then
    for _,entry in ipairs(entries)do if not entry.under then ordered[#ordered+1]=entry end end
  else ordered=entries end
  -- Child window backgrounds belong behind sibling controls, even when the
  -- source lists an anchored layout screen after its target gauges/labels.
  -- Preserve the authored ordering of all input items and child contents.
  for _,entry in ipairs(ordered)do
    local child,at=entry.node,entry.rect
    if (child.type=="Screen"or child.type=="Page")and at.w>0 and at.h>0 and B.Shown(screen,child)then
      ui.PushClipRect(at.x,at.y,at.x+at.w,at.y+at.h,true);drawClipDepth=drawClipDepth+1
      local painted=R.PaintControl(screen,child,at,instance)
      ui.PopClipRect();drawClipDepth=drawClipDepth-1
      if painted then at.paintedChromeNode=child end
    end
  end
  for _,entry in ipairs(ordered)do drawNode(instance,screen,entry.node,entry.rect) end
  dividers(instance,screen,node,box,flow,vertical,record)
  releasePlacements()
end
-- A host without a resident role atlas can return A_TargetRoleIcon#n in
-- place of a cell. Portable plans omit grid sheets. The stock role grid in
-- EQUI_Animations is vertical, four columns of eight 16-pixel cells. Use
-- only that known layout from the player's files, never the whole sheet.
local roleSheet={path="uifiles/default/TargetRole.tga"}
local function roleCell(instance,value,x,y,w,h)
  local index=tonumber(value:match("^A_TargetRoleIcon#(%d%d?)$"))
  if not index or index>=32 then
    emit(instance,"role-index","Unsupported extended target role cell")
    return
  end
  local clock=activeFrame or (rawget(ui,"MemoFrame") or ui.GetFrameCount)()
  local texture,tw,th=image(instance,"A_TargetRoleIcon",clock,roleSheet)
  if not texture then return end
  if tw~=64 or th~=128 then
    emit(instance,"role-grid","Unsupported extended target role sheet dimensions")
    return
  end
  local col,row=index//8,index%8
  ui.DrawImage(texture,x,y,x+w,y+h,col/4,row/8,(col+1)/4,(row+1)/8,1,1,1,1)
end
paintDynamicArt=function(instance,screen,node,box,part,value,u0,v0,u1,v1)
  if value==false then return true end -- the model explicitly draws nothing
  if value==nil then return false end
  local x,y,w,h=box.x,box.y,box.w,box.h
  if part=="decal" then x,y,w,h=decalRect(node,box) end
  if w<=0 or h<=0 then return true end
  if type(value)=="string" then
    if screen=="ExtendedTargetWnd" and part=="decal" and value:find("A_TargetRoleIcon#",1,true)==1 then
      roleCell(instance,value,x,y,w,h)
    else drawAnimation(instance,value,x,y,w,h,B.Color(screen,node,part,instance.controlTint)) end
    return true
  end
  ui.DrawImage(value,x,y,x+w,y+h,u0 or 0,v0 or 0,u1 or 1,v1 or 1,1,1,1,1)
  return true
end
dynamicArt=function(instance,screen,node,box,part)
  return paintDynamicArt(instance,screen,node,box,part,B.Call("windows","ChildArt",screen,B.Id(node),part))
end
local function measureTab(instance,tab,page,s,revision,stripFace)
  local f=page.fields or EMPTY
  local icon=f.TabIcon~="" and f.TabIcon or nil
  local active=f.TabIconActive~="" and f.TabIconActive or icon
  local caption=f.TabText
  if not caption or caption=="" then
    caption=page.text and page.text~="" and page.text or (not active and page.item) or ""
  end
  local face=stripFace or font(instance,page)
  if revision and tab.revision==revision and tab.face==face and tab.caption==caption
      and tab.s==s and tab.icon==icon and tab.active==active then return end
  tab.s,tab.revision,tab.face,tab.caption,tab.icon,tab.active=s,revision,face,caption,icon,active
  tab.tw,tab.th,tab.limit,tab.label,tab.labelWidth=0,0,nil,nil,nil
  if caption~="" then
    ui.PushFont(face);tab.tw,tab.th=ui.CalcTextSize(caption);ui.PopFont()
  end
  local iw=natural(instance,icon)
  local aw=natural(instance,active)
  tab.iconWidth=math.max(iw,aw)*s
  tab.content=tab.tw+tab.iconWidth+(tab.tw>0 and tab.iconWidth>0 and 2*s or 0)
end
local function fitInventoryTab(tab)
  local limit=tab.w-8*tab.s
  if tab.limit==limit then return end
  tab.limit=limit
  local label=tab.caption
  if tab.content<=limit or label=="" then
    tab.label,tab.labelWidth=label,tab.tw
    return
  end
  -- The classic client shortens a caption with three periods. Measure only
  -- on resize or font/text changes and keep the full name for the tooltip.
  ui.PushFont(tab.face)
  local cut=#label
  local width
  repeat
    while cut>0 and label:byte(cut)>=128 and label:byte(cut)<192 do cut=cut-1 end
    cut=math.max(0,cut-1)
    tab.label=label:sub(1,cut).."..."
    width=ui.CalcTextSize(tab.label)
  until cut==0 or width<=limit-(tab.content-tab.tw)
  ui.PopFont()
  tab.labelWidth=width
end
local function paintTab(instance,node,page,tab,selected,frame)
  local label=tab.label or tab.caption
  local offset=tab.label and not selected and 2*tab.s or 0
  local content=tab.content-tab.tw+(tab.labelWidth or tab.tw)
  -- Null frame templates are intentional, notably on icon-only hotbar tabs.
  if frame then drawFrame(instance,frame,tab.x,tab.y+offset,tab.w,tab.h-offset,WHITE,tab.s)
  else buttonArt(instance,node,tab,tab.hover,tab.pressed,selected,true) end
  local x=tab.x+math.max(0,(tab.w-content)/2)
  ui.PushClipRect(tab.x,tab.y,tab.x+tab.w,tab.y+tab.h,true);drawClipDepth=drawClipDepth+1
  local icon=selected and tab.active or tab.icon
  if icon then
    local w,h=natural(instance,icon)
    w,h=w*tab.s,h*tab.s
    drawAnimation(instance,icon,x+(tab.iconWidth-w)/2,tab.y+(tab.h-h)/2,w,h,WHITE)
  end
  if label~="" then
    local colors=page.colors or EMPTY
    local c=selected and colors.TabTextActiveColor or colors.TabTextColor or instance.palette.text
    local r,g,b,a=components(c)
    ui.PushFont(tab.face)
    ui.DrawText(x+tab.content-tab.tw,tab.y+(tab.h-tab.th)/2+offset,r,g,b,a,label)
    ui.PopFont()
  end
  ui.PopClipRect();drawClipDepth=drawClipDepth-1
  if tab.hover and (label~=tab.caption or tab.content>tab.w) and tab.caption~="" then ui.SetTooltip(tab.caption) end
end
local function inventoryPageFrame(instance,record,reference,body,selected)
  local f=template(instance,reference)
  if not f or not f.Top or not f.TopLeft or not f.TopRight then return false end
  -- The page's top edge joins the two bottom caps of the raised tab.
  -- Keep the page controls at their authored origin beneath the header.
  local s=body.s
  local _,height=natural(instance,f.Top)
  if height<=0 then return false end
  if record.pageFrame~=f then
    record.pageFrame=f
    record.openFrame=setmetatable({Top=false},{__index=f})
  end
  local y=body.y-2*s
  drawFrame(instance,record.openFrame,body.x,y,body.w,body.h+2*s,WHITE,s,false,true)
  local left=body.x+natural(instance,f.TopLeft)*s
  local right=body.x+body.w-natural(instance,f.TopRight)*s
  local join=selected.x+selected.w
  if selected.x>left then drawAnimation(instance,f.Top,left,y,selected.x-left,height*s,WHITE) end
  if join<right then drawAnimation(instance,f.Top,join,y,right-join,height*s,WHITE) end
  return true
end
local function drawTabs(instance,screen,node,box)
  local record=state(instance,screen,node)
  local id=B.Id(node)
  local picked=B.Call("windows","TabPage",screen,id) or record.page or 0
  local pages,f=node.children or EMPTY,node.fields or EMPTY
  if #pages==0 then return end
  -- The host can retain a page number belonging to another skin.
  if not pages[picked+1] then picked=0 end
  local s=box.s or 1
  local header=tabHeader(node,s)
  local inventory=screen=="InventoryWindow" and id=="IW_Subwindows" and header>0
  if header>0 then
    local tabs=record.tabs
    if not tabs then tabs={};record.tabs=tabs end
    local revision=ui.GetIO().fontRevision
    local fixed=number(f.TabWidth)*s
    -- Inventory uses one strip font even where individual pages choose
    -- different fonts (IB and Graphite). The 1x captures show equal slots
    -- between 8-pixel shoulders, with no per-caption minimum or padding.
    local face=inventory and font(instance,node)
    local inset=inventory and math.min(8*s,box.w/4) or 0
    local available=box.w-2*inset
    if inventory and fixed<=0 then fixed=available/#pages end
    local width=0
    for n,page in ipairs(pages) do
      local tab=tabs[n]
      if not tab then tab={id="##tab:"..id..":"..n};tabs[n]=tab end
      measureTab(instance,tab,page,s,revision,face)
      tab.width=fixed>0 and fixed or math.max(32*s,tab.content+20*s)
      width=width+tab.width
    end
    -- Keep every page reachable on narrow windows. Resolve the click before
    -- painting so only the newly selected title uses the active art and tint.
    local fit=math.min(1,available/width)
    local x=box.x+inset
    for n=1,#pages do
      local tab=tabs[n]
      tab.x,tab.y,tab.w,tab.h=x,box.y,tab.width*fit,header
      local nextX=x+tab.w
      if inventory then
        tab.x=math.floor(x+1e-6)
        tab.w=math.floor(nextX+1e-6)-tab.x
        fitInventoryTab(tab)
      end
      local clicked
      clicked,tab.hover,tab.pressed=hit(tab.id,tab,true)
      if clicked then
        B.Call("windows","SetTabPage",screen,id,n-1)
        record.page=n-1;picked=n-1
      end
      x=nextX
    end
    local frame=template(instance,f.TabBorderTemplate) and f.TabBorderTemplate
    for n,page in ipairs(pages) do paintTab(instance,node,page,tabs[n],n-1==picked,frame) end
  end
  local page=pages[picked+1]
  local body=record.body
  if not body then body={};record.body=body end
  body.x,body.y,body.w,body.h,body.s=box.x,box.y+header,box.w,math.max(0,box.h-header),s
  -- Keep the presenter's client dimensions. The source page background
  -- belongs behind the page frame, and the controls in front of both.
  R.PaintControl(screen,page,body,instance)
  if f.PageBorderTemplate and not (inventory and inventoryPageFrame(instance,record,f.PageBorderTemplate,body,record.tabs[picked+1])) then
    drawFrame(instance,f.PageBorderTemplate,body.x,body.y,body.w,body.h,WHITE,s)
  end
  if inventory then inventoryContent(instance,node,body,body) end
  children(instance,screen,page,body)
end

local function controlEvents(instance,screen,node,box)
  local events=B.Events(screen,node)
  if not events then return end
  local enabled,_,_,_,action=B.State(screen,node)
  local clicked=hit("##value:"..B.Id(node),box,enabled or action)
  if events.phases then
    phases(instance,screen,node,box,function(phase,outside)
      if phase:sub(1,4)=="left" and not enabled then return false end
      return B.Click(screen,node,phase,outside)
    end)
  else
    if clicked and enabled and events.left then B.Click(screen,node,"left") end
    if (enabled or action) and events.right and ui.IsItemClicked(ui.Mouse.Right) then
      B.Click(screen,node,"right");consumeRight(instance)
    end
  end
  tooltip(screen,node)
end

local function paintNode(instance,screen,node,box)
  if B.DrawControl and B.DrawControl(screen,node,box,instance,R)==true then return end
  local kind=node.type
  if kind=="Label" or kind=="StaticText" or kind=="StaticHeader" then
    local events=B.Events(screen,node)
    local enabled=true
    if events then
      enabled=B.State(screen,node)
      local clicked=hit("##label:"..B.Id(node),box,enabled)
      if clicked and enabled and events.left then B.Click(screen,node,"left") end
      if enabled and events.right and ui.IsItemClicked(ui.Mouse.Right) then B.Click(screen,node,"right");consumeRight(instance) end
      tooltip(screen,node)
    end
    local caption,tint=B.Text(screen,node,true)
    if caption~="" then
      text(instance,node,box,caption,not enabled and instance.palette.disabled or B.Color(screen,node,nil,instance.controlTint) or tint or (node.colors or EMPTY).TextColor)
    end
  elseif kind=="Button" then drawButton(instance,screen,node,box)
  elseif kind=="Gauge" then drawGauge(instance,screen,node,box);controlEvents(instance,screen,node,box)
  elseif kind=="InvSlot" then drawSlot(instance,screen,node,box)
  elseif kind=="SpellGem" then drawGem(instance,screen,node,box)
  elseif kind=="HotButton" then drawHot(instance,screen,node,box)
  elseif kind=="Editbox" then drawEdit(instance,screen,node,box)
  elseif kind=="Slider" then drawSlider(instance,screen,node,box)
  elseif kind=="Combobox" then drawCombo(instance,screen,node,box)
  elseif kind=="Listbox" then drawList(instance,screen,node,box)
  elseif kind=="STMLbox" then drawStml(instance,screen,node,box)
  elseif kind=="TabBox" then drawTabs(instance,screen,node,box)
  elseif kind=="StaticAnimation" or kind=="StaticTintedBlendAnimation" then
    if not dynamicArt(instance,screen,node,box,"decal") and not dynamicArt(instance,screen,node,box,"background") then
      local a=node.art or EMPTY;R.Animation(instance,(a.animation and a.animation~="") and a.animation or a.background,box,B.Color(screen,node,"decal",instance.controlTint) or (node.colors or EMPTY).Tint)
    end
    controlEvents(instance,screen,node,box)
  elseif kind=="StaticFrame" then
    local a=node.art or {};R.Frame(instance,a.template~="" and a.template or a.drawTemplate,box,WHITE,box.s)
  elseif kind=="Screen" or kind=="Page" then
    R.PaintControl(screen,node,box,instance)
    local inner=box
    if screen=="InventoryWindow" and kind=="Screen" and truth((node.fields or EMPTY).Style_Border) then
      local record=state(instance,screen,node)
      if not record.inner then record.inner={} end
      inner=inventoryContent(instance,node,box,record.inner)
    end
    children(instance,screen,node,inner)
  else children(instance,screen,node,box) end
  if B.AfterControl then B.AfterControl(screen,node,box,instance,R) end
end

drawNode=function(instance,screen,node,box,filtered)
  if not filtered and paintFilter and paintFilter(screen,node) then return end
  if not filtered and clippedControl(screen,node,box.x,box.y,box.w,box.h,box.s or 1) then return end
  if box.w<=0 or box.h<=0 or not B.Shown(screen,node) then return end
  local x0,y0,x1,y1=clipBounds(node,box.x,box.y,box.w,box.h,box.s or 1)
  local left,top,right,bottom=clipLeft,clipTop,clipRight,clipBottom
  if cullClipped and node.children and #node.children>0 then
    clipLeft,clipTop=math.max(left,x0),math.max(top,y0)
    clipRight,clipBottom=math.min(right,x1),math.min(bottom,y1)
  end
  ui.PushClipRect(x0,y0,x1,y1,true);drawClipDepth=drawClipDepth+1
  paintNode(instance,screen,node,box)
  ui.PopClipRect();drawClipDepth=drawClipDepth-1
  clipLeft,clipTop,clipRight,clipBottom=left,top,right,bottom
end

-- Specialized presenters retain the same geometry and artwork while owning a
-- control's full domain interaction (chat, buffs, inventory drag/drop, etc.).
-- This helper deliberately creates no input item and dispatches no action.
local nestedChrome=setmetatable({},{__mode="k"})
function R.PaintControl(screen,node,box,instance,options)
  options=options or EMPTY
  local kind=node.type
  if kind=="Gauge" then drawGauge(instance,screen,node,box,options)
  elseif kind=="Label" or kind=="StaticText" or kind=="StaticHeader" then
    if options.caption~=nil and options.caption~=false and (options.tint or options.caption=="") then
      text(instance,node,box,options.caption,options.tint)
      return true
    end
    local caption,tint=B.Text(screen,node,true)
    text(instance,node,box,options.caption~=nil and options.caption or caption,
      options.tint or B.Color(screen,node,nil,instance.controlTint) or tint or (node.colors or EMPTY).TextColor)
  elseif kind=="Button" or kind=="InvSlot" or kind=="HotButton" or kind=="SpellGem" then
    local enabled,checked=options.enabled,options.checked
    if enabled==nil or checked==nil then
      local liveEnabled,liveChecked=B.State(screen,node)
      if enabled==nil then enabled=liveEnabled end
      if checked==nil then checked=liveChecked end
    end
    -- Row presenters own input. The live role cell still belongs to the
    -- host, including false to hide it and nil to retain the authored decal.
    local decal,u0,v0,u1,v1
    if kind=="Button" and not options.skipDecal then
      decal,u0,v0,u1,v1=B.Call("windows","ChildArt",screen,B.Id(node),"decal")
    end
    buttonArt(instance,node,box,options.hovered==true,options.active==true,checked,enabled,options.tint,
      false,options.skipDecal==true or decal~=nil,decal and type(decal)~="string")
    if decal then paintDynamicArt(instance,screen,node,box,"decal",decal,u0,v0,u1,v1) end
    if options.caption~=nil then text(instance,node,box,options.caption,options.tint) end
  elseif kind=="StaticAnimation" or kind=="StaticTintedBlendAnimation" then
    if not options.skipDecal then
      if dynamicArt(instance,screen,node,box,"decal") or dynamicArt(instance,screen,node,box,"background") then return true end
      local art=node.art or {}
      R.Animation(instance,(art.animation and art.animation~="") and art.animation or art.background,box,
        options.tint or B.Color(screen,node,"decal",instance.controlTint) or (node.colors or EMPTY).Tint)
    end
  elseif kind=="StaticFrame" then
    local art=node.art or {}
    R.Frame(instance,art.template~="" and art.template or art.drawTemplate,box,options.tint or WHITE,box.s)
  elseif kind=="Screen"or kind=="Page"then
    if box.paintedChromeNode==node then return true end
    local art,fields=node.art or{},node.fields or{}
    local reference=art.drawTemplate
    if not reference or reference==""then reference=fields.DrawTemplate end
    -- A clipping/layout screen must never acquire the selected outer frame by
    -- fallback. Only its own authored draw template can decorate this region.
    if not reference or reference==""or not template(instance,reference)then return false end
    local bordered,titled,transparent=truth(fields.Style_Border),truth(fields.Style_Titlebar),truth(fields.Style_Transparent)
    if transparent and not bordered and not titled then return false end
    local own=nestedChrome[node]
    local close=fields.Style_Closebox
    if not own or own.art.drawTemplate~=reference or own.font~=node.font or own.colors~=node.colors
        or own.fields.Style_Border~=bordered or own.fields.Style_Titlebar~=titled
        or own.fields.Style_Transparent~=transparent or own.fields.Style_Closebox~=close then
      own={name=node.name,font=node.font,colors=node.colors,art={drawTemplate=reference},fields={
        Style_Border=bordered,Style_Titlebar=titled,Style_Transparent=transparent,Style_Closebox=close}}
      nestedChrome[node]=own
    end
    if instance.index.portable==1 and not instance.chromeMetrics[own] then instance.chromeMetrics[own]={} end
    R.WindowChrome(own,node.text,box,instance,{close=false,alpha=options.alpha})
  else return false end
  return true
end

local sourcePaintControl=R.PaintControl
local function drawChildren(instance,screen,plan,box)
  if plan.type=="Page"then R.PaintControl(screen,plan,box,instance)end
  children(instance,screen,plan,box)
end
function R.DrawChildren(screen,plan,instance,box,adapter)
  local borrow=adapter and adapter.BorrowsDrawRects==true and instance.index.portable==1
    and adapter==B.Presenter(screen)
  local childPrefix
  if borrow then childPrefix=B.UnderlayPrefix(screen) end
  local previous,positions=borrowDrawRects,paintProvider
  local prefix,cull=underlayPrefix,cullClipped
  borrowDrawRects,underlayPrefix,cullClipped,paintProvider=borrow,childPrefix,nil,nil
  local ok,why=presenterCall(screen,drawChildren,instance,screen,plan,box)
  borrowDrawRects,paintProvider=previous,positions
  underlayPrefix,cullClipped=prefix,cull
  if not ok then error(why,0) end
end

local function checkPlan(instance,node,depth)
  if depth>64 then return false,"Control graph exceeds the supported depth" end
  if not supported[node.type] then return false,"Control adapter required: "..tostring(node.type).."/"..B.Id(node) end
  local fields=node.fields or EMPTY
  if node.type=="TileLayoutBox" and truth(fields.SnapToChildren) then
    return false,"Parent-size adapter required for SnapToChildren: "..B.Id(node)
  end
  if fields.Layout and fields.Layout~="" then
    local strategy=find(instance,"templates",fields.Layout)
    if not strategy then return false,"Missing authored layout strategy: "..tostring(fields.Layout) end
    local config=strategy.fields or EMPTY
    if truth(config.ResizeHorizontal) or truth(config.ResizeVertical) then
      return false,"Parent-size adapter required for layout strategy: "..tostring(fields.Layout)
    end
  end
  for _,need in ipairs(B.Requirements(node.type)) do
    if not B.Function(need[1],need[2]) then return false,"Host API unavailable: "..need[1].."."..need[2] end
  end
  if node.type=="STMLbox" and instance and not instance.stml then
    local ok,lib=pcall(dofile,"lib/stml.lua")
    if not ok or type(lib)~="table" or not lib.DrawLines then return false,"Functional STML helper unavailable" end
    instance.stml=lib
  end
  for _,child in ipairs(node.children or EMPTY) do local ok,why=checkPlan(instance,child,depth+1);if not ok then return false,why end end
  return true
end

function R.CanDraw(plan,instance,screen)
  if type(plan)~="table" or type(plan.children)~="table" then return false,"No compiled control graph" end
  local cached=instance and instance.preflight[plan]
  local ok,why
  if cached then ok,why=cached[1],cached[2]
  else ok,why=checkPlan(instance,plan,0);if instance then instance.preflight[plan]={ok,why} end end
  if ok and screen and not B.Model(screen) then ok=false;why="No host model for "..screen end
  if ok then ok,why=B.Compatible(screen or plan.name or plan.item,plan,instance) end
  if not ok and instance then
    local key="adapter:"..tostring(screen or plan.item)
    if not instance.messages[key] then emit(instance,key,why.."; using the themed functional presentation") end
  end
  return ok,why
end

local paintGroup
do
  local plans=setmetatable({},{__mode="k"})
  local sourcePaint=R.PaintControl
  local function slotFor(node,adapter)
    return {node=node,name=sourceId(node),alias=node.statusNativeName,
      authored=(node.fields or EMPTY).Visible~=false,replaced=node.statusReplaced,
      row=adapter.PassiveGroupRow(node)}
  end
  local function groupPlan(plan,adapter)
    local root=retainedGroup(plan)
    if not root or root.flow then return false end
    local slots={snapshot=not root.leaves}
    local rowCount=0
    for i,node in ipairs(root.source) do
      if not node._packColorsNormalized then return false end
      local slot=slotFor(node,adapter)
      if node.type=="Screen" or node.type=="Page" then
        -- Only collapse a pure clipping wrapper. A decorated or specialized
        -- screen needs the normal sibling-background and presenter passes.
        local art=(node.art or EMPTY).drawTemplate
        local template=(node.fields or EMPTY).DrawTemplate
        if art and art~="" or template and template~="" or slot.row or node.statusGroupPaintOnly
            or node.statusHealthColumn or node.statusHealthRow~=nil or node.statusHealthPercentGauge then return false end
        local group=retainedGroup(node)
        if not group or group.flow or not group.leaves or #group.source~=1 then return false end
        local child=group.source[1]
        if not child._packColorsNormalized then return false end
        slot.child=slotFor(child,adapter)
        if not slot.child.row then return false end
        rowCount=rowCount+1
      elseif node.children and #node.children>0 then return false
      elseif slot.row then rowCount=rowCount+1 end
      slots[i]=slot
    end
    return rowCount>0 and slots or false
  end
  local function position(slot,parent)
    local at=sourceGeometry(slot.node,parent,slot)
    slot.x0,slot.y0,slot.x1,slot.y1=clipBounds(slot.node,at.x,at.y,at.w,at.h,at.s)
    slot.drawable=at.w>0 and at.h>0
  end
  local function drawRect(slot,scratch)
    scratch.x,scratch.y,scratch.w,scratch.h,scratch.s=slot.x,slot.y,slot.w,slot.h,slot.s
    return scratch
  end
  local function row(slot,instance,draw,scratch)
    if slot.x0<clipRight and slot.x1>clipLeft and slot.y0<clipBottom and slot.y1>clipTop then
      ui.PushClipRect(slot.x0,slot.y0,slot.x1,slot.y1,true);drawClipDepth=drawClipDepth+1
      draw(slot.node,drawRect(slot,scratch),instance,R,slot.row)
      ui.PopClipRect();drawClipDepth=drawClipDepth-1
    end
  end
  paintGroup=function(instance,screen,plan,box)
    local scope=layoutReader(screen,"PassiveGroupReads")
    local reads=scope and scope(screen,plan)
    if not reads or paintFilter or underlayPrefix~=false or R.PaintControl~=sourcePaint
        or R.Geometry~=sourceGeometry or B.UseHostRect~=sourceHostRect then return children(instance,screen,plan,box) end
    local slots=plans[plan]
    if slots==nil then slots=groupPlan(plan,paintProvider);plans[plan]=slots end
    if not slots then return children(instance,screen,plan,box) end
    reads.groupPainting=true
    if slots.x~=box.x or slots.y~=box.y or slots.w~=box.w or slots.h~=box.h or slots.s~=box.s then
      for _,slot in ipairs(slots) do
        position(slot,box)
        if slot.child then position(slot.child,slot) end
      end
      slots.x,slots.y,slots.w,slots.h,slots.s=box.x,box.y,box.w,box.h,box.s
    end
    local shown,draw=paintProvider.GroupSlotShown,paintProvider.PaintGroupRow
    local scratch=reads.groupRect
    if not scratch then scratch={};reads.groupRect=scratch end
    local snapshot,gen=slots.snapshot,reads.groupGeneration
    -- The general nested layout fixes sibling membership before painting.
    -- A model action can still hide a later sibling immediately. Flat
    -- fixed layouts sample live membership at each sibling instead.
    if snapshot then
      for _,slot in ipairs(slots) do slot.visible=shown(reads,slot) end
    end
    for _,slot in ipairs(slots) do
      if slot.drawable and (not snapshot or slot.visible) then
        if slot.child or slot.row then
          if snapshot and gen==reads.groupGeneration or shown(reads,slot) then
            local child=slot.child
            if child then
              if child.drawable and slot.x0<clipRight and slot.x1>clipLeft and slot.y0<clipBottom
                  and slot.y1>clipTop and shown(reads,child) then
                local l,t,r,b=clipLeft,clipTop,clipRight,clipBottom
                clipLeft,clipTop=math.max(l,slot.x0),math.max(t,slot.y0)
                clipRight,clipBottom=math.min(r,slot.x1),math.min(b,slot.y1)
                ui.PushClipRect(slot.x0,slot.y0,slot.x1,slot.y1,true);drawClipDepth=drawClipDepth+1
                row(child,instance,draw,scratch)
                ui.PopClipRect();drawClipDepth=drawClipDepth-1
                clipLeft,clipTop,clipRight,clipBottom=l,t,r,b
              end
            else row(slot,instance,draw,scratch) end
          end
        else drawNode(instance,screen,slot.node,drawRect(slot,scratch)) end
      end
    end
    reads.groupPainting=nil
  end
end

-- Duxa's Player HUD has four clipping screens around oversized gauge layers.
-- Their fixed source geometry is safe to retain. Model reads, painters and
-- input handlers still run for the current repaint.
local paintDuxaPlayer
do
  local function slotFor(node)
    local kind=node.type
    if not node._packColorsNormalized then return nil end
    local slot={node=node,indicator=sourceId(node):find("A_AttackIndicatorAnim",1,true)==1}
    if kind=="Screen" then
      local nested=retainedGroup(node)
      local art=(node.art or EMPTY).drawTemplate
      local template=(node.fields or EMPTY).DrawTemplate
      if art and art~="" or template and template~="" or not nested or nested.flow or not nested.leaves
          or #nested.source~=1 or nested.source[1].type~="Gauge" then return nil end
      slot.child=slotFor(nested.source[1])
      if not slot.child or slot.child.indicator then return nil end
    elseif node.children and #node.children>0 then return nil
    elseif kind~="Gauge" and kind~="Button" and kind~="Label" and kind~="StaticAnimation" then return nil end
    return slot
  end
  local function prepare(root)
    if root.flow or root.leaves then return false end
    local slots={}
    for i,node in ipairs(root.source) do
      slots[i]=slotFor(node)
      if not slots[i] then return false end
    end
    return slots
  end
  local function position(slot,parent)
    sourceGeometry(slot.node,parent,slot)
    slot.left,slot.top,slot.right,slot.bottom=clipBounds(slot.node,slot.x,slot.y,slot.w,slot.h,slot.s)
    if slot.child then position(slot.child,slot) end
  end
  local function submit(slot,view,instance,generation)
    if slot.w<=0 or slot.h<=0 or generation~=view.revision and not B.Shown("PlayerWindow",slot.node) then return end
    ui.PushClipRect(slot.left,slot.top,slot.right,slot.bottom,true)
    drawClipDepth=drawClipDepth+1
    if slot.child then
      -- The inner gauge's visibility belongs to this point in the draw.
      submit(slot.child,view,instance,nil)
    else
      local rect=view.playerRect
      rect.x,rect.y,rect.w,rect.h,rect.s=slot.x,slot.y,slot.w,slot.h,slot.s
      paintNode(instance,"PlayerWindow",slot.node,rect)
    end
    ui.PopClipRect()
    drawClipDepth=drawClipDepth-1
  end
  paintDuxaPlayer=function(instance,screen,plan,box)
    local reader=layoutReader(screen,"FixedPlayerReads")
    local view=reader and reader()
    if not view or paintFilter or cullClipped or underlayPrefix~="A_AttackIndicatorAnim"
        or R.PaintControl~=sourcePaintControl or R.Geometry~=sourceGeometry or B.UseHostRect~=sourceHostRect then
      return children(instance,screen,plan,box)
    end
    local root=retainedGroup(plan)
    if not root then return children(instance,screen,plan,box) end
    local slots=root.playerSlots
    if slots==nil then slots=prepare(root);root.playerSlots=slots end
    if not slots then return children(instance,screen,plan,box) end
    view.paintingPlayer=true
    if not view.playerRect then view.playerRect={} end
    if slots.x~=box.x or slots.y~=box.y or slots.w~=box.w or slots.h~=box.h or slots.s~=box.s then
      for _,slot in ipairs(slots) do position(slot,box) end
      slots.x,slots.y,slots.w,slots.h,slots.s=box.x,box.y,box.w,box.h,box.s
    end
    -- Nested source layouts choose visible siblings before resolving their
    -- underlays. An input handler can still hide a later sibling immediately.
    local generation=view.revision
    for _,slot in ipairs(slots) do slot.visible=B.Shown(screen,slot.node) end
    local hasUnder=false
    for _,slot in ipairs(slots) do
      slot.under=slot.visible and slot.indicator and underlay(screen,slot.node)
      hasUnder=hasUnder or slot.under
    end
    if hasUnder then
      for _,slot in ipairs(slots) do if slot.under then submit(slot,view,instance,generation) end end
    end
    for _,slot in ipairs(slots) do
      if slot.visible and not slot.under then submit(slot,view,instance,generation) end
    end
    view.paintingPlayer=nil
  end
end

function R.Draw(screen,plan,instance,target,adapter,skipPaint,viewport)
  local ok,why
  if adapter~=nil then
    if type(adapter)~="table" or type(adapter.CanDraw)~="function" then
      return false,"An audited source presenter is required"
    end
    ok,why=adapter.CanDraw(screen,plan,instance)
  else ok,why=R.CanDraw(plan,instance,screen) end
  if not ok then return false,why end
  local borrow=adapter and adapter.BorrowsDrawRects==true and instance.index.portable==1
  if borrow and adapter.NativeControlsOnly then
    borrow=B.Presenter(screen)==nil and B.DrawControl==sourceDraw and B.AfterControl==sourceAfter
      and R.PaintControl==sourcePaintControl
  end
  local owned=false
  if not target then
    local shown,x,y,w,h,sized,place=B.Call("windows","Replace",screen,true)
    if not shown then return true end
    local design=plan.rect or {}
    ui.SetNextWindowPos(x or number(design.x),y or number(design.y),place and flag("Cond","Always") or flag("Cond","FirstUseEver"))
    ui.SetNextWindowSize(sized and w or math.max(32,number(design.w)),sized and h or math.max(32,number(design.h)),place and flag("Cond","Always") or flag("Cond","FirstUseEver"))
    local visible,open=ui.Begin((B.Call("windows","Title",screen) or plan.text or screen).."###pack:"..screen,true,0)
    owned=true
    if not open then B.Call("windows","Show",screen,false) end
    if not visible then ui.End();return true end
    local px,py=ui.GetCursorScreenPos();local pw,ph=ui.GetContentRegionAvail()
    target={x=px,y=py,w=pw,h=ph,s=(ui.GetIO().uiScale or 1)}
  end
  target.s=target.s or target.scale or 1
  local token=R.PushStyle(instance)
  ui.PushClipRect(target.x,target.y,target.x+target.w,target.y+target.h,true)
  -- Presenters can omit known empty controls after resolving layout, leaving
  -- flow membership, clipping, coverage and later controls' state intact.
  local outerPaintFilter,outerBorrowed,outerPositions=paintFilter,borrowDrawRects,paintProvider
  local prefix,cull=underlayPrefix,cullClipped
  local left,top,right,bottom=clipLeft,clipTop,clipRight,clipBottom
  paintFilter=skipPaint
  borrowDrawRects=borrow
  -- A source presenter can omit passive empty slots from the paint list.
  -- Full geometry still drives flow, measurement, coverage and sizing.
  paintProvider=borrowDrawRects and adapter
  underlayPrefix=nil
  if borrowDrawRects then underlayPrefix=B.UnderlayPrefix(screen) end
  cullClipped=adapter and adapter.CullClipped
  viewport=viewport or target
  clipLeft,clipTop,clipRight,clipBottom=viewport.x,viewport.y,viewport.x+viewport.w,viewport.y+viewport.h
  local paint=screen=="GroupWindow" and paintGroup or children
  if screen=="PlayerWindow" and instance.profile.id=="DuxaUI-stock" then paint=paintDuxaPlayer end
  -- Packed bars use explicit placements. Omit invisible input items only
  -- on a quiet, unhovered bar. Keep all face, timer and key-map reads live.
  -- A press begun here still gets its drag or release outside the window.
  local outerHotbar=passiveHotbar
  passiveHotbar=adapter and not owned and plan._packColorsNormalized and screen:match("^HotButtonWnd%d*$")
    and rawget(ui,"IsWindowHovered") and not ui.IsWindowHovered(flag("HoveredFlags","ChildWindows"))
    and not ui.IsMouseDown(ui.Mouse.Left) and not ui.IsMouseReleased(ui.Mouse.Left)
    and not ui.IsMouseDown(ui.Mouse.Right) and not ui.IsMouseReleased(ui.Mouse.Right)
    and not ui.GetIO().nav_active
  local success,drawError=presenterCall(screen,paint,instance,screen,plan,target)
  passiveHotbar=outerHotbar
  paintFilter,borrowDrawRects,paintProvider=outerPaintFilter,outerBorrowed,outerPositions
  underlayPrefix,cullClipped=prefix,cull
  clipLeft,clipTop,clipRight,clipBottom=left,top,right,bottom
  ui.PopClipRect();R.PopStyle(token)
  if owned then
    local x,y=ui.GetWindowPos();local w,h=ui.GetWindowSize();B.Call("windows","Placed",screen,x,y,w,h,true)
    ui.End()
  end
  if not success then error(drawError,0) end -- never invoke a second body after partial host actions
  return true
end

-- Decoration runs AFTER an inherited widget. It must never register an item, move the
-- cursor, inspect input or dispatch an action: the original widget owns all interaction.
local function widgetAppearance(instance,kind,face,vertical)
  local entries=instance.widgetAppearance
  if not entries then entries={};instance.widgetAppearance=entries end
  local key=kind=="Checkbox" and "check" or kind=="Button" and "button" or vertical and "vertical" or "horizontal"
  local selected=kind=="Checkbox" and selector(instance,"checkbox") or nil
  local node=entries[key]
  if not node or node.font~=face or node.art.drawTemplate~=selected then
    node={type=kind=="Slider" and "Slider" or "Button",font=face,art={drawTemplate=selected},
      fields={Style_HCenter=kind~="Checkbox",Style_VCenter=true,Vertical=vertical},_packColorsNormalized=true}
    entries[key]=node
  end
  return node
end
local function widgetRect(scratch,key,x,y,w,h,s)
  local at=scratch and scratch[key]
  if not at then at={};if scratch then scratch[key]=at end end
  at.x,at.y,at.w,at.h,at.s=x,y,w,h,s
  return at
end
function R.DecorateWidget(instance,kind,box,opts,scratch)
  opts=opts or EMPTY;box.s=box.s or box.scale or 1
  local enabled=opts.enabled~=false
  local f=instance.style.fonts or EMPTY
  local face=f.button or f.text or 3
  local caption=tostring(opts.caption or "")
  local marker=caption:find("##",1,true)
  if marker then caption=caption:sub(1,marker-1) end
  local tint=opts.danger and (instance.palette.danger or instance.palette.hp) or nil
  if kind=="Button" or kind=="SmallButton" then
    local node=widgetAppearance(instance,"Button",face)
    buttonArt(instance,node,box,opts.hovered or opts.primary,opts.active,opts.checked,enabled,tint)
    if opts.primary or opts.checked then border(box,instance.palette.text) end
    text(instance,node,box,caption,enabled and instance.palette.text or instance.palette.disabled)
  elseif kind=="Checkbox" then
    local node=widgetAppearance(instance,"Checkbox",face)
    ui.PushFont(font(instance,node));local _,height=ui.CalcTextSize("Ag");ui.PopFont()
    local size=math.min(box.h,height+4*box.s)
    local marker=widgetRect(scratch,"marker",box.x,box.y+(box.h-size)/2,size,size,box.s)
    buttonArt(instance,node,marker,opts.hovered,opts.active,opts.checked,enabled,tint)
    if opts.checked and not nodeTemplate(instance,node,"Button") then
      if size>0 then
        local x,y=marker.x+size*.25,marker.y+size*.25
        ui.DrawRectFilled(x,y,x+size*.5,y+size*.5,unpack(enabled and instance.palette.text or instance.palette.disabled))
      end
    end
    local label=widgetRect(scratch,"label",box.x+size+5*box.s,box.y,math.max(0,box.w-size-5*box.s),math.max(0,box.h))
    text(instance,node,label,caption,enabled and instance.palette.text or instance.palette.disabled)
  elseif kind=="SliderInt" or kind=="SliderFloat" or kind=="Slider" then
    local node=widgetAppearance(instance,"Slider",face,truth(opts.vertical))
    sliderArt(instance,node,box,opts.fraction,opts.hovered,opts.active,enabled)
    text(instance,node,box,opts.valueText or caption,enabled and instance.palette.text or instance.palette.disabled)
  else return false end
  return true
end
-- Only this implementation consumes its geometry and options synchronously.
R.BorrowWidgetArguments=R.DecorateWidget

function R.StyleTheme(T,instance)
  if T._packStyled==instance then return T end
  T._packStyled=instance
  instance.theme=T
  local panels,panelDepth={},0
  T.Panel=function(x0,y0,x1,y1,s,opts)
    panelDepth=panelDepth+1
    local area=panels[panelDepth]
    if not area then area={};panels[panelDepth]=area end
    area.x,area.y,area.w,area.h,area.s=x0,y0,x1-x0,y1-y0,s
    local ok,why=pcall(R.Chrome,instance,area,opts or EMPTY)
    panelDepth=panelDepth-1
    if not ok then error(why,0) end
  end
  T.Button=function(id,x0,y0,x1,y1,s,caption,opts)
    opts=opts or {};local box={x=x0,y=y0,w=x1-x0,h=y1-y0,s=s}
    local clicked,hover,pressed
    if T.Hit then
      ui.BeginDisabled(opts.enabled==false);clicked=T.Hit(id,x0,y0,x1,y1)
      hover,pressed=ui.IsItemHovered(),ui.IsItemActive();ui.EndDisabled()
    else clicked,hover,pressed=hit(id,box,opts.enabled~=false) end
    local node={name=id,type="Button",font=(instance.style.fonts or {}).button or 3,fields={Style_HCenter=true,Style_VCenter=true}}
    local tint=opts.danger and (instance.palette.danger or instance.palette.hp) or nil
    buttonArt(instance,node,box,hover or opts.primary,pressed,opts.checked,opts.enabled~=false,tint)
    if opts.primary or opts.checked then border(box,instance.palette.text) end
    text(instance,node,box,caption,opts.enabled==false and instance.palette.disabled or instance.palette.text)
    if hover and opts.tooltip then ui.SetTooltip(opts.tooltip) end
    return clicked and opts.enabled~=false
  end
  T.Bar=function(key,x0,y0,x1,y1,s,fraction,tint,opts)
    opts=opts or {};local box={x=x0,y=y0,w=x1-x0,h=y1-y0,s=s}
    gaugeArt(instance,{name=key,type="Gauge"},box.x,box.y,box.w,box.h,box.s,fraction,tint,opts.alpha)
    local f=opts.font or (instance.style.fonts or {}).small or 2
    local c=color(opts.textColor,instance.palette.text);local ink={c[1],c[2],c[3],c[4]*number(opts.alpha,1)}
    if opts.center then text(instance,{font=f,fields={Style_HCenter=true,Style_VCenter=true}},box,opts.center,ink) end
    if opts.left or opts.text then text(instance,{font=f,fields={Style_VCenter=true}},box,opts.left or opts.text,ink) end
    if opts.right then text(instance,{font=f,fields={Style_RightJustify=true,Style_VCenter=true}},box,opts.right,ink) end
  end
  local slotFallbacks={"A_InvSlot","A_RecessedBox"}
  local slotButton={type="Button",fields={}}
  T.Icon=function(x,y,size,s,texture,u0,v0,u1,v1,ring,opts)
    opts=opts or EMPTY
    local alpha=number(opts.alpha,1);local well=number(opts.wellAlpha,1)
    -- Domain helpers still own inventory gestures, marks and rich tooltips.
    -- A scoped source node supplies the particular slot's artwork, rather than
    -- flattening every authored equipment cell to the theme's generic well.
    local source=instance.sourceSlotNode
    local chosen=source and (source.art or EMPTY).background or instance.style.slot
    local animation=type(chosen)=="table" and (chosen.animation or chosen.background) or chosen
    local sourceButton=source and nodeTemplate(instance,source,"Button")
    if not animation or animation=="" then animation=sourceButton and sourceButton.Normal end
    if not animation then
      for _,candidate in ipairs(slotFallbacks) do
        if find(instance,"animations",candidate) or find(instance,"images",candidate) then animation=candidate;break end
      end
    end
    local painted=drawAnimation(instance,animation,x,y,size,size,WHITE,nil,nil,nil,well)
    if not painted then
      local button=nodeTemplate(instance,slotButton,"Button")
      painted=button and drawAnimation(instance,button.Normal,x,y,size,size,WHITE,nil,nil,nil,well)
    end
    if not painted and size>0 then
      local background=instance.palette.background
      ui.DrawRectFilled(x,y,x+size,y+size,background[1],background[2],background[3],background[4]*well)
    end
    if source and not texture then
      drawAnimation(instance,sourceButton and sourceButton.NormalDecal,x,y,size,size,WHITE,nil,nil,nil,well)
    end
    if texture then
      local p=1.5*s
      if type(texture)=="string" then drawAnimation(instance,texture,x+p,y+p,size-2*p,size-2*p,WHITE,nil,nil,nil,alpha)
      else ui.DrawImage(texture,x+p,y+p,x+size-p,y+size-p,u0 or 0,v0 or 0,u1 or 1,v1 or 1,1,1,1,alpha) end
    end
    if ring or not source or not painted then
      local r,g,b,a
      if type(ring)=="table" then r,g,b,a=components(ring) else r,g,b,a=unpack(instance.palette.border) end
      ui.DrawRect(x,y,x+size,y+size,r,g,b,a*alpha,0,(ring and 1.5 or 1)*s)
    end
    return texture~=nil
  end
  T.HoverFx=function(x0,y0,x1,y1,s)
    if ui.IsItemActive() then ui.DrawRectFilled(x0,y0,x1,y1,0,0,0,0.25,0)
    elseif ui.IsItemHovered() then
      local ink=instance.palette.accent or instance.palette.text
      ui.DrawRectFilled(x0,y0,x1,y1,ink[1],ink[2],ink[3],0.08,0)
      ui.DrawRect(x0,y0,x1,y1,ink[1],ink[2],ink[3],0.9,0,1.5*s)
    end
  end
  return T
end

function R.Wrap(title,original,profile,screen)
  local instance=R.New(profile)
  return function(...)
    local plan=screen and R.Resolve(screen,instance)
    if plan and R.CanDraw(plan,instance,screen) then return R.Draw(screen,plan,instance) end
    local token=R.PushStyle(instance)
    local result=table.pack(pcall(original,...));R.PopStyle(token)
    if not result[1] then error(result[2],0) end
    return unpack(result,2,result.n)
  end
end

R.Bindings=B
return R
