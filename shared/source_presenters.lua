-- Source geometry and host behavior are independent: these presenters supply the
-- five main window families without replacing their inherited registration lifecycle.
local context=dofile("lib/pack_context.lua")
local previous=rawget(_G,"hailstone_skin_presenters")
if previous and previous.context==context then return previous end
local API=hs.UI
local P={context=context,BorrowsDrawRects=true}
rawset(_G,"hailstone_skin_presenters",P)
local chats,toolsOpen,hotbars={},{},{}
local itemLayouts,itemLayoutScreens,itemSources={},{},setmetatable({},{__mode="k"})
local listed,lastName,lastAtSelect={},nil,false
local chatWindows={}
local memoFrame=rawget(ui,"MemoFrame") or ui.GetFrameCount
local frameShared=rawget(ui,"FrameShared")
local stateRevision=rawget(ui,"StateRevision")
local libraries={}
local measured=setmetatable({},{__mode="k"})
local repaired=setmetatable({},{__mode="k"})
local supplementalSlots=setmetatable({},{__mode="k"})
local admissionGraphs=setmetatable({},{__mode="k"})
local inventoryCoverage=setmetatable({},{__mode="k"})
local EMPTY={}
local activePlayer,playerPool=nil,{}
local slotView,slotViews=nil,{}
local useSourceVisibility={}
local function lib(name)
  if libraries[name]==nil then
    local ok,result=pcall(dofile,"lib/"..name..".lua")
    libraries[name]=ok and result or false
  end
  return libraries[name] or nil
end
local function call(module,member,...)
  local source=API[module];local fn=source and source[member]
  if type(fn)=="function" then return fn(...) end
  return nil
end
local function id(node) return tostring(node.name or node.item or "") end
local function family(screen)
  if screen=="InventoryWindow" or screen=="PlayerWindow" then return screen end
  if screen:match("^Chat%d+$") then return "ChatWindow" end
  if screen=="HotButtonWnd" or screen:match("^HotButtonWnd%d+$") then return "HotButtonWnd" end
  if screen=="ItemDisplayWindow" or screen:match("^ItemDisplayWindow#%d+$") then return "ItemDisplayWindow" end
end
local optionalInventoryLists={Merc_Slot_List="Mercenary inventory is unavailable.",Merc_Stance_List="Mercenary stances are unavailable here.",Mounts_MountList="Mount collection is unavailable.",
  Mounts_KeyRingList="Mount collection is unavailable."}
function P.Handles(screen) return type(screen)=="string" and family(screen)~=nil end
local function refreshSession()
  local state=call("session","GameState")
  local selecting=state==1 or state==2
  local name=call("character","Name");if name=="" then name=nil end
  if selecting and not lastAtSelect or name and lastName and name~=lastName then chats={};itemLayouts={};itemLayoutScreens={} end
  lastAtSelect=selecting
  if selecting then lastName=nil elseif name then lastName=name end
end
local function refreshChat()
  for screen in pairs(listed) do listed[screen]=nil end
  for _,window in ipairs(call("chat","Windows",chatWindows) or EMPTY) do listed["Chat"..window.slot]=window end
  for screen in pairs(chats) do if not listed[screen] then chats[screen]=nil end end
  return listed
end
-- The status callback runs maintenance even with all chat windows closed.
-- Carry the host reads into each chat window that uses the shared list,
-- without making Player, inventory or hotbars depend on incoming chat.
local sessionKey,chatKey={},{}
local lastSession,lastChat
function P.Frame(key)
  if key and key~="ChatWindow" and key~="ItemDisplayWindow" then return end
  if frameShared then
    frameShared(sessionKey,refreshSession)
    if key~="ItemDisplayWindow" then frameShared(chatKey,refreshChat) end
  else
    local frame=memoFrame()
    if frame~=lastSession then refreshSession();lastSession=frame end
    if key~="ItemDisplayWindow" and frame~=lastChat then refreshChat();lastChat=frame end
  end
end
local inventoryActions={IW_Destroy=true,IW_Tinting=true,IW_FacePick=true,IW_AltAdvBtn=true,IW_Skills=true,
  DoneButton=true,IW_DoneButton=true,AltCurr_DisplayMissingButton=true,AltCurr_CreateItemButton=true,
  AltCurr_ReclaimButton=true,IW_CharacterView=true,Hailstone_AutoInventory=true,ShroudProgressButton=true}
-- The source balance buttons own their captions. Modern uses separate child
-- IDs for the create/reclaim actions and their live enabled state.
local crystalActions={IW_GoodPoints="IW_CreateRadiant",IW_EvilPoints="IW_CreateEbon",
  IW_ReclaimButton="IW_ReclaimCrystals"}
local inventoryWindows={IW_Achievements="AchievementsWnd",IW_PlotItems="RealEstateItemsWnd",
  Hailstone_AdvancedInventory="InventoryManagerWnd"}
local function canUseCrystal(action)
  local _,available=call("windows","ChildState","InventoryWindow","IW_CrystalBalances")
  return available==true and call("windows","ChildState","InventoryWindow",action)==true
end
local playerActions={PlayerHP=true,PlayerMana=true,PlayerFatigue=true,PetHP=true,
  GroupRoleTank=true,GroupRoleAssist=true,GroupRolePuller=true}
local hotActions={HB_PageUpButton=true,HB_PageDownButton=true,HB_PageLeftButton=true,HB_PageRightButton=true}
local inventorySlots={}
for n=0,32 do
  inventorySlots[tostring(n)]=n
  inventorySlots["inventory/Equip "..n]=n
  if n>=23 then inventorySlots["inventory/General "..(n-23)]=n end
end
local function slot(node)
  local value=node.slot
  if type(value)=="number" then return value>=0 and value<=32 and value%1==0 and value or nil end
  if type(value)~="string" then return nil end
  local known=inventorySlots[value]
  if known~=nil then return known end
  local equip=value:match("^inventory/Equip (%d+)$")
  local bag=value:match("^inventory/General (%d+)$")
  local n=tonumber(equip or value:match("^%d+$"))
  if bag then n=tonumber(bag);n=n and n<=9 and 23+n or nil end
  return n and n>=0 and n<=32 and n%1==0 and n or nil
end
P.InventorySlot=slot
local function nativeAction(key,name)
  if key=="InventoryWindow" then return inventoryActions[name] or name:match("^IW_Money[0-3]$")~=nil end
  if key=="PlayerWindow" then return playerActions[name]==true end
  if key=="HotButtonWnd" then return hotActions[name] or name:match("^HB_Button%d+$")~=nil end
  if key=="ItemDisplayWindow" then
    return name=="IconButton" or name=="IDW_ModButton" or name=="Hailstone_EvolvingFinalResult" or name=="IDW_Appearance_Socket_Buy_Button"
      or name:match("^IDW_Socket_Slot_[1-6]_Item$")~=nil or name=="IDW_Appearance_Socket_Item"
  end
  return false
end
function P.Enabled(screen,node)
  local key=type(screen)=="string" and family(screen)
  if key=="PlayerWindow" and id(node)=="PW_CombatStateAnim" then return true end
  if key=="InventoryWindow" and node.type=="Button" then
    local name=id(node)
    local action=crystalActions[name]
    if action then return canUseCrystal(action) end
    local window=inventoryWindows[name]
    if window then return type(API.windows.Show)=="function" and call("windows","ChildState",window,"")~=nil end
  end
  if key and node.type=="Button" and not nativeAction(key,id(node)) then return false end
end
local function invalidateSlotVisibility()
  local slots=slotView
  while slots do
    slots.revision=slots.revision+1
    slots.covered=nil
    slots=slots.parent
  end
end
function P.Click(screen,node,phase,outside)
  if slotView then invalidateSlotVisibility() end
  if screen=="InventoryWindow" and node.type=="Button" then
    local name=id(node)
    local action,window=crystalActions[name],inventoryWindows[name]
    if action or window then
      if outside or phase and phase~="left" or not P.Enabled(screen,node) then return false end
      if action then return call("windows","ClickChild",screen,action,"left",false) end
      API.windows.Show(window,true)
      return true
    end
  end
  if screen=="PlayerWindow" then
    local view=activePlayer
    while view do
      view.revision=view.revision+1
      view=view.parent
    end
    if id(node)=="PW_CombatStateAnim" then return true end
  end
end
function P.CharacterGauge(kind)
  local view=activePlayer
  if not view or kind<0 or kind>255 or kind%1~=0 then return call("character","Gauge",kind) end
  local gauge=view.gauges[kind]
  if not gauge then gauge={};view.gauges[kind]=gauge end
  if gauge.revision~=view.revision then
    gauge[1],gauge[2],gauge[3],gauge[4],gauge[5],gauge[6]=call("character","Gauge",kind)
    gauge.revision=view.revision
  end
  return table.unpack(gauge,1,6)
end
local leftOnly={left=true,right=false}
local leftRight={left=true,right=true}
local mouseActions={left=true,right=true,phases=false}
local mousePhases={left=true,right=true,phases=true}
function P.Events(screen,node)
  local key,name=family(screen),id(node)
  if key=="InventoryWindow" and (crystalActions[name] or inventoryWindows[name]) then return leftOnly end
  if nativeAction(key,name) then
    if key=="PlayerWindow" then return name=="PlayerHP" and leftRight or leftOnly end
    return key=="ItemDisplayWindow" and mousePhases or mouseActions
  end
end
local required = {
  ChatWindow={{"chat","Windows"},{"chat","Text"},{"chat","Submit"},{"chat","TakeFocus"}},
  HotButtonWnd={{"hotbars","Info"},{"hotbars","Click"},{"cursor","PickUp"}},
  InventoryWindow={{"inventory","Item"},{"inventory","ClickSlot"},{"character","Label"}},
}
local needDefault={{"windows","ClickChild"},{"character","Gauge"}}
local supported={Screen=true,Page=true,LayoutBox=true,HorizontalLayoutBox=true,VerticalLayoutBox=true,
  TileLayoutBox=true,TemplateContainer=true,Label=true,Gauge=true,Button=true,InvSlot=true,HotButton=true,
  StaticAnimation=true,StaticTintedBlendAnimation=true,StaticFrame=true,StaticText=true,StaticHeader=true,
  STMLbox=true,Editbox=true,TabBox=true,Listbox=true}
