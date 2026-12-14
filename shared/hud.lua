-- Inherit window ownership, movement, resizing, Escape, menus and persistence.
-- Source control graphs supply authored bodies; richer client presentations
-- keep their existing behavior and share this skin's frame/control helpers.
local context = dofile("lib/pack_context.lua")
local previousImport=context.importingHud
context.importingHud=true
local ok,base=pcall(hs.UI.interfaces.LoadBase,"lib/hud.lua")
context.importingHud=previousImport
if not ok then error(base,0) end
if base._skinContext == context then return base end
base._skinContext = context
local API, R, instance = hs.UI, context.renderer, context.instance
instance.hud=base
local EMPTY={}
local function presentationPath(screen,path,reason)
  if not screen or context.paths[screen]==path then return end
  context.paths[screen]=path
  if reason and path~="source" then
    instance.messages=instance.messages or {}
    instance.messages["presenter:"..screen]=tostring(reason)
  end
  local log=rawget(ui,"Log")
  if type(log)=="function" then
    log("UI skin presentation: "..screen.."="..path..(reason and "; "..tostring(reason) or ""))
  end
end
local nativeWindow=base.Window
-- Modern's menu and Escape handling both use opts.onClose, including a
-- bag's Done action. Leave that callback in place and omit only the extra
-- X that hud.Window would paint on top of the authored close control.
local closeX=base.CloseX
local sourceCloses=setmetatable({},{__mode="k"})
if closeX then
  function base.CloseX(id,x,y,size,close,...)
    if id=="##hudclose" and sourceCloses[close] then return end
    return closeX(id,x,y,size,close,...)
  end
end
local ownsBodies=not context.privateOwner
local setting=ownsBodies and (base.T and base.T.Setting or rawget(ui,"GetSetting"))
local modernKeys,modernCount={},0
local function modernKey(screen)
  local key=modernKeys[screen]
  if not key then
    key="hud.modernLayout."..screen
    if modernCount<192 then modernKeys[screen]=key;modernCount=modernCount+1 end
  end
  return key
end
local source
do
  local ok,result=pcall(dofile,"lib/pack_source_presenters.lua")
  if ok then source=result
  else
    if instance.messages then instance.messages.presenter=tostring(result) end
    source={Handles=function()return false end,OpenTools=function()end,Tools=function()end}
  end
end
local generic={BorrowsDrawRects=true,NativeControlsOnly=true}
function generic.CanDraw(screen,plan) return R.CanDraw(plan,instance,screen) end
function generic.Draw(screen,plan,owner,box)
  -- The air meter uses only the built-in control painter. Its rectangles
  -- are temporary, like those used by the scoped status and player painters.
  return R.Draw(screen,plan,owner,box,screen=="BreathWindow" and generic or nil)
end
local sourceChrome=type(rawget(R,"ChromeInsets"))=="function" and type(rawget(R,"WindowChrome"))=="function"
local status
do
  local ok,result=pcall(dofile,"lib/pack_status_presenters.lua")
  if ok then status=result end
end
local models
do
  local ok,result=pcall(dofile,"lib/pack_model_presenters.lua")
  if ok then models=result end
end
local managedScopes,managedDepth={},0
local function finishManaged(previous,ok,...)
  context.managedChrome=previous
  managedDepth=managedDepth-1
  if not ok then error((...),0) end
  return ...
end
local function managed(fn,...)
  local previous=context.managedChrome
  managedDepth=managedDepth+1
  local scopeState=managedScopes[managedDepth]
  if not scopeState then
    scopeState={}
    managedScopes[managedDepth]=scopeState
  end
  scopeState.pending=true
  context.managedChrome=scopeState
  local scope=_G.hailstone_skin_managed_begin
  if type(scope)=="function" then return finishManaged(previous,pcall(scope,fn,...)) end
  return finishManaged(previous,pcall(fn,...))
end
local function finishSource(previous,adapter,ok,...)
  adapter.busy=false
  adapter.body=nil
  context.sourceManagedPanel=previous
  if not ok then error((...),0) end
  return ...
end
local enhanced = {OptionsWindow=true, InventoryWindow=true, SpellBookWnd=true, MapViewWnd=true,
  TaskWnd=true, ItemDisplayWindow=true, PluginConsent=true, WebBrowserWnd=true,
  PetInfoWindow=true, TargetWindow=true, BuffWindow=true, ShortDurationBuffWindow=true,
  ExtendedTargetWnd=true, ExtendedTargetWindow=true}
local function preserve(screen)
  return not screen or enhanced[screen] or screen:match("^Chat%d+$")
    or screen:match("^ItemDisplayWindow#")
