-- Loaded only from the frame menu. A saved skin layout is a set of placement
-- and presentation settings, never item bindings, hotbar actions or chat data.
local context=dofile("lib/pack_context.lua")
local API=hs.UI
local M={}
local S
local title="Skin layouts  /  "..context.profile.label.."###uiPackLayouts"
local function supported(group,member)
  return API[group] and type(API[group][member])=="function"
    and (not API.Supports or API.Supports(group,member))
end

-- LayoutProfilesWindow settings are local to this character and interface.
-- The native cross-character profile snapshot excludes the manager's own
-- settings, so applying a Modern profile cannot overwrite this library.
local limit=16
local function slotKey(i) return "hud.skinLayout."..i..".LayoutProfilesWindow" end
local undoKey=slotKey("undo")
local groups={"All windows","This window","Player and group","Buffs and spells","Hotbars","Chat",
  "Inventory and bags","Map and navigation","Other windows"}
local category,screens,enhanced={},{},{}
local function add(screen,group,modern)
  if type(screen)~="string" or #screen>80 or not screen:match("^[%w_%-]+#?%d*$")
      or screen=="LayoutProfilesWindow" or category[screen] then return end
  screens[#screens+1]=screen
  category[screen]=group
  enhanced[screen]=modern
end
local function family(group,names,modern)
  for name in names:gmatch("%S+") do add(name,group,modern) end
end
family(3,"PlayerWindow TargetWindow GroupWindow ExtendedTargetWnd TargetOfTargetWindow PetInfoWindow RaidWindow",true)
family(3,"AggroMeterWnd BreathWindow")
family(4,"BuffWindow ShortDurationBuffWindow CastSpellWnd AuraWindow SpellBookWnd",true)
family(4,"CastingWindow")
family(7,"InventoryWindow BankWnd BigBankWnd WorldContainer InspectWnd LootWnd",true)
family(7,"InventoryManagerWnd")
family(8,"CompassWindow MapViewWnd Minimap Menu TrackingWnd")
family(9,"AchievementsWnd AchievementWnd TaskWnd SkillsWindow AAWindow AbilityBookWnd OptionsWindow ChatWindowManagerWindow UnitFrameManagerWindow")
for i=1,10 do
  add(i==1 and "HotButtonWnd" or "HotButtonWnd"..i,5,true)
  add("Pack"..i,7,true)
end
for i=1,32 do add("Chat"..i,6,true) end
for i=1,36 do add("Bag"..i,7,true) end
for i=1,24 do add("BankPack"..i,7,true) end
for i=1,2 do add("SharedBankPack"..i,7,true) end
for i=1,6 do
  local suffix=i==1 and "" or "#"..i
  add("ItemDisplayWindow"..suffix,7,true)
  add("SpellDisplayWindow"..suffix,4,true)
end
for name in pairs(context.instance.index.windows) do
  if name:match("Wnd$") or name:match("Window$") then add(name,9) end
end
local fields={"pos","size","scale","alpha","lock","rolled","fades","modernLayout"}
local labels={pos="Position",size="Size",scale="Scale",alpha="Opacity",lock="Lock",rolled="Rolled up",
  fades="Fade",modernLayout="Modern layout",perRow="Buttons per row"}
local globalFields={["hud.scale"]="HUD scale",["hud.locked"]="Lock all",["hud.minimap"]="Minimap",
  ["hud.snap"]="Snap to grid",["hud.snap.size"]="Grid size"}
local function key(field,name) return "hud."..field.."."..name end
local function read(k) return ui.GetSetting(k) or "" end
local function validName(name)
  return type(name)=="string" and #name>0 and #name<=48 and not name:find("[^%w_%- ]")
    and not name:find("^ ") and not name:find(" $")
end
local function dims()
  local io=ui.GetIO()
  return math.floor(io.width),math.floor(io.height)
end
local function finite(n)
  return type(n)=="number" and n==n and math.abs(n)<1000000
end
local function pair(value)
  local a,b=value:match("^(-?%d+%.?%d*),(-?%d+%.?%d*)$")
  return tonumber(a),tonumber(b)
end
local function valid(k,v)
  local field,name=k:match("^hud%.(%a+)%.([%w_%-]+#?%d*)$")
  if not globalFields[k] and (not labels[field] or not name or #name>80 or name=="LayoutProfilesWindow"
      or (field=="perRow" and not name:match("^HotButtonWnd%d*$"))) then return false end
  if v=="" then return true end
  if #v>48 then return false end
  if field=="pos" or field=="size" then
    local x,y=pair(v)
    return finite(x) and finite(y) and (field=="pos" or x>0 and y>0)
  end
  local n=tonumber(v)
  if k=="hud.snap.size" then return n and n%1==0 and n>=4 and n<=64 end
  if k=="hud.scale" or field=="scale" then return n and n>=.1 and n<=10 end
  if field=="alpha" then return n and n>=0 and n<=1 end
  if field=="perRow" then return n and n%1==0 and n>=1 and n<=12 end
  return v=="0" or v=="1"
end
local function eachWindowKey(screen,visit)
  for _,field in ipairs(fields) do visit(key(field,screen),field,screen) end
  if category[screen]==5 then visit(key("perRow",screen),"perRow",screen) end
end
local function eachSetting(visit)
  for _,screen in ipairs(screens) do eachWindowKey(screen,visit) end
  for k in pairs(globalFields) do visit(k) end
end
local function encode(name,width,height,values)
  local parts={}
  for k,v in pairs(values) do
    if not valid(k,v) then return nil,"Check the value of "..k.." before saving." end
    parts[#parts+1]=k.."="..v
  end
  table.sort(parts)
  return "1|"..name.."|"..width.."|"..height.."|"..table.concat(parts,"|")
end
local function decode(raw)
  if #raw>256*1024 then return end
  local name,w,h,body=raw:match("^1|([^|]+)|(%d+)|(%d+)|(.*)$")
  w,h=tonumber(w),tonumber(h)
  if not validName(name) or not finite(w) or not finite(h) or w<=0 or h<=0 then return end
  local values,positions={},0
  if body~="" then
    for entry in (body.."|"):gmatch("(.-)|") do
      local k,v=entry:match("^([^=]+)=(.*)$")
      if not k or values[k]~=nil or not valid(k,v) then return end
      values[k]=v
      if k:match("^hud%.pos%.") then positions=positions+1 end
    end
  end
  return {name=name,width=w,height=h,values=values,positions=positions}
end
local function active()
  return M.open and API.session.InGame() and S.character==API.character.Name()
end
local function list(selectSlot)
  S.library,S.selected,S.free={},nil,nil
  for slot=1,limit do
    local raw=read(slotKey(slot))
    if raw=="" then S.free=S.free or slot
    else
      local entry=decode(raw) or {name="Unreadable layout "..slot,damaged=true}
      entry.slot,entry.raw=slot,raw
      S.library[#S.library+1]=entry
      if slot==selectSlot then S.selected=entry end
    end
  end
  table.sort(S.library,function(a,b)return a.name:lower()<b.name:lower()end)
  S.selected=S.selected or S.library[1]
  S.undo=decode(read(undoKey))
end
function M.Open(screen)
  local character=API.character.Name()
  if not API.session.InGame() or not character or character=="" then return end
  for name in pairs(context.paths) do add(name,9) end
  add(screen,9)
  table.sort(screens)
  S={character=character,screen=screen,scope=category[screen] and 2 or 1,importScope=1,padReturn=S and S.padReturn,
    keep=true,fit=true,editor="",message="",opening=true}
  list()
  M.open=true
  return S
end
function M.Close()
  if S and S.padReturn and API.gamepad.Mode()=="menu" then API.gamepad.SetMode(S.padReturn) end
  M.open,S=false,nil
end

local function write(k,v)
  return ui.SetSetting(k,v)==true
end
local function rollback(key,previous)
  return write(key,previous) and "The previous value was restored." or "The previous value could not be restored."
end
local function update(slot,value,old)
  local k=slotKey(slot)
  if read(k)~=old then list();return nil,"Saved layouts changed. Select the layout again." end
  if not write(k,value) then return nil,"The client refused the layout setting." end
  -- Only an explicit save/rename/delete may ask the host to wait for disk.
  if ui.FlushSettings and not ui.FlushSettings() then
    local result=rollback(k,old)
    list(slot)
    return nil,"Could not save layouts to disk. "..result
  end
  list(slot)
  S.editor=""
  return true
end
local function named(name)
  for _,entry in ipairs(S.library) do
    if not entry.damaged and entry.name:lower()==name:lower() then return entry end
  end
end
local nameHint="Use 1 to 48 letters, numbers, spaces, hyphens or underscores."
function M.Save(name,replace)
  if not active() then return nil,"Open the layout editor in game." end
  if not validName(name) then return nil,nameHint end
  local existing=named(name)
  if existing and replace~=existing then return nil,"A layout already has this name.",existing end
  local slot=existing and existing.slot or S.free
  if not slot then return nil,"All "..limit.." layouts are in use. Delete one or replace an existing layout." end
  local values={}
  eachSetting(function(k)
    local v=read(k)
    if v~="" then values[k]=v end
  end)
  local w,h=dims()
  local raw,why=encode(name,w,h,values)
  if not raw then return nil,why end
  return update(slot,raw,existing and existing.raw or "")
end
function M.Rename(entry,name)
  if not active() or not entry or entry.damaged then return nil,"Select a readable layout." end
  if not validName(name) then return nil,nameHint end
  local duplicate=named(name)
  if duplicate and duplicate~=entry then return nil,"A layout already has this name." end
  return update(entry.slot,encode(name,entry.width,entry.height,entry.values),entry.raw)
end
function M.Delete(entry)
  if not active() or not entry then return nil,"Select a layout." end
  return update(entry.slot,"",entry.raw)
end

-- A preview contains exact before/after values. Recheck every affected
-- setting before applying so a drag during review never loses a newer edit.
local function preview(title)
  local w,h=dims()
  return {title=title,width=w,height=h,changes={},rects={},checked=0,kept=0,invalid=0}
end
local function change(plan,k,nextValue)
  local previous=read(k)
  if previous==nextValue then return end
  local field,name=k:match("^hud%.(%a+)%.(.+)$")
  local label=globalFields[k] or name.."  /  "..labels[field]
  local a,b=previous~="" and previous or "default",nextValue~="" and nextValue or "default"
  plan.changes[#plan.changes+1]={key=k,before=previous,after=nextValue,
    text=label.."     "..a.."  ->  "..b}
end
local function selected(name,scope)
  return scope==1 or scope==2 and S.screen==name or category[name]==scope
end
local function position(x,y,w,h)
  return string.format("%d,%d",math.floor(math.min(w-1,math.max(0,x))+.5),
    math.floor(math.min(h-1,math.max(0,y))+.5))
end
function M.Load(entry,fit)
  if not entry or entry.damaged then return nil,"Select a readable layout." end
  local plan=preview("Load "..entry.name)
  plan.slot,plan.raw=entry.slot,entry.raw
  eachSetting(function(k,field)
    local v=entry.values[k] or ""
    if fit and field=="pos" and v~="" and (entry.width~=plan.width or entry.height~=plan.height) then
      local x,y=pair(v)
      v=position(x*plan.width/entry.width,y*plan.height/entry.height,plan.width,plan.height)
    end
    change(plan,k,v)
  end)
  return plan
end
local resetFields={
  {pos=true},{size=true,scale=true,perRow=true},{alpha=true,rolled=true,lock=true,fades=true,modernLayout=true},
}
local resetNames={"Reset positions","Reset sizes","Reset appearance and locks","Reset window settings"}
function M.Reset(scope,mode)
  local plan=preview(resetNames[mode].." / "..groups[scope])
  for _,name in ipairs(screens) do
    if selected(name,scope) then
      eachWindowKey(name,function(k,field)
        if mode==4 or resetFields[mode][field] then change(plan,k,"") end
      end)
    end
  end
  return plan
end
function M.Preset(modern)
  local plan=preview(modern and "Enhanced" or "Classic")
  for _,name in ipairs(screens) do
    if not modern or enhanced[name] then change(plan,key("modernLayout",name),modern and "1" or "") end
  end
  return plan
end
local function placement()
  if supported("windows","ClassicPlacement") then return API.windows.ClassicPlacement end
end
local function classicRect(query,name)
  local instance,R=context.instance,context.renderer
  local cached=instance.plans and instance.plans[name]
  local rect=cached and cached.rect
  if not rect then
    local x,y,w,h=query(name)
    if not x or w~=0 and h~=0 then return x,y,w,h end
    -- A fixed-size window can have a position without dimensions. Resolve
    -- just this template, including cold bags/chat, before converting anchors.
    local alias=context.profile.screenAliases and context.profile.screenAliases[name]
    local template=alias or R and R.Bindings and R.Bindings.Template(name) or name
    if not R or not R.Resolve or not instance.index.windows[template] then return x,y,w,h end
    local plan=R.Resolve(name,instance)
    rect=plan and plan.rect
    if not rect then return x,y,w,h end
  end
  if finite(rect.w) and finite(rect.h) and rect.w>0 and rect.h>0 then
    return query(name,math.floor(rect.w+.5),math.floor(rect.h+.5))
  end
  return query(name)
end
function M.Import(scope,keep)
  local query=placement()
  if not query then return nil,"This client does not expose saved Classic positions." end
  local plan=preview("Import Classic positions / "..groups[scope])
  for _,name in ipairs(screens) do
    if selected(name,scope) then
      local k=key("pos",name)
      if keep and read(k)~="" then plan.kept=plan.kept+1
      else
        local x,y,w,h=classicRect(query,name)
        if x==nil then
          if y=="loading" then return nil,"Reading the saved Classic layout...","loading" end
        elseif finite(x) and finite(y) and finite(w) and finite(h) and w>0 and h>0
            and x<plan.width and y<plan.height and x+w>0 and y+h>0 then
          plan.checked=plan.checked+1
          x=math.max(0,math.min(x,plan.width-w))
          y=math.max(0,math.min(y,plan.height-h))
          local pos=position(x,y,plan.width,plan.height)
          if read(k)~=pos then
            change(plan,k,pos)
            plan.rects[#plan.rects+1]={name=name,x=x,y=y,w=w,h=h}
          end
        else plan.invalid=plan.invalid+1 end
      end
    end
  end
  plan.summary=string.format("%d positions found, %d existing positions kept, %d unusable.",
    plan.checked,plan.kept,plan.invalid)
  if plan.checked==0 then return nil,"No matching saved Classic positions. "..plan.summary end
  if #plan.rects>0 then
    local ok,visual=pcall(dofile,"lib/layout_preview.lua")
    if ok and visual and visual.prepare and visual.draw then
      plan.view,plan.draw=visual.prepare(plan),visual.draw
    end
  end
  return plan
end
function M.Undo()
  local raw=read(undoKey)
  local undo=decode(raw)
  if not undo then return nil,"No previous layout change is available." end
  local plan=preview("Undo last layout change")
  plan.undo=raw
  for k,v in pairs(undo.values) do change(plan,k,v) end
  table.sort(plan.changes,function(a,b)return a.key<b.key end)
  return plan
end
local function refresh()
  local shared=rawget(_G,"modern")
  if shared then
    -- Current Modern shares geometry across owners with separate HUD scales.
    -- Older versions keep one solved layout for the whole display.
    if shared.layouts and shared.geometry then shared.geometry=shared.geometry+1 end
    shared.solved=nil
  end
  local result=false
  if supported("layoutProfiles","Refresh") then result=API.layoutProfiles.Refresh() end
  ui.Invalidate()
  return result
end
function M.Apply(plan)
  if not active() then return nil,"The active character changed." end
  if not plan or #plan.changes==0 then return nil,"No changes to apply." end
  local w,h=dims()
  local prior=read(undoKey)
  if w~=plan.width or h~=plan.height or (plan.undo and plan.undo~=prior)
      or (plan.slot and read(slotKey(plan.slot))~=plan.raw) then
    return nil,"The layout or display changed. Review it again."
  end
  local previous={}
  local modern=rawget(_G,"modern")
  local checkOpen=not supported("layoutProfiles","Refresh") and ui.WindowUp and modern and modern.keys
  for _,item in ipairs(plan.changes) do
    if read(item.key)~=item.before or not valid(item.key,item.after) then
      return nil,"Window settings changed. Review the preview again."
    end
    -- Without the host's generation bump an open ImGui dialog writes its
    -- old position back on its next frame. HUD frames move immediately.
    if checkOpen then
      local name=item.key:match("^hud%.pos%.(.+)$")
      local keys=checkOpen[name]
      if keys and keys.id and not (modern.frames and modern.frames[name]) and ui.WindowUp(keys.id,1) then
        return nil,"Close "..name.." and try again. This client cannot move an open dialog."
      end
    end
    previous[item.key]=item.before
  end
  local undo,why=encode("Undo",w,h,previous)
  if not undo then return nil,why end
  if not write(undoKey,plan.undo and "" or undo) then return nil,"Could not save the undo data." end
  for i,item in ipairs(plan.changes) do
    if not write(item.key,item.after) then
      local restored=true
      for j=i-1,1,-1 do
        local before=plan.changes[j]
        if not write(before.key,before.before) then restored=false end
      end
      if restored then restored=write(undoKey,prior) end
      S.undo=decode(read(undoKey))
      refresh()
      return nil,restored and "The client refused the change. Your previous settings were restored."
        or "Could not restore all settings. Check your layout before continuing."
    end
  end
  S.undo=decode(read(undoKey))
  refresh()
  return true,plan.title.." applied."
end

local function message(ok,why)
  S.message=why or (ok and "Layout saved." or "The change could not be saved.")
  S.confirm=nil
end
local function stage(plan,why,reason)
  if reason=="loading" then
    if not S.reading then S.reading=ui.GetTime() end
    S.message=why
    return
  end
  S.reading=nil
  if not plan then S.message=why;return end
  if #plan.changes==0 then S.message="Already in place. "..(plan.summary or "");return end
  S.preview,S.message=plan,""
end
local function button(label,disabled)
  ui.BeginDisabled(disabled==true)
  local result=ui.Button(label)
  ui.EndDisabled()
  return result and not disabled
end
local function scope(current,id)
  ui.SetNextItemWidth(-1)
  if ui.BeginCombo(id,groups[current]) then
    for i,title in ipairs(groups) do
      if i~=2 or category[S.screen] then
        if ui.Selectable(title,current==i) then current=i end
      end
    end
    ui.EndCombo()
  end
  return current
end
local function savedLayouts()
  ui.TextWrapped("Save window positions, sizes, appearance and grid settings for this character and skin.")
  ui.SetNextItemWidth(-1)
  S.editor=ui.InputTextWithHint("##skinLayoutName","Layout name",S.editor,49)
  if button("Save current",S.editor=="") then
    local ok,why,existing=M.Save(S.editor)
    if existing then
      S.confirm={label="Replace "..existing.name.." with the current layout?",name=S.editor,replace=existing}
    else message(ok,why) end
  end
  if supported("layoutProfiles","List") and context.canShow("LayoutProfilesWindow") then
    ui.SameLine()
    if ui.Button("Shared Layout Profiles...") then API.windows.Show("LayoutProfilesWindow",true) end
    if ui.IsItemHovered() then ui.SetTooltip("Use the client's shared profiles to include chat and window visibility.") end
  end
  ui.Separator()
  ui.TextDisabled("Saved layouts  ("..#S.library.." / "..limit..")")
  if not S.selected then return end
  ui.SetNextItemWidth(-1)
  if ui.BeginCombo("##skinLayoutChoice",S.selected.name) then
    for _,entry in ipairs(S.library) do
      if ui.Selectable(entry.name.."##layout"..entry.slot,entry==S.selected) then
        S.selected,S.message=entry,""
      end
    end
    ui.EndCombo()
  end
  local picked=S.selected
  if picked.damaged then ui.TextWrapped("This layout cannot be read. It will be kept unless you delete it.")
  else
    ui.Text(string.format("%d saved positions at %d x %d",picked.positions,picked.width,picked.height))
    local width,height=dims()
    if width~=picked.width or height~=picked.height then
      S.fit=ui.Checkbox("Scale positions to this display",S.fit)
    end
    if ui.Button("Preview and load") then stage(M.Load(picked,S.fit)) end
    ui.SameLine()
    if ui.Button("Rename...") then S.confirm={rename=picked,name=picked.name} end
    ui.SameLine()
  end
  if ui.Button("Delete...") then S.confirm={label="Delete "..picked.name.." from this skin?",delete=picked} end
end
local function arrange()
  ui.TextWrapped("Presets change window controls while keeping your positions and sizes.")
  if ui.Button("Classic") then stage(M.Preset(false)) end
  ui.SameLine()
  if ui.Button("Enhanced") then stage(M.Preset(true)) end
  ui.TextWrapped("Enhanced uses Modern controls for combat frames, chat, hotbars, spells, inventory and bags.")
  ui.Separator()
  local unlocked=read("hud.unlocked")=="1"
  local on=ui.Checkbox("Layout mode (show every frame)",unlocked)
  if on~=unlocked then write("hud.unlocked",on and "1" or "0") end
  local snap=read("hud.snap")=="1"
  on=ui.Checkbox("Snap to grid",snap)
  if on~=snap then write("hud.snap",on and "1" or "0") end
  if on then
    ui.SetNextItemWidth(168)
    local value,changed=ui.SliderInt("Grid size",tonumber(read("hud.snap.size")) or 10,4,64)
    if changed then write("hud.snap.size",tostring(value)) end
    ui.TextDisabled("Hold Shift while dragging to place freely.")
  end
  ui.Separator()
  ui.TextDisabled("Reset windows")
  S.scope=scope(S.scope,"##skinReset")
  if S.scope==2 then ui.Text(S.screen) end
  for mode,label in ipairs(resetNames) do
    if mode%2==0 then ui.SameLine() end
    if ui.Button(label) then stage(M.Reset(S.scope,mode)) end
  end
end
local function importLayout()
  ui.TextWrapped("Import positions from the saved Classic UI for this character. Window sizes and visibility stay as they are.")
  if not placement() then
    ui.TextWrapped("This client cannot read Classic positions. Update Hailstone to use this feature.")
    return
  end
  S.importScope=scope(S.importScope,"##classicScope")
  if S.importScope==2 then ui.Text(S.screen) end
  S.keep=ui.Checkbox("Keep windows I have already placed",S.keep)
  if ui.Button("Preview Classic positions") then stage(M.Import(S.importScope,S.keep)) end
end

local destinations={
  {"Unit Frame Manager","UnitFrameManagerWindow"},
  {"Chat Window Manager","ChatWindowManagerWindow"},
  {"Advanced Inventory","InventoryManagerWnd"},
  {"Lua Scripts","ScriptsWnd"},
}
local function tools()
  ui.TextWrapped("Use Modern layout on the frame to see custom bars and unit frame presets in play.")
  for _,link in ipairs(destinations) do
    if context.canShow(link[2]) and ui.Button(link[1]) then API.windows.Show(link[2],true) end
  end
  local buffs=rawget(_G,"modern_buff_manager")
  if buffs and buffs.Open and ui.Button("Buff & Song Bar Manager") then
    buffs.Open(S.screen=="ShortDurationBuffWindow" and S.screen or "BuffWindow")
  end
  ui.Separator()
  ui.TextDisabled("Active add-ons")
  if context.canShow("OptionsWindow") and ui.Button("Open Options") then API.windows.Show("OptionsWindow",true) end
  ui.TextWrapped("See Addons in Options for settings contributed by active plugins.")
  local checked=supported("plugins","MenuActivate")
  if supported("plugins","Menu") and (checked or supported("plugins","MenuClick")) then
    local entries=API.plugins.Menu()
    if #entries==0 then ui.TextDisabled("No add-on menu entries.") end
    for i,item in ipairs(entries) do
      local label=item.label:gsub("#","# ")
      ui.PushID(item.owner)
      local clicked=ui.Button(label.."##plugin"..i)
      ui.PopID()
      ui.SameLine()
      ui.TextWrapped(item.plugin)
      if clicked then
        -- A retired token must never fall through to a different action at
        -- the same index. Only older hosts need the positional API.
        if checked then
          if item.token then API.plugins.MenuActivate(item.token) end
        else API.plugins.MenuClick(i) end
        return
      end
    end
  end
end
local function padConnected()
  return supported("gamepad","Connected") and supported("gamepad","Mode")
    and supported("gamepad","Pressed") and API.gamepad.Connected()
end
local function controller()
  if not padConnected() then return end
  local pad=API.gamepad
  if pad.Mode()=="menu" then
    local glyph=supported("gamepad","Glyph") and pad.Glyph("b") or "B"
    ui.TextWrapped("Controller navigation is active. Press "..glyph.." to go back.")
  elseif supported("gamepad","RequestFocus") and supported("gamepad","SetMode")
      and ui.Button("Use controller here") then
    S.padReturn=pad.Mode()
    pad.RequestFocus(title)
    ui.Invalidate()
  end
  ui.Separator()
end
local function canSwitch()
  if not supported("interfaces","List") or not supported("settings","SetOption")
      or not supported("settings","Option") or API.settings.Option("ui_name")==nil then return false end
  -- Match Modern Options, including restrictions added while confirming.
  if supported("contributions","List") then
    for _,item in ipairs(API.contributions.List("OptionsWindow")) do
      if item.target=="setting:ui_name" and item.disabled then return false end
    end
  end
  return true
end
local function interfaceName(info)
  if info and info.name and info.name~="" then return info.name end
  if info and info.id and info.id~="" then return info.id end
  return "Unknown"
end
local function interfaces()
  controller()
  local status=supported("interfaces","Status") and API.interfaces.Status()
  if status then
    ui.TextWrapped("Requested interface   "..interfaceName(status.selected))
    ui.TextWrapped("Running interface   "..interfaceName(status.loaded))
    if status.state=="fallback" or status.state=="error" then
      ui.TextWrapped("The requested interface could not start. Select a working interface below or reinstall the add-on from the login screen.")
    end
  end
  if canSwitch() then
    ui.TextWrapped("Change the interface for this server. Built-in Gamepad provides controller navigation.")
    for _,entry in ipairs(API.interfaces.List()) do
      if entry.source=="builtin" and (entry.id=="modern" or entry.id=="gamepad") then
        if button("Switch to "..entry.name,entry.available==false) then
          S.confirm={switch=entry.id,label="Use "..entry.name.." for this server?"}
        end
        if entry.available==false then ui.TextWrapped(entry.reason or "Unavailable") end
      end
    end
  else
    ui.TextWrapped("Interface switching is unavailable here. Check Options or choose an interface at login.")
  end
  if context.canShow("OptionsWindow") and ui.Button("Open Options") then API.windows.Show("OptionsWindow",true) end
end
local function confirm()
  local c=S.confirm
  if c.rename then
    ui.Text("Rename "..c.rename.name)
    ui.SetNextItemWidth(-1)
    c.name=ui.InputTextWithHint("##rename", "New name",c.name,49)
  else ui.TextWrapped(c.label) end
  if ui.Button("Cancel") then S.confirm=nil;return end
  ui.SameLine()
  if ui.Button(c.rename and "Rename" or c.replace and "Replace" or c.switch and "Switch" or "Delete") then
    if c.rename then message(M.Rename(c.rename,c.name))
    elseif c.replace then message(M.Save(c.name,c.replace))
    elseif c.delete then
      local ok,why=M.Delete(c.delete)
      message(ok,why or (ok and "Layout deleted."))
    else
      if not canSwitch() then message(false,"Interface switching is no longer available.");return end
      -- Re-resolve by stable ID after confirmation. The list can be
      -- reordered by an add-on update while the editor is open.
      for i,entry in ipairs(API.interfaces.List()) do
        if entry.source=="builtin" and entry.id==c.switch and entry.available~=false then
          API.settings.SetOption("ui_name",i-1)
          message(true,"Switch requested. If the interface does not load, choose Modern at login.")
          return
        end
      end
      message(false,"That interface is no longer available.")
    end
  end
end
local function review(s)
  local plan=S.preview
  ui.TextWrapped(plan.title)
  if plan.summary then ui.TextWrapped(plan.summary) end
  if plan.view then
    local width=ui.GetContentRegionAvail()
    plan.draw(plan.view,width,math.min(144*s,width*.5),{.07,.08,.1},{.36,.39,.41},{.7,.81,1},{1,1,1})
    ui.TextDisabled("Classic frame outlines. This skin keeps its own sizes.")
  end
  ui.Text(#plan.changes.." changes")
  if ui.BeginChild("##skinChanges",0,130*s,true) then
    for _,item in ipairs(plan.changes) do ui.TextWrapped(item.text) end
  end
  ui.EndChild()
  if ui.Button("Cancel") then S.preview=nil;return end
  ui.SameLine()
  if ui.Button(plan.undo and "Undo" or "Apply changes") then
    S.preview=nil
    message(M.Apply(plan))
  end
end
local tabs={{"Saved",savedLayouts},{"Arrange",arrange},{"Import",importLayout},{"Tools",tools},{"Interface",interfaces}}
local function body(s)
  if S.confirm then confirm()
  elseif S.preview then review(s)
  elseif S.reading then
    if ui.Button("Cancel") then S.reading,S.message=nil,""
    elseif ui.GetTime()-S.reading>10 then S.reading,S.message=nil,"The Classic layout is still loading. Try again."
    else
      stage(M.Import(S.importScope,S.keep))
      if S.reading then ui.Invalidate() end
    end
  else
    if ui.BeginTabBar("##skinLayouts") then
      for _,tab in ipairs(tabs) do
        if ui.BeginTabItem(tab[1]) then
          tab[2]()
          ui.EndTabItem()
        end
      end
      ui.EndTabBar()
    end
    ui.Separator()
    if button("Undo last layout change",not S.undo) then stage(M.Undo()) end
    ui.SameLine()
    if ui.Button("Close") then M.open=false end
  end
  if S.message~="" then ui.TextWrapped(S.message) end
end
function M.Draw()
  if not active() then M.Close();return end
  local io=ui.GetIO()
  if io.width<=0 or io.height<=0 then return end
  local s=io.uiScale or 1
  local w,h=math.min(495*s,io.width),math.min(432*s,io.height)
  if S.opening or S.width~=io.width or S.height~=io.height or S.scale~=s then
    -- ImGui may leave only a sliver of the title visible after a display
    -- change. Recenter once and discard coordinates for the old viewport.
    if not S.opening and (S.preview or S.reading) then
      S.preview,S.reading=nil,nil
      S.message="The display changed. Preview the layout again."
    end
    S.width,S.height,S.scale=io.width,io.height,s
    ui.SetNextWindowPos((io.width-w)/2,(io.height-h)/2,ui.Cond.Always)
    ui.SetNextWindowSize(w,h,ui.Cond.Always)
    if S.opening then S.opening=false;ui.SetNextWindowFocus() end
  end
  ui.SetNextWindowSizeConstraints(math.min(w,390*s),math.min(h,240*s),io.width,io.height)
  local visible,open=ui.Begin(title,true,
    ui.WindowFlags.NoSavedSettings | ui.WindowFlags.NoCollapse)
  if visible then
    local navigating=padConnected() and API.gamepad.Mode()=="menu"
    if S.padReturn and not navigating then S.padReturn=nil end
    if not io.typing and ui.IsWindowFocused(3)
        and (ui.IsKeyPressed(ui.Key.Escape) or navigating and API.gamepad.Pressed("b")) then
      if S.confirm or S.preview or S.reading then S.confirm,S.preview,S.reading,S.message=nil,nil,nil,""
      else open=false end
    else body(s) end
  end
  ui.End()
  if not open or not M.open then M.Close() end
end
return M