-- Only an unsupported type, editor, tab or list can cause a live admission
-- check to fail. Retain those nodes and the ancestors that can hide them.
local function admissionGraph(node,depth)
  local kind=node.type
  local needed=depth>64 or not supported[kind] or kind=="TabBox" or kind=="Listbox" or kind=="Editbox"
  local children
  if depth<=64 then
    for _,child in ipairs(node.children or EMPTY)do
      local branch=admissionGraph(child,depth+1)
      if branch then
        children=children or {}
        children[#children+1]=branch
      end
    end
  end
  if needed or children then return {node=node,children=children} end
end
-- Some older bars have numbered Button/InvSlot/SpellGem stacks instead of
-- typed HotButton controls. Only normalize aliases on their own bar.
local function hotName(screen,node)
  local name=id(node)
  local bar,part=name:match("^HB(%d+)_(.+)$")
  if bar and tonumber(bar)==(tonumber(screen:match("(%d+)$")) or 1) and node.type~="HotButton" then
    if node.type=="Button" and (part:match("^Button%d+$") or hotActions["HB_"..part])
        or node.type=="InvSlot" and part:match("^InvSlot%d+$") and not slot(node)
        or node.type=="SpellGem" and part:match("^SpellGem%d+$")
        or node.type=="Label" and part=="CurrentPageLabel" then return "HB_"..part end
  end
  return name
end
local function checkSourceControl(screen,key,node,depth,branch)
  if key=="HotButtonWnd" and node.type=="SpellGem" and hotName(screen,node):match("^HB_SpellGem%d+$") and not tonumber(node.eqType) then return true end
  if depth>64 or not supported[node.type] then return false,"Source control adapter unavailable: "..tostring(node.type) end
  local children=node.children
  if (not children or #children==0) and node.type~="Editbox" and node.type~="TabBox" and node.type~="Listbox" then return true end
  if call("windows","ChildShown",screen,id(node))==false then return true end
  if key~="ChatWindow" and node.type=="Editbox" then return false,"Source text-entry adapter unavailable" end
  if node.type=="TabBox" then
    if key~="InventoryWindow" and key~="ItemDisplayWindow" and key~="HotButtonWnd" then return false,"Source tabs are not presentation-only" end
    if not API.windows.SetTabPage then return false,"Source tab service unavailable" end
  elseif node.type=="Listbox" then
    local name=id(node)
    if key~="InventoryWindow" then return false,"Source list adapter unavailable: "..name end
    if name=="AltCurr_PointList" then
      if not API.windows.ListClick or not API.windows.ListRow or type((call("windows","ListInfo",screen,name)))~="number" then
        return false,"Alternate-currency list unavailable"
      end
    elseif name~="EI_ItemList" and name~="ProgressionList" and not optionalInventoryLists[name] then return false,"Source list adapter unavailable: "..name end
  end
  for _,child in ipairs(branch and (branch.children or EMPTY) or children or EMPTY) do
    local ok,why=checkSourceControl(screen,key,branch and child.node or child,depth+1,branch and child)
    if not ok then return false,why end
  end
  return true
end
function P.CanDraw(screen,plan)
  local key=type(screen)=="string" and family(screen)
  if not key or type(plan)~="table" or plan.type~="Screen" then return false,"No source presenter" end
  local needs=required[key] or needDefault
  for _,need in ipairs(needs) do
    if not API[need[1]] or type(API[need[1]][need[2]])~="function" then
      return false,"Source presenter needs "..need[1].."."..need[2]
    end
  end
  if key=="ChatWindow" and (not lib("stml") or not lib("chatlinks")) then return false,"Chat text helpers unavailable" end
  if key=="InventoryWindow" and not lib("items") then return false,"Inventory gesture helper unavailable" end
  -- A packaged graph whose entire shape is accepted needs no visibility
  -- queries during compatibility checks. Controls still query live state.
  local root
  if plan._packColorsNormalized then
    root=admissionGraphs[plan]
    if root==nil then root=admissionGraph(plan,0) or false;admissionGraphs[plan]=root end
    if not root then return true end
  end
  return checkSourceControl(screen,key,plan,0,root)
end
local function walk(node,fn)
  fn(node)
  for _,child in ipairs(node.children or {}) do walk(child,fn) end
end
local function slotIdentity(key,node,screen)
  if key=="InventoryWindow" and node.type=="InvSlot" then return slot(node) end
  if key=="HotButtonWnd" and node.type=="HotButton" then
    local record=hotbars[screen]
    local cached=record and record.slotIds[node]
    if cached~=nil then return cached or nil end
    -- Legacy names such as HB1_Button1 still address the same native slot.
    -- Use the renderer's mapping so coverage and clicks agree.
    local bar,button=lib("pack_bindings").HotTarget(screen,node)
    return bar==screen and tonumber(button:match("%d+$")) or nil
  end
  if key=="ItemDisplayWindow" and (node.type=="Button"or node.type=="InvSlot") then
    local name=id(node)
    if name:match("^IDW_Socket_Slot_[1-6]_Item$") or name=="IDW_Appearance_Socket_Item"then return name end
  end
end
local function referenceSize(plan,instance,R,inset)
  local base=measured[plan]or plan.rect or EMPTY
  inset=inset or R and R.ChromeInsets and R.ChromeInsets(plan,instance,1)
  return math.max(1,(base.w or 320)-(inset and inset.left+inset.right or 0)),
    math.max(1,(base.h or 200)-(inset and inset.top+inset.bottom or 0))
end
local function indexSlots(root,hotIds)
  local nodes,templates,first={},{}
  local projected,depends={},{}
  local dividers=false
  local function watch(node)
    if not depends[node] then depends[node]=true;nodes[#nodes+1]=node end
  end
  local function visit(node)
    local fields=node.fields or EMPTY
    local linear=node.type=="HorizontalLayoutBox" or node.type=="VerticalLayoutBox"
    local flow=linear or node.type=="TileLayoutBox" or type(fields.Layout)=="string" and fields.Layout~=""
    local n
    if hotIds then n=hotIds[node] or nil
    elseif node.type=="InvSlot" then n=slot(node) end
    local coversSlot=n~=nil
    if coversSlot then
      first=first or node
      templates[n]=templates[n] or node
    end
    for _,child in ipairs(node.children or EMPTY)do
      if visit(child) then coversSlot=true end
    end
    if coversSlot then
      projected[node]=true
      if node~=root then watch(node) end
      -- A flow sibling moves a slot when it hides, even if it is only
      -- decoration. Concrete dividers may move slots without a visibility
      -- change; keep measuring those layouts as the player drags.
      if linear and fields.Style_Dividers~=false then dividers=true end
      if flow then for _,child in ipairs(node.children or EMPTY)do watch(child) end end
    end
    return coversSlot
  end
  visit(root)
  return {nodes=not dividers and nodes or nil,projected=projected,templates=templates,first=first,shown={}}
end

-- Coverage only depends on these live visibility values and the client
-- bounds. A changed input triggers the normal renderer reachability audit.
local function checkVisibility(record,screen,bindings)
  local changed=false
  for _,node in ipairs(record.nodes)do
    local visible=bindings.Shown(screen,node)
    if record.shown[node]~=visible then changed=true;record.shown[node]=visible end
  end
  return changed
end
local function coverageMatches(record,screen,instance,R,width,height)
  local cached=record.result
  local matches=cached and cached.instance==instance and cached.renderer==R
    and cached.visit==(R and R.VisitChildren) and cached.w==width and cached.h==height
  local bindings=lib("pack_bindings")
  if not bindings then return false end
  local previous,owner=bindings.PushPresenter(screen)
  local ok,changed=pcall(checkVisibility,record,screen,bindings)
  bindings.PopPresenter(previous,owner)
  if not ok then record.result=nil;error(changed,0) end
  if changed then matches=false end
  if not matches then record.result=nil end
  return matches
end
local noExtras={}
local function missing(screen,plan,instance,R,inset)
  local key=family(screen)
  if key~="InventoryWindow" and key~="HotButtonWnd" and key~="ItemDisplayWindow" then return noExtras end
  local width,height=referenceSize(plan,instance,R,inset)
  local bar=key=="HotButtonWnd" and hotbars[screen]
  local coverage=bar and bar.plan==plan and bar.coverage
  if key=="InventoryWindow" and plan._packColorsNormalized and R and R.VisitChildren then
    coverage=inventoryCoverage[plan]
    if not coverage then
      coverage=indexSlots(plan)
      inventoryCoverage[plan]=coverage
    end
  end
  if coverage and coverage.nodes and coverageMatches(coverage,screen,instance,R,width,height) then
    return coverage.result.absent,coverage.first,coverage.templates,width,coverage
  end
  local base={x=0,y=0,w=width,h=height,s=1}
  local seen,template,templates,pageOf,placed,prototypes={},nil,{},{},{},{}
  local function indexSlot(node)
    local n=slotIdentity(key,node,screen)
    if n~=nil then
      template=template or node
      templates[n]=templates[n]or node
    end
    return n
  end
  local function index(node,page,parent,inFlow)
    if node.type=="Page"then page=node end
    pageOf[node]=page or false
    local at=parent
    if node~=plan then
      if R and R.Geometry then at=R.Geometry(node,parent)
      else local r=node.rect or {};at={x=parent.x+(r.x or 0),y=parent.y+(r.y or 0),w=r.w or 0,h=r.h or 0,s=1}end
    end
    local n=indexSlot(node)
    if n~=nil and not inFlow and at.w>0 and at.h>0 then
      prototypes[#prototypes+1]={key=n,box=at,page=pageOf[node]}
    end
    local f=node.fields or {}
    local flow=inFlow or node.type=="TileLayoutBox"or node.type=="HorizontalLayoutBox"or node.type=="VerticalLayoutBox"
      or type(f.Layout)=="string"and f.Layout~=""
    for _,child in ipairs(node.children or{})do index(child,page,at,flow)end
  end
  if key=="ItemDisplayWindow"then index(plan,nil,base,false)
  elseif coverage then template,templates=coverage.first,coverage.templates
  else walk(plan,indexSlot)end
  if R and R.VisitChildren then
    R.VisitChildren(screen,plan,instance,base,function(node,at,visible)
      local n=slotIdentity(key,node,screen)
      if n~=nil then
        seen[n]=true
        if key=="ItemDisplayWindow"then placed[#placed+1]={key=n,box=visible or at,page=pageOf[node]}end
      end
    end,{allPages=true,nodesOnly=key~="ItemDisplayWindow",nodes=coverage and coverage.projected})
  else walk(plan,function(node)local n=slotIdentity(key,node,screen);if n~=nil then seen[n]=true end end)end
  -- Some source files provide socket prototypes at one shared origin; native
  -- code originally positioned them. Separate live sockets must never share
  -- an input target. Keep distinct selectable pages independent.
  local function overlaps(records)
  for a=1,#records do for b=a+1,#records do
    local one,two=records[a],records[b]
    if one.key~=two.key and one.page==two.page then
      local p,q=one.box,two.box
      local overlap=math.max(0,math.min(p.x+p.w,q.x+q.w)-math.max(p.x,q.x))
        *math.max(0,math.min(p.y+p.h,q.y+q.h)-math.max(p.y,q.y))
      if overlap>math.min(p.w*p.h,q.w*q.h)*.5 then seen[one.key],seen[two.key]=nil,nil end
    end
  end end
  end
  overlaps(placed)
  -- Classify the authored prototype group even when only one host socket is
  -- currently shown. Hidden sibling prototypes do not become live controls.
  overlaps(prototypes)
  local out={}
  if key=="InventoryWindow" then for n=0,32 do if not seen[n] then out[#out+1]=n end end
  elseif key=="HotButtonWnd" then for n=1,12 do if not seen[n] then out[#out+1]=n end end
  elseif key=="ItemDisplayWindow" then
    for n=1,7 do
      local name=n==7 and "IDW_Appearance_Socket_Item"or "IDW_Socket_Slot_"..n.."_Item"
      if call("windows","ChildShown",screen,name)==true and not seen[name]then out[#out+1]=name end
    end
  end
  if coverage and coverage.nodes then
    coverage.result={instance=instance,renderer=R,visit=R and R.VisitChildren,w=base.w,h=base.h,absent=out}
  end
  return out,template,templates,base.w
end
local function slotsForDraw(screen,plan,instance,R,layout)
  if layout and layout.plan==plan and layout.frame==memoFrame() then
    layout.plan=nil
    -- Size and Draw belong to one HUD callback. Reuse the stable coverage
    -- probes only within it, without input, an action, or a replaced reader.
    -- A repaired plan has different nodes and must read its own visibility.
    local coverage=layout.coverage
    layout.coverage=nil
    if coverage and slotView and slotView.cache and slotView.screen==screen
        and coverage.result==layout.result and API.windows and layout.reader==API.windows.ChildShown
        and type(layout.revision)=="number" and layout.revision==stateRevision() then
      slotView.covered=coverage.shown
    end
    return layout.absent,layout.template,layout.templates,layout.width
  end
  return missing(screen,plan,instance,R)
end
local function extrasHeight(absent,template,clientWidth)
  if #absent==0 then return 0 end
  local size=math.max(24,math.min(48,tonumber((template and template.rect or {}).h) or 40))
  local per=math.max(1,math.floor(clientWidth/(size+4)))
  return math.ceil(#absent/per)*(size+4)+4
end
local function tabsHeight(screen)
  local window=listed[screen]
  return window and #(window.tabs or {})>1 and 24 or 0
end
local function transferHeight(screen)
  return family(screen)=="ItemDisplayWindow" and call("evolving","CanTransferDisplayed",screen) and 28 or 0
end
local function copy(value)
  if type(value)~="table" then return value end
  local out={};for k,v in pairs(value) do out[k]=copy(v) end
  local meta=getmetatable(value);if type(meta)=="table"then setmetatable(out,meta)end
  return out
end
-- The supplied Default, Vert and WoW captures share a runtime extension
-- absent from their 428 x 500 XML. Only the two bottom rows move down 25
-- design pixels. Use Modern's searchable inventory for the extra button.
-- Leave the loaded plan intact for older hosts and other inventory layouts.
local inventoryFooter=setmetatable({},{__mode="k"})
local footerSkins={default=true,["vert-stock"]=true,["wow-stock"]=true}
local footerActions={IW_Skills=true,IW_AltAdvBtn=true,IW_DoneButton=true,IW_Destroy=true,
  IW_FacePick=true,IW_Tinting=true,IW_PlotItems=true}
local function inventoryPlan(plan,instance,R)
  if not plan._packColorsNormalized or not footerSkins[(instance.profile or EMPTY).id]
      or not plan.rect or plan.rect.w~=428 or plan.rect.h~=500 then return plan end
  local cached=inventoryFooter[plan]
  if cached~=nil then return cached or plan end
  inventoryFooter[plan]=false
  if type(API.windows.Show)~="function" or call("windows","ChildState","InventoryManagerWnd","")==nil then return plan end
  local tabs=(plan.children or EMPTY)[1]
  local page=tabs and (tabs.children or EMPTY)[1]
  if not page or id(tabs)~="IW_Subwindows" then return plan end
  local function branch(n)
    local result={}
    for k,v in pairs(n)do result[k]=v end
    result.children={table.unpack(n.children)}
    return result
  end
  local body=branch(page)
  local done
  for i,node in ipairs(body.children)do
    local name=node.item or id(node) -- the screen ID of IW_DoneButton is DoneButton
    if name=="IW_FindItem" or name=="Hailstone_AdvancedInventory" then return plan end
    if footerActions[name] and node.type=="Button" then
      local moved=copy(node)
      moved.rect.y=moved.rect.y+25
      body.children[i]=moved
      if name=="IW_DoneButton" then done=moved end
    end
  end
  if not done then return plan end
  local search=copy(done)
  search.name,search.item,search.text="Hailstone_AdvancedInventory","Hailstone_AdvancedInventory","Find Item"
  search.rect.x,search.rect.w=done.rect.x+done.rect.w+1,84
  search.fields.TooltipReference="Search carried, equipped and banked items in Advanced Inventory"
  body.children[#body.children+1]=search
  local result=branch(plan)
  result.children[1]=branch(tabs)
  result.children[1].children[1]=body
  result.rect=copy(plan.rect)
  result.rect.h=result.rect.h+25
  if R and R.RetainLayout then R.RetainLayout(result) end
  if instance.chromeMetrics then instance.chromeMetrics[result]={} end
  inventoryFooter[plan]=result
  return result
end
local function itemSource(plan)
  if type(plan)~="table"then return end
  local saved=itemSources[plan];if saved then return saved end
  local nodes,descriptionPage,tab={}
  local function index(node,page,owner)
    if node.type=="Page"then page=node end
    if node.type=="TabBox"then owner=node end
    nodes[id(node)]=node
    if id(node)=="ItemDescription"then descriptionPage,tab=page,owner end
    for _,child in ipairs(node.children or{})do index(child,page,owner)end
  end
  index(plan)
  if not nodes.IconButton or not nodes.IDW_ItemInfo1 or not nodes.ItemDescription or not descriptionPage then return end
  local fonts,seen={},{}
  for _,node in pairs(nodes)do
    local font=node.font or 3
    if not seen[font]then seen[font]=true;fonts[#fonts+1]=node end
  end
  saved={nodes=nodes,page=descriptionPage,tab=tab,fonts=fonts};itemSources[plan]=saved;return saved
end
local function itemPlain(value)
  return tostring(value or""):gsub("\r",""):gsub("<[Bb][Rr]%s*/?>","\n"):gsub("</?[Pp]>","\n"):gsub("<[^>]*>","")
    :gsub("&nbsp;"," "):gsub("&lt;","<"):gsub("&gt;",">"):gsub("&quot;",'"'):gsub("&apos;","'"):gsub("&amp;","&")
end
local function itemMeasure(R,instance,node,value,s)
  local w,h
  if R and R.MeasureText then w,h=R.MeasureText(instance,node,value)
  else w,h=ui.CalcTextSize(value)end
  return math.max(0,tonumber(w)or 0)/s,math.max(1,tonumber(h)or 12)/s
end
local function itemWrap(R,instance,node,value,width,s)
  value=tostring(value or"");width=math.max(1,width)
  local lines={}
  local function append(word,line)
    local candidate=line==""and word or line.." "..word
    if itemMeasure(R,instance,node,candidate,s)<=width then return candidate end
    if line~=""then lines[#lines+1]=line end
    local part=""
    for character in word:gmatch(".[\128-\191]*")do
      if part~=""and itemMeasure(R,instance,node,part..character,s)>width then lines[#lines+1]=part;part=""end
      part=part..character
    end
    return part
  end
  for paragraph in (value.."\n"):gmatch("(.-)\n")do
    local line=""
    for word in paragraph:gmatch("%S+")do line=append(word,line)end
    lines[#lines+1]=line
  end
  local _,lineHeight=itemMeasure(R,instance,node,"Ag",s)
  return table.concat(lines,"\n"),math.max(1,#lines)*lineHeight,math.max(1,#lines)
end
local function itemAbsolute(node,x,y,w,h)
  node.rect={x=x,y=y,w=math.max(1,w),h=math.max(1,h)}
  node.anchors={explicit={left=false,right=false,top=false,bottom=false}}
  node.fields=copy(node.fields or{})
  for _,name in ipairs({"LeftAnchorOffset","RightAnchorOffset","TopAnchorOffset","BottomAnchorOffset",
    "LeftAnchorToLeft","RightAnchorToLeft","TopAnchorToTop","BottomAnchorToTop","Layout"})do node.fields[name]=nil end
  return node
end

local playerPanels = {
  ["drakah-pers-adeptus-stock"] = {height = 22},
  ["nemesis-stock"] = {height = 48, move = {PlayerHP = true, PlayerMana = true, PetHP = true}},
}
local preparedPlayers = setmetatable({}, {__mode = "k"})
local playerRowNames = {"PlayerHP", "PlayerMana", "PetHP"}

local function playerPanel(screen, instance)
  local profile = instance and instance.profile
  if screen == "PlayerWindow" and profile then return playerPanels[tostring(profile.id):lower()] end
end

local function playerBody(plan, panel)
  local saved = preparedPlayers[plan]
  if saved then return saved end

  local body, gauges = copy(plan), {}
  local function prepare(parent)
    local children = {}
    for _, node in ipairs(parent.children or {}) do
      local name = id(node)
      if node.type == "Gauge" and panel.move and panel.move[name] then
        gauges[name] = node
      else
        if node.type == "Gauge" and name == "PlayerHP" then
          -- The legacy name rectangle extends above the window. Keep the bar
          -- and its hit target at the authored track inside the body.
          local rect, fields = node.rect, node.fields or {}
          local offset = tonumber(fields.GaugeOffsetY) or 0
          itemAbsolute(node, rect.x, rect.y + offset, rect.w, rect.h - offset)
          node.fields.GaugeOffsetY = 0
          node.sourceGaugeCaption = ""
        end
        prepare(node)
        children[#children + 1] = node
      end
    end
    parent.children = children
  end
  prepare(body)
  saved = {body = body, gauges = gauges, caption = {type = "Label", name = "Hailstone_SelfName",
    font = gauges.PlayerHP and gauges.PlayerHP.font or 3, fields = {Style_HCenter = true, Style_VCenter = true}}}
  preparedPlayers[plan] = saved
  return saved
end

local function playerRows(screen, saved, inset, width, header, scale)
  local mask, y = 0, 20 * scale
  for i, key in ipairs(playerRowNames) do
    if saved.gauges[key] and call("windows", "ChildShown", screen, key) ~= false and y + 7 * scale <= header then
      mask = mask | (1 << i)
      y = y + 9 * scale
    end
  end
  local layout = saved.rows
  if layout and layout.mask == mask and layout.inset == inset and layout.width == width then return layout end
  layout = {mask = mask, inset = inset, width = width, children = {}}
  for i, key in ipairs(playerRowNames) do
    if mask & (1 << i) ~= 0 then
      local row = itemAbsolute(copy(saved.gauges[key]), inset, 20 + #layout.children * 9, width, 7)
      row.fields.GaugeOffsetX, row.fields.GaugeOffsetY = 0, 0
      row.sourceGaugeCaption = ""
      layout.children[#layout.children + 1] = row
    end
  end
  saved.rows = layout
  return layout
end

local function drawPlayer(screen, plan, instance, box, R, panel)
  local saved = playerBody(plan, panel)
  -- These two skins move controls into a separate header. Their edited body
  -- becomes immutable only after playerBody has finished moving the gauges.
  local retain = plan._packColorsNormalized and R.RetainLayout
  if retain and saved.retain ~= retain then
    retain(saved.body)
    saved.retain = retain
  end
  local scratch = activePlayer.panel
  if not scratch then
    scratch = {card = {}, title = {}, body = {}, options = {}, tint = {1, 1, 1, 1}}
    activePlayer.panel = scratch
  end
  local scale = box.s or 1
  local header = math.min(panel.height * scale, math.max(0, box.h - scale))
  local inset = math.min(4 * scale, box.w / 8)
  local card = scratch.card
  card.x, card.y, card.w, card.h, card.s = box.x + inset, box.y, box.w - inset * 2, header, scale
  local fraction, gaugeName, raw, r, g, b = P.CharacterGauge(1)
  local name = call("character", "Name")
  if not name or name == "" then name = gaugeName or "" end
  if header > 0 then
    local tint
    if r then
      tint = scratch.tint
      tint[1], tint[2], tint[3] = r, g, b
    end
    R.PaintHealthBox(instance, card, (raw == nil or raw >= 0) and fraction or nil, tint)
    local title, options = scratch.title, scratch.options
    title.x, title.y, title.w, title.h, title.s = card.x + inset, card.y, card.w - inset * 2, math.min(20 * scale, header), scale
    options.caption, options.tint = name:match("^[^\r\n]*"), instance.palette.text
    ui.PushClipRect(title.x, title.y, title.x + title.w, title.y + title.h, true)
    local ok, errorText = pcall(R.PaintControl, screen, saved.caption, title, instance, options)
    ui.PopClipRect()
    options.caption, options.tint = nil, nil
    if not ok then error(errorText, 0) end
    if panel.move then
      local rows = playerRows(screen, saved, inset / scale, title.w / scale, header, scale)
      if retain and rows.retain ~= retain then
        retain(rows)
        rows.retain = retain
      end
      R.DrawChildren(screen, rows, instance, card, P)
    end
  end
  local body = scratch.body
  body.x, body.y, body.w, body.h, body.s = box.x, box.y + header, box.w, math.max(1, box.h - header), scale
  return R.Draw(screen, saved.body, instance, body, P)
end
local function managedItemNode(name)
  return name=="IconButton"or name=="ItemDescription"or name=="IDW_ModButton"or name=="IDW_ModButtonLabel"
    or name=="Hailstone_EvolvingFinalResult"or name:match("^IDW_ItemInfo%d+$")or name:match("^IDW_Row%d+Col%d+[A-Za-z]+$")
    or name:match("^IDW_Heroic%d+$")or name:match("^IDW_Socket_Slot_[1-6]_Screen$")or name=="IDW_Appearance_Socket_Screen"
    or name:match("^IDW_ClassTitle%d*$")or name:match("^IDW_RaceTitle%d*$")or name=="IDW_DeityTitle"
    or name=="IDW_CollectedLabel"or name=="IDW_ConvertButton"or name=="IDW_ConvertButtonLabel"
end
-- These source nodes are runtime-positioned prototypes: the original item
-- builder placed info lines, shared stat/value boxes and socket rows after it
-- knew the item. Reconstruct that responsibility using the selected skin's
-- fonts, icon size, margins, column proportions and control artwork.
local itemInfoIds,itemStatIds,itemHeroicIds={},{},{}
for n=1,13 do itemInfoIds[n]="IDW_ItemInfo"..n;itemHeroicIds[n]="IDW_Heroic"..n end
for row=1,26 do
  itemStatIds[row]={}
  for col=1,3 do
    local prefix="IDW_Row"..row.."Col"..col
    itemStatIds[row][col]={label=prefix.."Stat",value=prefix.."Value"}
  end
end
local function liveItemText(screen,name,allowHidden)
  if not allowHidden and call("windows","ChildShown",screen,name)==false then return "" end
  return tostring(call("windows","Text",screen,name) or "")
end
local function itemText(screen,name,inputs,allowHidden)
  local value=liveItemText(screen,name,allowHidden)
  inputs[#inputs+1]={allowHidden and "description" or "text",name,value}
  return value
end
local function itemPosition(screen,name,inputs,wide)
  local x,y,w=call("windows","ChildRect",screen,name)
  inputs[#inputs+1]={wide and "rect" or "point",name,x,y,w}
  return x,y,w
end
local function itemVisibility(screen,name,inputs)
  local shown=call("windows","ChildShown",screen,name)
  inputs[#inputs+1]={"shown",name,shown}
  return shown
end
local function sameItemLayout(screen,instance,R,scale,inputs)
  -- Replay only the live reads that shaped this layout, in their original
  -- order. A hidden stat or socket stops the check before any child reads.
  for _,input in ipairs(inputs)do
    local kind,name=input[1],input[2]
    if kind=="text" or kind=="description" then
      if liveItemText(screen,name,kind=="description")~=input[3] then return false end
    elseif kind=="shown" then
      if call("windows","ChildShown",screen,name)~=input[3] then return false end
    elseif kind=="font" then
      local w,h=itemMeasure(R,instance,name,"Wg",scale)
      if w~=input[3] or h~=input[4] then return false end
    else
      local x,y,w=call("windows","ChildRect",screen,name)
      if x~=input[3] or y~=input[4] or kind=="rect" and w~=input[5] then return false end
    end
  end
  return true
end
function P.ItemLayout(screen,plan,instance,R,width,height,s)
  if type(screen)~="string"or family(screen)~="ItemDisplayWindow"or not API.windows or type(API.windows.Text)~="function"then return plan end
  local source=itemSource(plan);if not source then return plan end
  s=math.max(.01,tonumber(s)or 1);width=math.max(1,tonumber(width)or 400);height=math.max(1,tonumber(height)or 200)
  local face=call("settings","Option","font_face")
  local cache=itemLayouts[screen]
  if not cache or cache.source~=plan or cache.instance~=instance then
    cache={source=plan,instance=instance,entries={}};itemLayouts[screen]=cache
  end
  if itemLayoutScreens[1]~=screen then
    for index,name in ipairs(itemLayoutScreens)do if name==screen then table.remove(itemLayoutScreens,index);break end end
    table.insert(itemLayoutScreens,1,screen)
    if #itemLayoutScreens>12 then itemLayouts[table.remove(itemLayoutScreens)]=nil end
  end
  for index,entry in ipairs(cache.entries)do
    if entry.width==width and entry.viewportHeight==height and entry.scale==s and entry.face==face
      and entry.geometry==(R and R.Geometry) and entry.measure==(R and R.MeasureText)
      and sameItemLayout(screen,instance,R,s,entry.inputs) then
      if index>1 then table.remove(cache.entries,index);table.insert(cache.entries,1,entry) end
      return entry.plan,entry.height
    end
  end
  local inputs={}
  local infos,cells,heroics,sockets={},{},{},{}
  for _,name in ipairs(itemInfoIds)do
    local text=itemText(screen,name,inputs)
    if text~=""then infos[#infos+1]={name=name,text=text}end
  end
  for row,ids in ipairs(itemStatIds)do
    cells[row]=EMPTY
    for col,names in ipairs(ids)do
      local text=itemText(screen,names.label,inputs)
      if text~=""then
        if cells[row]==EMPTY then cells[row]={} end
        local value=itemText(screen,names.value,inputs)
        local x,y,w=itemPosition(screen,names.label,inputs,true)
        cells[row][col]={label=names.label,value=names.value,text=text,valueText=value,x=x,y=y,w=w}
      end
    end
  end
  for _,name in ipairs(itemHeroicIds)do
    local text=itemText(screen,name,inputs)
    if text~=""then
      local x,y=itemPosition(screen,name,inputs,false)
      local owner,distance
      if x and y then for row=1,26 do for col=1,3 do local cell=cells[row][col]
        if cell and cell.x and cell.y and math.abs(y-cell.y)<1 then
          local delta=math.abs(x-cell.x-(cell.w or 0))
          if not distance or delta<distance then owner,distance=cell,delta end
        end
      end end end
      local entry={name=name,text=text};heroics[#heroics+1]=entry
      if owner then owner.heroic=entry;entry.assigned=true end
    end
  end
  for n=1,7 do
    local prefix=n==7 and"IDW_Appearance_Socket"or"IDW_Socket_Slot_"..n
    local screenShown=itemVisibility(screen,prefix.."_Screen",inputs)
    -- The screen is authoritative. An item child may retain its default shown
    -- state while its parent socket screen is hidden by the live model.
    if screenShown==true or screenShown==nil and itemVisibility(screen,prefix.."_Item",inputs)==true then
      local description=itemText(screen,prefix.."_Description",inputs,true)
      local buy=n==7 and itemVisibility(screen,prefix.."_Buy_Button",inputs)==true
      local buyText=buy and itemText(screen,prefix.."_Buy_Button",inputs)or""
      sockets[#sockets+1]={prefix=prefix,text=description,appearance=n==7,buy=buy,buyText=buyText}
    end
  end
  local modifier=itemText(screen,"IDW_ModButtonLabel",inputs)
  local final=itemText(screen,"Hailstone_EvolvingFinalResult",inputs)
  for _,node in ipairs(source.fonts)do
    local fw,fh=itemMeasure(R,instance,node,"Wg",s)
    inputs[#inputs+1]={"font",node,fw,fh}
  end
  local prepared=copy(plan);local nodes={};walk(prepared,function(node)nodes[id(node)]=node end)
  local page=nodes[id(source.page)];local tab=source.tab and nodes[id(source.tab)]
  local function prune(node)
    local children={}
    for _,child in ipairs(node.children or{})do
      if not managedItemNode(id(child))then prune(child);children[#children+1]=child end
    end
    node.children=children
  end
  prune(page)
  local function take(name,fallback,kind)
    local node=nodes[name]or copy(fallback or source.nodes.IDW_ItemInfo1)
    node.name=name;node.item=name;node.children={};node.sourceReplaced=nil
    if kind then node.type=kind end
    return node
  end
  local tabBox=tab and R and R.Geometry and R.Geometry(source.tab,{x=0,y=0,w=width,h=height,s=1})or{x=0,y=0}
  local left,top=math.max(0,tabBox.x or 0),math.max(0,tabBox.y or 0)
  left=math.min(left,math.max(0,(width-1)/2))
  local pageWidth=math.max(1,width-2*left)
  local tabHeight=tab and tonumber((tab.fields or{}).TabHeight)or 22
  local sourceIcon=source.nodes.IconButton
  local icon=R and R.Geometry and R.Geometry(sourceIcon,{x=0,y=0,w=pageWidth,h=height,s=1})or sourceIcon.rect or{}
  local first=source.nodes.IDW_ItemInfo1
  local margin=math.max(0,math.min(10,tonumber((source.nodes.IDW_Row1Col1Stat or first).rect.x)or 10,pageWidth/8))
  local gap=math.max(2,math.min(4,(tonumber((first.rect or{}).h)or 20)/5))
  local iconX=math.min(math.max(margin,icon.x or margin),math.max(0,pageWidth-1))
  local iconSize=math.max(1,math.min(math.max(20,math.min(icon.w or 44,icon.h or 44)),pageWidth-iconX-margin))
  local headerY=math.max(0,(first.rect or{}).y or 0)
  local iconY=math.max(headerY,icon.y or headerY)
  local textX=math.max(iconX+iconSize+gap,(first.rect or{}).x or 60)
  if pageWidth-margin-textX<40 then textX=margin;headerY=iconY+iconSize+gap end
  local textWidth=math.max(1,pageWidth-margin-textX)
  local iconNode=take("IconButton",sourceIcon,"Button")
  page.children[#page.children+1]=itemAbsolute(iconNode,iconX,iconY,iconSize,iconSize)
  local y=headerY
  local function label(name,value,x,atY,w,fallback)
    local node=take(name,fallback,"Label")
    local wrapped,h=itemWrap(R,instance,node,value,w,s)
    node.sourceItemText=wrapped;itemAbsolute(node,x,atY,w,h)
    page.children[#page.children+1]=node;return h,node
  end
  for _,entry in ipairs(infos)do
    local h=label(entry.name,entry.text,textX,y,textWidth,first);y=y+h+gap
  end
  y=math.max(y,iconY+iconSize)+gap
  local available=math.max(1,pageWidth-2*margin)
  local per=math.max(1,math.min(3,math.floor(available/100)))
  local columnGap
  for col=1,2 do
    local one,two=source.nodes["IDW_Row1Col"..col.."Stat"],source.nodes["IDW_Row1Col"..(col+1).."Stat"]
    if one and two then
      local authored=(two.rect.x or 0)-(one.rect.x or 0)-(one.rect.w or 0)
      if authored>0 then columnGap=math.min(columnGap or authored,authored)end
    end
  end
  columnGap=math.max(gap,math.min(columnGap or gap,math.max(gap,(available-per*85)/math.max(1,per-1))))
  for band=1,3,per do
    local last=math.min(3,band+per-1);local columns,total={},0
    for col=band,last do
      local sourceStat=source.nodes["IDW_Row1Col"..col.."Stat"]or first
      local weight=math.max(1,tonumber((sourceStat.rect or{}).w)or 100)
      columns[col]={weight=weight};total=total+weight
    end
    local hasBand=false;for row=1,26 do for col=band,last do if cells[row][col]then hasBand=true end end end
    if hasBand then
      local lastRow
      for row=1,26 do
        local any=false;for col=band,last do if cells[row][col]then any=true end end
        if any then
          if lastRow and row>lastRow+1 then y=y+gap*2 end
          local rowHeight,x=0,margin
          for col=band,last do
            local columnWidth=(available-columnGap*(last-band))*columns[col].weight/total
            local cell=cells[row][col]
            if cell then
              local stat=source.nodes[cell.label]or first
              local valueNode=source.nodes[cell.value]or stat
              local heroic=cell.heroic
              local heroicWidth=heroic and math.min(columnWidth*.3,math.max(14,itemMeasure(R,instance,source.nodes[heroic.name]or stat,heroic.text,s)))or 0
              local valueWidth=math.min(columnWidth*.45,math.max(22,itemMeasure(R,instance,valueNode,cell.valueText,s)))
              if columnWidth<85 then
                local h=label(cell.label,cell.text,x,y,columnWidth,stat)
                local vh=label(cell.value,cell.valueText,x,y+h+gap,math.max(1,columnWidth-heroicWidth-gap),valueNode)
                local hh=heroic and label(heroic.name,heroic.text,x+columnWidth-heroicWidth,y+h+gap,heroicWidth,stat)or 0
                rowHeight=math.max(rowHeight,h+gap+math.max(vh,hh))
              else
                local labelWidth=math.max(1,columnWidth-valueWidth-heroicWidth-gap*(heroic and 2 or 1))
                local h=label(cell.label,cell.text,x,y,labelWidth,stat)
                local vh=label(cell.value,cell.valueText,x+labelWidth+gap,y,valueWidth,valueNode)
                local hh=heroic and label(heroic.name,heroic.text,x+columnWidth-heroicWidth,y,heroicWidth,stat)or 0
                rowHeight=math.max(rowHeight,h,vh,hh)
              end
            end
            x=x+columnWidth+columnGap
          end
          y=y+rowHeight+gap;lastRow=row
        end
      end
      y=y+gap
    end
  end
  for _,entry in ipairs(heroics)do if not entry.assigned then y=y+label(entry.name,entry.text,margin,y,available,first)+gap end end
  if modifier~=""then
    local button=take("IDW_ModButton",{type="Button",font=first.font,fields={}},"Button")
    local size=math.max(12,math.min(20,(button.rect or{}).h or 15))
    page.children[#page.children+1]=itemAbsolute(button,margin,y,size,size)
    local h=label("IDW_ModButtonLabel",modifier,margin+size+gap,y,math.max(1,available-size-gap),first)
    y=y+math.max(size,h)+gap*2
  end
  for _,entry in ipairs(sockets)do
    local prefix=entry.prefix
    local group=take(prefix.."_Screen",{type="Screen",font=first.font,fields={}},"Screen")
    local button=take(prefix.."_Item",source.nodes.IDW_Socket_Slot_1_Item or sourceIcon,"Button")
    local details=take(prefix.."_Description",source.nodes.IDW_Socket_Slot_1_Description or source.nodes.ItemDescription,"STMLbox")
    local size=math.max(20,math.min(48,(button.rect or{}).h or(entry.appearance and 40 or 20),available))
    if not source.nodes[prefix.."_Item"]and not source.nodes.IDW_Socket_Slot_1_Item then
      -- Older skins have no socket prototype. Their item-icon placeholder is
      -- not an empty augment slot; use selected button chrome and live art.
      button.art={};button.fields=copy(button.fields or{})
      button.fields.ButtonDrawTemplate=nil
      button.fields.DecalSize={CX=size,CY=size};button.fields.DecalOffset={X=0,Y=0}
    end
    local descriptionX=size+gap*2
    local buyWidth=entry.buy and math.min(100,math.max(64,itemMeasure(R,instance,first,entry.buyText~=""and entry.buyText or"Buy Now",s)+12))or 0
    local buyBelow=entry.buy and available-descriptionX-buyWidth-gap<70
    local descriptionWidth=math.max(1,available-descriptionX-(entry.buy and not buyBelow and buyWidth+gap or 0))
    local _,descriptionHeight,descriptionLines=itemWrap(R,instance,details,itemPlain(entry.text),descriptionWidth,s)
    local lineSpacing=4*(tonumber(ui.GetIO().uiScale)or 1)/s
    local rowHeight=math.max(size,tonumber((group.rect or{}).h)or 0,descriptionHeight+descriptionLines*lineSpacing+gap*2)
    group.children={itemAbsolute(button,0,0,size,size),itemAbsolute(details,descriptionX,0,descriptionWidth,rowHeight)}
    if entry.buy then
      local buy=take(prefix.."_Buy_Button",{type="Button",font=first.font,fields={Style_HCenter=true,Style_VCenter=true}},"Button")
      local caption=entry.buyText~=""and entry.buyText or buy.text~=""and buy.text or"Buy Now"
      local buyHeight
      buy.sourceItemCaption,buyHeight=itemWrap(R,instance,buy,caption,buyBelow and available or buyWidth,s)
      buyHeight=math.max(22,buyHeight+8)
      local buyY=buyBelow and rowHeight+gap or 0
      group.children[#group.children+1]=itemAbsolute(buy,buyBelow and 0 or available-buyWidth,buyY,buyBelow and available or buyWidth,buyHeight)
      rowHeight=math.max(rowHeight,buyY+buyHeight)
    end
    page.children[#page.children+1]=itemAbsolute(group,margin,y,available,rowHeight)
    y=y+rowHeight+gap*2
  end
  if final~=""then
    local button=take("Hailstone_EvolvingFinalResult",{type="Button",font=first.font,fields={Style_HCenter=true,Style_VCenter=true}},"Button")
    local h;button.sourceItemCaption,h=itemWrap(R,instance,button,final,available,s);h=math.max(24,h+8)
    page.children[#page.children+1]=itemAbsolute(button,margin,y,available,h);y=y+h+gap
  end
  local descriptionHeight=math.max(80,height-top-tabHeight-y-gap)
  local body=take("ItemDescription",source.nodes.ItemDescription,"STMLbox")
  page.children[#page.children+1]=itemAbsolute(body,margin,y,available,descriptionHeight)
  local fullHeight=top+tabHeight+y+descriptionHeight+gap
  itemAbsolute(page,0,0,pageWidth,fullHeight-top-tabHeight)
  if tab then itemAbsolute(tab,left,top,pageWidth,fullHeight-top)end
  prepared.rect={x=0,y=0,w=width,h=fullHeight};prepared.sourceItemLayout=true
  table.insert(cache.entries,1,{width=width,viewportHeight=height,scale=s,face=face,geometry=R and R.Geometry,
    measure=R and R.MeasureText,inputs=inputs,plan=prepared,height=fullHeight})
  if #cache.entries>4 then table.remove(cache.entries)end
  return prepared,fullHeight
end
function P.OwnsScroll(screen,plan)
  return type(screen)=="string"and family(screen)=="ItemDisplayWindow"and itemSource(plan)~=nil
    and API.windows and type(API.windows.Text)=="function"or false
end
local noHotOverride={}
local function hotShown(name,record)
  if name=="HB_InvSlot" or name:match("^HB_InvSlot%d+$") or name:match("^HB_SpellGem%d+$") then return false end
  -- Fixed-layout bars can place the arrows and label directly in the root.
  if not record.spinner and (hotActions[name] or name=="HB_VerticalCurrentPageLabel"
      or name=="HB_HorizontalCurrentPageLabel") then return false end
  if name=="HB_VerticalBarPageButtons" then return record.spinner and record.vertical end
  if name=="HB_HorizontalBarPageButtons" then return record.spinner and not record.vertical end
  if name:match("^HB_.*BarTemplate$") then return false end
end
local function hotPlan(screen,plan,instance,R)
  local record=hotbars[screen]
  local same=record and record.source==plan and record.instance==instance and record.renderer==R
    and record.chrome==(R and R.ChromeInsets) and record.geometry==(R and R.Geometry)
  -- This host revision covers both the bar's native settings and the
  -- per-row pack setting. Older hosts still read all three on every call.
  local bars=API.hotbars
  local revisionFn=bars and rawget(bars,"SettingsRevision")
  local revision=type(revisionFn)=="function" and revisionFn()
  local setting=bars and bars.Setting
  if same and type(revision)=="number" and record.revision==revision and record.revisionFn==revisionFn
      and record.setting==setting and record.getSetting==ui.GetSetting then return record.plan end
  local bar=tonumber(screen:match("(%d+)$")) or 1
  local percent=math.max(40,math.min(175,tonumber(call("hotbars","Setting",bar,"PercentSize")) or 100))/100
  local spinner=call("hotbars","Setting",bar,"ShowSpinner")~=false
  local columns=tonumber(ui.GetSetting("hud.perRow."..screen))
  if columns then columns=math.max(1,math.min(12,math.floor(columns))) end
  if same and record.percent==percent and record.spinner==spinner and record.configuredColumns==columns then
    record.revision,record.revisionFn,record.setting,record.getSetting=revision,revisionFn,setting,ui.GetSetting
    return record.plan
  end
  record={source=plan,percent=percent,spinner=spinner,configuredColumns=columns,plan=copy(plan),
    revision=revision,revisionFn=revisionFn,setting=setting,getSetting=ui.GetSetting,
    instance=instance,renderer=R,chrome=R and R.ChromeInsets,geometry=R and R.Geometry,slotIds={},visibility={}}
  hotbars[screen]=record
  local tile,first,templates={},nil,{}
  walk(record.plan,function(node)
    local name=hotName(screen,node)
    if name~=id(node) then node.name=name end
    -- Legacy bars predate the two orientation-specific page labels. Both
    -- native labels follow the same bar's live page, including key presses.
    if node.type=="Label" and name=="HB_CurrentPageLabel" then
      name="HB_HorizontalCurrentPageLabel"
      node.name=name
    end
    record.visibility[node]=name
    if node.type=="Button" then
      local n=tonumber(name:match("^HB_Button(%d+)$"))
      if n and n>=1 and n<=12 then node.type="HotButton" end
    end
    if node.type=="TileLayoutBox" and name=="HB_HotButtonLayout" then tile=node end
    if node.type=="HotButton" then
      first=first or node
      record.slotIds[node]=slotIdentity("HotButtonWnd",node,screen) or false
    end
    if name:match("^HB_.*BarTemplate$") then templates[name]=node end
  end)
  if not tile.type then tile=nil end
  local insets=R and R.ChromeInsets and R.ChromeInsets(plan,instance,1) or {left=0,right=0,top=0,bottom=0}
  -- SnapToChildren applies before the first resize too. Use the authored
  -- aspect and spinner template to find a whole number of columns. The
  -- resulting frame must contain the entire last row, even when only its
  -- top few pixels intersect the starting XML rectangle.
  if not columns and tile and first and tile.fields and tile.fields.SnapToChildren
      and tile.fields.HorizontalFirst~=false and #(tile.children or EMPTY)==12 then
    local template=templates[not spinner and "HB_NoSpinnerBarTemplate"
      or plan.rect.h>plan.rect.w and "HB_VerticalBarTemplate" or "HB_HorizontalBarTemplate"]
    local a=template and template.anchors
    if a and a.rightToLeft==false and a.bottomToTop==false then
      local gap=tonumber(tile.fields.Spacing) or 5
      local room=plan.rect.w-insets.left-insets.right-(a.left or 0)-(a.right or 0)
      columns=math.max(1,math.min(12,math.floor((room+gap)/(first.rect.w+gap))))
    end
  end
  if columns and tile and first then
    local rows=math.ceil(12/columns)
    record.vertical=rows>columns
    local template=templates[not spinner and "HB_NoSpinnerBarTemplate"
      or record.vertical and "HB_VerticalBarTemplate" or "HB_HorizontalBarTemplate"]
    if template then tile.anchors=copy(template.anchors);tile.fields=copy(tile.fields)
      -- The template reserves the spinner gutter. Letting the parent layout
      -- stretch the tile again discards its offsets and shifts every hit box.
      for _,name in ipairs({"TopAnchorOffset","BottomAnchorOffset","LeftAnchorOffset","RightAnchorOffset",
          "UseInLayoutHorizontal","UseInLayoutVertical"}) do
        tile.fields[name]=(template.fields or {})[name]
      end
    end
    local f=tile.fields or {};f.HorizontalFirst=true;tile.fields=f
    local gap=tonumber(f.Spacing) or 5;local secondary=tonumber(f.SecondarySpacing) or 5
    local sw,sh=first.rect.w,first.rect.h
    local a=tile.anchors or {}
    local left,right=tonumber(a.left) or 0,tonumber(a.right) or 0
    local top,bottom=tonumber(a.top) or 0,tonumber(a.bottom) or 0
    record.plan.rect.w=insets.left+insets.right+left+right+columns*sw+(columns-1)*gap
    record.plan.rect.h=insets.top+insets.bottom+top+bottom+rows*sh+(rows-1)*secondary
  else
    record.vertical=plan.rect.h>plan.rect.w
    if tile and first and R and R.Geometry then
      local at=R.Geometry(tile,{x=0,y=0,w=plan.rect.w-insets.left-insets.right,
        h=plan.rect.h-insets.top-insets.bottom,s=1})
      local gap=tonumber((tile.fields or {}).Spacing) or 5
      record.columns=math.max(1,math.min(12,math.floor((at.w+gap)/(first.rect.w+gap))))
    end
  end
  record.columns=columns or record.columns or (record.vertical and 1 or 12)
  record.first,record.tile=first,tile
  -- The graph and native slot identities are immutable until a setting rebuild.
  -- Keep the host's live visibility/state reads in bindings; only the presenter's
  -- source prototype and spinner decisions are prepared here.
  for node,name in pairs(record.visibility)do
    local shown=hotShown(name,record)
    record.visibility[node]=shown==nil and noHotOverride or shown
  end
  -- PercentSize is a host setting for the authored control grid, not a switch
  -- back to the inherited presenter's button dimensions or arrangement.
  if percent~=1 then
    walk(record.plan,function(node)
      if node~=record.plan then
        for _,name in ipairs({"x","y","w","h"}) do if node.rect and node.rect[name] then node.rect[name]=node.rect[name]*percent end end
        for _,name in ipairs({"left","right","top","bottom"}) do if node.anchors and node.anchors[name] then node.anchors[name]=node.anchors[name]*percent end end
        for _,name in ipairs({"Spacing","SecondarySpacing","PaddingLeft","PaddingRight","PaddingTop","PaddingBottom",
          "TopAnchorOffset","BottomAnchorOffset","LeftAnchorOffset","RightAnchorOffset"}) do
          if node.fields and tonumber(node.fields[name]) then node.fields[name]=node.fields[name]*percent end
        end
      end
    end)
    record.plan.rect.w=insets.left+insets.right+math.max(1,record.plan.rect.w-insets.left-insets.right)*percent
    record.plan.rect.h=insets.top+insets.bottom+math.max(1,record.plan.rect.h-insets.top-insets.bottom)*percent
  end
  if plan._packColorsNormalized then
    -- Embedded bags, decorations and spinner controls need no extra model
    -- queries for coverage unless their visibility can move a hotbutton.
    record.coverage=indexSlots(record.plan,record.slotIds)
    if R and R.RetainLayout then R.RetainLayout(record.plan) end
  end
  return record.plan
end
local function readShown(view,screen,node)
  local value=view.shown[node]
  if not value then value={};view.shown[node]=value end
  if value.revision~=view.revision then
    local shown=call("windows","ChildShown",screen,id(node))
    value.shown=shown==nil and useSourceVisibility or shown
    value.revision=view.revision
  end
  if value.shown==useSourceVisibility then return (node.fields or EMPTY).Visible~=false end
  return value.shown~=false
end
function P.Shown(screen,node)
  if node.sourceReplaced then return false end
  if screen=="PlayerWindow" then
    if activePlayer then return readShown(activePlayer,screen,node) end
    return
  end
  if screen=="InventoryWindow" and optionalInventoryLists[id(node)] then
    return call("windows","ListInfo",screen,id(node))~=nil
  end
  local record=hotbars[screen]
  if record then
    local shown=record.visibility[node]
    if shown==nil then shown=hotShown(id(node),record) end
    if shown~=nil and shown~=noHotOverride then return shown end
  end
  if slotView and slotView.cache and slotView.screen==screen then
    local covered=slotView.covered
    if covered and covered[node]~=nil then return covered[node] end
    return readShown(slotView,screen,node)
  end
end
function P.Resize(screen,plan,instance,R,w,h)
  if family(screen)~="HotButtonWnd" then return end
  local prepared=hotPlan(screen,plan,instance,R)
  local record=hotbars[screen]
  local first,tile=record.first,record.tile
  if not first or not tile then return end
  local gap=tonumber((tile.fields or {}).Spacing) or 5
  local secondary=tonumber((tile.fields or {}).SecondarySpacing) or 5
  local current=record.columns
  local columns
  if math.abs(w-prepared.rect.w)>=math.abs(h-prepared.rect.h) then
    local inset=prepared.rect.w-(current*(first.rect.w+gap)-gap)
    columns=math.floor((w-inset+gap)/(first.rect.w+gap)+.5)
  else
    local insets=R.ChromeInsets(plan,instance,1)
    local rows=math.max(1,math.floor((h-insets.top-insets.bottom)/(first.rect.h+secondary)+.5))
    columns=math.ceil(12/rows)
  end
  ui.SetSetting("hud.perRow."..screen,math.max(1,math.min(12,columns)))
end
function P.Size(screen,plan,instance,R,layout)
  local key=family(screen)
  P.Frame(key)
  local authored=plan
  if key=="InventoryWindow" then plan=inventoryPlan(plan,instance,R) end
  if key=="HotButtonWnd" then plan=hotPlan(screen,plan,instance,R) end
  local w,h=(plan.rect or {}).w or 320,(plan.rect or {}).h or 200
  if key=="ItemDisplayWindow"and itemSource(plan)and API.windows and API.windows.Text then
    if w<=0 then
      w=320
      for col=1,3 do local node=itemSource(plan).nodes["IDW_Row1Col"..col.."Stat"]
        if node then w=math.max(w,(node.rect.x or 0)+(node.rect.w or 0)+20)end
      end
    end
    h=math.max(230,h)
    local inset=R and R.ChromeInsets and R.ChromeInsets(plan,instance,1)or{left=0,right=0,top=0,bottom=0}
    local io=ui.GetIO();local scale=math.max(.01,tonumber(io.uiScale)or 1)
    local _,natural=P.ItemLayout(screen,plan,instance,R,math.max(1,w-inset.left-inset.right),
      math.max(1,h-inset.top-inset.bottom),scale)
    if natural then
      local limit=math.max(120,(tonumber(io.height)or 1080)/scale*.8)
      return w,math.min(limit,math.max(h,natural+inset.top+inset.bottom+transferHeight(screen)))
    end
  end
  local inset
  -- Inventory's XML size is the outer rectangle. Its anchored tab box can
  -- span that full width, so adding frame insets to it widens the window
  -- twice. Missing equipment or bag slots still get their own rows below.
  if key~="InventoryWindow" and R and R.MeasureChildren and R.ChromeInsets then
    -- Hotbar settings reshape the grid. Border, title and font still belong
    -- to the original, whose chrome metrics the HUD already resolved.
    inset=R.ChromeInsets(authored,instance,1)
    local saved=measured[plan]
    if not saved or saved.left~=inset.left or saved.right~=inset.right or saved.top~=inset.top or saved.bottom~=inset.bottom then
      local cw,ch=R.MeasureChildren(screen,plan,instance,{x=0,y=0,w=math.max(1,w-inset.left-inset.right),
        h=math.max(1,h-inset.top-inset.bottom),s=1})
      -- Absolute controls parked outside a source window stay clipped. Only
      -- compensate its chrome here; generated host extras are added explicitly.
      saved={left=inset.left,right=inset.right,top=inset.top,bottom=inset.bottom,
        w=math.max(w,math.min(cw,w)+inset.left+inset.right),
        h=math.max(h,math.min(ch,h)+inset.top+inset.bottom)}
      measured[plan]=saved
    end
    w,h=saved.w,saved.h
  end
  local panel = playerPanel(screen, instance)
  local absent,template,templates,clientWidth,coverage=missing(screen,plan,instance,R,inset)
  -- The inherited window sizes and paints together. Keep static slot
  -- coverage for that draw only; slot content is still read by each control.
  if layout and absent~=noExtras then
    layout.plan,layout.frame=plan,memoFrame()
    layout.absent,layout.template,layout.templates,layout.width=absent,template,templates,clientWidth
    layout.coverage=nil
    if coverage and #absent==0 and stateRevision and API.windows and not slotView then
      layout.coverage,layout.result=coverage,coverage.result
      layout.reader,layout.revision=API.windows.ChildShown,stateRevision()
    end
  end
  return w,h+extrasHeight(absent,template,clientWidth)+tabsHeight(screen)+transferHeight(screen)+(panel and panel.height or 0)
end
local chatGroupLink=1003
local function chat(screen)
  local value=chats[screen]
  if not value then
    local index=tonumber(screen:match("^Chat(%d+)$"))
    value={slot=index,input="",links={},version=-1,lines={},follow=true,tabButtons={}}
    value.onLink=function(link)
      if link[1]==chatGroupLink then value.groupClickFrame=memoFrame() end
      call("chat","Link",index,link[1],link[2])
    end
    value.inputOpts={history=function(older)
      local text=call("chat","History",index,older)
      if text~=nil then value.links={};return lib("chatlinks").Collapse(value.links,text,0) end
    end,tab=function(text,back)
      local result=call("chat","CycleReply",lib("chatlinks").Expand(value.links,text),back)
      if result~=nil then value.links={} end
      return result
    end}
    chats[screen]=value
  end
  return value
end
local chatTextColor={1,1,1,1}
-- The border and scrollbar belong to the same XML template. Hide only the
-- rail and its hit targets, without changing the plan shared by all tabs.
local function withoutChatRail(c,node)
  if c.railNode~=node or c.railFields~=node.fields then
    local fields=setmetatable({Style_VScroll=false},{__index=node.fields or EMPTY})
    c.withoutRail=setmetatable({fields=fields},{__index=node})
    c.railNode,c.railFields=node,node.fields
  end
  return c.withoutRail
end
local function chatOutput(screen,node,box,instance,R)
  local c,stml=chat(screen),lib("stml")
  local window=listed[screen]
  local selected=window and (window.tabs or EMPTY)[window.tab]
  local scrollTab=selected and selected.slot and rawget(ui,"ScrollChatTab")
  local managed=type(scrollTab)=="function"
  if window then
    -- The selected index can stay the same when a tab is removed or moved
    -- between groups. Each transcript/version belongs to its host slot.
    local tab=selected and selected.slot or window.tab
    if c.tab~=tab then
      c.tab,c.version,c.follow=tab,-1,not managed
      c.grab,c.scrollMax,c.groupClickFrame=nil,nil,nil
    end
  end
  -- Managed tabs own timestamps, formatting and collapsible groups. Older
  -- hosts expose only the shared timestamp switch and a flat transcript.
  local stamps
  if not managed then stamps=ui.GetSetting("chat.timestamps")=="1" end
  local version,lines,reset,count=call("chat","Text",c.slot,c.version,true,stamps,true,managed,managed)
  local changed=version~=c.version and lines~=nil
  if changed then
    c.version=version
    if reset then stml.UpdateLines(c,lines,chatTextColor) else stml.AppendLines(c,lines,count,chatTextColor) end
  end
  local font=math.max(0,math.min(10,call("chat","Info",c.slot) or 3))
  local face=call("chat","FontFace",c.slot)
  local hidden=selected and selected.scrollbar==false
  local x,y,w,h,flags,requested=box.x,box.y,box.w,box.h,0
  if hidden then c.grab=nil end
  if R.ChatRegion then
    x,y,w,h,flags,requested=R.ChatRegion(instance,hidden and withoutChatRail(c,node) or node,box,c)
  end
  if hidden then flags=flags | ((ui.WindowFlags or EMPTY).NoScrollbar or 0);requested=nil end
  ui.SetCursorScreenPos(x,y);ui.PushChatFont(font,face)
  ui.BeginChild("##source-chat-output",w,h,false,flags)
  local drawnY,drawnMax=c.scrollY,c.scrollMax
  c.scrollY,c.scrollMax=ui.GetScrollY(),ui.GetScrollMaxY()
  local bottom=c.scrollY>=c.scrollMax-2
  local width,height=ui.GetContentRegionAvail();local pw,ph=ui.CalcTextSize("Wg il")
  local revision=ui.GetIO().fontRevision
  if c.wrapWidth~=width or c.fontWidth~=pw or c.fontHeight~=ph
      or c.font~=font or c.face~=face or c.fontRevision~=revision then
    c.wrapWidth,c.fontWidth,c.fontHeight=width,pw,ph
    c.font,c.face,c.fontRevision=font,face,revision
    c.wrapKey=(c.wrapKey or 0)+1
    changed=true
  end
  stml.DrawLines(c,width,height,c.wrapKey,c.onLink)
  local page=call("chat","Page",c.slot)
  local step=math.max(1,height-8*(box.s or 1))
  if c.groupClickFrame and memoFrame()-c.groupClickFrame>1 then c.groupClickFrame=nil end
  if managed then
    scrollTab(c.slot,c.tab,page,step,c.follow,c.groupClickFrame~=nil)
  elseif requested==nil then
    if page then ui.SetScrollY(math.max(0,c.scrollY+page*step))
    elseif bottom or c.follow then ui.SetScrollHereY(1) end
  end
  -- Let the host track this tab even on drag frames. Its saved position
  -- takes effect on return, while direct scrollbar input wins this frame.
  if requested~=nil then ui.SetScrollY(requested);c.scrollY=requested end
  -- The XML thumb paints before BeginChild can report this frame's scroll
  -- range. ImGui also applies new content heights and requests next frame.
  -- Refresh only this window until the painted thumb catches up.
  if not hidden and flags~=0 and (changed or c.viewHeight~=height or page or requested~=nil
      or c.follow or drawnY~=c.scrollY or drawnMax~=c.scrollMax) then
    local redraw=rawget(ui,"RedrawIn") or ui.GetFrameCount
    redraw(0)
  end
  c.viewHeight=height
  c.follow=false
  ui.EndChild();ui.PopFont()
end
local function chatInput(screen,node,box,instance,R)
  local c,links=chat(screen),lib("chatlinks")
  local expanded=#c.links>0 and links.Expand(c.links,c.input) or c.input
  local taken,replace=call("chat","TakeFocus",c.slot,expanded)
  if taken then
    if replace then c.input="";c.links={} end
    c.input=c.input..links.Collapse(c.links,taken,#c.input);c.focus=30
  end
  ui.SetCursorScreenPos(box.x,box.y);ui.SetNextItemWidth(box.w)
  if (c.focus or 0)>0 and not ui.IsMouseDown(ui.Mouse.Left) then ui.SetKeyboardFocusHere();c.focus=c.focus-1 end
  local flags=(ui.InputTextFlags or {}).EnterReturnsTrue or 0
  c.inputOpts.moveToEnd=(c.focus or 0)>0
  local token,vars,clear
  if R.BeginChatInput then token,vars,clear=R.BeginChatInput(instance,node,box) end
  local ok,text,enter=pcall(ui.InputText,"##source-chat-input",c.input,2048,flags,c.inputOpts)
  if token then R.EndChatInput(token,vars,clear) end
  if not ok then error(text,0) end
  if ui.IsItemActive() then c.focus=0 end
  c.input=text
  if text=="" and next(c.links) then c.links={} end
  if enter then
    local expanded,why=links.ForSubmit(c.links,text)
    if expanded then
      if expanded~="" then call("chat","Submit",c.slot,expanded) end
      c.input="";c.links={};c.follow=true;c.error=nil
    else c.error=why end
  end
  if c.error then ui.SetTooltip(c.error) end
end

local function drawChatTabs(window, box, instance, R,buttons)
  local s = box.s or 1
  local gap, height = 3 * s, 20 * s
  local total = 0
  for index, tab in ipairs(window.tabs) do
    local button=buttons[index]
    if not button or button.title~=tab.title or button.unread~=tab.unread then
      local title=tab.title
      if not title or title=="" then title="Chat "..index end
      local label=(tab.unread and "* " or "")..title
      button={title=tab.title,unread=tab.unread,label=label,id=label.."##source-tab"..index}
      buttons[index]=button
    end
    button.width=ui.CalcTextSize(button.label)+10*s
    total=total+button.width+(index>1 and gap or 0)
  end
  for index=#buttons,#window.tabs+1,-1 do buttons[index]=nil end

  if total > box.w then
    local token = R.PushStyle(instance)
    ui.SetCursorScreenPos(box.x, box.y)
    ui.SetNextItemWidth(box.w)
    if ui.BeginCombo("##source-chat-tabs", (buttons[window.tab] or buttons[1]).label) then
      for index=1,#window.tabs do
        local selected = index == window.tab
        if ui.Selectable(buttons[index].id, selected) and not selected then
          call("chat", "SelectTab", window.slot, index)
        end
        if selected then ui.SetItemDefaultFocus() end
      end
      ui.EndCombo()
    end
    R.PopStyle(token)
    return
  end

  local x = box.x
  for index=1,#window.tabs do
    local button=buttons[index]
    local width=button.width
    ui.SetCursorScreenPos(x, box.y)
    if ui.Button(button.id, width, height) and index ~= window.tab then
      call("chat", "SelectTab", window.slot, index)
    end
    if index == window.tab then
      local accent = instance.palette.accent or instance.palette.text
      if accent then
        local y = box.y + height - 2 * s
        ui.DrawLine(x + 3 * s, y, x + width - 3 * s, y, accent[1], accent[2], accent[3], accent[4] or 1, s)
      end
    end
    x = x + width + gap
  end
end

local bagAddresses=setmetatable({},{__mode="k"})
local disabledSlot={enabled=false,checked=false}
local function drawInventorySlot(screen,node,box,instance,R)
  local n,bag=slot(node)
  if not n and type(node.slot)=="string" then
    -- An embedded backpack cell (Delta) addresses a place inside a bag.
    -- It never counts as coverage for the bag's own inventory slot.
    local address=bagAddresses[node]
    if not address or address.path~=node.slot then
      local parent,index=node.slot:match("^inventory/Equip (%d+)/(%d+)$")
      parent,index=tonumber(parent),tonumber(index)
      if not parent or parent<23 or parent>32 or not index or index>254 then return false end
      address={path=node.slot,parent=parent,index=index}
      bagAddresses[node]=address
    end
    n,bag=address.parent,address.index
    -- An absent, replaced or smaller bag leaves the authored well in
    -- place but must not offer a drop or send a click for a missing slot.
    if call("inventory","HasSlot",n,bag)~=true then
      if not R.Animation or not R.Animation(instance,(node.art or EMPTY).background,box) then
        R.PaintControl(screen,node,box,instance,disabledSlot)
      end
      return true
    end
  end
  if not n then return false end
  -- Several skins embed equipment and pack slots in the hotbar itself.
  -- They have the same gestures and recast data as InventoryWindow.
  local items=lib("items")
  local draw=items and (items.DrawInvSlot or items.InvSlot)
  if not draw then return false end
  local previous=instance.sourceSlotNode
  instance.sourceSlotNode=node
  local ok,why=pcall(draw,n,bag,box.x,box.y,math.min(box.w,box.h),box.s or 1,nil)
  instance.sourceSlotNode=previous
  if not ok then error(why,0) end
  return true
end

local function inventoryPortrait(screen,node,box,instance,R)
  local fields=node.fields or EMPTY
  local inset=fields.Style_Border and R.ChromeInsets and R.ChromeInsets(node,instance,box.s or 1) or EMPTY
  local x,y=box.x+(inset.left or 0),box.y+(inset.top or 0)
  local w,h=box.w-(inset.left or 0)-(inset.right or 0),box.h-(inset.top or 0)-(inset.bottom or 0)
  if w<=0 or h<=0 then return false end
  -- Most skins leave ClassAnim empty for the client. Others supply their
  -- own portrait, or a background behind the model. Keep their XML order.
  local artwork,alternate=false,false
  for _,child in ipairs(node.children or EMPTY)do
    local art=child.art or EMPTY
    local animation=art.animation
    if not animation or animation=="" then animation=(child.fields or EMPTY).Animation end
    if animation and animation~="" or art.background and art.background~="" then
      artwork=true
      local name=id(child)
      if name=="ClassAnim" or name=="Inv_Portrait" then
        local shown=P.Shown(screen,child)
        if shown==nil then shown=call("windows","ChildShown",screen,name) end
        if shown==true or shown==nil and (child.fields or EMPTY).Visible~=false then alternate=true end
      end
    end
  end
  if artwork and R.DrawChildren then
    R.DrawChildren(screen,node,instance,{x=x,y=y,w=w,h=h,s=box.s or 1},P)
    if alternate then return true end
  end
  -- The texture belongs to this frame. Never retain it across a load,
  -- equipment change or renderer reset. The outer box still owns the drop.
  if not ui.DrawImage or w<8 or h<8 then return false end
  local texture=call("character","Portrait",math.floor(w+.5),math.floor(h+.5))
  if not texture then return false end
  ui.DrawImage(texture,x,y,x+w,y+h,0,0,1,1,1,1,1,1)
  return true
end

function P.DrawControl(screen,node,box,instance,R)
  if node.type=="InvSlot" and (screen=="InventoryWindow" or hotbars[screen]) then
    return drawInventorySlot(screen,node,box,instance,R)
  end
  if screen=="PlayerWindow" or hotbars[screen] then return false end
  local key,name=family(screen),id(node)
  if key=="ItemDisplayWindow"and node.sourceItemCaption~=nil and R.DrawButton then
    R.DrawButton(screen,node,box,instance,node.sourceItemCaption);return true
  elseif key=="ItemDisplayWindow"and node.sourceItemText~=nil and R.PaintText then
    R.PaintText(screen,node,box,instance,node.sourceItemText);return true
  elseif key=="ChatWindow" then
    if name=="CWChatInput" or node.type=="Editbox" then chatInput(screen,node,box,instance,R);return true end
    if name=="CWChatOutput" or node.type=="STMLbox" then chatOutput(screen,node,box,instance,R);return true end
  elseif key=="InventoryWindow" then
    if node.type=="Listbox" and (name=="EI_ItemList" or name=="ProgressionList") then
      ui.SetCursorScreenPos(box.x,box.y)
      ui.TextDisabled(name=="EI_ItemList" and "Equipment sets are unavailable." or "Progression information is unavailable.")
      return true
    end
    if name=="IW_CharacterView" then
      R.PaintControl(screen,node,box,instance)
      local preview=inventoryPortrait(screen,node,box,instance,R)
      ui.SetCursorScreenPos(box.x,box.y)
      if ui.InvisibleButton("##source-doll",math.max(1,box.w),math.max(1,box.h)) then call("windows","ClickChild",screen,name,"left") end
      if ui.IsItemHovered() then
        local tip=(node.fields or EMPTY).TooltipReference
        if type(tip)~="string" or tip=="" then tip="Drop held equipment here." end
        ui.SetTooltip(preview and tip or tip.." Character preview is unavailable.")
      end
      return true
    end
  end
  return false
end
local function extraSlots(screen,plan,instance,box,R,absent,template,templates,offset)
  if #absent==0 then return end
  local s=box.s or 1
  local size=math.max(24,math.min(48,tonumber((template and template.rect or {}).h) or 40))
  local per=math.max(1,math.floor(box.w/((size+4)*s)))
  local key=family(screen)
  local cache
  if plan._packColorsNormalized then
    cache=supplementalSlots[plan]
    if not cache or cache.screen~=screen then cache={screen=screen};supplementalSlots[plan]=cache end
  end
  -- Scratch space belongs to this synchronous draw, so an input handler
  -- opening a nested window cannot move the outer slot's hit rectangle.
  local rect
  if cache and slotView and slotView.screen==screen then
    rect=slotView.extra or {}
    slotView.extra=rect
  end
  for index,n in ipairs(absent) do
    local source=templates[n]or template
    local root=cache and cache[n]
    if not root or root.source~=source or root.size~=size then
      local node={};for k,v in pairs(source or EMPTY) do node[k]=v end
      node.name=key=="InventoryWindow" and "InvSlot"..n or key=="HotButtonWnd"and "HB_Button"..n or n
      node.type=key=="InventoryWindow" and "InvSlot" or key=="HotButtonWnd"and "HotButton"or "Button"
      if key=="HotButtonWnd"then node.eqType=nil end -- the new slot uses its own canonical name
      node.slot=key=="InventoryWindow"and n or nil;node.children={};node.rect={x=0,y=0,w=size,h=size};node.anchors={};node.fields={}
      root={children={node},source=source,size=size}
      if cache then
        cache[n]=root
        if R.RetainLayout then R.RetainLayout(root) end
      end
    end
    local node=root.children[1]
    local at=rect or {}
    at.x,at.y=box.x+((index-1)%per)*(size+4)*s,box.y+offset+((index-1)//per)*(size+4)*s
    at.w,at.h,at.s=size*s,size*s,s
    if not P.DrawControl(screen,node,at,instance,R) then
      R.DrawChildren(screen,root,instance,at,cache and P or nil)
    end
  end
end
local function replaceUnreachable(screen,plan,absent,R)
  if #absent==0 then return plan end
  local key=table.concat(absent,",")
  local cached=repaired[plan]
  if cached and cached.key==key and cached.screen==screen then return cached.plan end
  local identities={};for _,n in ipairs(absent)do identities[n]=true end
  local function clone(node)
    local out={};for k,v in pairs(node)do out[k]=v end
    out.children={};for _,child in ipairs(node.children or {})do out.children[#out.children+1]=clone(child)end
    if identities[slotIdentity(family(screen),node,screen)]then out.sourceReplaced=true end
    return out
  end
  local result=clone(plan)
  if plan._packColorsNormalized and R.RetainLayout then R.RetainLayout(result) end
  repaired[plan]={key=key,screen=screen,plan=result}
  return result
end
local contentRects={}
local function drawArea(screen,plan,instance,box,R,offset,height)
  if offset==0 and height==box.h and box.s~=nil then return R.Draw(screen,plan,instance,box,P) end
  -- An extra row or tab strip changes the content area. Return its rectangle
  -- to the pool after painting, including nested draws and renderer errors.
  local index=#contentRects
  local content=contentRects[index] or {}
  if index>0 then contentRects[index]=nil end
  content.x,content.y,content.w,content.h,content.s=box.x,box.y+offset,box.w,height,box.s
  local ok,drawn,why=pcall(R.Draw,screen,plan,instance,content,P)
  if #contentRects<8 then contentRects[#contentRects+1]=content end
  if not ok then error(drawn,0) end
  return drawn,why
end
local function paintPlayer(screen,plan,instance,box,R)
  local panel=playerPanel(screen,instance)
  if panel and R.PaintHealthBox then return drawPlayer(screen,plan,instance,box,R,panel) end
  local drawn,why=drawArea(screen,plan,instance,box,R,0,math.max(1,box.h))
  if not drawn then return false,why end
  return true
end
local function drawPlayerScope(screen,plan,instance,box,R)
  local at=#playerPool
  local view=playerPool[at] or {gauges={},shown=setmetatable({},{__mode="k"}),revision=0}
  if at>0 then playerPool[at]=nil end
  view.parent=activePlayer
  view.revision=view.revision+1
  activePlayer=view
  local ok,drawn,why=pcall(paintPlayer,screen,plan,instance,box,R)
  view.paintingPlayer=nil
  activePlayer=view.parent
  view.parent=nil
  if #playerPool<4 then playerPool[#playerPool+1]=view end
  if not ok then error(drawn,0) end
  return drawn,why
end
local function drawBody(screen,plan,instance,box,R,layout)
  if family(screen)=="ItemDisplayWindow"then
    local s=box.s or 1;local transfer=transferHeight(screen)*s
    local availableHeight=math.max(1,box.h-transfer)
    local prepared,extent=P.ItemLayout(screen,plan,instance,R,box.w/s,availableHeight/s,s)
    if prepared.sourceItemLayout then
      local child=extent*s>availableHeight+.01
      local content={x=box.x,y=box.y,w=box.w,h=math.max(availableHeight,extent*s),s=s}
      local visible=true
      if child then
        ui.SetCursorScreenPos(box.x,box.y)
        visible=ui.BeginChild("##source-item-layout",box.w,availableHeight,false,0)
        local x,y=ui.GetCursorScreenPos();local w,h=ui.GetContentRegionAvail()
        prepared,extent=P.ItemLayout(screen,plan,instance,R,w/s,h/s,s)
        content={x=x,y=y,w=w,h=math.max(h,extent*s),s=s}
      end
      local ok,drawn,why=true,true,nil
      if visible then ok,drawn,why=pcall(R.Draw,screen,prepared,instance,content,P)end
      if child then
        if visible then ui.SetCursorScreenPos(content.x,content.y);ui.Dummy(content.w,content.h)end
        ui.EndChild()
      end
      if not ok then error(drawn,0)end
      if drawn==false then return false,why end
      if transfer>0 then
        ui.SetCursorScreenPos(box.x,box.y+box.h-transfer)
        if ui.Button("Transfer evolving experience##source-transfer",box.w,math.max(1,transfer-4*s))then
          call("evolving","OpenFromDisplay",screen)
        end
      end
      return true
    end
  end
  local absent,template,templates,clientWidth=slotsForDraw(screen,plan,instance,R,layout)
  local extra=extrasHeight(absent,template,clientWidth)*(box.s or 1)
  local tabs=tabsHeight(screen)*(box.s or 1)
  local transfer=transferHeight(screen)*(box.s or 1)
  if tabs>0 then drawChatTabs(listed[screen],box,instance,R,chat(screen).tabButtons) end
  local height=math.max(1,box.h-extra-tabs-transfer)
  local drawn,why=drawArea(screen,replaceUnreachable(screen,plan,absent,R),instance,box,R,tabs,height)
  if not drawn then return false,why end
  if extra>0 then extraSlots(screen,plan,instance,box,R,absent,template,templates,tabs+height) end
  if transfer>0 then
    ui.SetCursorScreenPos(box.x,box.y+box.h-transfer)
    if ui.Button("Transfer evolving experience##source-transfer",box.w,math.max(1,transfer-4*(box.s or 1))) then
      call("evolving","OpenFromDisplay",screen)
    end
  end
  if family(screen)=="ChatWindow" and ui.IsWindowHovered((ui.HoveredFlags or {}).ChildWindows or 0) then
    if ui.IsMouseClicked(ui.Mouse.Left) then call("chat","Activate",chat(screen).slot) end
    if ui.IsMouseClicked(ui.Mouse.Right) and not ui.GetIO().alt then
      call("chat","Menu",chat(screen).slot)
      local hud=lib("hud");if hud and hud.T then hud.T.TakeRightClick() end
    end
  end
  return true
end
function P.Draw(screen,plan,instance,box,R,layout)
  local key=family(screen)
  P.Frame(key)
  if key=="InventoryWindow" then plan=inventoryPlan(plan,instance,R) end
  if key=="HotButtonWnd" then plan=hotPlan(screen,plan,instance,R) end
  if screen=="PlayerWindow" then return drawPlayerScope(screen,plan,instance,box,R) end
  -- The original item helper can mutate game state at any point during a
  -- press, drag, or release. Use its live visibility path for those repaints.
  if screen~="InventoryWindow" and not hotbars[screen] then return drawBody(screen,plan,instance,box,R,layout) end
  local cache=ui.IsMouseDown and ui.IsMouseReleased and ui.Mouse
    and not ui.IsMouseDown(ui.Mouse.Left) and not ui.IsMouseDown(ui.Mouse.Right)
    and not ui.IsMouseReleased(ui.Mouse.Left) and not ui.IsMouseReleased(ui.Mouse.Right)
  if not cache and not slotView then return drawBody(screen,plan,instance,box,R,layout) end
  local n=#slotViews
  local view=slotViews[n] or {shown=setmetatable({},{__mode="k"}),revision=0}
  if n>0 then slotViews[n]=nil end
  view.screen,view.parent,view.revision,view.cache=screen,slotView,view.revision+1,cache
  slotView=view
  local ok,drawn,why=pcall(drawBody,screen,plan,instance,box,R,layout)
  slotView=view.parent
  if slotView and not cache then invalidateSlotVisibility() end
  view.parent,view.covered=nil,nil
  if #slotViews<4 then slotViews[#slotViews+1]=view end
  if not ok then error(drawn,0) end
  return drawn,why
end
function P.OpenTools(screen) toolsOpen[screen]=true end
function P.Tools(screen,title,body,size,s)
  if not toolsOpen[screen] or not body then return end
  local w,h=size(s)
  ui.SetNextWindowSize(math.max(240,w*s+24*s),math.max(180,h*s+48*s),(ui.Cond or {}).FirstUseEver or 0)
  local visible,open=ui.Begin("Client tools: "..title.."###source-tools:"..screen,true,0)
  toolsOpen[screen]=open
  local success,why=true,nil
  if visible then
    ui.SetWindowFontScale(s/(ui.GetIO().uiScale or 1))
    local x,y=ui.GetCursorScreenPos();local width,height=ui.GetContentRegionAvail()
    success,why=pcall(body,x,y,width,height,s)
    ui.SetWindowFontScale(1)
  end
  ui.End()
  if not success then error(why,0) end
end
do
  local shown,drawControl=P.Shown,P.DrawControl
  function P.FixedPlayerReads()
    if activePlayer and not activePlayer.parent and not activePlayer.paintingPlayer and P.Shown==shown
        and P.DrawControl==drawControl and not P.AfterControl and not P.FilterPaintPositions then return activePlayer end
  end
end
return P