end

local function fit(w,h,s)
  local io=ui.GetIO()
  local W,H=tonumber(io.width),tonumber(io.height)
  local ratio=1
  if W and W>0 then ratio=math.min(ratio,math.max(1,W-12*s)/(math.max(1,w)*s)) end
  if H and H>0 then ratio=math.min(ratio,math.max(1,H-12*s)/(math.max(1,h)*s)) end
  return math.max(1/s,w*ratio),math.max(1/s,h*ratio),ratio
end

local inventoryHelpOpen=false
local function inventoryHelp(clicked)
  local id="##source-inventory-help"
  if clicked then ui.OpenPopup(id);inventoryHelpOpen=true end
  if not inventoryHelpOpen then return end
  if not ui.BeginPopup(id) then inventoryHelpOpen=false;return end
  ui.Text("Inventory help")
  ui.Separator()
  ui.Text("Right-click the frame for layout and window options.")
  ui.Text("Use Advanced Inventory to find items in bags or the bank.")
  if API.windows.ChildState("InventoryManagerWnd","")~=nil and ui.MenuItem("Open Advanced Inventory") then
    API.windows.Show("InventoryManagerWnd",true)
  end
  ui.EndPopup()
end

local function drawSource(scratch,screen,title,appearance,presenter,options,opts,layout,current,fields,
    designW,designH,x,y,w,h,sourceScale)
  local outer=scratch.outer
  outer.x,outer.y,outer.w,outer.h,outer.s=x,y,w,h,sourceScale
  local insets=R.ChromeInsets(appearance,instance,sourceScale)
  local closable=opts.onClose~=nil or options.closable~=false
  local close=closable and insets.close
  local hovered,pressed,clicked=false,false,false
  if close then
    local cx,cy=x+w-close.right-close.width,y+close.top
    clicked=base.T.Hit("##source-close",cx,cy,cx+close.width,cy+close.height)
    hovered,pressed=ui.IsItemHovered(),ui.IsItemActive()
  end
  local chrome=scratch.chrome
  chrome.close=closable
  chrome.closeHovered,chrome.closePressed=hovered,pressed
  chrome.help,chrome.minimize=false,false
  if screen=="InventoryWindow" then
    local help=close and insets.help
    if help and w>=help.right+help.width+insets.left then
      local hx,hy=x+w-help.right-help.width,y+help.top
      local show=base.T.Hit("##source-help",hx,hy,hx+help.width,hy+help.height)
      chrome.help,chrome.helpHovered,chrome.helpPressed=true,ui.IsItemHovered(),ui.IsItemActive()
      if chrome.helpHovered and not show then ui.SetTooltip("Inventory help") end
      inventoryHelp(show)
    end
  end
  local minimize=opts.rollup and insets.minimize
  if minimize and base.SetRolled then
    local mx,my=x+minimize.left,y+minimize.top
    local toggle=base.T.Hit("##source-minimize",mx,my,mx+minimize.width,my+minimize.height)
    chrome.minimize,chrome.minimizeHovered,chrome.minimizePressed=true,ui.IsItemHovered(),ui.IsItemActive()
    if chrome.minimizeHovered then ui.SetTooltip(opts.rolled and "Expand" or "Roll up") end
    if toggle then base.SetRolled(screen,not opts.rolled) end
  end
  ui.PushClipRect(x,y,x+w,y+h,false)
  local chromeOk,chromeError=pcall(R.WindowChrome,appearance,title,outer,instance,chrome)
  ui.PopClipRect()
  if not chromeOk then error(chromeError,0) end
  if clicked then
    if opts.onClose then opts.onClose()
    else API.windows.Show(screen,false);current(true) end
    return -- close may destroy or reassign the model before its body runs
  end
  if not current() or opts.rolled then return end
  local client=scratch.client
  client.viewport=nil
  client.x,client.y,client.s=x+insets.left,y+insets.top,sourceScale
  client.w=math.max(1,w-insets.left-insets.right)
  client.h=math.max(1,h-insets.top-insets.bottom)
  local scrollX,scrollY=fields.Style_HScroll==true,fields.Style_VScroll==true
  local child=false
  local ownsScroll=presenter.OwnsScroll and presenter.OwnsScroll(screen,appearance,instance)==true
  if (scrollX or scrollY) and not ownsScroll then
    local virtualW=math.max(client.w,designW*sourceScale-insets.left-insets.right)
    local virtualH=math.max(client.h,designH*sourceScale-insets.top-insets.bottom)
    if presenter.ContentSize then
      local cw,ch=presenter.ContentSize(screen,appearance,instance,R,layout)
      virtualW=math.max(virtualW,(cw or 0)*sourceScale)
      virtualH=math.max(virtualH,(ch or 0)*sourceScale)
    end
    local viewport=scratch.viewport
    viewport.x,viewport.y,viewport.w,viewport.h=client.x,client.y,client.w,client.h
    client.viewport=viewport
    ui.SetCursorScreenPos(client.x,client.y)
    child=true
    local visible=ui.BeginChild("##source-client",client.w,client.h,false,
      scrollX and ui.WindowFlags.HorizontalScrollbar or 0)
    client.x,client.y=ui.GetCursorScreenPos()
    if scrollX then client.w=virtualW end
    if scrollY then client.h=virtualH end
    if not visible then ui.EndChild();return end
  end
  local ok,drawn,reason,closed=pcall(presenter.Draw,screen,appearance,instance,client,R,layout)
  if child then
    ui.SetCursorScreenPos(client.x,client.y);ui.Dummy(client.w,client.h)
    ui.EndChild()
  end
  if not ok then
    instance.messages=instance.messages or {}
    instance.messages["presenter:"..screen]=tostring(drawn)
    error(drawn,0)
  end
  if not current(closed==true) then return end
  if drawn==false then
    local message="Source presenter failed for "..tostring(screen)..": "..tostring(reason or "no reason returned")
    instance.messages=instance.messages or {}
    instance.messages["presenter:"..screen]=message
    error(message,0)
  end
  if instance.messages then instance.messages["presenter:"..screen]=nil end
