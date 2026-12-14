local root=arg[1] or "."
local checks=0
local function eq(actual,expected)
  checks=checks+1;assert(actual==expected,tostring(actual).." ~= "..tostring(expected))
end
local calls,frame,character,state={},1,"Tester",3
local windows={{slot=1,tab=1,tabs={{title="Main"},{title="Combat"}}}}
local input,enter,active,focus,clicked="",false,false,0,false
local selectedTabLabel
local left,right=false,false
local settings,viewport={}, {width=1920,height=1080,uiScale=1,alt=false}
local context={instance={palette={},profile={}},paths={}}
local modules={}
local function record(name,...)
  calls[#calls+1]={name,...}
end
local function count(name)
  local n=0;for _,call in ipairs(calls) do if call[1]==name then n=n+1 end end;return n
end
hs={UI={
  session={GameState=function()return state end},character={Name=function()return character end,
    Gauge=function()return .5 end,Label=function()return "live" end},
  windows={ClickChild=function(...)record("click",...);return true end,ChildState=function()return true,false,17,99,false end},
  inventory={Item=function()return {name="Item"} end,ClickSlot=function(...)record("slotclick",...);return true end,
    SlotName=function(slot)return "Slot "..slot end},
  cursor={PickUp=function()return true end},hotbars={Info=function()return {}end,Click=function()return true end},
  chat={Windows=function()return windows end,Text=function(_,version)return version+1,{"line"},true,1 end,
    Submit=function(...)record("submit",...)end,TakeFocus=function()local value=focus;focus=nil;return value end,
    Info=function()return 3 end,Page=function()return nil end,History=function()return "history" end,
    CycleReply=function()return "/tell Next " end,Link=function(...)record("link",...)end,
    Activate=function(...)record("activate",...)end,Menu=function(...)record("menu",...)end,
    SelectTab=function(...)record("tab",...)end},
  evolving={CanTransferDisplayed=function(screen)return screen=="ItemDisplayWindow#2" end,
    OpenFromDisplay=function(...)record("transfer",...)end}
}}
ui={InputTextFlags={EnterReturnsTrue=1},HoveredFlags={ChildWindows=1},Mouse={Left=0,Right=1},Cond={FirstUseEver=1},
  GetFrameCount=function()return frame end,GetSetting=function(key)return settings[key]end,
  SetSetting=function(key,value)settings[key]=value end,
  SetCursorScreenPos=function(x,y)record("cursor",x,y)end,SetNextItemWidth=function()end,
  SetKeyboardFocusHere=function()record("focus")end,IsMouseDown=function()return false end,
  InputText=function(_,current,_,_,opts)record("input",current,opts);return input,enter end,
  IsItemActive=function()return active end,IsItemHovered=function()return false end,
  SetTooltip=function()end,InvisibleButton=function()return clicked end,
  PushChatFont=function()record("pushfont")end,PopFont=function()record("popfont")end,
  BeginChild=function(...)record("beginchild",...);return true end,EndChild=function()record("endchild")end,
  GetScrollY=function()return 0 end,GetScrollMaxY=function()return 0 end,
  GetContentRegionAvail=function()return 320,180 end,CalcTextSize=function()return 24,12 end,
  SetScrollHereY=function()record("follow")end,SetScrollY=function()end,
  SameLine=function()end,Button=function(label,w,h)record("button",label,w,h);return clicked end,
  BeginCombo=function(id,preview)record("chatcombo",id,preview);return true end,
  Selectable=function(label,selected)record("chatoption",label,selected);return label==selectedTabLabel end,
  SetItemDefaultFocus=function()record("tabfocus")end,EndCombo=function()record("endcombo")end,
  DrawLine=function(...)record("line",...)end,
  IsWindowHovered=function()return true end,IsMouseClicked=function(which)return which==0 and left or which==1 and right end,
  GetIO=function()return viewport end,
  SetNextWindowSize=function(w,h)record("toolsize",w,h)end,
  Begin=function()record("begin");return true,true end,End=function()record("end")end,
  SetWindowFontScale=function(scale)record("fontscale",scale)end,GetCursorScreenPos=function()return 30,40 end,
  Dummy=function(w,h)record("extent",w,h)end,WindowFlags={HorizontalScrollbar=256}
}
modules["lib/items.lua"]={InvSlot=function(...)record("invslot",...)end}
modules["lib/chatlinks.lua"]={Collapse=function(links,text)return text end,Expand=function(links,text)return text end,
  ForSubmit=function(links,text)if text=="ambiguous"then return nil,"unresolved link"end;return text end}
modules["lib/stml.lua"]={UpdateLines=function(c,lines)c.lines=lines;record("update")end,
  AppendLines=function()record("append")end,DrawLines=function(c,w,h,key,onLink)record("lines",w,h);onLink({27,"tag"})end}
modules["lib/hud.lua"]={T={TakeRightClick=function()record("righttaken")end}}
modules["lib/pack_context.lua"]=context
local originalDofile=dofile
modules["lib/pack_bindings.lua"]=originalDofile(root.."/shared/bindings.lua")
dofile=function(path)if modules[path]then return modules[path]end;return originalDofile(path)end
rawset(_G,"hailstone_skin_presenters",nil)
local P=originalDofile(root.."/shared/source_presenters.lua")
local B=modules["lib/pack_bindings.lua"]
for _,screen in ipairs({"Chat1","Chat32","BreathWindow","CastingWindow","AggroMeterWnd"})do
  eq(B.UnderlayPrefix(screen),false)
end
eq(B.UnderlayPrefix("Chat33"),nil)
eq(B.UnderlayPrefix("PlayerWindow"),"A_AttackIndicatorAnim")
do
  local original=hs.UI.character
  local calls=0
  hs.UI.Supports=function(module,member)
    calls=calls+1
    return hs.UI[module][member]~=nil
  end
  for _=1,3 do eq(B.Function("character","Gauge"),original.Gauge) end
  eq(calls,1)
  hs.UI.character={Gauge=original.Gauge}
  eq(B.Function("character","Gauge"),original.Gauge);eq(calls,2)
  hs.UI.character.Gauge=function()return .75 end
  eq(B.Function("character","Gauge")(),.75);eq(calls,3)
  hs.UI.character.Gauge=nil
  eq(B.Function("character","Gauge"),nil)
  hs.UI.character=original
  hs.UI.Supports=function()return false end
  eq(B.Function("character","Gauge"),nil)
  hs.UI.Supports=nil
  eq(B.Function("character","Gauge"),original.Gauge)
end
do
  -- On a replay-capable host the maintenance callback can be kept while
  -- one chat redraws. Every chat must read the shared dependencies itself.
  local oldFrame,oldWindows,oldState=ui.GetFrameCount,hs.UI.chat.Windows,hs.UI.session.GameState
  local keys,shares,sessionReads,chatReads,memos={},0,0,0,0
  local revision=0
  ui.StateRevision=function()return revision end
  ui.GetFrameCount=function()error("replay disabled by frame read")end
  ui.MemoFrame=function()memos=memos+1;return frame end
  ui.FrameShared=function(key,build)
    shares=shares+1
    if not keys[key]or keys[key].frame~=frame then keys[key]={frame=frame,value=build()} end
    return keys[key].value
  end
  local current=windows
  hs.UI.chat.Windows=function()chatReads=chatReads+1;return current end
  hs.UI.session.GameState=function()sessionReads=sessionReads+1;return state end
  rawset(_G,"hailstone_skin_presenters",nil)
  local replay=originalDofile(root.."/shared/source_presenters.lua")
  local rootPlan={type="Screen",rect={w=100,h=100},children={}}
  local blank={Draw=function()return true end,DrawChildren=function()end}
  local box,layout={x=0,y=0,w=100,h=100,s=1},{}
  replay.Size("HotButtonWnd",rootPlan,context.instance,blank,layout)
  replay.Draw("HotButtonWnd",rootPlan,context.instance,box,blank,layout)
  replay.Size("PlayerWindow",rootPlan)
  replay.Draw("PlayerWindow",rootPlan,context.instance,box,blank)
  eq(memos,2);eq(shares,0);eq(chatReads,0);eq(sessionReads,0)
  replay.Size("ItemDisplayWindow",rootPlan)
  eq(sessionReads,1);eq(chatReads,0)
  replay.Frame()
  local before=shares
  local _,h=replay.Size("Chat1",rootPlan)
  eq(h,124)
  replay.Size("Chat2",rootPlan)
  eq(shares,before+4);eq(sessionReads,1);eq(chatReads,1)
  frame=frame+1;current={}
  _,h=replay.Size("Chat1",rootPlan)
  eq(h,100);eq(sessionReads,2);eq(chatReads,2)
  local probes,visible,released=0,true,false
  local oldShown=hs.UI.windows.ChildShown
  ui.IsMouseReleased=function()return released end
  hs.UI.windows.ChildShown=function()probes=probes+1;return visible end
  local bar={type="Screen",rect={w=300,h=60},children={},_packColorsNormalized=true}
  for n=1,12 do bar.children[n]={type="HotButton",name="HB_Button"..n,rect={w=20,h=20}} end
  blank.Draw=function(screen,plan)
    local node=plan.children[1]
    eq(B.Shown(screen,node),visible)
    replay.Click(screen,node)
    visible=not visible
    eq(B.Shown(screen,node),visible)
    return true
  end
  local function checkSlotReads(expected,afterSize)
    frame=frame+1;visible=true;probes=0
    replay.Size("HotButtonWnd",bar,context.instance,blank,layout)
    eq(probes,12)
    if afterSize then afterSize() end
    replay.Draw("HotButtonWnd",bar,context.instance,box,blank,layout)
    eq(probes,expected)
  end
  checkSlotReads(14) -- cold placement
  checkSlotReads(13) -- stable placement shares the twelve checks, then a click invalidates
  checkSlotReads(14,function()revision=revision+1;visible=false end)
  checkSlotReads(14,function()released=true;visible=false end)
  released=false
  checkSlotReads(14,function()
    visible=false
    local original=hs.UI.windows.ChildShown
    hs.UI.windows.ChildShown=function(...)return original(...) end
  end)
  hs.UI.windows.ChildShown=oldShown
  ui.StateRevision,ui.IsMouseReleased=nil,nil
  rawset(_G,"hailstone_skin_presenters",P)
  ui.GetFrameCount,ui.MemoFrame,ui.FrameShared=oldFrame,nil,nil
  hs.UI.chat.Windows,hs.UI.session.GameState=oldWindows,oldState
end
do
  local old=rawget(_G,"hailstone_skin_status_presenters")
  local lookups,visible=0,true
  rawset(_G,"hailstone_skin_status_presenters",{
    Handles=function(screen)lookups=lookups+1;return screen=="Outer"or screen=="Inner"end,
    Shown=function(screen)return screen=="Outer" and visible end,
  })
  local screen,owner=B.PushPresenter("Outer")
  eq(lookups,0)
  eq(B.Shown("Outer",{}),true)
  visible=false
  eq(B.Shown("Outer",{}),false);eq(lookups,1)
  local outer,outerOwner=B.PushPresenter("Inner")
  eq(B.Shown("Inner",{}),false);eq(lookups,2)
  B.PopPresenter(outer,outerOwner)
  eq(B.Shown("Outer",{}),false);eq(lookups,2)
  B.PopPresenter(screen,owner)
  eq(B.Shown("Outer",{}),false);eq(lookups,3)
  rawset(_G,"hailstone_skin_status_presenters",old)
end
do
  local originalSupport,originalGauge=hs.UI.Supports,hs.UI.character.Gauge
  local probes=0
  hs.UI.Supports=function()probes=probes+1;return true end
  eq(B.Function("character","Gauge"),originalGauge);eq(probes,1)
  eq(B.Call("character","Gauge",1),.5);eq(probes,1)
  hs.UI.character.Gauge=function()return .25 end
  eq(B.Call("character","Gauge",1),.25)
  hs.UI.character.Gauge=nil
  eq(B.Call("character","Gauge",1),nil);eq(probes,2)
  hs.UI.Supports,hs.UI.character.Gauge=originalSupport,originalGauge
end
for _,screen in ipairs({"InventoryWindow","PlayerWindow","HotButtonWnd","HotButtonWnd10","Chat32","ItemDisplayWindow#6"})do eq(P.Handles(screen),true)end
eq(P.Handles("OtherWindow"),false)
do
  local originalGauge=hs.UI.character.Gauge
  local originalChild=hs.UI.windows.ChildGauge
  local originalClick=hs.UI.windows.ClickChild
  local originalShown=hs.UI.windows.ChildShown
  local reads,hp=0,.25
  local visibilityReads,visible=0,true
  hs.UI.character.Gauge=function(kind)eq(kind,1);reads=reads+1;return hp,"HP" end
  hs.UI.windows.ChildGauge=function(_,name)if name=="NativeGauge"then return .75,"Override" end end
  hs.UI.windows.ChildShown=function(_,name)
    visibilityReads=visibilityReads+1
    if name=="PlayerHP" then return visible end
  end
  hs.UI.windows.ClickChild=function()hp=.5;visible=false;return true end
  local player={type="Screen",rect={w=100,h=70}}
  local box={x=0,y=0,w=100,h=70,s=1}
  local titled={name="PlayerHP",eqType="1"}
  local alias={name="PlayerHP overlay",eqType="1"}
  eq(P.Draw("PlayerWindow",player,context.instance,box,{Draw=function(screen)
    local view=P.FixedPlayerReads()
    eq(type(view),"table")
    P.AfterControl=function()end
    eq(P.FixedPlayerReads(),nil)
    P.AfterControl=nil
    local control=P.DrawControl
    P.DrawControl=function()return true end
    eq(P.FixedPlayerReads(),nil)
    P.DrawControl=control
    view.paintingPlayer=true
    eq(P.FixedPlayerReads(),nil)
    eq(P.Draw("PlayerWindow",player,context.instance,box,{Draw=function()
      eq(P.FixedPlayerReads(),nil)
      return true
    end}),true)
    view.paintingPlayer=nil
    eq(P.FixedPlayerReads(),view)
    eq(B.Gauge(screen,titled),.25);eq(B.Gauge(screen,alias),.25);eq(reads,1)
    eq(B.Shown(screen,titled),true);eq(B.Shown(screen,titled),true);eq(visibilityReads,1)
    eq(B.Shown(screen,{name="AuthoredHidden",fields={Visible=false}}),false)
    eq(B.Gauge(screen,{name="NativeGauge",eqType="1"}),.75);eq(reads,1)
    eq(B.Click(screen,titled,"left"),true)
    eq(B.Shown(screen,titled),false);eq(visibilityReads,3)
    eq(B.Gauge(screen,alias),.5);eq(reads,2)
    return true
  end}),true)
  hp=.625
  eq(B.Gauge("PlayerWindow",alias),.625);eq(reads,3)
  visible=true
  eq(B.Shown("PlayerWindow",titled),true);eq(visibilityReads,4)
  hs.UI.character.Gauge,hs.UI.windows.ChildGauge,hs.UI.windows.ClickChild=originalGauge,originalChild,originalClick
  hs.UI.windows.ChildShown=originalShown
end
local plan={type="Screen",rect={w=300,h=200},children={}}
for _,screen in ipairs({"InventoryWindow","PlayerWindow","HotButtonWnd","Chat1","ItemDisplayWindow"})do
  local ok=P.CanDraw(screen,plan,context.instance);eq(ok,true)
end
do
  local queries,show=0,false
  local original=hs.UI.windows.ChildShown
  hs.UI.windows.ChildShown=function(_,name)
    queries=queries+1
    if name=="Deferred"then return show end
  end
  local nested={type="Screen",name="Deferred",children={{type="Gauge",name="PlayerHP"}}}
  local packaged={type="Screen",_packColorsNormalized=true,children={nested}}
  eq(P.CanDraw("PlayerWindow",packaged),true)
  eq(P.CanDraw("PlayerWindow",packaged),true)
  eq(queries,0)
  eq(B.Shown("PlayerWindow",nested),false)
  show=true
  eq(B.Shown("PlayerWindow",nested),true)
  local special={type="Screen",_packColorsNormalized=true,children={{type="Screen",name="Deferred",children={{type="Editbox"}}}}}
  show=false;eq(P.CanDraw("PlayerWindow",special),true)
  show=true;eq(P.CanDraw("PlayerWindow",special),false)
  hs.UI.windows.ChildShown=original
end
local inventoryTabs=hs.UI.windows.TabPage
hs.UI.windows.TabPage=function(_,name)if name=="IW_Subwindows"then return 0 end end
hs.UI.windows.SetTabPage=function()record("unexpected-tab-action")end
hs.UI.windows.ListInfo=function(_,name)if name=="AltCurr_PointList"then return 0,3 end end
hs.UI.windows.ListRow=function()return {}end
hs.UI.windows.ListClick=function()record("unexpected-list-action")end
local inventoryPlan={type="Screen",rect={w=428,h=500},children={{type="TabBox",name="IW_Subwindows",children={
  {type="Page",children={{type="Listbox",name="EI_ItemList"},{type="Listbox",name="ProgressionList"},
    {type="Listbox",name="AltCurr_PointList"}}}}}}}
eq(P.CanDraw("InventoryWindow",inventoryPlan,context.instance),true)
eq(count("unexpected-tab-action"),0);eq(count("unexpected-list-action"),0)
inventoryPlan.children[1].name="InventedTabs"
eq(P.CanDraw("InventoryWindow",inventoryPlan,context.instance),true) -- visual tabs may keep local state
inventoryPlan.children[1].name="IW_Subwindows"
eq(count("click"),0);eq(count("submit"),0)
eq(P.InventorySlot({slot="inventory/Equip 0"}),0)
eq(P.InventorySlot({slot="inventory/General 9"}),32)
eq(P.InventorySlot({slot="inventory/General 10"}),nil)
do
  local shown,release=hs.UI.windows.ChildShown,ui.IsMouseReleased
  local node={name="InvSlot13",type="InvSlot",slot="inventory/Equip 13"}
  local value,reads,released=true,0,false
  ui.IsMouseReleased=function()return released end
  hs.UI.windows.ChildShown=function()reads=reads+1;return value end
  local box={x=0,y=0,w=428,h=500,s=1}
  local function draw(body)
    return P.Draw("InventoryWindow",inventoryPlan,context.instance,box,{Draw=body},
      {plan=inventoryPlan,frame=frame,absent={},width=428})
  end
  draw(function()
    eq(B.Shown("InventoryWindow",node),true);eq(B.Shown("InventoryWindow",node),true);eq(reads,1)
    value=false;P.Click("InventoryWindow",node)
    eq(B.Shown("InventoryWindow",node),false);eq(reads,2)
    return true
  end)
  value=true
  draw(function()eq(B.Shown("InventoryWindow",node),true);eq(reads,3);return true end)
  released=true
  draw(function()
    eq(B.Shown("InventoryWindow",node),true);value=false
    eq(B.Shown("InventoryWindow",node),false);eq(reads,5);return true
  end)
  released=false
  eq(pcall(draw,function()error("abort slot paint")end),false)
  eq(P.Shown("InventoryWindow",node),nil)
  hs.UI.windows.ChildShown,ui.IsMouseReleased=shown,release
end
eq(P.InventorySlot({slot=-1}),nil)
eq(B.UseHostRect("ItemDisplayWindow",{name="IDW_ModButton"}),false)
local enabled,checked,value,maximum=B.State("InventoryWindow",{name="IW_Destroy",fields={}})
eq(enabled,true);eq(checked,false);eq(value,17);eq(maximum,99)
eq(B.State("InventoryWindow",{name="UnknownAction",type="Button"}),false)
do
  local api=hs.UI.windows
  local state,show=api.ChildState,api.Show
  local available,enabled,missing=true,true,false
  api.ChildState=function(screen,name)
    if screen~="InventoryWindow" then if not missing then return true end;return end
    if name=="IW_CrystalBalances" then return true,available end
    if name=="IW_CreateRadiant" or name=="IW_CreateEbon" or name=="IW_ReclaimCrystals" then return enabled end
    return true
  end
  api.Show=function(window,value)record("openInventoryTool",window,value)end
  for name,action in pairs({IW_GoodPoints="IW_CreateRadiant",IW_EvilPoints="IW_CreateEbon",
      IW_ReclaimButton="IW_ReclaimCrystals"}) do
    local button={name=name,type="Button"}
    local clicks=count("click")
    available=false
    eq(B.State("InventoryWindow",button),false)
    eq(B.Click("InventoryWindow",button,"left"),false)
    available,enabled=true,false
    eq(B.State("InventoryWindow",button),false)
    eq(B.Click("InventoryWindow",button,"left"),false)
    enabled=true
    eq(B.State("InventoryWindow",button),true)
    eq(B.Click("InventoryWindow",button,"right"),false)
    eq(B.Click("InventoryWindow",button,"left",true),false)
    eq(count("click"),clicks)
    eq(B.Click("InventoryWindow",button,"left"),true)
    eq(count("click"),clicks+1);eq(calls[#calls][3],action);eq(calls[#calls][4],"left")
  end
  for name,window in pairs({IW_Achievements="AchievementsWnd",IW_PlotItems="RealEstateItemsWnd",
      Hailstone_AdvancedInventory="InventoryManagerWnd"}) do
    local button={name=name,type="Button"}
    missing=true
    eq(B.State("InventoryWindow",button),false);eq(B.Click("InventoryWindow",button,"left"),false)
    missing=false
    eq(B.State("InventoryWindow",button),true)
    eq(B.Click("InventoryWindow",button,"right"),false)
    eq(B.Click("InventoryWindow",button,"left"),true)
    eq(calls[#calls][2],window);eq(calls[#calls][3],true)
  end
  eq(count("openInventoryTool"),3)
  api.ChildState,api.Show=state,show
end
eq(B.Events("PlayerWindow",{name="PlayerHP"}).right,true)
eq(B.Events("PlayerWindow",{name="PlayerMana"}).left,true)
eq(B.DrawControl("InventoryWindow",{type="InvSlot",slot="inventory/Equip 13"},{x=9,y=11,w=40,h=40,s=1},context.instance,{}),true)
eq(calls[#calls][1],"invslot");eq(calls[#calls][2],13);eq(calls[#calls][4],9);eq(calls[#calls][5],11)
eq(calls[#calls][8],nil);eq(context.instance.sourceSlotNode,nil)
local invSlot=modules["lib/items.lua"].InvSlot
context.instance.sourceSlotNode="outer-slot"
modules["lib/items.lua"].InvSlot=function()error("slot helper failure")end
eq(pcall(P.DrawControl,"InventoryWindow",{type="InvSlot",slot=13},{x=0,y=0,w=40,h=40,s=1},context.instance,{}),false)
eq(context.instance.sourceSlotNode,"outer-slot")
context.instance.sourceSlotNode=nil;modules["lib/items.lua"].InvSlot=invSlot
do
  local items=modules["lib/items.lua"]
  local oldHas=hs.UI.inventory.HasSlot
  local owner=context.instance
  local box={x=9,y=11,w=40,h=38,s=1}
  local cell={type="InvSlot",slot="inventory/Equip 23/0",art={background="Well"}}
  local available,draws,wells=true,0,0
  local probe={Animation=function(instance,art,at)
    eq(art,"Well");eq(at,box);wells=wells+1;return true
  end}
  hs.UI.inventory.HasSlot=function(parent,index)
    eq(parent,23);eq(index,0);return available
  end
  items.DrawInvSlot=function(parent,index,x,y,size)
    eq(parent,23);eq(index,0);eq(x,9);eq(y,11);eq(size,38)
    eq(owner.sourceSlotNode,cell);draws=draws+1
  end
  eq(P.InventorySlot(cell),nil)
  eq(P.DrawControl("InventoryWindow",cell,box,owner,probe),true)
  eq(draws,1);eq(wells,0);eq(owner.sourceSlotNode,nil)
  available=false
  eq(P.DrawControl("InventoryWindow",cell,box,owner,probe),true)
  hs.UI.inventory.HasSlot=nil
  eq(P.DrawControl("InventoryWindow",cell,box,owner,probe),true)
  eq(draws,1);eq(wells,2)
  for _,invalid in ipairs({"inventory/Equip 22/0","inventory/Equip 33/0","inventory/Equip 23/-1",
      "inventory/Equip 23/255","inventory/Equip 23/2/1","inventory/Equip 23/0garbage"})do
    cell.slot=invalid
    eq(P.DrawControl("InventoryWindow",cell,box,owner,probe),false)
  end
  eq(draws,1);eq(wells,2)
  hs.UI.inventory.HasSlot=oldHas
  items.DrawInvSlot=nil
end
local doll={type="Screen",name="IW_CharacterView",fields={Style_Border=true}}
local dollPaints=0
eq(P.DrawControl("InventoryWindow",doll,{x=9,y=11,w=40,h=60,s=1},context.instance,
  {PaintControl=function(screen,node,at,owner)
    eq(screen,"InventoryWindow");eq(node,doll);eq(at.x,9);eq(owner,context.instance);dollPaints=dollPaints+1
  end}),true)
eq(dollPaints,1)
do
  local oldImage,oldHover,oldTip,oldButton=ui.DrawImage,ui.IsItemHovered,ui.SetTooltip,ui.InvisibleButton
  local oldPortrait,oldShown=hs.UI.character.Portrait,hs.UI.windows.ChildShown
  local texture,tip,drew,artwork,requests,clicked={},nil,nil,0,0,false
  local box={x=9,y=11,w=100,h=152,s=1.25}
  local rr={PaintControl=function()end,ChromeInsets=function(n,inst,s)
    eq(n,doll);eq(s,1.25);return{left=2,right=3,top=4,bottom=5}
  end,DrawChildren=function(_,n,_,client)
    eq(n,doll);eq(client.x,11);eq(client.w,95);eq(client.h,143);artwork=artwork+1
  end}
  ui.DrawImage=function(...)drew={...}end
  ui.SetTooltip=function(text)tip=text end
  ui.IsItemHovered=function()return true end
  ui.InvisibleButton=function(key,w,h)
    eq(key,"##source-doll");eq(w,100);eq(h,152)
    return clicked
  end
  local function render()
    drew,tip=nil,nil
    eq(P.DrawControl("InventoryWindow",doll,box,context.instance,rr),true)
  end
  render();eq(drew,nil);eq(tip:find("unavailable",1,true)~=nil,true)
  hs.UI.character.Portrait=function(w,h)
    eq(w,95);eq(h,143);requests=requests+1
    return texture
  end
  doll.fields.TooltipReference="Equip here"
  doll.children={{type="StaticAnimation",name="ClassAnim",fields={},art={animation=""}}}
  clicked=true;render();clicked=false
  eq(drew[1],texture);eq(drew[2],11);eq(drew[3],15);eq(drew[4],106);eq(drew[5],158)
  eq(drew[6],0);eq(drew[7],0);eq(drew[8],1);eq(drew[9],1);eq(tip,"Equip here")
  local event=calls[#calls]
  eq(event[1],"click");eq(event[2],"InventoryWindow");eq(event[3],"IW_CharacterView");eq(event[4],"left")
  texture=nil;render();eq(drew,nil);eq(tip:find("unavailable",1,true)~=nil,true)
  texture={};render();eq(drew[1],texture);eq(requests,3)
  hs.UI.windows.ChildShown=function()return nil end
  doll.children[1].art.animation="SkinPortrait"
  render();eq(artwork,1);eq(drew,nil);eq(requests,3);eq(tip,"Equip here")
  doll.children[1].name="Background"
  render();eq(artwork,2);eq(drew[1],texture);eq(requests,4)
  doll.children[1].name="Inv_Portrait";doll.children[1].fields.Visible=false
  render();eq(drew[1],texture)
  ui.DrawImage,ui.IsItemHovered,ui.SetTooltip,ui.InvisibleButton=oldImage,oldHover,oldTip,oldButton
  hs.UI.character.Portrait,hs.UI.windows.ChildShown=oldPortrait,oldShown
end
local box={x=12,y=30,w=300,h=120,s=1}
P.Frame();focus="/tell Friend ";input="hello";enter=true
eq(P.DrawControl("Chat1",{name="CWChatInput",type="Editbox"},box,context.instance,{}),true)
eq(count("submit"),1);eq(count("focus"),1)
local submitted=calls[#calls];eq(submitted[1],"submit");eq(submitted[2],1);eq(submitted[3],"hello")
input="ambiguous";enter=true
P.DrawControl("Chat1",{name="CWChatInput",type="Editbox"},box,context.instance,{})
eq(count("submit"),1)
P.DrawControl("Chat1",{name="CWChatOutput",type="STMLbox"},box,context.instance,{})
eq(count("link"),1);eq(count("pushfont"),count("popfont"));eq(count("beginchild"),count("endchild"))
do
  local oldScroll,oldInput=ui.SetScrollY,ui.InputText
  local scrolled,styles=nil,0
  local layer={
    ChatRegion=function(_,_,r)return r.x+2,r.y+2,r.w-16,r.h-4,8,23 end,
    BeginChatInput=function()styles=styles+1;return "token",1,true end,
    EndChatInput=function(t,v,clear)eq(t,"token");eq(v,1);eq(clear,true);styles=styles-1 end,
  }
  ui.SetScrollY=function(y)scrolled=y end
  local followed=count("follow")
  P.DrawControl("Chat1",{name="CWChatOutput",type="STMLbox"},box,context.instance,layer)
  eq(scrolled,23);eq(count("follow"),followed)
  ui.InputText=function()error("fixture chat failure")end
  local ok,why=pcall(P.DrawControl,"Chat1",{name="CWChatInput",type="Editbox"},box,context.instance,layer)
  eq(ok,false);eq(why:find("fixture chat failure",1,true)~=nil,true);eq(styles,0)
  ui.SetScrollY,ui.InputText=oldScroll,oldInput
end
local R={Draw=function(screen,p,instance,content,adapter)
  eq(context.sourceManagedPanel==true,false)
  eq(adapter,P);record("sourcebody",content.x,content.y,content.w,content.h,content.s);return true
end,DrawChildren=function(screen,p)record("extra",p.children[1].name)end,
  PushStyle=function()record("chatstyle");return "style"end,PopStyle=function(token)eq(token,"style");record("endchatstyle")end}
local ordinaryAudits=0
R.VisitChildren=function()ordinaryAudits=ordinaryAudits+1 end
eq(P.Draw("PlayerWindow",plan,context.instance,{x=12,y=30,w=300,h=200,s=1},R),true)
local _,height=P.Size("Chat1",plan);eq(height,224)
P.Draw("Chat1",plan,context.instance,{x=12,y=30,w=300,h=224,s=1},R)
eq(ordinaryAudits,0)
R.VisitChildren=nil
local body;for _,call in ipairs(calls)do if call[1]=="sourcebody"then body=call end end
eq(body[3],54);eq(body[5],200)
eq(count("button"),2);eq(count("chatcombo"),0)
windows[1].tab=2
windows[1].tabs={{title="Main"},{title="Combat"},{title="Loot"},{title="Tradeskills",unread=true}}
frame=frame+1
selectedTabLabel="* Tradeskills##source-tab4"
P.Draw("Chat1",plan,context.instance,{x=12,y=30,w=100,h=224,s=1.5},R)
eq(count("button"),2);eq(count("chatcombo"),1);eq(count("chatoption"),4)
eq(count("tabfocus"),1);eq(count("endcombo"),1);eq(count("tab"),1)
eq(count("chatstyle"),1);eq(count("endchatstyle"),1)
do
  local original=hs.UI.chat.Text
  local versions={}
  hs.UI.chat.Text=function(_,version)
    versions[#versions+1]=version
    return 10,{"replacement transcript"},true,1
  end
  windows[1].tabs[2].slot=7
  local output={name="CWChatOutput",type="STMLbox"}
  P.DrawControl("Chat1",output,box,context.instance,{})
  P.DrawControl("Chat1",output,box,context.instance,{})
  windows[1].tabs[2].slot=8
  P.DrawControl("Chat1",output,box,context.instance,{})
  eq(versions[1],-1);eq(versions[2],10);eq(versions[3],-1)
  hs.UI.chat.Text=original
end
do
  local tab=windows[1].tabs[2]
  local output={name="CWChatOutput",type="STMLbox",fields={Style_VScroll=true,Style_Border=true}}
  local stml,chat=modules["lib/stml.lua"],hs.UI.chat
  local oldDraw,oldFont,oldChild,oldScroll=stml.DrawLines,ui.PushChatFont,ui.BeginChild,ui.SetScrollY
  local oldText,oldInfo,oldPage=chat.Text,chat.Info,chat.Page
  local font,face,page,group=3,"First",1,true
  local key,flags,scrolled,region,requested,scroll,managed
  local layer={ChatRegion=function(_,node,r,c)
    region=node
    eq(node.fields.Style_Border,true)
    if node.fields.Style_VScroll then c.grab=5;return r.x,r.y,r.w-14,r.h,8,requested end
    eq(c.grab,nil)
    return r.x,r.y,r.w,r.h,8
  end}
  local function draw()
    frame=frame+1
    P.DrawControl("Chat1",output,box,context.instance,layer)
  end
  chat.FontFace=function(slot)eq(slot,1);return face end
  chat.Info=function()return font end
  chat.Page=function()return page end
  chat.Text=function(slot,version,names,stamps,since,groups,format)
    eq(slot,1);eq(names,true);eq(since,true);eq(groups,format);managed=format
    if format then eq(stamps,nil) else eq(stamps,true) end
    return version
  end
  ui.WindowFlags.NoScrollbar=16
  ui.ScrollChatTab=function(...)scroll={...};scrolled=nil end
  ui.SetScrollY=function(y)scrolled=y end
  ui.PushChatFont=function(index,family)eq(index,font);eq(family,face);oldFont()end
  ui.BeginChild=function(id,w,h,border,value)
    flags=value;eq(w,tab.scrollbar and box.w-14 or box.w)
    return oldChild(id,w,h,border,value)
  end
  stml.DrawLines=function(_,_,_,k,link)
    key=k
    if group then link({1003,"group"});group=false end
  end
  local followed=count("follow")
  tab.slot,tab.scrollbar=9,true
  draw()
  eq(managed,true);eq(region,output);eq(flags,8);eq(scrolled,nil)
  eq(scroll[1],1);eq(scroll[2],9);eq(scroll[3],1);eq(scroll[4],172)
  eq(scroll[5],false);eq(scroll[6],true)
  -- Hidden tabs keep the authored border but no active thumb or reserved width.
  tab.scrollbar=false;page=nil
  draw()
  eq(scroll[6],true);eq(flags,24);eq(region.fields.Style_VScroll,false)
  eq(output.fields.Style_VScroll,true)
  local hidden,stable=region,key
  draw()
  eq(scroll[6],false);eq(region,hidden);eq(key,stable)
  -- These changes require a rewrap even when the glyph probe measures the same.
  face="Second";draw();eq(key~=stable,true);stable=key
  viewport.fontRevision=2;draw();eq(key~=stable,true);stable=key
  font=4;draw();eq(key~=stable,true)
  tab.slot,tab.scrollbar,requested=8,true,42
  draw()
  eq(scroll[2],8);eq(scroll[5],false);eq(scrolled,42)
  eq(region,output);eq(flags,8);eq(count("follow"),followed)
  -- Older clients retain page keys and the global timestamp preference.
  ui.ScrollChatTab,chat.FontFace,face=nil,nil,nil
  settings["chat.timestamps"]="1";requested=nil;page=1
  draw()
  eq(managed,false);eq(scrolled,172)
  tab.scrollbar,ui.WindowFlags.NoScrollbar,viewport.fontRevision,settings["chat.timestamps"]=nil,nil,nil,nil
  stml.DrawLines,ui.PushChatFont,ui.BeginChild,ui.SetScrollY=oldDraw,oldFont,oldChild,oldScroll
  chat.Text,chat.Info,chat.Page=oldText,oldInfo,oldPage
end
do
  -- A retained frame must not freeze the thumb at the previous child
  -- range. These are the initial, provisional and settled HUD20 ranges.
  local oldY,oldMax,oldRedraw,oldText=ui.GetScrollY,ui.GetScrollMaxY,ui.RedrawIn,hs.UI.chat.Text
  local y,maximum,version,redraws=0,0,11,0
  local paintedY,paintedMax,requested
  local output={name="CWChatOutput",type="STMLbox"}
  local layer={ChatRegion=function(_,_,r,c)
    paintedY,paintedMax=c.scrollY,c.scrollMax
    return r.x,r.y,r.w-14,r.h,8,requested
  end}
  ui.GetScrollY=function()return y end
  ui.GetScrollMaxY=function()return maximum end
  ui.RedrawIn=function(seconds)eq(seconds,0);redraws=redraws+1 end
  hs.UI.chat.Text=function(_,known)
    if known==version then return version end
    return version,{"line"},true,1
  end
  local function draw(expected)
    frame=frame+1
    P.DrawControl("Chat1",output,box,context.instance,layer)
    eq(redraws,expected)
  end
  draw(1)
  y,maximum=359,359;draw(2);eq(paintedMax,0)
  y,maximum=355,355;draw(3);eq(paintedMax,359)
  draw(3);eq(paintedY,355);eq(paintedMax,355)
  y=140;draw(4);draw(4);eq(paintedY,140)
  requested=100;draw(5)
  requested=nil;y=100;draw(5);eq(paintedY,100)
  version=12;draw(6);draw(6)
  ui.GetScrollY,ui.GetScrollMaxY,ui.RedrawIn,hs.UI.chat.Text=oldY,oldMax,oldRedraw,oldText
end
for _,call in ipairs(calls)do
  if call[1]=="chatcombo"then eq(call[3],"Combat")end
  if call[1]=="tab"then eq(call[2],1);eq(call[3],4)end
end
selectedTabLabel=nil
windows[1].tab=1;windows[1].tabs={{title="Main"},{title="Combat"}}
frame=frame+1
clicked=true
P.Draw("ItemDisplayWindow#2",plan,context.instance,{x=0,y=0,w=300,h=228,s=1},R)
eq(count("transfer"),1);eq(P.Size("ItemDisplayWindow#2",plan),300)
P.OpenTools("InventoryWindow")
P.Tools("InventoryWindow","Inventory",function(x,y,w,h,s)record("tools",x,y,w,h,s)end,function()return 500,600 end,1)
eq(count("begin"),1);eq(count("end"),1);eq(count("tools"),1)
local toolsSize;for _,call in ipairs(calls)do if call[1]=="toolsize"then toolsSize=call end end
eq(toolsSize[2],524);eq(toolsSize[3],648)
P.OpenTools("PlayerWindow")
local ok=pcall(P.Tools,"PlayerWindow","Player",function()error("controlled")end,function()return 100,100 end,1)
eq(ok,false);eq(count("begin"),count("end"))

-- Exercise the actual bridge rather than substituting the existing Modern body:
-- source outer size, physical chrome insets and original size preparation coexist.
local sizes,fallbacks,panels,clipDepth=0,0,0,0
local chromeError=false
local nativeOptions,savedSize,placed=false,nil,false
local authoredPlan={type="Screen",rect={x=11,y=13,w=300,h=200},fields={Style_Titlebar=true},children={}}
context.renderer=R
R.Resolve=function()return authoredPlan end
R.TrackWindow=function()end
local genericAudits=0
R.CanDraw=function()genericAudits=genericAudits+1;return false,"generic path must not replace the major presenter"end
R.ChromeInsets=function(_,_,s)return {left=3*s,right=5*s,top=17*s,bottom=7*s,titleHeight=17*s}end
R.WindowChrome=function(_,title,outer)
  record("chrome",outer.x,outer.y,outer.w,outer.h,outer.s)
  if chromeError then error("chrome failure")end
end
hs.UI.windows.Shown=function()return true end
ui.PushClipRect=function()clipDepth=clipDepth+1 end
ui.PopClipRect=function()clipDepth=clipDepth-1 end
ui.MenuItem=function()return false end
local base={T={Hit=function()return false end}}
base.Window=function(screen,title,opts,body)
  if hs.UI.windows.Shown(screen)==false then record("closed-window",screen,opts,body);return end
  nativeOptions=opts
  local w,h=opts.size(1.5)
  if savedSize and opts.grow then w,h=opts.grow(savedSize[1],savedSize[2],1.5)end
  if opts.panel~=false then panels=panels+1 end
  opts.rolled=false
  local x,y=20,30
  if opts.place then
    local px,py=opts.place(viewport.width,viewport.height,w*1.5,h*1.5,1.5)
    if placed then x=math.max(0,math.min(px,viewport.width-w*1.5));y=math.max(0,math.min(py,viewport.height-h*1.5))
    else eq(px,16.5);eq(py,19.5)end
  end
  body(x,y,w*1.5,h*1.5,1.5)
end
base.Dialog=function()fallbacks=fallbacks+1 end
hs.UI.interfaces={LoadBase=function(path)eq(path,"lib/hud.lua");return base end}
modules["lib/pack_context.lua"]=context
modules["lib/pack_source_presenters.lua"]=P
local hud=originalDofile(root.."/shared/hud.lua")
do
  local originalShown=hs.UI.windows.Shown
  hs.UI.windows.Shown=function()return false end
  local options={}
  local body=function()error("closed window drew a body")end
  hud.Window("FixtureClosed","Closed",options,body)
  local closed=calls[#calls]
  eq(closed[1],"closed-window");eq(closed[3],options);eq(closed[4],body)
  eq(context.paths.FixtureClosed,nil)
  hs.UI.windows.Shown=originalShown
end
local opts={size=function()sizes=sizes+1;return 500,600 end,resizable={240,180},
  place=function(W,H,w,h,s,x,y)return x,y end}
hud.Dialog("ItemDisplayWindow","Item",opts,function()fallbacks=fallbacks+1 end)
eq(sizes,1);eq(fallbacks,0);eq(panels,0);eq(context.paths.ItemDisplayWindow,"source")
opts.bodyOnlySize=true
hud.Dialog("ItemDisplayWindow","Item",opts,function()fallbacks=fallbacks+1 end)
eq(sizes,1);eq(fallbacks,0)
opts.bodyOnlySize=nil
eq(context.sourceManagedPanel,nil);eq(clipDepth,0)
for _,entry in ipairs(calls)do if entry[1]=="sourcebody"then body=entry end end
eq(body[2],24.5);eq(body[3],55.5);eq(body[4],438);eq(body[5],264)
context.sourceManagedPanel="outer owner"
chromeError=true
ok=pcall(hud.Dialog,"ItemDisplayWindow","Item",opts,function()fallbacks=fallbacks+1 end)
eq(ok,false);eq(context.sourceManagedPanel,"outer owner");eq(clipDepth,0);eq(fallbacks,0)

-- Tall authored hotbars fit with one scale shared by chrome, source hits and
-- glyphs. The source plan itself and saved dimensions remain untouched.
chromeError=false;placed=true;context.sourceManagedPanel=nil
viewport={width=1280,height=720,uiScale=1.5,alt=false}
authoredPlan={type="Screen",rect={x=11,y=13,w=61,h=506},fields={},children={}}
for n=1,12 do authoredPlan.children[n]={type="HotButton",name="HB_Button"..n,rect={x=0,y=(n-1)*40,w=40,h=40}}end
hud.Window("HotButtonWnd","Hotbuttons",{size=function()return 620,58 end},function()error("Modern primary body must not draw")end)
local chrome
for _,entry in ipairs(calls)do
  if entry[1]=="sourcebody"then body=entry elseif entry[1]=="chrome"then chrome=entry end
end
eq(math.floor(chrome[5]+.5),702)
eq(chrome[3]+chrome[5]<=viewport.height,true)
eq(chrome[6],body[6]);eq(math.abs(chrome[6]-702/506)<.000001,true)
eq(authoredPlan.rect.h,506);eq(nativeOptions.fit,false)
local restored=calls[#calls];eq(restored[1],"fontscale");eq(restored[2],1)
eq(genericAudits,0)

-- Scroll-capable authored bodies preserve their virtual extent when a player
-- has saved a smaller frame; all child and font scopes close on draw failure.
authoredPlan={type="Screen",rect={x=0,y=0,w=300,h=400},fields={Style_VScroll=true,Style_HScroll=true},children={}}
savedSize={200,160}
local childBefore=count("beginchild")
hud.Dialog("ItemDisplayWindow","Item",{size=function()return 500,600 end,resizable={32,32}},function()end)
eq(count("beginchild"),childBefore+1);eq(count("beginchild"),count("endchild"))
local extent
for _,entry in ipairs(calls)do if entry[1]=="extent"then extent=entry end end
eq(extent[2],438);eq(extent[3],564)
local draw=R.Draw
R.Draw=function()error("controlled source failure")end
ok=pcall(hud.Dialog,"ItemDisplayWindow","Item",{size=function()return 1,1 end,resizable={32,32}},function()end)
eq(ok,false);eq(count("beginchild"),count("endchild"));eq(context.sourceManagedPanel,nil)
restored=calls[#calls];eq(restored[1],"fontscale");eq(restored[2],1)
R.Draw=draw;savedSize=nil
local before=count("beginchild")
P.ContentSize=function()error("controlled content query")end
ok=pcall(hud.Dialog,"ItemDisplayWindow","Item",{size=function()return 1,1 end,resizable={32,32}},function()end)
eq(ok,false);eq(count("beginchild"),before);eq(count("beginchild"),count("endchild"))
eq(context.sourceManagedPanel,nil)
restored=calls[#calls];eq(restored[1],"fontscale");eq(restored[2],1)
P.ContentSize=nil

-- The real source solver overrides inherited defaults without overwriting a
-- player's settings. Unknown future windows retain the inherited solver result.
local nativeCalls,mapX=0,nil
local inherited={Solve=function()
  nativeCalls=nativeCalls+1
  return {PlayerWindow={x=900,y=600},FutureWindow={x=70,y=80},Minimap=mapX and {x=mapX,y=0}}
end}
hs.UI.interfaces.LoadBase=function(path)eq(path,"lib/layout.lua");return inherited end
R.Resolve=function(screen)if screen=="PlayerWindow"then return {rect={x=17,y=23,w=200,h=100}}end end
local layout=originalDofile(root.."/shared/layout.lua")
local positions=layout.Solve(1280,720,1.5,{PlayerWindow={w=300,h=150},FutureWindow={w=20,h=20}})
eq(positions.PlayerWindow.x,25.5);eq(positions.PlayerWindow.y,34.5);eq(positions.FutureWindow.x,70)
eq(originalDofile(root.."/shared/layout.lua"),layout)
local locations={PlayerWindow={x=3,y=0},TargetWindow={x=3,y=95},GroupWindow={x=3,y=135},
  ExtendedTargetWnd={x=148,y=135},CastSpellWnd={x=0,y=25},HotButtonWnd={x=0,y=230},Chat1={x=95,y=280}}
R.Resolve=function(screen)local at=locations[screen];return at and {rect=at}end
local frames={PlayerWindow={w=160,h=95},TargetWindow={w=150,h=40},GroupWindow={w=145,h=260},
  ExtendedTargetWnd={w=145,h=260},CastSpellWnd={w=55,h=373},HotButtonWnd={w=525,h=53},Chat1={w=421,h=200}}
local function noOverlap(rects)
  for a,one in pairs(rects)do if frames[a] then
    eq(one.x>=0 and one.y>=0 and one.x+one.w<=1280 and one.y+one.h<=720,true)
    for b,two in pairs(rects)do if frames[b] and a<b then
      eq(one.x+one.w<=two.x or two.x+two.w<=one.x or one.y+one.h<=two.y or two.y+two.h<=one.y,true)
    end end
  end end
end
positions=layout.Solve(1280,720,1,frames);noOverlap(positions)
local again=layout.Solve(1280,720,1,frames)
for name,at in pairs(positions)do if frames[name]then eq(at.x,again[name].x);eq(at.y,again[name].y)end end
settings["hud.pos.GroupWindow"]="900,200"
positions=layout.Solve(1280,720,1,frames)
-- The real HUD uses the setting directly; solver leaves it unchanged and packs
-- unsaved peers around that actual saved rectangle rather than its source root.
eq(settings["hud.pos.GroupWindow"],"900,200")
positions.GroupWindow={x=900,y=200,w=145,h=260};noOverlap(positions)
settings["hud.pos.GroupWindow"]=nil

-- Symmetric candidates keep the first position from the obstacle, so clamped
-- duplicates cannot move a frame to the opposite side of a saved neighbor.
locations.PlayerWindow={x=40,y=0};locations.TargetWindow={x=40,y=0}
local twoFrames={PlayerWindow={w=20,h=20},TargetWindow={w=20,h=20}}
settings["hud.pos.PlayerWindow"]="40,0"
positions=layout.Solve(100,20,1,twoFrames)
eq(positions.TargetWindow.x,66);eq(positions.TargetWindow.y,0)
eq(positions.PlayerWindow.x,40);eq(settings["hud.pos.PlayerWindow"],"40,0")
do
  -- Switching between targets with and without overflow rows can return to
  -- identical geometry. The caller may already have modified the last result.
  local before=nativeCalls
  for i=1,4 do
    local w=i%2==1 and 25 or 20
    twoFrames.PlayerWindow.w=w
    positions.TargetWindow.x=-1
    positions=layout.Solve(100,20,1,twoFrames)
    eq(positions.TargetWindow.x,w==25 and 14 or 66)
    eq(positions.PlayerWindow.w,w)
  end
  twoFrames.Minimap={w=20,h=20}
  mapX=66
  eq(layout.Solve(100,20,1,twoFrames).TargetWindow.x,14)
  mapX=14
  eq(layout.Solve(100,20,1,twoFrames).TargetWindow.x,66)
  mapX=nil;twoFrames.Minimap=nil
  settings["hud.pos.PlayerWindow"]="48,0"
  eq(layout.Solve(100,20,1,twoFrames).TargetWindow.x,22)
  locations.TargetWindow.x=75
  eq(layout.Solve(100,20,1,twoFrames).TargetWindow.x,75)
  eq(layout.Solve(85,20,1,twoFrames).TargetWindow.x,22)
  eq(nativeCalls,before+9)
end
-- If every candidate overlaps, use the least covered position.
locations.TargetWindow.x=0;settings["hud.pos.PlayerWindow"]="0,0"
positions=layout.Solve(25,20,1,twoFrames)
eq(positions.TargetWindow.x,5);eq(positions.TargetWindow.y,0)
eq(settings["hud.pos.PlayerWindow"],"0,0")
settings["hud.pos.PlayerWindow"]=nil

-- Source hotbar settings reshape the actual authored grid. A vertical source
-- does not become the inherited 12-column layout merely by opening the window.
local hot={type="Screen",rect={w=54,h=500},fields={},children={
  {type="TileLayoutBox",name="HB_HotButtonLayout",rect={x=4,y=4,w=40,h=488},anchors={},
    fields={Spacing=4,SecondarySpacing=4},children={}}
}}
for n=1,12 do hot.children[1].children[n]={type="HotButton",name="HB_Button"..n,rect={x=0,y=0,w=36,h=36}}end
local hr={ChromeInsets=function()return {left=2,right=2,top=2,bottom=2}end,
  Geometry=function(node)return node.rect end}
hs.UI.hotbars.Setting=function(_,key)if key=="PercentSize"then return 100 end;return true end
settings["hud.perRow.HotButtonWnd2"]=nil
local hw,hh=P.Size("HotButtonWnd2",hot,context.instance,hr);eq(hw,54);eq(hh,500)
eq(B.Shown("HotButtonWnd2",{name="HB_VerticalBarPageButtons"}),true)
eq(B.Shown("HotButtonWnd2",{name="HB_HorizontalBarPageButtons"}),false)
eq(B.Shown("HotButtonWnd2",{name="HB_InvSlot"}),false)
hs.UI.windows.ChildShown=function()return true end
eq(B.Shown("CastSpellWnd",{name="CSPW_Spell0"}),true)
eq(B.Shown("BuffWindow",{name="Buff0"}),true)
settings["hud.perRow.HotButtonWnd2"]=4
hw,hh=P.Size("HotButtonWnd2",hot,context.instance,hr);eq(hw,160);eq(hh,120)
hs.UI.hotbars.Setting=function(_,key)if key=="PercentSize"then return 150 end;return false end
hw,hh=P.Size("HotButtonWnd2",hot,context.instance,hr);eq(hw,238);eq(hh,178)
eq(B.Shown("HotButtonWnd2",{name="HB_VerticalBarPageButtons"}),false)
eq(B.Shown("HotButtonWnd2",{name="HB_HorizontalBarPageButtons"}),false)
eq(hot.rect.w,54);eq(hot.children[1].children[1].rect.w,36)
local oldHot={type="Screen",rect={w=300,h=100},children={{type="Button",name="HB_Button1",rect={w=36,h=36},fields={}},
  {type="SpellGem",name="HB_SpellGem1",rect={w=36,h=36},eqType="",fields={}}}}
eq(P.CanDraw("HotButtonWnd3",oldHot,context.instance),true)
P.Size("HotButtonWnd3",oldHot,context.instance,hr)
eq(B.Shown("HotButtonWnd3",oldHot.children[2]),false)
do
  -- A wide authored tile can leave only a sliver of the final row showing.
  -- Both the artwork and the input rectangle must fit, at either scale.
  local orig=hs.UI.hotbars.Setting
  local percent,spinner=100,true
  hs.UI.hotbars.Setting=function(_,key)if key=="PercentSize"then return percent end;return spinner end
  local tile={type="TileLayoutBox",name="HB_HotButtonLayout",rect={w=316,h=45},
    fields={Spacing=4,SecondarySpacing=2,SnapToChildren=true},anchors={bottomToTop=false},children={}}
  for n=1,12 do tile.children[n]={type="HotButton",name="HB_Button"..n,rect={w=36,h=30}} end
  local page={type="Label",name="HB_CurrentPageLabel",rect={w=20,h=12}}
  local arrow={type="Button",name="HB_PageLeftButton",rect={w=12,h=12}}
  local template={rightToLeft=false,bottomToTop=false,left=4,right=16,top=0,bottom=0}
  local bar={type="Screen",rect={w=350,h=49},children={tile,page,arrow,
    {name="HB_HorizontalBarTemplate",anchors=template},{name="HB_NoSpinnerBarTemplate",anchors=template}}}
  local render=setmetatable({Draw=function(screen,prepared)
    eq(prepared.children[2].name,"HB_HorizontalCurrentPageLabel")
    eq(P.Shown(screen,prepared.children[2])~=false,spinner)
    eq(P.Shown(screen,prepared.children[3])~=false,spinner)
    return true
  end},{__index=hr})
  for _,scale in ipairs({1,1.5})do
    percent,spinner=100*scale,scale==1
    local w,h=P.Size("HotButtonWnd5",bar,context.instance,render)
    eq(w,4+336*scale);eq(h,4+62*scale)
    eq(P.Draw("HotButtonWnd5",bar,context.instance,{x=0,y=0,w=w-4,h=h-4,s=1},render),true)
  end
  eq(page.name,"HB_CurrentPageLabel");eq(bar.rect.h,49)
  hs.UI.hotbars.Setting=orig
end
eq(oldHot.children[1].type,"Button")
local target,control=B.HotTarget("BandolierWnd",{type="HotButton",eqType="hotbutton/Bar 8/0"})
eq(target,"HotButtonWnd9");eq(control,"HB_Button1")
eq(B.HotTarget("BandolierWnd",{type="HotButton",eqType="hotbutton/Bar 10/0"}),nil)
eq(B.HotTarget("BandolierWnd",{type="HotButton",eqType="hotbutton/Bar 0/12"}),nil)
-- Reachability uses resolved/clipped placements, including selectable pages;
-- hidden/zero-sized authored controls cannot suppress a live fallback slot.
local flow={type="Screen",rect={w=100,h=100},children={}}
for n=1,12 do flow.children[n]={type="HotButton",name="HB_Button"..n,rect={w=40,h=40},unreachable=n>=11}end
local placedDraws,extraNames,extraNodes={},{},{}
local coverageAudits=0
local reach={ChromeInsets=function()return {left=10,right=10,top=10,bottom=10}end,
  VisitChildren=function(screen,p,owner,at,visit,options)
    coverageAudits=coverageAudits+1
    eq(options.allPages,true)
    local function scan(node)
      for _,child in ipairs(node.children or {})do
        if not child.unreachable and not child.sourceReplaced then visit(child,{x=0,y=0,w=40,h=40,s=1},{x=0,y=0,w=40,h=40,s=1})end
        scan(child)
      end
    end
    scan(p)
  end,
  Draw=function(screen,p)placedDraws[#placedDraws+1]=p;return true end,
  DrawChildren=function(screen,p)extraNames[#extraNames+1]=p.children[1].name;extraNodes[#extraNodes+1]=p.children[1] end}
hs.UI.hotbars.Setting=function(_,key)if key=="PercentSize"then return 100 end;return true end
local fw,fh=P.Size("HotButtonWnd4",flow,context.instance,reach)
eq(fw,100);eq(fh,192) -- client80 fits one44px cell per row, not two from outer100
eq(coverageAudits,1)
P.Draw("HotButtonWnd4",flow,context.instance,{x=0,y=0,w=80,h=172,s=1},reach)
eq(coverageAudits,2) -- one fresh host visibility pass during Draw
eq(#extraNames,2);eq(extraNames[1],"HB_Button11");eq(extraNames[2],"HB_Button12")
eq(placedDraws[#placedDraws].children[11].sourceReplaced,true)
eq(P.Shown("HotButtonWnd4",placedDraws[#placedDraws].children[11]),false)
eq(flow.children[11].sourceReplaced,nil)
local legacy={type="Screen",rect={w=60,h=520},children={}}
for n=1,12 do
  legacy.children[n]={type="HotButton",name="HB1_Button"..n,eqType="hotbutton/Bar 0/"..(n-1),rect={w=40,h=40}}
end
local lw,lh=P.Size("HotButtonWnd",legacy,context.instance,reach)
eq(lw,60);eq(lh,520)
P.Draw("HotButtonWnd",legacy,context.instance,{x=0,y=0,w=40,h=520,s=1},reach)
eq(#extraNames,2) -- all 12 authored identities already exist
eq(placedDraws[#placedDraws].children[12].name,"HB1_Button12")
do
  local layout={}
  local previous=coverageAudits
  P.Size("HotButtonWnd",legacy,context.instance,reach,layout)
  P.Draw("HotButtonWnd",legacy,context.instance,{x=0,y=0,w=40,h=520,s=1},reach,layout)
  eq(coverageAudits,previous+1)
  eq(layout.plan,nil)
  P.Size("HotButtonWnd",legacy,context.instance,reach,layout)
  frame=frame+1
  P.Draw("HotButtonWnd",legacy,context.instance,{x=0,y=0,w=40,h=520,s=1},reach,layout)
  eq(coverageAudits,previous+3)
end
do
  local authored={type=legacy.type,rect=legacy.rect,children=legacy.children,_packColorsNormalized=true}
  local layout={}
  local box={x=0,y=0,w=40,h=520,s=1}
  local previous=coverageAudits
  for _=1,2 do
    P.Size("HotButtonWnd",authored,context.instance,reach,layout)
    P.Draw("HotButtonWnd",authored,context.instance,box,reach,layout)
    frame=frame+1
  end
  eq(coverageAudits,previous+1) -- static packaged slots retain their coverage between frames
  local setting=hs.UI.hotbars.Setting
  hs.UI.hotbars.Setting=function(bar,key)
    if key=="ShowSpinner"then return false end
    return setting(bar,key)
  end
  P.Size("HotButtonWnd",authored,context.instance,reach,layout)
  P.Draw("HotButtonWnd",authored,context.instance,box,reach,layout)
  eq(coverageAudits,previous+2) -- changing chrome/slot configuration rebuilds the plan
  hs.UI.hotbars.Setting=setting
end
do
  -- Preparing a source graph resolves canonical slot identities once. Coverage
  -- remains live for non-packaged/flow graphs without reparsing each slot on
  -- every Size, Draw and visibility pass.
  local authored={type="Screen",rect={w=60,h=520},children={}}
  for n=1,12 do
    authored.children[n]={type="HotButton",name="Legacy7_"..n,eqType="hotbutton/Bar 6/"..(n-1),rect={w=40,h=40}}
  end
  for _,node in ipairs({
    {type="HotButton",name="Foreign",eqType="hotbutton/Bar 0/0"},
    {type="HotButton",name="HB_Button99"},
    {type="InvSlot",name="HB_InvSlot1"},{type="SpellGem",name="HB_SpellGem1"},
    {type="Page",name="HB_VerticalBarPageButtons"},{type="Page",name="HB_HorizontalBarPageButtons"},
    {type="Page",name="HB_HorizontalBarTemplate"},{type="Label",name="Decoration"},
  })do node.rect={w=40,h=40};authored.children[#authored.children+1]=node end
  local r={};for key,value in pairs(reach)do r[key]=value end
  local target,setting,childShown=B.HotTarget,hs.UI.hotbars.Setting,hs.UI.windows.ChildShown
  local parsed,percent,spinner=0,100,true
  B.HotTarget=function(...)parsed=parsed+1;return target(...)end
  hs.UI.hotbars.Setting=function(_,key)return key=="PercentSize"and percent or spinner end
  local function paint()
    P.Size("HotButtonWnd7",authored,context.instance,r)
    P.Draw("HotButtonWnd7",authored,context.instance,{x=0,y=0,w=40,h=500,s=1},r)
    return placedDraws[#placedDraws]
  end
  local prepared=paint()
  eq(parsed,14)
  eq(P.Shown("HotButtonWnd7",prepared.children[1]),nil)
  for _,n in ipairs({15,16,18,19})do eq(P.Shown("HotButtonWnd7",prepared.children[n]),false)end
  eq(P.Shown("HotButtonWnd7",prepared.children[17]),true)
  eq(P.Shown("HotButtonWnd7",prepared.children[20]),nil)
  prepared.children[1].sourceReplaced=true
  eq(P.Shown("HotButtonWnd7",prepared.children[1]),false)
  prepared.children[1].sourceReplaced=nil
  hs.UI.windows.ChildShown=function()return false end
  eq(B.Shown("HotButtonWnd7",prepared.children[1]),false)
  hs.UI.windows.ChildShown=function()return true end
  eq(B.Shown("HotButtonWnd7",prepared.children[1]),true)
  frame=frame+1
  eq(paint(),prepared);eq(parsed,14)
  -- Settings stay live even within one frame, and a new renderer must not
  -- inherit a grid prepared with another renderer's geometry/insets.
  percent,spinner=150,false
  local scaled=paint();eq(parsed,28);eq(scaled==prepared,false)
  eq(scaled.children[1].rect.w,60)
  eq(P.Shown("HotButtonWnd7",scaled.children[17]),false)
  local chrome=r.ChromeInsets
  r.ChromeInsets=function(...)return chrome(...)end
  eq(paint()==scaled,false);eq(parsed,42)
  B.HotTarget,hs.UI.hotbars.Setting,hs.UI.windows.ChildShown=target,setting,childShown
end
do
  local setting=hs.UI.hotbars.Setting
  hs.UI.hotbars.Setting=function(_,key)if key=="PercentSize"then return 100 end;return true end
  settings["hud.perRow.HotButtonWnd2"]=nil
  P.Size("HotButtonWnd2",hot,context.instance,hr)
  P.Resize("HotButtonWnd2",hot,context.instance,hr,160,500)
  eq(settings["hud.perRow.HotButtonWnd2"],4)
  local w,h=P.Size("HotButtonWnd2",hot,context.instance,hr)
  eq(w,160);eq(h,120)
  hs.UI.hotbars.Setting=setting
end
local incomplete={type=legacy.type,rect=legacy.rect,children={table.unpack(legacy.children,1,11)}}
P.Draw("HotButtonWnd",incomplete,context.instance,{x=0,y=0,w=40,h=564,s=1},reach)
eq(#extraNames,3);eq(extraNames[3],"HB_Button12")
local nativeBar,nativeButton=B.HotTarget("HotButtonWnd",extraNodes[3])
eq(nativeBar,"HotButtonWnd");eq(nativeButton,"HB_Button12")
do
  -- Extra decorations and embedded inventory slots still paint, but only
  -- a slot, its ancestors or its flow siblings can change bar coverage.
  local oldShown,oldSetting,oldRevision=hs.UI.windows.ChildShown,hs.UI.hotbars.Setting,hs.UI.hotbars.SettingsRevision
  local revision,percent,reads,probes,audits,padding=0,100,0,{},0,true
  hs.UI.hotbars.SettingsRevision=function()return revision end
  hs.UI.hotbars.Setting=function(_,k)reads=reads+1;if k=="PercentSize"then return percent end;return true end
  hs.UI.windows.ChildShown=function(_,name)
    probes[name]=(probes[name] or 0)+1
    if name=="Pad"then return padding end
  end
  local bar={type="Screen",rect={w=240,h=80},_packColorsNormalized=true,children={
    {type="InvSlot",name="Pri",slot="inventory/Equip 13"},{type="Label",name="Decoration"},
    {type="TileLayoutBox",name="Tile",children={{type="Label",name="Pad"}}}}}
  for i=1,12 do
    bar.children[3].children[i+1]={type="HotButton",name="HB_Button"..i,rect={w=20,h=20}}
  end
  local probe={VisitChildren=function(screen,plan,_,_,visit,opts)
    audits=audits+1
    eq(opts.nodes[plan.children[1]],nil);eq(opts.nodes[plan.children[2]],nil)
    local tile=plan.children[3];eq(opts.nodes[tile],true)
    for i=2,padding and 12 or 13 do visit(tile.children[i]) end
  end}
  local w,h=P.Size("HotButtonWnd8",bar,context.instance,probe)
  eq(w,240);eq(h,112);eq(audits,1);eq(reads,2)
  for i=1,3 do frame=frame+1;P.Size("HotButtonWnd8",bar,context.instance,probe) end
  eq(probes.Pri,nil);eq(probes.Decoration,nil);eq(probes.Pad,4);eq(probes.Tile,4);eq(probes.HB_Button12,4)
  eq(audits,1);eq(reads,2)
  padding=false
  w,h=P.Size("HotButtonWnd8",bar,context.instance,probe)
  eq(h,80);eq(audits,2);eq(reads,2)
  percent,revision=150,1
  w,h=P.Size("HotButtonWnd8",bar,context.instance,probe)
  eq(w,360);eq(h,120);eq(audits,3);eq(reads,4)
  hs.UI.hotbars.Setting=oldSetting
  w,h=P.Size("HotButtonWnd8",bar,context.instance,probe)
  eq(w,240);eq(audits,4) -- a replaced settings reader cannot reuse the old result
  hs.UI.windows.ChildShown,hs.UI.hotbars.SettingsRevision=oldShown,oldRevision
end
local socketPlan={type="Screen",rect={w=100,h=100},children={{type="Button",name="IDW_Socket_Slot_1_Item",rect={w=40,h=40},unreachable=true}}}
hs.UI.windows.ChildShown=function(_,name)return name=="IDW_Socket_Slot_1_Item"or name=="IDW_Appearance_Socket_Item"end
extraNames={}
fw,fh=P.Size("ItemDisplayWindow#9",socketPlan,context.instance,reach)
eq(fh,192)
P.Draw("ItemDisplayWindow#9",socketPlan,context.instance,{x=0,y=0,w=80,h=172,s=1},reach)
eq(#extraNames,2);eq(extraNames[1],"IDW_Socket_Slot_1_Item");eq(extraNames[2],"IDW_Appearance_Socket_Item")
eq(P.Events("ItemDisplayWindow#9",{name=extraNames[1]}).phases,true)
eq(P.Events("ItemDisplayWindow#9",{name=extraNames[2]}).phases,true)
eq(placedDraws[#placedDraws].children[1].sourceReplaced,true)
eq(socketPlan.children[1].sourceReplaced,nil)
local collisions={type="Screen",rect={w=100,h=100},children={}}
for n=1,6 do collisions.children[n]={type="Button",name="IDW_Socket_Slot_"..n.."_Item",rect={w=40,h=40}}end
hs.UI.windows.ChildShown=function(_,name)return name:match("^IDW_Socket_Slot_[1-6]_Item$")~=nil end
extraNames={}
fw,fh=P.Size("ItemDisplayWindow#10",collisions,context.instance,reach)
eq(fh,368)
P.Draw("ItemDisplayWindow#10",collisions,context.instance,{x=0,y=0,w=80,h=348,s=1},reach)
eq(#extraNames,6)
for _,node in ipairs(placedDraws[#placedDraws].children)do eq(node.sourceReplaced,true)end
for _,node in ipairs(collisions.children)do eq(node.sourceReplaced,nil)end
local single={};for k,v in pairs(reach)do single[k]=v end
single.VisitChildren=function(screen,p,owner,at,visit,options)
  eq(options.allPages,true)
  visit(p.children[1],{x=0,y=0,w=40,h=40,s=1},{x=0,y=0,w=40,h=40,s=1})
end
hs.UI.windows.ChildShown=function(_,name)return name=="IDW_Socket_Slot_1_Item"end
extraNames={}
fw,fh=P.Size("ItemDisplayWindow#11",collisions,context.instance,single)
eq(fh,148)
P.Draw("ItemDisplayWindow#11",collisions,context.instance,{x=0,y=0,w=80,h=128,s=1},single)
eq(#extraNames,1);eq(extraNames[1],"IDW_Socket_Slot_1_Item")
local inTabs={type="Screen",rect={w=100,h=100},children={}}
for n=0,32 do inTabs.children[#inTabs.children+1]={type="InvSlot",name="InvSlot"..n,slot=n,rect={w=40,h=40},inactive=n==0}end
fw,fh=P.Size("InventoryWindow",inTabs,context.instance,reach)
eq(fh,100) -- allPages exposes the still-selectable inactive page, so no duplicate
do
  local hide=false
  local previousShown=hs.UI.windows.ChildShown
  hs.UI.windows.ChildShown=function(_,name)
    if name=="Gear" then return not hide end
  end
  local audits=0
  local geometry={ChromeInsets=reach.ChromeInsets,VisitChildren=function(screen,root,_,_,visit,opts)
    audits=audits+1
    eq(opts.allPages,true)
    if B.Shown(screen,root.children[1])then
      for _,child in ipairs(root.children[1].children)do visit(child) end
    end
  end}
  local contents={type="Page",name="Gear",children=inTabs.children}
  local fixed={type="Screen",rect=inTabs.rect,children={contents},_packColorsNormalized=true}
  local _,height=P.Size("InventoryWindow",fixed,context.instance,geometry)
  eq(height,100);eq(audits,1)
  frame=frame+1
  _,height=P.Size("InventoryWindow",fixed,context.instance,geometry)
  eq(height,100);eq(audits,1)
  hide=true
  _,height=P.Size("InventoryWindow",fixed,context.instance,geometry)
  eq(height>100,true);eq(audits,2)
  hide=false
  _,height=P.Size("InventoryWindow",fixed,context.instance,geometry)
  eq(height,100);eq(audits,3)
  geometry.ChromeInsets=function()return {left=3,right=7,top=8,bottom=9}end
  P.Size("InventoryWindow",fixed,context.instance,geometry);eq(audits,4)
  local dynamic={type="Screen",rect=fixed.rect,children={{type="TileLayoutBox",name="Gear",children=inTabs.children}},_packColorsNormalized=true}
  P.Size("InventoryWindow",dynamic,context.instance,geometry)
  P.Size("InventoryWindow",dynamic,context.instance,geometry)
  eq(audits,5)
  -- A non-slot sibling contributes to the tile layout. Changing its
  -- visibility invalidates coverage even though the controls did not move
  -- in this fixture's stub renderer.
  local padding={type="Label",name="Padding"}
  local children={padding}
  for _,child in ipairs(inTabs.children)do children[#children+1]=child end
  local flow={type="Screen",rect=fixed.rect,children={{type="TileLayoutBox",name="Gear",children=children}},_packColorsNormalized=true}
  local pad=true
  hs.UI.windows.ChildShown=function(_,name)if name=="Padding"then return pad end end
  P.Size("InventoryWindow",flow,context.instance,geometry)
  P.Size("InventoryWindow",flow,context.instance,geometry)
  eq(audits,6)
  pad=false;P.Size("InventoryWindow",flow,context.instance,geometry);eq(audits,7)
  local movable={type="Screen",rect=fixed.rect,children={{type="HorizontalLayoutBox",name="Gear",children=children}},_packColorsNormalized=true}
  P.Size("InventoryWindow",movable,context.instance,geometry)
  P.Size("InventoryWindow",movable,context.instance,geometry)
  eq(audits,9)
  hs.UI.windows.ChildShown=previousShown
end
-- Use all twenty actual portable plans, with populated model contracts rather
-- than empty startup windows. Text metrics here are deterministic fixtures;
-- native ImGui/font/pixel acceptance is a separate CPU capture pass.
local skins={"default","default_old","aya-stock","delta-stock","drakah-pers-adeptus-stock","DuxaUI-stock",
  "Graphite-stock","ib-stock","lodidodi-stock","Lords-stock","Nemesis-stock","po2-stock","po2alt-stock",
  "qqcustom-stock","qqui-stock","sars-stock","Sparxx-stock","Takus-stock","vert-stock","wow-stock"}
local currentSkin,model,metricScale,fontFace="default",nil,1,"face-a"
local fonts,currentFont={},3
local originalMeasure,originalPop=ui.CalcTextSize,ui.PopFont
ui.PushFont=function(font)fonts[#fonts+1]=currentFont;currentFont=font end
ui.PopFont=function()currentFont=table.remove(fonts)or 3 end
ui.CalcTextSize=function(value)
  local longest,rows=0,0
  for line in (tostring(value).."\n"):gmatch("(.-)\n")do
    local characters=0;for _ in line:gmatch(".[\128-\191]*")do characters=characters+1 end
    longest=math.max(longest,characters);rows=rows+1
  end
  local pixels=({10,12,14,16,19,22})[currentFont]or 14
  local faceFactor=fontFace=="face-b"and value~="Wg"and 1.2 or 1
  return longest*pixels*.55*metricScale*faceFactor,math.max(1,rows)*pixels*metricScale
end
local fixtureDofile=dofile
dofile=function(path)
  if path=="lib/pack_bindings.lua"then return B end
  if path:sub(1,12)=="lib/layouts/"then
    return originalDofile(root.."/layouts/"..currentSkin.."/"..path:sub(13))
  end
  return fixtureDofile(path)
end
hs.UI.interfaces={LoadBase=function(path)return originalDofile(root.."/layouts/default/"..path:sub(13))end}
hs.UI.settings={Option=function(name)if name=="font_face"then return fontFace end end}
local realR=originalDofile(root.."/shared/renderer.lua")
hs.UI.windows.Text=function(_,name)
  local value=model and model.text[name]
  return value or"",value~=nil
end
hs.UI.windows.ChildShown=function(_,name)
  if not model then return false end
  if model.shown[name]~=nil then return model.shown[name]end
  return name=="IconButton"or name=="ItemDescription"or name=="ItemDescriptionTabBox"
    or name=="ItemDescriptionTab"or name=="ItemLoreTab"or name=="ItemLore"
end
hs.UI.windows.ChildRect=function(_,name)
  local row,col=name:match("^IDW_Row(%d+)Col(%d+)Stat$")
  if row then return 10+(tonumber(col)-1)*130,100+(tonumber(row)-1)*16,100,20 end
  local heroic=tonumber(name:match("^IDW_Heroic(%d+)$"))
  if heroic and model.heroic[heroic]then
    local at=model.heroic[heroic];return 110+(at.col-1)*130,100+(at.row-1)*16,40,20
  end
end
local function populated(dense)
  local value={text={},shown={},heroic={}}
  local function text(name,caption)value.text[name]=caption;value.shown[name]=true end
  text("IDW_ItemInfo1",dense and"Ancient Mantle of the Celestial Dragon Protector of the Eternal Multiverse with an UnbreakableÜberlangenGegenstandsbezeichnung"
    or"Belt of the Four Winds")
  text("IDW_ItemInfo2","Magic, Lore, No Trade, Heirloom, Quest, Augmentation")
  text("IDW_ItemInfo3","Class: WAR CLR PAL RNG SHD DRU MNK BRD ROG SHM NEC WIZ MAG ENC BST BER")
  text("IDW_ItemInfo4","Race: HUM BAR ERU ELF HIE DEF DWF TRL OGR HFL GNM IKS VAH FRG DRK")
  text("IDW_ItemInfo5","Slots: Charm Ear Head Face Neck Shoulder Arms Back Wrist Range Hands Primary Secondary Finger Chest Legs Feet Waist Power Source Ammo")
  if dense then text("IDW_ItemInfo6","Deity: Rodcet Nife, The Tribunal, Brell Serilis, Tunare, Veeshan")end
  for row=1,dense and 26 or 5 do for col=1,3 do
    if dense or col<3 then
      local prefix="IDW_Row"..row.."Col"..col
      text(prefix.."Stat",dense and("Recommended effectiveness statistic "..row..":"..col)or({"Size:","Weight:","Strength:","Stamina:","Dexterity:"})[row])
      text(prefix.."Value",dense and("-123456789."..row..col)or(row==1 and"MEDIUM"or"25"))
      if dense and #value.heroic<13 then
        local n=#value.heroic+1;value.heroic[n]={row=row,col=col};text("IDW_Heroic"..n,"+123")
      end
    end
  end end
  text("IDW_ModButtonLabel","Unmodified");value.shown.IDW_ModButton=true
  text("ItemDescription","ilvl: 151<BR><c '#ffff00'>Long effect text.</c><BR>Additional details and comparison text.")
  for n=1,7 do
    local prefix=n==7 and"IDW_Appearance_Socket"or"IDW_Socket_Slot_"..n
    local shown=dense or n==1
    value.shown[prefix.."_Screen"]=shown
    -- A hidden parent can retain a true child default in the native model.
    value.shown[prefix.."_Item"]=true
    if shown then
      text(prefix.."_Description","Slot "..n..", type 7 (General: Group): <a WndNotify=\"0,0^0\">An extraordinarily long augment description with all of its original linked text retained</a>")
    end
  end
  if dense then
    value.shown.IDW_Appearance_Socket_Buy_Button=true
    text("IDW_Appearance_Socket_Buy_Button","Jetzt diese Erscheinungsfassung freischalten")
    text("Hailstone_EvolvingFinalResult","Vollständiges Entwicklungsergebnis dieses Gegenstands anzeigen")
  end
  return value
end
local function inspectItem(plan,instance,width,height,s)
  local prepared,extent=P.ItemLayout("ItemDisplayWindow",plan,instance,realR,width,height,s)
  eq(prepared.sourceItemLayout,true);eq(plan.sourceItemLayout,nil);eq(#fonts,0)
  eq(P.OwnsScroll("ItemDisplayWindow",plan),true);eq(P.OwnsScroll("InventoryWindow",plan),false)
  local seen,rects={},{}
  realR.VisitChildren("ItemDisplayWindow",prepared,instance,{x=0,y=0,w=width*s,h=extent*s,s=s},function(node,at,visible)
    local name=node.name or node.item
    local semantic=node.sourceItemText~=nil or node.sourceItemCaption~=nil or name=="IconButton"or name=="IDW_ModButton"
      or name=="ItemDescription"or name:match("^IDW_.*Socket.*_Item$")or name:match("^IDW_.*Socket.*_Description$")
    if semantic then
      eq(seen[name],nil);seen[name]=node
      eq(math.abs(visible.w-at.w)<.00001,true);eq(math.abs(visible.h-at.h)<.00001,true)
      eq(at.x>=-.00001 and at.y>=-.00001 and at.x+at.w<=width*s+.00001 and at.y+at.h<=extent*s+.00001,true)
      if node.sourceItemText or node.sourceItemCaption then
        local tw,th=realR.MeasureText(instance,node,node.sourceItemText or node.sourceItemCaption)
        eq(tw<=at.w+.00001,true);eq(th<=at.h+.00001,true)
      end
      for _,other in ipairs(rects)do
        local overlap=math.max(0,math.min(at.x+at.w,other.x+other.w)-math.max(at.x,other.x))
          *math.max(0,math.min(at.y+at.h,other.y+other.h)-math.max(at.y,other.y))
        eq(overlap<.00001,true)
      end
      rects[#rects+1]=at
    end
  end,{allPages=true})
  for name,caption in pairs(model.text)do
    if caption~=""and name~="IDW_Appearance_Socket_Buy_Button"then eq(seen[name]~=nil,true)end
  end
  eq(seen.IDW_Socket_Slot_1_Item~=nil,true)
  eq(seen.IDW_Socket_Slot_2_Item~=nil,model.shown.IDW_Socket_Slot_2_Screen)
  local originalInfo
  local function original(node)
    if node.name=="IDW_ItemInfo1"then originalInfo=node end
    for _,child in ipairs(node.children or{})do original(child)end
  end
  original(plan);eq(seen.IDW_ItemInfo1.font,originalInfo.font)
  local inherited=getmetatable(originalInfo.fields)
  if inherited then eq(getmetatable(seen.IDW_ItemInfo1.fields),inherited)end
  return prepared,extent,seen
end
-- Walk the real clipped geometry of every authored bar. Count the native
-- destinations at the point of paint, including any added slots. A hidden,
-- duplicated or cross-bar action is a failure even if the grid looks full.
local embedded,intersecting,bagCells=0,0,0
local function inspectHotbars(instance)
  local shown,columns,release=hs.UI.windows.ChildShown,settings["hud.perRow.HotButtonWnd2"],ui.IsMouseReleased
  local items=modules["lib/items.lua"]
  local drawItem=items.DrawInvSlot
  hs.UI.windows.ChildShown=function()return nil end
  settings["hud.perRow.HotButtonWnd2"]=nil
  ui.IsMouseReleased=function()return false end
  local probe=setmetatable({},{__index=realR})
  for bar=1,10 do
    local name=bar==1 and "HotButtonWnd" or "HotButtonWnd"..bar
    local plan=assert(realR.Resolve(name,instance))
    local layout,seen={},{}
    local inset=realR.ChromeInsets(plan,instance,1)
    local checkColumns=bar==1 and currentSkin=="default" and 12 or nil
    local function checkEmbedded(node,at)
      if node.type=="InvSlot" and P.InventorySlot(node) then
        local draws=0
        items.DrawInvSlot=function(n,bag,x,y,size)
          eq(n,P.InventorySlot(node));eq(bag,nil);eq(x,at.x);eq(y,at.y);eq(size,math.min(at.w,at.h))
          eq(instance.sourceSlotNode,node);draws=draws+1
        end
        eq(P.DrawControl(name,node,at,instance,probe),true)
        eq(draws,1);eq(instance.sourceSlotNode,nil)
        embedded=embedded+1
      end
    end
    local function countSlot(node,at,visible)
      if node.type=="InvSlot" and P.InventorySlot(node) then intersecting=intersecting+1 end
      if node.type~="HotButton" then return end
      local screen,slot=B.HotTarget(name,node)
      eq(screen,name);eq(seen[slot],nil);seen[slot]=true
      if checkColumns then
        -- The outer LayoutVertical must not move the snapped tile back to
        -- the client origin. Match the rendered and clickable cell edges.
        local index=tonumber(slot:match("(%d+)$"))-1
        local origin=checkColumns==12 and 9 or 11
        eq(at.x+inset.left,origin+(index%checkColumns)*41)
        eq(at.y+inset.top,origin+(index//checkColumns)*38)
        eq(at.w,37);eq(at.h,34);eq(visible.w,at.w);eq(visible.h,at.h)
      end
    end
    probe.Draw=function(screen,body,owner,at)
      realR.VisitChildren(screen,body,owner,at,countSlot,{allPages=true})
      -- QQ UI parks a column outside its fixed frame. Check the binding
      -- of these slots separately, without altering the actual clip.
      realR.VisitChildren(screen,body,owner,at,checkEmbedded,{allPages=true,clip={x=0,y=0,w=4096,h=4096}})
      return true
    end
    probe.DrawChildren=function(_,body,_,at)
      eq(at.w>0 and at.h>0,true);countSlot(body.children[1])
    end
    local w,h=P.Size(name,plan,instance,probe,layout)
    if currentSkin:lower()=="qqui-stock" and bar<=4 then
      eq(P.CanDraw(name,plan,instance),true)
      eq(#layout.absent,2);eq(layout.absent[1],11);eq(layout.absent[2],12)
      for _,child in ipairs(layout.plan.children) do
        if child.type=="SpellGem" or child.type=="InvSlot" and child.name:match("^HB_InvSlot") then
          eq(P.Shown(name,child),false)
        end
      end
    end
    frame=frame+1
    local ww,hh=P.Size(name,plan,instance,probe,layout)
    eq(ww,w);eq(hh,h)
    local box={x=0,y=0,w=layout.width,h=h-inset.top-inset.bottom,s=1}
    eq(P.Draw(name,plan,instance,box,probe,layout),true)
    for n=1,12 do eq(seen["HB_Button"..n],true)end
    if bar==1 and currentSkin:lower()=="delta-stock" then
      local old=settings["hud.perRow.HotButtonWnd"]
      settings["hud.perRow.HotButtonWnd"]=11
      frame=frame+1
      checkColumns,seen=11,{}
      w,h=P.Size(name,plan,instance,probe,layout)
      eq(w,480);eq(#layout.absent,0)
      box.w,box.h=w-inset.left-inset.right,h-inset.top-inset.bottom
      eq(P.Draw(name,plan,instance,box,probe,layout),true)
      for n=1,12 do eq(seen["HB_Button"..n],true)end
      settings["hud.perRow.HotButtonWnd"]=old
    end
  end
  local has=hs.UI.inventory.HasSlot
  local function inspectCell(node)
    if node.type=="InvSlot" and type(node.slot)=="string" then
      local parent,index=node.slot:match("^inventory/Equip (%d+)/(%d+)$")
      if parent then
        local checked=false
        hs.UI.inventory.HasSlot=function(slot,bag)
          eq(slot,tonumber(parent));eq(bag,tonumber(index));checked=true;return true
        end
        items.DrawInvSlot=function(slot,bag)
          eq(checked,true);eq(slot,tonumber(parent));eq(bag,tonumber(index));bagCells=bagCells+1
        end
        eq(P.DrawControl("InventoryWindow",node,{x=0,y=0,w=32,h=32},instance,probe),true)
      end
    end
    for _,child in ipairs(node.children or {})do inspectCell(child)end
  end
  inspectCell(assert(realR.Resolve("InventoryWindow",instance)))
  items.DrawInvSlot,hs.UI.inventory.HasSlot=drawItem,has
  hs.UI.windows.ChildShown,settings["hud.perRow.HotButtonWnd2"],ui.IsMouseReleased=shown,columns,release
end
local matrix=0
local cachePlan,cacheInstance
for _,skin in ipairs(skins)do
  currentSkin=skin
  local profile=originalDofile(root.."/ui/"..skin.."/lib/pack_profile.lua")
  local instance=realR.New(profile);local source=realR.Resolve("ItemDisplayWindow",instance)
  eq(source~=nil,true)
  do
    local shown=hs.UI.windows.ChildShown
    hs.UI.windows.ChildShown=function()return nil end
    local inventory=assert(realR.Resolve("InventoryWindow",instance))
    local show=hs.UI.windows.Show
    hs.UI.windows.Show=function()error("sizing opened a window")end
    local w,h=P.Size("InventoryWindow",inventory,instance,realR)
    eq(w,inventory.rect.w)
    -- QQ UI omits two general slots. Its extra row keeps those reachable.
    local search=skin=="default" or skin=="vert-stock" or skin=="wow-stock"
    eq(h,inventory.rect.h+(skin=="qqui-stock" and 32 or search and 25 or 0))
    if search then
      eq(inventory.rect.h,500)
      local _,again=P.Size("InventoryWindow",inventory,instance,realR)
      eq(again,h)
      local found=false
      local adapter=setmetatable({Draw=function(screen,plan)
        local nodes=plan.children[1].children[1].children
        local button=nodes[#nodes]
        eq(button.name,"Hailstone_AdvancedInventory");eq(button.text,"Find Item")
        eq(button.rect.y,447);eq(button.rect.x,301)
        eq(#nodes,#inventory.children[1].children[1].children+1)
        found=true;return true
      end},{__index=realR})
      P.Draw("InventoryWindow",inventory,instance,{x=0,y=0,w=w,h=h,s=1},adapter)
      eq(found,true)
    end
    hs.UI.windows.Show=show
    hs.UI.windows.ChildShown=shown
  end
  inspectHotbars(instance)
  for _,dense in ipairs({false,true})do
    model=populated(dense)
    for _,width in ipairs({220,400,640})do for _,scale in ipairs({.75,1.5})do
      metricScale=scale
      local prepared,extent,seen=inspectItem(source,instance,width,240,scale)
      eq(extent>240,true);matrix=matrix+1
      if dense then
        if width==220 then eq(seen.Hailstone_EvolvingFinalResult.sourceItemCaption:find("\n",1,true)~=nil,true)end
        eq(seen.IDW_Appearance_Socket_Buy_Button~=nil,true)
      end
    end end
  end
  if skin=="default"then cachePlan,cacheInstance=source,instance end
end
eq(matrix,240)
currentSkin="default";model=populated(false);metricScale=1
-- Sparse source columns retain the authored gutter: a value such as MEDIUM
-- must not visually run into the following AC/stat caption.
local _,_,gutterSeen=inspectItem(cachePlan,cacheInstance,400,240,1)
local gutterValue,gutterLabel=gutterSeen.IDW_Row1Col1Value.rect,gutterSeen.IDW_Row1Col2Stat.rect
eq(math.abs(gutterLabel.x-gutterValue.x-gutterValue.w-20)<.00001,true)
model=populated(true)
local authored=P.ItemLayout("ItemDisplayWindow",cachePlan,cacheInstance,realR,400,200,1)
local resized=P.ItemLayout("ItemDisplayWindow",cachePlan,cacheInstance,realR,500,350,1)
local scrollbar=P.ItemLayout("ItemDisplayWindow",cachePlan,cacheInstance,realR,486,350,1)
eq(P.ItemLayout("ItemDisplayWindow",cachePlan,cacheInstance,realR,400,200,1),authored)
eq(P.ItemLayout("ItemDisplayWindow",cachePlan,cacheInstance,realR,500,350,1),resized)
eq(P.ItemLayout("ItemDisplayWindow",cachePlan,cacheInstance,realR,486,350,1),scrollbar)
for n=1,5 do P.ItemLayout("ItemDisplayWindow",cachePlan,cacheInstance,realR,500+n,350,1)end
eq(P.ItemLayout("ItemDisplayWindow",cachePlan,cacheInstance,realR,400,200,1)~=authored,true)
local other=P.ItemLayout("ItemDisplayWindow#2",cachePlan,cacheInstance,realR,400,200,1)
eq(other~=authored,true)
local oldText=other.children[1].children[1].children[#other.children[1].children[1].children].name
eq(oldText,"ItemDescription")
model.text.IDW_ItemInfo1="A different inspected item"
local changed=P.ItemLayout("ItemDisplayWindow#2",cachePlan,cacheInstance,realR,400,200,1)
eq(changed~=other,true)
fontFace="face-b"
eq(P.ItemLayout("ItemDisplayWindow#2",cachePlan,cacheInstance,realR,400,200,1)~=changed,true)
fontFace="face-a"
do
  local valueId="IDW_Row1Col3Value"
  local labelId="IDW_Row1Col3Stat"
  model.shown[labelId]=false
  local original=hs.UI.windows.Text
  hs.UI.windows.Text=function(screen,name)
    assert(name~=valueId,"a hidden stat cannot allocate or read its value")
    return original(screen,name)
  end
  local hidden=P.ItemLayout("ItemDisplayWindow",cachePlan,cacheInstance,realR,400,200,1)
  model.text[valueId]="Changes behind the hidden stat"
  eq(P.ItemLayout("ItemDisplayWindow",cachePlan,cacheInstance,realR,400,200,1),hidden)
  hs.UI.windows.Text=original
  model.shown[labelId]=true
  eq(P.ItemLayout("ItemDisplayWindow",cachePlan,cacheInstance,realR,400,200,1)~=hidden,true)
end
local recent=P.ItemLayout("ItemDisplayWindow#200",cachePlan,cacheInstance,realR,400,200,1)
for n=201,212 do P.ItemLayout("ItemDisplayWindow#"..n,cachePlan,cacheInstance,realR,400,200,1)end
eq(P.ItemLayout("ItemDisplayWindow#200",cachePlan,cacheInstance,realR,400,200,1)~=recent,true)
local beforeSelect=P.ItemLayout("ItemDisplayWindow",cachePlan,cacheInstance,realR,400,200,1)
state=1;frame=frame+1;P.Frame();state=3;frame=frame+1;P.Frame()
eq(P.ItemLayout("ItemDisplayWindow",cachePlan,cacheInstance,realR,400,200,1)~=beforeSelect,true)
local paint,buttons=0,0
local captionNode={type="Button",name="Hailstone_EvolvingFinalResult",sourceItemCaption="Wrapped\ncaption"}
eq(P.DrawControl("ItemDisplayWindow",captionNode,{x=0,y=0,w=100,h=40,s=1},cacheInstance,
  {DrawButton=function(_,node,_,_,caption)eq(node,captionNode);eq(caption,"Wrapped\ncaption");buttons=buttons+1 end}),true)
eq(buttons,1)
local labelNode={type="Label",name="IDW_ItemInfo1",sourceItemText="Wrapped\nname"}
eq(P.DrawControl("ItemDisplayWindow",labelNode,{x=0,y=0,w=100,h=40,s=1},cacheInstance,
  {PaintText=function(_,node,_,_,caption)eq(node,labelNode);eq(caption,"Wrapped\nname");paint=paint+1 end}),true)
eq(paint,1)
local drawnItem,childBefore=0,count("endchild")
local probeR={};for name,fn in pairs(realR)do probeR[name]=fn end
probeR.Draw=function(_,prepared)eq(prepared.sourceItemLayout,true);drawnItem=drawnItem+1;return true end
P.Draw("ItemDisplayWindow",cachePlan,cacheInstance,{x=0,y=0,w=220,h=180,s=1},probeR)
eq(drawnItem,1);eq(count("endchild"),childBefore+1)
probeR.Draw=function()error("populated item draw failure")end
eq(pcall(P.Draw,"ItemDisplayWindow",cachePlan,cacheInstance,{x=0,y=0,w=220,h=180,s=1},probeR),false)
eq(count("endchild"),childBefore+2)
eq(#fonts,0)

-- Legacy self panels keep their source body while putting the clipped name
-- and parked vital gauges inside the frame at different HUD scales.
do
  local oldGauge,oldShown=hs.UI.character.Gauge,hs.UI.windows.ChildShown
  hs.UI.character.Gauge=function(kind)eq(kind,1);return .76,"Tester\nSurname",760 end
  hs.UI.windows.ChildShown=function(_,name)if name=="PetHP" then return false end end
  for _,skin in ipairs({"drakah-pers-adeptus-stock","Nemesis-stock"}) do
    currentSkin=skin
    local profile=originalDofile(root.."/ui/"..skin.."/lib/pack_profile.lua")
    local instance=realR.New(profile)
    local source=assert(realR.Resolve("PlayerWindow",instance))
    local sourceHP
    for _,node in ipairs(source.children) do if node.name=="PlayerHP" then sourceHP=node end end
    local originalY=assert(sourceHP).rect.y
    local sizeW,sizeH=P.Size("PlayerWindow",source,instance,realR)
    local panelHeight=skin=="Nemesis-stock" and 48 or 22
    eq(sizeH>=source.rect.h+panelHeight,true)
    for _,scale in ipairs({0.75,1.5}) do
      local card,caption,drawn,rows
      local probe={
        PaintHealthBox=function(owner,at,fraction,tint)
          eq(owner,instance);eq(fraction,.76);eq(tint,nil);card=at
        end,
        PaintControl=function(_,_,at,_,options)
          caption=options.caption;eq(at.y,card.y);eq(at.w<=card.w,true)
        end,
        Draw=function(_,body,_,client)
          eq(client.y,card.y+panelHeight*scale)
          for _,node in ipairs(body.children) do
            if node.name=="PlayerHP" then
              eq(skin,"drakah-pers-adeptus-stock");eq(node.rect.y,21)
              eq(node.rect.h,8);eq(node.sourceGaugeCaption,"")
              drawn=true
            end
          end
          return true
        end,
        DrawChildren=function(_,container,_,parent)
          rows=container.children
          eq(#rows,2);eq(rows[1].name,"PlayerHP");eq(rows[2].name,"PlayerMana")
          local first=realR.Geometry(rows[1],parent)
          local second=realR.Geometry(rows[2],parent)
          eq(first.y+first.h<=second.y,true);eq(second.y+second.h<=parent.y+parent.h,true)
        end,
      }
      eq(P.Draw("PlayerWindow",source,instance,{x=10,y=30,w=sizeW*scale,h=sizeH*scale,s=scale},probe),true)
      eq(caption,"Tester");eq(card.h,panelHeight*scale);eq(clipDepth,0)
      eq(drawn==true,skin=="drakah-pers-adeptus-stock")
      eq(rows~=nil,skin=="Nemesis-stock");eq(sourceHP.rect.y,originalY)
      if rows then
        local original=rows
        P.Draw("PlayerWindow",source,instance,{x=50,y=30,w=sizeW*scale,h=sizeH*scale,s=scale},probe)
        eq(rows,original)
        P.Draw("PlayerWindow",source,instance,{x=10,y=30,w=(sizeW+16)*scale,h=sizeH*scale,s=scale},probe)
        eq(rows~=original,true);eq(rows[1].rect.w,original[1].rect.w+16)
        hs.UI.windows.ChildShown=function(_,key) return key~="PlayerMana" end
        probe.DrawChildren=function(_,container)rows=container.children end
        P.Draw("PlayerWindow",source,instance,{x=10,y=30,w=sizeW*scale,h=sizeH*scale,s=scale},probe)
        eq(#rows,2);eq(rows[2].name,"PetHP");eq(rows[2].rect.y,29)
        hs.UI.windows.ChildShown=function(_,key)if key=="PetHP" then return false end end
      end
    end
  end
  hs.UI.character.Gauge,hs.UI.windows.ChildShown=oldGauge,oldShown
end
dofile=fixtureDofile;ui.CalcTextSize=originalMeasure;ui.PopFont=originalPop
local private={instance={},renderer=R}
modules["lib/pack_context.lua"]=private
local privateP=originalDofile(root.."/shared/source_presenters.lua")
eq(privateP~=P,true);eq(privateP.context,private)
eq(originalDofile(root.."/shared/source_presenters.lua"),privateP)
dofile=originalDofile
eq(embedded,101);eq(intersecting,96);eq(bagCells,400)
print("Source presenters: "..checks.." assertions passed; "..matrix.." populated item layouts and 200 hotbars across 20 skins")
