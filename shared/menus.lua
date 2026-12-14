-- Import the built-in menus without copying their input, actions or lifecycle.
-- Only this trusted entry's synchronous import captures its registrations.
local context = dofile("lib/pack_context.lua")
local API = hs.UI
if context.menuImporting then return API.interfaces.LoadBase("menus.lua") end

local function finite(value)
  return type(value)=="number" and value==value and value~=math.huge and value~=-math.huge
end
local function panel(x0,y0,x1,y1,r,g,b,a,radius)
  local palette=context.instance and context.instance.palette
  local background=palette and palette.background
  if type(background)~="table" or not finite(background[1]) or not finite(background[2])
    or not finite(background[3]) or not finite(a) or a<0.9 or a>1 or not finite(radius) or radius<=0 then return false end
  if not finite(x0) or not finite(y0) or not finite(x1) or not finite(y1)
    or not finite(r) or not finite(g) or not finite(b) then return false end
  return x1>x0 and y1>y0 and math.abs(r-background[1])<0.00001
    and math.abs(g-background[2])<0.00001 and math.abs(b-background[3])<0.00001
end

local function decorate(callback)
  local scopes,depth={},0
  local failed=false
  local function newScope()
    local s={rect={},paint={color={0,0,0,1}}}
    function s.fill(x0,y0,x1,y1,r,g,b,a,radius,...)
      if not failed and not s.painting and panel(x0,y0,x1,y1,r,g,b,a,radius) then
        s.painting=true
        local box,paint=s.rect,s.paint
        box.x,box.y,box.w,box.h,box.s=x0,y0,x1-x0,y1-y0,ui.GetIO().uiScale or 1
        paint.color[1],paint.color[2],paint.color[3],paint.alpha=r,g,b,a
        ui.PushClipRect(x0,y0,x1,y1,true)
        local ok,why=pcall(context.renderer.Chrome,context.instance,box,paint)
        ui.PopClipRect()
        s.painting=false
        if ok then return end
        failed=true
        if type(ui.Log)=="function" then pcall(ui.Log,"UI menu artwork fallback: "..tostring(why)) end
      end
      return s.original(x0,y0,x1,y1,r,g,b,a,radius,...)
    end
    return s
  end
  local function finish(s,ok,...)
    ui.DrawRectFilled=s.original
    s.original=nil
    depth=depth-1
    if not ok then error((...),0) end
    return ...
  end
  return function(...)
    local original=ui.DrawRectFilled
    if failed or type(original)~="function" then return callback(...) end
    depth=depth+1
    local s=scopes[depth]
    if not s then s=newScope();scopes[depth]=s end
    s.original,s.painting=original,false
    ui.DrawRectFilled=s.fill
    return finish(s,pcall(callback,...))
  end
end

-- Some clients reserve the binding draft and synchronous layout flush for
-- built-in packs. The live bar still exposes its ordinary per-option edits.
-- Offer those only in the Modern body, where all these controls take effect.
local barOptions={
  {"grid","Show empty buttons"},{"actionText","Action names"},{"counts","Stack counts"},
  {"frame","Bar frame"},{"borders","Button borders"},{"slotBackground","Slot backgrounds"},
  {"zoom","Zoom icons"},{"tooltip","Tooltips"},
}
local pageOptions={
  {"defaultPage","Starting page"},{"shiftPage","Shift"},{"ctrlPage","Ctrl"},{"altPage","Alt"},
  {"combatPage","In combat"},{"petPage","With pet"},
}
local function slider(label,value,minimum,maximum)
  ui.SetNextItemWidth(160)
  local nextValue,changed=ui.SliderInt(label,value,minimum,maximum)
  if changed then return nextValue end
end
local function paging(api,index)
  local rules=api.Paging(index)
  if not rules then return end
  local changed=false
  ui.TextDisabled("Zero disables a page override")
  for _,field in ipairs(pageOptions) do
    local key=field[1]
    local value=slider(field[2],rules[key],key=="defaultPage" and 1 or 0,10)
    if value then rules[key],changed=value,true end
  end
  if changed then
    local why=api.SetPaging(index,rules)
    if why then ui.TextDisabled(why) end
  end
