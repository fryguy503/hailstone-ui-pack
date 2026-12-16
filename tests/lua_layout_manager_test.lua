-- Real manager and menu entry, with a character-scoped settings store and
-- scripted clicks. No file access by the runtime or real character data.
local checks=0
local function eq(actual,expected,why)
  checks=checks+1
  assert(actual==expected,(why or "mismatch").." ["..tostring(actual).." / "..tostring(expected).."]")
end
local function ok(value,why) eq(not not value,true,why) end
local load=loadfile
local modernPath=arg[1]
local function newSession()
  local C={profile={label="Demo"},paths={},instance={index={windows={NoteWindow=true,OtherWnd=true}},
    plans={PlayerWindow={rect={w=143,h=59}}}}}
  local env={modern={solved=true}}
  env._G=env
  setmetatable(env,{__index=_G})
  local data={user="A",name="A",active=true,io={width=1920,height=1080,uiScale=1},cache={},
    refreshed=0,invalidations=0,registrations={},loaded=0,time=0,tab="Saved",calls={},store={}}
  data.cache.A=data.store
  local function record(name,...)data.calls[#data.calls+1]={name,...}end
  local function nop()end
  local function click(label)
    if data.click==label then data.click=nil;return true end
    return false
  end
  local function window(name,draw)data.registrations[name]=draw end
  local API={
    session={InGame=function()return data.active end},
    character={Name=function()return data.name end},
    interfaces={LoadBase=function()end,
      List=function()return data.packs end,
      Status=function()return {selected={name="Missing"},loaded={name="Demo"},state="fallback"}end},
    settings={Option=function(k)assert(k=="ui_name");if not data.missingOption then return 2 end end,
      SetOption=function(k,v)data.switch={k,v} end},
    contributions={List=function(k)assert(k=="OptionsWindow");return data.contributions or {} end},
    plugins={Menu=function()data.menus=(data.menus or 0)+1;return data.plugins or {}end,
      MenuClick=function(i)data.dispatched=i end},
    gamepad={Connected=function()return data.pad end,Mode=function()return data.mode end,
      RequestFocus=function(name)data.focus=name;data.mode="menu" end,
      SetMode=function(mode)data.mode=mode end,Pressed=function(k)assert(k=="b");return data.back end},
    layoutProfiles={List=function()return {}end,Refresh=function()data.refreshed=data.refreshed+1;return true end},
    windows={Show=function(k,v)data.shown={k,v}end,
      ChildState=function(k,id)assert(id=="");if k~=data.missing then return true end end},
    Supports=function(group,member)return data.blocked~=member end}
  data.packs={{source="builtin",id="modern",name="Modern"},{source="builtin",id="gamepad",name="Gamepad"},
    {source="addon",id="addon.example",name="Modern"}}
  local UI={
    GetSetting=function(key)
      data.reads=(data.reads or 0)+1
      return data.store[key]
    end,
    SetSetting=function(key,value)
      record(key,value)
      if key==data.refuse then return false end
      data.store[key]=value
      return true
    end,
    FlushSettings=function()return not data.flushFailed end,
    GetIO=function()return data.io end,
    Invalidate=function()data.invalidations=data.invalidations+1 end,
    GetTime=function()return data.time end,
    GetContentRegionAvail=function()return 476 end,
    GetCursorScreenPos=function()return 5,6 end,
    GetMousePos=function()return -1,-1 end,
    CalcTextSize=function(v)return 8*#v,12 end,
    DrawRectFilled=nop,DrawRect=nop,DrawText=nop,Dummy=nop,PushClipRect=nop,PopClipRect=nop,
    window=window,MenuItem=click,Button=click,BeginCombo=function()return false end,EndCombo=nop,
    BeginDisabled=nop,EndDisabled=nop,IsItemHovered=nop,SameLine=nop,Separator=nop,SetNextItemWidth=nop,
    Text=nop,TextDisabled=nop,TextWrapped=function(v)record("text",v)end,
    SetNextWindowFocus=function()data.focusCount=(data.focusCount or 0)+1 end,
    SetNextWindowPos=function(x,y)data.x,data.y=x,y;data.moves=(data.moves or 0)+1 end,
    SetNextWindowSize=function(w,h)data.w,data.h=w,h end,SetNextWindowSizeConstraints=nop,
    Begin=function(name)data.beginTitle=name;return true,true end,End=nop,
    PushID=function(id)data.lastId=id;data.depth=(data.depth or 0)+1 end,PopID=function()data.depth=data.depth-1 end,
    Key={Escape=1},Cond={Always=1},WindowFlags={NoSavedSettings=1,NoCollapse=2},
    IsWindowFocused=function()return not data.unfocused end,IsWindowHovered=nop,IsKeyPressed=function()return data.esc end,
    BeginTabBar=function()return true end,BeginTabItem=function(name)return name==data.tab end,
    EndTabItem=nop,EndTabBar=nop,BeginChild=function()return true end,EndChild=nop,
    InputTextWithHint=function(_,_,v)local t=data.text;data.text=nil;return t or v,false end,
    SliderInt=function(_,v)return data.grid or v,data.grid~=nil end,
    Checkbox=function(label,v)if click(label)then return not v,true end;return v,false end,
  }
  env.ui,env.hs=UI,{UI=API}
  local function execute(path)return assert(load(path,"t",env))()end
  env.dofile=function(path)
    if path=="lib/pack_context.lua"then return C end
    if path=="lib/layout_preview.lua" and modernPath then return execute(modernPath.."/"..path) end
    if path=="lib/pack_layout_manager.lua"then
      data.loaded=data.loaded+1
      data.M=execute("shared/layout_manager.lua")
      return data.M
    end
    error("Missing library "..path)
  end
  execute("shared/menus.lua")
  local draw=assert(data.registrations["UI Pack Layouts"])
  function data.open()
    data.click="Skin layouts..."
    C.layoutMenu("PlayerWindow")
  end
  function data.frame(tab,choice)
    data.tab=tab or data.tab
    data.click=choice
    draw()
    eq(data.click,nil,"unhandled button "..tostring(choice))
  end
  data.UI,data.API,data.env,data.context=UI,API,env,C
  return data
end
local function profileKey(slot)return "hud.skinLayout."..slot..".LayoutProfilesWindow"end

do
  local D=newSession()
  for i=1,100 do D.frame() end
  eq(D.loaded,0);eq(D.reads,nil);eq(D.invalidations,0)
  D.open()
  eq(D.loaded,1);eq(D.invalidations,1)
  D.frame("Saved","Shared Layout Profiles...")
  eq(D.shown[1],"LayoutProfilesWindow")
  D.text="Raid"
  D.frame("Saved","Save current")
  local first=assert(D.store[profileKey(1)])
  D.store["hud.pos.PlayerWindow"]="21,30"
  D.text="raid"
  D.frame("Saved","Save current");D.frame(nil,"Cancel")
  eq(first,D.store[profileKey(1)])
  D.frame(nil,"Save current");D.frame(nil,"Replace")
  ok(first~=D.store[profileKey(1)])
  D.frame(nil,"Rename...");D.text="Combat";D.frame(nil,"Rename")
  ok(D.store[profileKey(1)]:find("|Combat|",1,true))
  D.frame(nil,"Delete...");D.frame(nil,"Cancel")
  ok(D.store[profileKey(1)]~="")
  D.frame(nil,"Delete...");D.frame(nil,"Delete")
  eq(D.store[profileKey(1)],"")
  D.frame(nil,"Close")
  local reads=D.reads
  for i=1,100 do D.frame() end
  eq(reads,D.reads)
  D.open();eq(D.loaded,1)
  D.name="B";D.frame()
  eq(D.M.open,false)
end

do
  local D=newSession()
  D.open()
  local M=D.M
  local S=M.Open("PlayerWindow")
  for _,bad in ipairs({""," x","x ","A#test","a|b","a\nb","a=b",string.rep("q",49)})do
    eq(M.Save(bad),nil,bad)
  end
  local store=D.store
  store["hud.pos.PlayerWindow"]="400,200"
  store["hud.size.PlayerWindow"]="200,100"
  store["hud.modernLayout.Chat32"]="1"
  store["hud.pos.SpellDisplayWindow#6"]="30,56"
  store["hud.pos.BankPack24"]="77,88"
  store["hud.pos.OtherWnd"]="25,35"
  store["hud.scale.PlayerWindow"]="1.25"
  store["hud.alpha.NoteWindow"]="0.25"
  store["hud.perRow.HotButtonWnd10"]="7"
  store["hud.snap.size"]="12"
  store["hud.snap"]="1"
  store["hud.scale"]="1.2"
  store["hud.unlocked"]="1"
  store["hud.lockLayout.HotButtonWnd"]="1"
  store["chat.timestamps"]="1"
  store["items.trash"]="item"
  ok(M.Save("Combat layout"))
  local raw=assert(store[profileKey(1)])
  for _,key in ipairs({"chat.timestamps","items.trash","hud.lockLayout.","hud.unlocked"})do
    eq(raw:find(key,1,true),nil)
    store[key]="unrelated"
  end
  local _,_,replace=M.Save("COMBAT LAYOUT")
  eq(replace,S.selected)
  ok(M.Save("Second"));eq(#S.library,2)
  eq(M.Rename(S.selected,"Combat layout"),nil)
  D.flushFailed=true
  eq(M.Rename(S.selected,"Fails"),nil)
  eq(S.selected.name,"Second")
  D.flushFailed=false
  ok(M.Delete(S.selected))
  M.Close()
  D.name,D.store="B",{}
  S=M.Open("PlayerWindow");eq(#S.library,0)
  ok(M.Save("Different name"))
  D.name,D.store="A",store
  S=M.Open("PlayerWindow")
  eq(#S.library,1);eq(S.selected.name,"Combat layout")
  for k in pairs(store)do if k:match("^hud%.") and not k:match("LayoutProfilesWindow$") then store[k]="" end end
  store["hud.rolled.PlayerWindow"]="1"
  D.io.width,D.io.height=960,540
  local changes=M.Load(S.selected,true)
  ok(#changes.changes>10)
  eq(store["hud.pos.PlayerWindow"],"")
  store["hud.pos.PlayerWindow"]="600,300"
  eq(M.Apply(changes),nil)
  D.refuse="hud.pos.PlayerWindow"
  eq(M.Apply(M.Load(S.selected,true)),nil)
  eq(store["hud.pos.BankPack24"],"")
  eq(store["hud.pos.PlayerWindow"],"600,300")
  eq(S.undo,nil)
  D.refuse=nil
  ok(M.Apply(M.Load(S.selected,true)))
  eq(store["hud.pos.PlayerWindow"],"200,100")
  eq(store["hud.size.PlayerWindow"],"200,100")
  eq(store["hud.pos.SpellDisplayWindow#6"],"15,28")
  eq(store["hud.alpha.NoteWindow"],"0.25")
  eq(store["hud.rolled.PlayerWindow"],"")
  eq(store["hud.snap.size"],"12")
  eq(store["hud.modernLayout.Chat32"],"1")
  eq(store["hud.scale"],"1.2")
  eq(store["hud.perRow.HotButtonWnd10"],"7")
  eq(store["items.trash"],"unrelated");eq(store["chat.timestamps"],"unrelated")
  eq(D.env.modern.solved,nil)
  ok(D.refreshed>=1)
  M.Close();S=M.Open("PlayerWindow")
  D.env.modern.layouts={[""]={geometry=8},plugin={geometry=8}}
  D.env.modern.geometry=8
  ok(M.Apply(M.Undo()))
  eq(D.env.modern.geometry,9)
  eq(D.env.modern.layouts.plugin.geometry,8)
  eq(store["hud.pos.PlayerWindow"],"600,300");eq(store["hud.rolled.PlayerWindow"],"1")
  eq(M.Undo(),nil)
  store[profileKey(2)]="1|Invalid|800|600|hud.pos.bad=nan,2"
  store[profileKey(3)]="1|Invalid|800|600|test.show.InventoryWindow=1"
  S=M.Open("PlayerWindow")
  local invalid=0
  for _,entry in ipairs(S.library)do
    if entry.damaged then invalid=invalid+1;eq(M.Load(entry,true),nil) end
  end
  eq(invalid,2)
  for i=4,16 do ok(M.Save("name"..i))end
  eq(M.Save("17"),nil)
  local previous=S.selected
  store[profileKey(previous.slot)]="1|Changed|800|600|"
  eq(M.Delete(previous),nil)
  eq(store[profileKey(previous.slot)],"1|Changed|800|600|")
end

do
  local D=newSession()
  D.open()
  local M=D.M
  local S=M.Open("PlayerWindow")
  local values=D.store
  values["hud.pos.PlayerWindow"]="15,30"
  values["hud.pos.TargetWindow"]="56,41"
  values["hud.pos.Pack1"]="100,200"
  values["hud.scale.TargetWindow"]="1.75"
  D.frame("Arrange","Reset positions");D.frame(nil,"Cancel")
  eq(values["hud.pos.PlayerWindow"],"15,30")
  D.frame(nil,"Reset positions");D.frame(nil,"Apply changes")
  eq(values["hud.pos.PlayerWindow"],"")
  eq(values["hud.pos.TargetWindow"],"56,41")
  ok(M.Apply(M.Reset(3,1)))
  eq(values["hud.pos.TargetWindow"],"")
  eq(values["hud.scale.TargetWindow"],"1.75")
  eq(values["hud.pos.Pack1"],"100,200")
  D.frame("Arrange","Snap to grid")
  D.grid=16;D.frame()
  eq(values["hud.snap"],"1");eq(values["hud.snap.size"],"16")
  D.frame("Arrange","Enhanced");D.frame(nil,"Apply changes")
  for _,name in ipairs({"Chat32","BuffWindow","PlayerWindow","HotButtonWnd10","Pack1","SharedBankPack2"}) do
    eq(values["hud.modernLayout."..name],"1",name)
  end
  eq(values["hud.modernLayout.AggroMeterWnd"],nil)
  eq(values["hud.pos.Pack1"],"100,200")
  D.frame("Arrange","Classic");D.frame(nil,"Apply changes")
  eq(values["hud.modernLayout.PlayerWindow"],"")
  D.frame(nil,"Undo last layout change");D.frame(nil,"Undo")
  eq(values["hud.modernLayout.PlayerWindow"],"1")
  values["hud.pos.PlayerWindow"]="150,200"
  local load=M.Preset(false)
  D.io.height=980;eq(M.Apply(load),nil)
  D.io.height=1080
  ok(M.Save("Before import"))
  eq(M.Import(1,false),nil)
  local loading=true
  D.API.windows.ClassicPlacement=function(screen,w,h)
    if loading then return nil,"loading" end
    if screen=="PlayerWindow" then eq(w,143);eq(h,59);return 17,29,128,46 end
    if screen=="TargetWindow" then return 1910,1006,120,94 end
    if screen=="Pack2" then return -12,20,64,64 end
    if screen=="InventoryWindow" then return 0/0,25,20,40 end
    if screen=="Pack3" then return -230,-180,1,2 end
    if screen=="Chat1" then return 120,169,0,40 end
    if screen=="Pack4" then return 663,808,10,8 end
    return nil,"missing"
  end
  D.blocked="ClassicPlacement"
  eq(M.Import(1,false),nil)
  D.blocked=nil
  D.frame("Import","Preview Classic positions")
  eq(S.preview,nil);ok(S.reading)
  D.frame()
  loading=false
  D.frame()
  local p=assert(S.preview)
  eq(#p.changes,3);eq(#p.rects,3);eq(p.invalid,3)
  if modernPath then ok(p.view);eq(#p.view.boxes,3) end
  eq(values["hud.pos.TargetWindow"],"")
  D.frame(nil,"Apply changes")
  eq(values["hud.pos.PlayerWindow"],"150,200")
  eq(values["hud.pos.TargetWindow"],"1800,986")
  eq(values["hud.scale.TargetWindow"],"1.75")
  eq(values["hud.pos.Pack2"],"0,20")
  eq(values["hud.pos.Pack4"],"663,808")
  eq(values["hud.pos.InventoryWindow"],nil)
  ok(M.Apply(M.Undo()))
  eq(values["hud.pos.Pack2"],"");eq(values["hud.pos.TargetWindow"],"")
  D.frame("Import","Keep windows I have already placed")
  D.frame(nil,"Preview Classic positions");D.frame(nil,"Apply changes")
  eq(values["hud.pos.PlayerWindow"],"17,29")
  D.frame("Saved","Preview and load");D.frame(nil,"Apply changes")
  eq(values["hud.pos.PlayerWindow"],"150,200")
  D.frame("Interface","Switch to Gamepad")
  D.packs[1],D.packs[2]=D.packs[2],D.packs[1]
  D.frame(nil,"Switch")
  eq(D.switch[1],"ui_name");eq(D.switch[2],0)
  D.frame("Interface","Switch to Modern")
  D.packs[2].available=false
  D.frame(nil,"Switch")
  eq(D.switch[2],0)
  D.frame("Interface","Open Options");eq(D.shown[1],"OptionsWindow")
  D.esc=true;D.frame();eq(M.open,false)
end
do
  local D=newSession()
  for _,screen in ipairs({"Chat1","Chat32","BankWnd","BigBankWnd","InventoryWindow","Pack3","BankPack9","SharedBankPack2","Bag36"})do
    local chat=screen:match("^Chat")
    D.click=chat and "Chat Window Manager" or "Advanced Inventory"
    D.context.layoutMenu(screen)
    eq(D.shown[1],chat and "ChatWindowManagerWindow" or "InventoryManagerWnd")
    eq(D.shown[2],true)
    eq(D.click,nil)
  end
  eq(D.loaded,0)
  D.missing,D.shown,D.click="InventoryManagerWnd",nil,"Advanced Inventory"
  D.context.layoutMenu("InventoryWindow")
  eq(D.shown,nil)
  D.missing=nil
  D.open()
  eq(D.menus,nil)
  for label,model in pairs({["Unit Frame Manager"]="UnitFrameManagerWindow",["Chat Window Manager"]="ChatWindowManagerWindow",
      ["Advanced Inventory"]="InventoryManagerWnd",["Lua Scripts"]="ScriptsWnd",["Open Options"]="OptionsWindow"}) do
    D.frame("Tools",label)
    eq(D.shown[1],model);eq(D.shown[2],true)
  end
  D.env.modern_buff_manager={Open=function(tray)D.tray=tray end}
  D.frame("Tools","Buff & Song Bar Manager");eq(D.tray,"BuffWindow")
  D.M.Open("ShortDurationBuffWindow")
  D.frame("Tools","Buff & Song Bar Manager");eq(D.tray,"ShortDurationBuffWindow")
  D.plugins={{label="Open",owner="first",plugin="First"},{label="Open",owner="second",plugin="Second"}}
  D.frame("Tools","Open##plugin2");eq(D.dispatched,2);eq(D.depth,0);eq(D.lastId,"second")
  D.plugins[1],D.plugins[2]=D.plugins[2],D.plugins[1]
  D.frame("Tools","Open##plugin1");eq(D.dispatched,1);eq(D.depth,0);eq(D.lastId,"second")
  D.dispatched=nil
  D.plugins[1].token=321
  D.API.plugins.MenuActivate=function(token)D.activated=token;return false end
  D.frame("Tools","Open##plugin1")
  eq(D.activated,321);eq(D.dispatched,nil,"stale token must not activate the replacement")
  D.activated=nil
  D.frame("Tools","Open##plugin2")
  eq(D.activated,nil);eq(D.dispatched,nil,"missing token cannot use positional dispatch")
  D.blocked="MenuClick"
  D.frame("Tools","Open##plugin1");eq(D.activated,321)
  D.API.plugins.MenuActivate=nil
  local count=D.menus
  D.frame("Tools");eq(D.menus,count)
  D.blocked=nil
  D.frame("Interface","Switch to Gamepad")
  D.contributions={{target="setting:ui_name",disabled=true}}
  D.frame("Interface","Switch")
  eq(D.switch,nil)
  D.contributions={}
  D.frame("Interface","Switch to Modern")
  D.missingOption=true
  D.frame("Interface","Switch");eq(D.switch,nil);eq(D.menus,count)
end

do
  local D=newSession()
  D.pad,D.mode,D.back=true,"game",true
  D.open()
  D.frame("Interface");eq(D.M.open,true);eq(D.mode,"game")
  D.frame("Interface","Use controller here")
  eq(D.focus,D.beginTitle);eq(D.mode,"menu")
  D.unfocused=true;D.frame();eq(D.M.open,true)
  D.unfocused=false;D.io.typing=true;D.frame();eq(D.M.open,true)
  D.io.typing=false;D.back=false
  D.frame("Interface","Switch to Gamepad")
  D.back=true;D.frame()
  eq(D.switch,nil);eq(D.mode,"menu");eq(D.M.open,true)
  D.frame();eq(D.M.open,false);eq(D.mode,"game")
  D.open();D.mode="cursor";D.back=false
  D.frame("Interface","Use controller here");eq(D.mode,"menu")
  D.mode="game";D.frame("Interface","Close");eq(D.mode,"game")
  D.open();D.mode="menu";D.back=true
  D.frame();eq(D.mode,"menu");eq(D.M.open,false)
end

do
  local D=newSession()
  D.open()
  local loads=0
  D.context.renderer={Resolve=function(name)
    eq(name,"NoteWindow")
    loads=loads+1
    return {rect={w=78.1,h=93.6}}
  end}
  D.API.windows.ClassicPlacement=function(name,w,h)
    if name~="NoteWindow" then return nil,"missing" end
    if not w then return 66,70,0,0 end
    eq(w,78);eq(h,94)
    return 70,90,w,h
  end
  local p=assert(D.M.Import(1,false));eq(loads,1)
  eq(p.rects[1].x,70);eq(p.rects[1].h,94)
  D.blocked="Refresh"
  D.env.modern.keys={NoteWindow={id="###modern.NoteWindow"}}
  D.UI.WindowUp=function(id)eq(id,"###modern.NoteWindow");return true end
  eq(D.M.Apply(p),nil);eq(D.store["hud.pos.NoteWindow"],nil)
  D.UI.WindowUp=function()return false end
  ok(D.M.Apply(p));eq(D.store["hud.pos.NoteWindow"],"70,90")
end
do
  local D=newSession()
  D.open()
  local S=D.M.Open("PlayerWindow")
  D.io.width,D.io.height,D.io.uiScale=3440,1440,1.5
  D.API.windows.ClassicPlacement=function(name)
    if name=="PlayerWindow" then return 2400,900,140,60 end
    return nil,"missing"
  end
  D.frame("Import","Preview Classic positions")
  ok(S.preview);eq(D.moves,1);eq(D.focusCount,1)
  D.io.width,D.io.height=0,0
  D.frame();eq(D.moves,1)
  D.io.width,D.io.height=1024,768
  D.frame()
  eq(D.moves,2);eq(D.focusCount,1)
  eq(D.x*2+D.w,1024);eq(D.y*2+D.h,768)
  ok(D.x>=0 and D.y>=0)
  eq(S.preview,nil);ok(S.message:find("display changed"))
  eq(D.store["hud.pos.PlayerWindow"],nil)
  D.frame();eq(D.moves,2)
  D.API.windows.ClassicPlacement=function()return nil,"loading"end
  D.frame("Import","Preview Classic positions")
  ok(S.reading)
  D.io.uiScale=2
  D.frame()
  eq(S.reading,nil);eq(D.moves,3);eq(D.focusCount,1)
  eq(D.w,990);eq(D.h,768);eq(D.x,17);eq(D.y,0)
  eq(D.refreshed,0)
end
print("Skin layouts: "..checks.." assertions passed")