end

-- HUD keeps the resize options on its window state. Each registered screen
-- therefore owns its adapter, including the functions that read its current
-- options. Nested draws of the same screen get a separate adapter.
local adapters,adapterCount={},0
local drawScratch,drawDepth={},0
local function newAdapter(screen)
  local a={opts={},minimum={},layout={}}
  local opts=a.opts
  function a.defaultSize() return a.plan.rect.w,a.plan.rect.h end
  if screen=="ExtendedTargetWnd" then
    -- The source rows have their own heights. Modern calls grow after
    -- restoring the player's size, so fit the expanded result only once.
    function a.grow(w,h,s)
      w,h=a.presenter.Grow(screen,a.plan,instance,R,w,h,s,a.drawLayout)
      w,h,a.sourceFit=fit(w,h,s)
      opts.titleHeight=a.titleHeight*a.sourceFit
      return w,h
    end
  end
  function a.size(s)
    if not a.bodyOnlySize then a.originalSize(s) end
    if a.presenter.Size then
      local minW,minH
      a.designW,a.designH,minW,minH=a.presenter.Size(screen,a.plan,instance,R,a.drawLayout)
      if opts.resizable and minW and minH then
        a.minimum[1]=math.min(a.minimum[1],minW)
        a.minimum[2]=math.min(a.minimum[2],minH)
      end
    end
    if a.grow and opts.grow==a.grow then return a.designW,a.designH end
    local w,h
    w,h,a.sourceFit=fit(math.max(1,a.designW),math.max(1,a.designH),s)
    opts.titleHeight=a.titleHeight*a.sourceFit
    return w,h
  end
  function a.resize(w,h)
    return a.presenter.Resize(screen,a.plan,instance,R,w/a.sourceFit,h/a.sourceFit)
  end
  function a.place(W,H,w,h,s)
    local x,y=(a.plan.rect.x or 0)*s,(a.plan.rect.y or 0)*s
    if a.options.place then return a.options.place(W,H,w,h,s,x,y) end
    return x,y
  end
  function a.menu(...)
    if a.originalMenu then a.originalMenu(...) end
    if a.key and ui.MenuItem("Use Modern layout",a.modern) then
      ui.SetSetting(a.key,a.modern and "" or "1")
    end
    if a.modern then
      if context.hotbarMenu then context.hotbarMenu(screen) end
    elseif a.hasBody and ui.MenuItem("Client tools...") then source.OpenTools(screen) end
    if context.layoutMenu then context.layoutMenu(screen) end
  end
  function a.current(closed)
    if closed or a.hostShown==true and API.windows.Shown(screen)==false then a.retired=true end
    if a.retired then R.TrackWindow(screen,false,instance) end
    return not a.retired
  end
  function a.close()
    if not a.current() then return end
    a.options.onClose()
    a.current(true)
  end
  sourceCloses[a.close]=true
  function a.toolBody(x,y,w,h,s)
    local values=a.options.managedSettings(a.options.key or screen)
    local colors=values and base.T.WindowColors and base.T.WindowColors(values.theme)
    return a.body(x,y,w,h,s,values,colors)
  end
  function a.authored(x,y,w,h,s)
    if not a.current() then return end
    context.sourceManagedPanel=false
    a.options.rolled=opts.rolled
    local scale=s*a.sourceFit
    local uiScale=ui.GetIO().uiScale or 1
    ui.SetWindowFontScale(scale/uiScale)
    drawDepth=drawDepth+1
    local scratch=drawScratch[drawDepth]
    if not scratch then
      scratch={outer={},client={},chrome={},viewport={}}
      drawScratch[drawDepth]=scratch
    end
    local ok,why=pcall(drawSource,scratch,screen,a.title,a.plan,a.presenter,a.options,opts,a.drawLayout,
      a.current,a.fields,a.designW,a.designH,x,y,w,h,scale)
    drawDepth=drawDepth-1
    ui.SetWindowFontScale(s/uiScale)
    if not ok then error(why,0) end
    if a.current() then
      source.Tools(screen,a.title,a.options.managedSettings and a.toolBody or a.body,a.originalSize,s)
    end
  end
  return a