end
function context.hotbarMenu(screen)
  local index=screen=="HotButtonWnd" and 1 or tonumber(screen:match("^HotButtonWnd(%d+)$"))
  if not index or index<1 or index>10 then return end
  local state=rawget(_G,"modernHotbarManagerState")
  if not state or state.mode or not state.bar or not state.update or not state.hardLocked then return end
  if not ui.BeginMenu("Modern hotbar options") then return end
  local bar,api=state.bar(index),API.hotbars
  local canSet=api and api.SetSetting
  if state.hardLocked(index) then
    ui.TextDisabled("Unlock layout to change button geometry")
  else
    local count=slider("Visible buttons",bar.count,1,12)
    if count then state.update(index,"count",count) end
    local gap=slider("Button spacing",bar.gap,0,16)
    if gap then state.update(index,"gap",gap) end
    if ui.MenuItem("Reverse buttons",bar.flipSlots) then state.update(index,"flipSlots",not bar.flipSlots) end
    if ui.MenuItem("Reverse rows",bar.flipRows) then state.update(index,"flipRows",not bar.flipRows) end
    if canSet then
      local scale=slider("Button size (%)",bar.scale,40,175)
      if scale then api.SetSetting(index,"PercentSize",scale) end
      if ui.MenuItem("Page buttons",bar.spinner) then api.SetSetting(index,"ShowSpinner",not bar.spinner) end
    end
  end
  if canSet and ui.MenuItem("Key labels",bar.keys) then api.SetSetting(index,"ShowKeyMap",not bar.keys) end
  for _,field in ipairs(barOptions) do
    local key=field[1]
    if bar[key]~=nil and ui.MenuItem(field[2],bar[key]) then state.update(index,key,not bar[key]) end
  end
  if state.rangeCues and state.settings and state.setGlobal and ui.BeginMenu("Out of range (all bars)") then
    local selected=state.settings().rangeCue
    for _,cue in ipairs(state.rangeCues) do
      if ui.MenuItem(cue,cue==selected) then state.setGlobal("rangeCue",cue) end
    end
    ui.EndMenu()
  end
  if api and api.Paging and api.SetPaging and ui.BeginMenu("Automatic paging") then
    paging(api,index)
    ui.EndMenu()
  end
  ui.EndMenu()
end

local registrar=ui.window
local previous=context.menuImporting
context.menuImporting=true
local capturing=false
local imported=table.pack(pcall(function()
  ui.window=function(name,callback,...)
    -- The ordinary context menus already use the shared Begin decorator.
    -- The cascade draws its own opaque cards in NoBackground windows.
    if name=="EQ Menu" and type(callback)=="function" then callback=decorate(callback) end
    return registrar(name,callback,...)
  end
  capturing=true
  return API.interfaces.LoadBase("menus.lua")
end))
if capturing then ui.window=registrar end
context.menuImporting=previous
if not imported[1] then error(imported[2],0) end
-- Load the editor on the first request. The closed callback reads no host
-- state and opening it invalidates even an otherwise fully kept HUD.
if not context.privateOwner and API.session and API.session.InGame then
  local manager
  -- ChildState returns nil when the client does not own a model for this
  -- window. Keep older clients free of menu entries that would do nothing.
  function context.canShow(name)
    local windows=API.windows
    return windows and windows.Show and windows.ChildState and windows.ChildState(name,"")~=nil
  end
  function context.layoutMenu(screen)
    -- The Unit Frame and Buff & Song Bar managers are already supplied by
    -- the inherited frame menus. These two live elsewhere in Modern.
    if screen:match("^Chat%d+$") then
      if context.canShow("ChatWindowManagerWindow") and ui.MenuItem("Chat Window Manager") then
        API.windows.Show("ChatWindowManagerWindow",true)
      end
    elseif screen=="InventoryWindow" or screen=="BankWnd" or screen=="BigBankWnd"
        or screen:match("^Pack%d+$") or screen:match("^BankPack%d+$")
        or screen:match("^SharedBankPack%d+$") or screen:match("^Bag%d+$") then
      if context.canShow("InventoryManagerWnd") and ui.MenuItem("Advanced Inventory") then
        API.windows.Show("InventoryManagerWnd",true)
      end
    end
    if ui.MenuItem("Skin layouts...") then
      manager=manager or dofile("lib/pack_layout_manager.lua")
      manager.Open(screen)
      ui.Invalidate()
    end
  end
  registrar("UI Pack Layouts",function()
    if manager and manager.open then manager.Draw() end
  end)
end
return table.unpack(imported,2,imported.n)
