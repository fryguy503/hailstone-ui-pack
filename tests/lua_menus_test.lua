local load=loadfile
local cases,assertions=0,0
local function check(ok,message)assertions=assertions+1;assert(ok,message or "check failed")end
local function equal(a,b,message)check(a==b,(message or "values differ")..": "..tostring(a).." / "..tostring(b))end
local function run(name,callback)
  local ok,why=xpcall(callback,debug.traceback)
  if not ok then error(name..": "..why,0) end
  cases=cases+1
end
local function packEqual(got,want)
  equal(got.n,want.n)
  for i=1,want.n do equal(got[i],want[i]) end
end

local function fixture(nested)
  local state={registrations={},fills={},chrome={},clips=0,logs={},imports=0,owner="selected/menus.lua"}
  local context={instance={palette={background={0.2,0.3,0.4,1}}},renderer={}}
  local UI={}
  local function registrar(...)
    local values=table.pack(...)
    state.registrations[values[1]]={values=values,owner=state.owner}
    return "registered",nil,17
  end
  UI.window=registrar
  UI.DrawRectFilled=function(...)state.fills[#state.fills+1]=table.pack(...);return "original fill" end
  UI.PushClipRect=function(x0,y0,x1,y1,intersect)
    equal(intersect,true);check(x1>x0 and y1>y0);state.clips=state.clips+1
  end
  UI.PopClipRect=function()check(state.clips>0);state.clips=state.clips-1 end
  UI.GetIO=function()return {uiScale=1.5}end
  UI.Log=function(text)state.logs[#state.logs+1]=text end
  local originalFill=UI.DrawRectFilled
  context.renderer.Chrome=function(instance,box,opts)
    equal(instance,context.instance);equal(state.clips,1)
    state.chrome[#state.chrome+1]={box=box,opts=opts}
    -- Chrome also fills the same background: the guard must prevent recursion.
    UI.DrawRectFilled(box.x,box.y,box.x+box.w,box.y+box.h,0.2,0.3,0.4,1,9)
    if state.artError then error("synthetic art error") end
    return false -- coherent fallback drawing is still a successful decoration
  end
  local environment={ui=UI,hs={UI={interfaces={}}},dofile=function(path)
    equal(path,"lib/pack_context.lua");return context
  end}
  environment._G=environment
  setmetatable(environment,{__index=_G})
  local function source()
    local chunk,why=load("shared/menus.lua","t",environment);assert(chunk,why)
    return chunk()
  end
  environment.hs.UI.interfaces.LoadBase=function(path)
    equal(path,"menus.lua");state.imports=state.imports+1
    if nested and state.imports==1 then return source() end
    if state.importError then error(state.importError) end
    local ordinary=function(...)state.ordinaryArgs=table.pack(...);return "ordinary",nil,3 end
    state.ordinary=ordinary
    local manual=function(...)
      state.callbackArgs=table.pack(...)
      state.actions=(state.actions or 0)+1
      if state.beforeDraw then state.beforeDraw() end
      UI.DrawRectFilled(10,20,210,120,0.2,0.3,0.4,0.98,9)
      if state.callbackError then error(state.callbackError) end
      return "manual",nil,8
    end
    state.manual=manual
    packEqual(table.pack(UI.window("Game Menus",ordinary,"ordinary-extra")),table.pack("registered",nil,17))
    packEqual(table.pack(UI.window("EQ Menu",manual,"manual-extra",nil,23)),table.pack("registered",nil,17))
    local foreign=function()return "foreign"end
    state.foreign=foreign
    UI.window("Unrelated callback",foreign)
    return "loaded",nil,29
  end
  return state,context,UI,source,registrar,originalFill,environment
end

run("scoped registration preserves names arguments ownership and results",function()
  local S,C,UI,source,registrar,fill=fixture(false)
  packEqual(table.pack(source()),table.pack("loaded",nil,29))
  equal(UI.window,registrar);equal(UI.DrawRectFilled,fill);equal(C.menuImporting,nil)
  equal(S.registrations["Game Menus"].values[2],S.ordinary)
  equal(S.registrations["Unrelated callback"].values[2],S.foreign)
  local registered=S.registrations["EQ Menu"]
  equal(registered.owner,"selected/menus.lua");equal(registered.values.n,5)
  equal(registered.values[3],"manual-extra");equal(registered.values[4],nil);equal(registered.values[5],23)
  check(registered.values[2]~=S.manual)
  packEqual(table.pack(registered.values[2]("argument",nil,31)),table.pack("manual",nil,8))
  packEqual(S.callbackArgs,table.pack("argument",nil,31))
  equal(S.actions,1);equal(#S.chrome,1);equal(#S.fills,1);equal(S.clips,0)
  equal(UI.window,registrar);equal(UI.DrawRectFilled,fill)
  local decorated=S.chrome[1];equal(decorated.box.x,10);equal(decorated.box.w,200)
  equal(decorated.box.s,1.5);equal(decorated.opts.alpha,0.98)
end)

run("nested selected Default Modern imports decorate exactly once and reload registers again",function()
  local S,C,UI,source,registrar,fill=fixture(true)
  source();equal(S.imports,2);equal(UI.window,registrar);equal(C.menuImporting,nil)
  local first=S.registrations["EQ Menu"].values[2]
  first();equal(#S.chrome,1);equal(#S.fills,1);equal(S.actions,1)
  -- A real entry reload clears its registrations while retaining VM globals.
  S.registrations={};S.imports=0
  source();local second=S.registrations["EQ Menu"].values[2]
  check(second~=first);second();equal(#S.chrome,2);equal(#S.fills,2)
  equal(UI.window,registrar);equal(UI.DrawRectFilled,fill);equal(C.menuImporting,nil);equal(S.clips,0)
end)

run("unrelated drawing and fade highlights retain exact original calls",function()
  local S,_,UI,source,_,fill=fixture(false)
  source()
  local expected={
    table.pack(1,2,3,4,0.2,0.3,0.4,0.49,9),
    table.pack(1,2,3,4,0.9,0.3,0.4,1,9),
    table.pack(1,2,3,4,0.2,0.3,0.4,1,0),
    table.pack(1,2,3,4,0.2,0.3,0.4,1,9,"extra"),
  }
  S.beforeDraw=function()
    for i=1,3 do UI.DrawRectFilled(table.unpack(expected[i],1,expected[i].n)) end
  end
  S.registrations["EQ Menu"].values[2]()
  for i=1,3 do packEqual(S.fills[i],expected[i]) end
  equal(#S.chrome,1);equal(UI.DrawRectFilled,fill)
  -- No decorator survives into an unrelated callback or later direct drawing.
  UI.DrawRectFilled(table.unpack(expected[4],1,expected[4].n));packEqual(S.fills[#S.fills],expected[4])
end)

run("art failure fails open restores clip and does not repeat actions",function()
  local S,_,UI,source,registrar,fill=fixture(false)
  source();S.artError=true
  local callback=S.registrations["EQ Menu"].values[2]
  packEqual(table.pack(callback()),table.pack("manual",nil,8))
  equal(S.actions,1);equal(S.clips,0);equal(#S.chrome,1);equal(#S.fills,2);equal(#S.logs,1)
  equal(S.fills[2][8],0.98)
  callback();equal(S.actions,2);equal(#S.chrome,1);equal(#S.fills,3);equal(#S.logs,1)
  equal(UI.window,registrar);equal(UI.DrawRectFilled,fill)
end)

run("callback errors retain identity after restoring functions and clip",function()
  local S,_,UI,source,registrar,fill=fixture(false)
  source();local problem={reason="original menu error"};S.callbackError=problem
  local ok,why=pcall(S.registrations["EQ Menu"].values[2])
  equal(ok,false);equal(why,problem);equal(S.actions,1);equal(S.clips,0)
  equal(UI.window,registrar);equal(UI.DrawRectFilled,fill)
end)

run("nested import errors restore marker and registrar and permit retry",function()
  local S,C,UI,source,registrar,fill=fixture(true)
  local problem={reason="import error"};S.importError=problem
  local ok,why=pcall(source);equal(ok,false);equal(why,problem)
  equal(UI.window,registrar);equal(UI.DrawRectFilled,fill);equal(C.menuImporting,nil)
  S.imports=0;S.importError=nil
  packEqual(table.pack(source()),table.pack("loaded",nil,29))
  check(S.registrations["EQ Menu"]);equal(UI.window,registrar);equal(C.menuImporting,nil)
end)

run("Modern bar controls use live owners, preserve locks, and never start a binding draft",function()
  local _,context,UI,source,_,_,env=fixture(true)
  source()
  local depth,menus,click,locked,index,reported=0,0,nil,false,10,nil
  UI.BeginMenu=function()depth=depth+1;menus=menus+1;return true end
  UI.EndMenu=function()depth=depth-1;check(depth>=0)end
  UI.MenuItem=function(label)return label==click end
  UI.SetNextItemWidth=function(w)check(w>0)end
  UI.SliderInt=function(label,value,lo,hi)
    check(value>=lo and value<=hi)
    if label==click then return value==hi and lo or hi,true end
    return value,false
  end
  UI.TextDisabled=function(text)reported=text end
  context.hotbarMenu("HotButtonWnd");equal(menus,0) -- older client
  local bar={count=12,gap=4,scale=100,spinner=true,keys=false,grid=true,actionText=false}
  local globals={rangeCue="None"}
  local state={bar=function(n)equal(n,index);return bar end,
    hardLocked=function(n)equal(n,index);return locked end,
    update=function(n,key,v)equal(n,index);bar[key]=v end,
    settings=function()return globals end,setGlobal=function(k,v)globals[k]=v end,
    rangeCues={"None","Tint button"}}
  env.modernHotbarManagerState=state
  local stock={}
  local writes=0
  local api={
    SetSetting=function(n,key,v)equal(n,index);stock[key]=v;return true end,
    Paging=function(n)
      equal(n,index);return {defaultPage=3,shiftPage=0,ctrlPage=1,altPage=2,combatPage=3,petPage=4}
    end,
    SetPaging=function(n,rules)
      equal(n,index);equal(rules.defaultPage,3);equal(rules.shiftPage,10);equal(rules.ctrlPage,1)
      equal(rules.altPage,2);equal(rules.combatPage,3);equal(rules.petPage,4)
      writes=writes+1;return "Unable to save"
    end,
    Bindings=function()error("Binding drafts are unavailable to this interface")end,
    FlushLayout=function()error("A live option must not force a layout flush")end,
  }
  env.hs.UI.hotbars=api
  context.hotbarMenu("PlayerWindow");context.hotbarMenu("HotButtonWnd11");equal(menus,0)
  local function draw(label)
    click=label
    context.hotbarMenu(index==1 and "HotButtonWnd" or "HotButtonWnd"..index)
    equal(depth,0)
  end
  state.mode="place";draw("Visible buttons");equal(menus,0);state.mode=nil
  locked=true
  draw("Visible buttons");equal(bar.count,12)
  draw("Button size (%)");equal(next(stock),nil)
  draw("Key labels");equal(stock.ShowKeyMap,true)
  locked=false
  draw("Button size (%)");equal(stock.PercentSize,175)
  draw("Page buttons");equal(stock.ShowSpinner,false)
  draw("Visible buttons");equal(bar.count,1)
  draw("Button spacing");equal(bar.gap,16)
  draw("Action names");equal(bar.actionText,true)
  draw("Tint button");equal(globals.rangeCue,"Tint button")
  equal(writes,0);draw("Shift");equal(writes,1);equal(reported,"Unable to save")
  index=1;env.hs.UI.hotbars={}
  draw("Show empty buttons");equal(bar.grid,false);equal(writes,1)
end)

if arg[1] then
  run("the installed Modern state and layout consume live edits for the selected bar",function()
    local _,context,UI,source,_,_,env=fixture(false)
    source()
    local settings,revision,click={},0,nil
    UI.GetSetting=function(k,default)return settings[k] or default end
    UI.SetSetting=function(k,v)settings[k]=v;revision=revision+1;return true end
    UI.BeginMenu=function()return true end
    UI.MenuItem=function(label)return label==click end
    UI.SliderInt=function(label,value)
      if label==click then return 5,true end
      return value,false
    end
    UI.SetNextItemWidth=function()end;UI.EndMenu=function()end
    local api=env.hs.UI
    api.settings={UiIni=function()return nil end}
    api.windows={Shown=function()return true end}
    api.hotbars={Setting=function()return nil end,SettingsRevision=function()return revision end}
    env.dofile=function(path)
      return assert(load(arg[1].."/"..path,"t",env))()
    end
    local manager=env.dofile("lib/hotbar_manager_state.lua")
    local layout=env.dofile("lib/hotbar_layout.lua")
    equal(manager.bar(3).count,12)
    for _,name in ipairs({"Visible buttons","Action names","Reverse rows","Tint button"}) do
      click=name
      context.hotbarMenu(layout.window(3))
    end
    local bar=manager.bar(3)
    equal(bar.count,5);equal(bar.actionText,true);equal(bar.flipRows,true)
    equal(layout.geometry(bar,bar.count,1,1920,1080).count,5)
    equal(manager.settings().rangeCue,"Tint button")
    equal(manager.mode,nil);equal(manager.bar(2).count,12)
    equal(settings["hud.hotbar.3.count"],"5")
  end)
end

print(string.format("Lua menus: %d cases, %d assertions passed",cases,assertions))