end

local function adapter(screen,options,key,modern)
  local a=adapters[screen]
  if not a or a.busy then
    a=newAdapter(screen)
    -- Keep a bounded number of window identities even when an addon generates
    -- new names. Resize callbacks always refer to their own window.
    if not adapters[screen] and adapterCount<192 then
      adapters[screen]=a
      adapterCount=adapterCount+1
    end
  end
  a.options,a.key,a.modern,a.originalMenu=options,key,modern,options.menu
  return a
end

-- The native HUD mutates its options (e.g. buff sizing in showOverride).
-- Keep its table, body and arguments intact. Only the menu is scoped.
local function finishModern(a,ok,...)
  a.options.menu=a.originalMenu
  a.busy=false
  if not ok then error((...),0) end
  return ...
end

local function sourceWindow(screen,title,plan,presenter,hostShown,options,body,key)
  local a=adapter(screen,options,key,false)
  a.title,a.plan,a.presenter,a.hostShown=title,plan,presenter,hostShown
  a.body,a.retired=body,false
  a.hasBody=body~=nil and not options.sourceOnly
  a.designW,a.designH,a.sourceFit=plan.rect.w,plan.rect.h,1
  a.originalSize=options.size or a.defaultSize
  a.bodyOnlySize=options.bodyOnlySize==true or presenter.BodyOnlySize and presenter.BodyOnlySize(screen)
  a.fields=plan.fields or EMPTY
  a.drawLayout=(presenter==source or presenter==status) and a.layout or nil
  a.layout.plan=nil
  local metrics=R.ChromeInsets(plan,instance,1)
  a.titleHeight=metrics.titleHeight
  local opts=a.opts
  for k in pairs(opts) do opts[k]=nil end
  for k,v in pairs(options) do opts[k]=v end
  opts.size,opts.place,opts.menu=a.size,a.place,a.menu
  opts.fit,opts.grow,opts.panel=false,fit,false
  -- Tell tabs have an explicit close even though plain chat is not closable.
  opts.onClose=options.onClose and a.close or nil
  if (screen=="InventoryWindow" or opts.rollup) and metrics.minimize and base.SetRolled and opts.rollup~=false then
    opts.rollup=true
    a.titleHeight=metrics.top+metrics.bottom
  end
  opts.titleHeight=a.titleHeight
  opts.rollup=opts.rollup and a.titleHeight>0
  if presenter.Resize and opts.onResize then opts.onResize=a.resize end
  if a.fields.Style_Sizable==false then opts.resizable=nil end
  if opts.resizable then
    if a.grow and presenter.Grow and not opts.onResize then opts.grow=a.grow end
    a.minimum[1]=math.min(plan.rect.w,opts.resizable[1])
    a.minimum[2]=math.min(plan.rect.h,opts.resizable[2])
    opts.resizable=a.minimum
  end
  presentationPath(screen,"source")
  local previous=context.sourceManagedPanel
  context.sourceManagedPanel=true
  a.busy=true
  return finishSource(previous,a,pcall(managed,nativeWindow,screen,title,opts,a.authored))
end

local adaptedScopes,adaptedDepth={},0
local function newAdaptedScope()
  local a={rect={},outer={},frame={alpha=1,frameOnly=true},chrome={alpha=1}}
  function a.draw(x,y,w,h,s,...)
    local r=a.rect
    r.x,r.y,r.w,r.h,r.s=x,y,w,h,s
    if a.dialog then
      local outer=a.outer
      outer.x,outer.y=ui.GetWindowPos()
      outer.w,outer.h=ui.GetWindowSize()
      outer.s=s
      ui.PushClipRect(outer.x,outer.y,outer.x+outer.w,outer.y+outer.h,false)
      local ok,why=pcall(R.Chrome,instance,outer,a.frame)
      ui.PopClipRect()
      if not ok then error(why,0) end
    end
    R.Chrome(instance,r,a.chrome)
    if a.plan and R.Draw(a.screen,a.plan,instance,r) then return end
    if a.body then return a.body(x,y,w,h,s,...) end
  end
  return a
end
local function finishAdapted(a,ok,...)
  adaptedDepth=adaptedDepth-1
  a.body,a.plan=nil,nil
  if not ok then error((...),0) end
  return ...
end
local function bridge(original, kind)
  return function(screen, title, options, body)
    options = options or {}
    -- Placement and binding previews own their hit boxes, including bars
    -- which are hidden in play. Never turn an editor click into a live cast.
    if options.editorHandle then return managed(original,screen,title,options,body) end
    -- Keep a route back even if every source window has been hidden.
    if screen=="LayoutProfilesWindow" and context.layoutMenu and ownsBodies then
      local a=adapter(screen,options,nil,true)
      options.menu,a.busy=a.menu,true
      return finishModern(a,pcall(managed,original,screen,title,options,body))
    end
    local plan, appearance, why
    local hostShown=screen and API.windows.Shown(screen)
    local shown=screen and (options.shown==true or hostShown)
    if kind=="dialog" and options.shown~=nil then shown=options.shown end
    local key=screen and shown and body and not options.sourceOnly and setting and modernKey(screen)
    if key and setting(key)=="1" then
      presentationPath(screen,"modern")
      local a=adapter(screen,options,key,true)
      options.menu,a.busy=a.menu,true
      return finishModern(a,pcall(managed,original,screen,title,options,body))
    end
    if screen then R.TrackWindow(screen,shown,instance) end
    -- The base still records the visibility transition. There is no draw
    -- callback to decorate for an explicitly closed native window.
    if screen and not shown and (hostShown==false or kind=="dialog" and options.shown==false) then
      if context.paths[screen] then presentationPath(screen,"adapted") end
      return original(screen,title,options,body)
    end
    -- Keep lazy plans lazy: the base also claims its hidden windows, as before.
    if screen and shown then
      appearance = R.Resolve(screen, instance)
    end
    local presenter
    -- A plugin's xtarget.window(row), aa.window(details) and other body
    -- callbacks own their hit boxes even when they reuse a stock screen ID.
    if appearance and ownsBodies then
      if status and status.Handles(screen) then presenter=status
      elseif source.Handles(screen) then presenter=source
      elseif models and models.Handles(screen) then presenter=models end
      if presenter then
        local ok,reason=presenter.CanDraw(screen,appearance,instance)
        if not ok then presenter=nil;why=reason end
      end
      -- A typed presenter supplies its own compatibility checks. Audit the
      -- raw graph only when the generic renderer can actually be selected.
      if not (presenter and sourceChrome) and not preserve(screen) then
        local ok,reason=R.CanDraw(appearance,instance,screen)
        if ok then
          plan=appearance
          presenter=presenter or generic
        elseif not why then why=reason end
      end
    end
    if presenter and sourceChrome then
      return sourceWindow(screen,title,appearance,presenter,hostShown,options,body,key)
    end
    local opts = options
    if plan and plan.rect and plan.rect.w and plan.rect.h then
      opts = {}; for key,value in pairs(options) do opts[key]=value end
      opts.size = function() return math.max(32,plan.rect.w), math.max(24,plan.rect.h) end
      if opts.resizable then opts.resizable={math.min(plan.rect.w,opts.resizable[1]),math.min(plan.rect.h,opts.resizable[2])} end
    end
    presentationPath(screen or title,plan and "source" or "adapted",why)
    local art = appearance and appearance.art or EMPTY
    local selected = art.drawTemplate
    if not selected or selected=="" then selected=art.template end
    if selected=="" then selected=nil end
    adaptedDepth=adaptedDepth+1
    local a=adaptedScopes[adaptedDepth]
    if not a then a=newAdaptedScope();adaptedScopes[adaptedDepth]=a end
    a.screen,a.plan,a.body,a.dialog=screen,plan,body,kind=="dialog"
    a.chrome.template,a.frame.template=selected,selected
    a.chrome.backgroundOnly=a.dialog
    return finishAdapted(a,pcall(managed,original,screen,title,opts,a.draw))
  end
end
base.Window = bridge(base.Window,"window")
base.Dialog = bridge(base.Dialog,"dialog")
return base
