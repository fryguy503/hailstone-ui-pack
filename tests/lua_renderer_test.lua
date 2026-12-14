-- Synthetic layout/action fixtures. No source game layouts or artwork are used.
local realDofile=dofile
local passed,assertions=0,0
local S,files,parentFiles
local function check(ok,message) assertions=assertions+1;assert(ok,message or "check failed") end
local function equal(a,b,message) check(a==b,(message or "values differ")..": "..tostring(a).." / "..tostring(b)) end
local function record(kind,...) S.events[#S.events+1]={kind=kind,args=table.pack(...)} end
local function disabled() for _,v in ipairs(S.disabled) do if v then return true end end return false end
local function action(module,name,...) record("action",module,name,...) end
local function reset()
  S={events={},draws={},texts={},disabled={},clips=0,fonts=0,colors=0,vars=0,children=0,tables=0,windows=0,
    click={},mouse={},released={},down={},active={},frame=1,time=0,x=0,y=0,text={},states={},io={},rows=0,scroll=0,reads=0,headers=0,
    art={},under={},rects={},visibleChildren={}}
end
reset()
local api={}
local function apiModule(name,methods)
  api[name]=setmetatable(methods,{__index=function(_,key) error("Unregistered API "..name.."."..key) end})
end
api.Supports=function(module,member) return api[module]~=nil and (not member or rawget(api[module],member)~=nil) end
apiModule("assets",{InterfaceImage=function(path)
  record("interfaceAsset",path)
  if S.interfaceImages and S.interfaceImages[path] then return table.unpack(S.interfaceImages[path]) end
end,Image=function(path) record("asset",path)
  if S.assetInfo and S.assetInfo[path]~=nil then
    local v=S.assetInfo[path];if v==false then return nil end;return table.unpack(v)
  end
  if path:find("missing",1,true) then return nil end;return S.imageHandle or "tex:"..path,64,32 end,
  ItemIcon=function(id)return "icon:"..id,0,0,1,1 end})
apiModule("interfaces",{
 LoadBase=function(path)
   if S.bundled then record("base",path);return parentFiles and parentFiles[path] end
   error("Compiled layouts must not use the code-base loader")
 end,
 LoadData=function(path,baseOnly)
   check(not S.bundled,"Bundled layouts must never read private data")
   record("data",path,baseOnly==true,S.caller)
   local source=baseOnly and parentFiles or files
   return source and source[path]
 end,
})
apiModule("windows",{
 ChildState=function(screen,id) if screen=="Unknown" then return nil end;local t=S.states[id] or {}
   if screen=="TextEntryWnd" and id=="OK" and S.minimum then return #((S.text.Entry or {})[1] or "")>=S.minimum end
   return t.enabled~=false,t.checked,t.value,t.count,t.action end,
 ChildShown=function(_,id) if S.visibleChildren[id]~=nil then return S.visibleChildren[id]end;return id~="Hidden" end,
 ChildUnder=function(_,id)return S.under[id]end,
 ChildArt=function(_,id,part)local a=S.art[id..":"..part];if a then return table.unpack(a,1,a.n) end end,
 ChildRect=function(_,id)local a=S.rects[id];if a then return table.unpack(a)end end,
 Text=function(_,id) local t=S.text[id];return t and t[1] or "",t and t[2] or false end,
 ChildColor=function()end,ChildTooltip=function() return "tip" end,
 ChildGauge=function()if S.noChildGauge then return nil,"" end;return 0.5,"50%" end,
 ClickChild=function(screen,id,phase,outside)
   action("windows","ClickChild",screen,id,phase,outside)
   if screen=="TextEntryWnd" and (id=="Entry" or id=="OK") and #((S.text.Entry or {})[1] or "")>=(S.minimum or 0) then S.accepted=true end
   if screen=="ConfirmationDialogBox" and phase=="left" then S.answered=true;S.answer=id=="Yes_Button" end
   return true end,
 SetText=function(screen,id,value)action("windows","SetText",screen,id,value)
   if S.applyText then if S.maximum then value=value:sub(1,S.maximum)end;S.text[id]={value,true}end end,
 SetSlider=function(...)action("windows","SetSlider",...) end,
 ComboInfo=function(_,id) if id:find(":",1,true) then return {"CellA","CellB"},0 end;return {"A","B"},0 end,
 ComboSelect=function(...)action("windows","ComboSelect",...)end,
 ListInfo=function()if S.noList then return nil end;return S.rows,2,0,{"Name","Value"},{40,80},S.multi end,
 ListRow=function(_,_,row)S.reads=S.reads+1;return {"Row"..row,"Value",disabled=S.rowDisabled} end,
 ListClick=function(...)action("windows","ListClick",...) end,ListHeaderClick=function(...)action("windows","ListHeaderClick",...) end,
 TabPage=function()return S.tab or 0 end,SetTabPage=function(...)action("windows","SetTabPage",...)end,
 StmlLink=function(...)action("windows","StmlLink",...)end,
 Replace=function()return S.shown~=false,20,30,200,100,false,false end,
 Title=function()return "Test"end,Show=function(...)action("windows","Show",...)end,Placed=function(...)action("windows","Placed",...)end,
})
apiModule("character",{Label=function(n)return "Label"..n end,Gauge=function()
  if S.unavailableGauge then return nil,"Hidden",-1 end
  if S.specialGauge then return 1,"Special",-2,0.5,0,0 end
  return S.air or 0.25,""
end})
apiModule("inventory",{SlotItem=function()return S.item end,Item=function(slot)record("itemLookup",slot);return S.inventoryItem or S.item end,
 ClickSlot=function(...)action("inventory","ClickSlot",...);return S.leftMade or false end})
apiModule("cursor",{HoldingButton=function()return S.holdingButton end,PickUp=function(...)action("cursor","PickUp",...);S.holdingButton=S.pickupMade;return S.pickupMade or false end})
apiModule("spells",{GemInfo=function()return S.gemInfo or {tex={},u0=0,u1=1,v0=0,v1=1,tooltip="Spell"}end,
 GemOverlay=function()end,GemClick=function(...)action("spells","GemClick",...)end,
 ButtonCoolDown=function()if S.cooldownTop then return S.cooldownTop,0.2,0.3,0.4,0.5 end end})
apiModule("hotbars",{Button=function()return "spell","Hot"end,Click=function(...)action("hotbars","Click",...)end,
 Info=function()return S.hotInfo or {tex={},enabled=true}end})
hs={UI=api}
ui={Col={Text=1,TextDisabled=2,FrameBg=3,Button=4,ButtonHovered=5,ButtonActive=6,Header=7,HeaderHovered=8,HeaderActive=9,Border=10},
  StyleVar={FrameRounding=1,WindowRounding=2,ChildRounding=3,PopupRounding=4,TabRounding=5,GrabRounding=6,ScrollbarRounding=7,WindowPadding=8},Mouse={Left=0,Right=1},HoveredFlags={AllowWhenDisabled=1},
  Cond={Always=1,FirstUseEver=2},InputTextFlags={ReadOnly=1,Password=2,EnterReturnsTrue=4},
  SelectableFlags={SpanAllColumns=1,AllowDoubleClick=2},TableFlags={ScrollY=1,RowBg=2,Resizable=4},TableColumnFlags={WidthFixed=1}}
ui.window=function() error("The renderer must not register/intercept UI windows") end
local originalWindow=ui.window
ui.GetFrameCount=function()return S.frame end;ui.GetTime=function()return S.time end
ui.GetIO=function()return S.io end
ui.CalcTextSize=function(value)check(type(value)=="string","text must be a string");return #value*7,14 end
ui.PushFont=function()S.fonts=S.fonts+1 end;ui.PopFont=function()S.fonts=S.fonts-1;check(S.fonts>=0)end
ui.PushClipRect=function(...)S.clips=S.clips+1;record("clip",...)end;ui.PopClipRect=function()S.clips=S.clips-1;check(S.clips>=0)end
ui.PushStyleColor=function()S.colors=S.colors+1 end;ui.PopStyleColor=function(n)S.colors=S.colors-n;check(S.colors>=0)end
ui.PushStyleVar=function(key,x,y)S.vars=S.vars+1;if key==ui.StyleVar.WindowPadding then S.zeroChildPadding=x==0 and y==0 end end
ui.PopStyleVar=function(n)S.vars=S.vars-n;check(S.vars>=0)end
ui.BeginDisabled=function(value)S.disabled[#S.disabled+1]=value end;ui.EndDisabled=function()check(#S.disabled>0);table.remove(S.disabled)end
ui.DrawImage=function(...)S.draws[#S.draws+1]=table.pack(...)end
ui.DrawRect=function(...)record("border",...)end;ui.DrawRectFilled=function(...)record("fill",...)end
ui.DrawRectGradient=function(...)record("gradient",...)end
ui.DrawText=function(...)local a=table.pack(...);S.texts[#S.texts+1]=a end
ui.SetCursorScreenPos=function(x,y)S.x,S.y=x,y end;ui.GetCursorScreenPos=function()return S.x,S.y end
ui.GetWindowPos=function()return 0,0 end;ui.GetWindowSize=function()return 200,100 end
ui.GetContentRegionAvail=function()if S.children>0 and S.childAvail then return table.unpack(S.childAvail)end;return 200,100 end
ui.SetNextWindowPos=function(...)record("windowpos",...)end;ui.SetNextWindowSize=function(...)record("windowsize",...)end
ui.Begin=function()S.windows=S.windows+1;return true,true end;ui.End=function()S.windows=S.windows-1;check(S.windows>=0)end
ui.InvisibleButton=function(id,w,h)S.last=id;record("hit",id,S.x,S.y,w,h);return not disabled() and S.click[id] or false end
ui.IsItemHovered=function()return S.hover~=false end
ui.IsItemActive=function()return not disabled() and S.active[S.last] or false end
ui.IsItemClicked=function(button)return not disabled() and S.mouse[button] and S.mouse[button][S.last] or false end
ui.IsMouseDown=function(button)return S.down[button] or false end
ui.IsMouseReleased=function(button)return S.released[button] or false end
ui.IsMouseClicked=function(button)return S.mouseClicked==button end
ui.IsMouseDoubleClicked=function()return S.double or false end
ui.IsMouseDragging=function()return S.drag or false end
ui.GetMousePos=function()return S.mx or 0,S.my or 0 end
ui.SetTooltip=function(...)record("tooltip",...)end
ui.SetNextItemWidth=function(...)record("width",...)end
ui.SetKeyboardFocusHere=function()record("focus")end
ui.InputText=function(id,value,capacity,flags)
  S.last=id;record("input",id,capacity,flags)
  local changed=not disabled() and S.input~=nil
  if flags&ui.InputTextFlags.EnterReturnsTrue~=0 then changed=not disabled() and S.enter==true end
  return S.input or value,changed
end
ui.InputTextMultiline=function(id,value,capacity,w,h,flags)record("multiline",id,capacity,w,h,flags);return S.input or value,not disabled() and S.input~=nil end
ui.BeginCombo=function(id)S.last=id;return S.combo==true and not disabled()end;ui.EndCombo=function()end
ui.Selectable=function(id,selected,flags)S.last=id;record("selectable",id,flags);return not disabled() and S.click[id] or false end
ui.BeginTable=function()S.tables=S.tables+1;return true end;ui.EndTable=function()S.tables=S.tables-1;check(S.tables>=0)end
ui.TableSetupColumn=function()end;ui.TableNextRow=function()end;ui.TableNextColumn=function()end
ui.TableHeadersRow=function()S.headers=S.headers+1 end;ui.TableHeadersRowClicked=function()S.headers=S.headers+1;return -1 end
ui.TableGetHoveredColumn=function()return 1 end
ui.GetScrollY=function()return S.scroll end;ui.SetScrollY=function(y)S.scroll=y;record("scroll",y)end
ui.Dummy=function(...)record("dummy",...)end;ui.Image=function(...)record("inlineimage",...)end;ui.SameLine=function()end;ui.TextColored=function(...)record("cell",...)end
ui.BeginChild=function()S.children=S.children+1;S.beginChildZeroPadding=S.zeroChildPadding;return true end;ui.EndChild=function()S.children=S.children-1;check(S.children>=0)end
setmetatable(ui,{__index=function(_,key)error("Unregistered UI function "..key)end})

local stml={Lines=function(raw)return {{raw}}end,DrawLines=function(view,width,height,key,callback)
  check(type(key)=="number");S.stmlView=view;S.stmlArgs={width,height,key}
  if S.stmlError then error("synthetic STML draw failure")end
  if S.stmlLink then callback({27,"item:123"})end
end}
dofile=function(path)
  if path:match("^lib/compiled/") then error("Compiled layouts must not use the code-root loader") end
  if path=="lib/pack_bindings.lua" then return realDofile("shared/bindings.lua") end
  if path=="lib/pack_renderer.lua" then return realDofile("shared/renderer.lua") end
  if path=="lib/stml.lua" then return stml end
  if files and files[path] then if S.bundled then record("selected",path)end;return files[path] end
  error("Fixture file does not exist: "..path)
end
local function syntheticRenderer(renderer)
  renderer.testProductionCompatible=renderer.Bindings.Compatible
  local screens={Test=true,InventoryWindow=true,ActionsWindow=true,Bag3=true,CastSpellWnd=true,HotButtonWnd2=true,["ItemDisplayWindow#3"]=true}
  -- Semantic control fixtures explicitly opt in their fake models. The shipped
  -- bindings retain their conservative audit gate; no synthetic IDs are shipped.
  renderer.Bindings.Compatible=function(screen,p,instance)
    if screens[screen] then return true end
    return renderer.testProductionCompatible(screen,p,instance)
  end
  return renderer
end
local R=syntheticRenderer(realDofile("shared/renderer.lua"))
local serial=0
local function fixture(index)
  serial=serial+1
  index=index or {version=2,windows={},images={},animations={},templates={}}
  files={["lib/compiled/index.lua"]=index};parentFiles={}
  return R.New({id="fixture"..serial,index="lib/compiled/index.lua"}),index
end
local function node(kind,id,x,y,w,h,fields)
  return {type=kind,name=id,item=id,text=id,rect={x=x or 0,y=y or 0,w=w or 80,h=h or 20},
    fields=fields or {},font=3,colors={},art={},children={}}
end
local function plan(...)
  local p=node("Screen","Test",0,0,200,100);p.children={...};return p
end
local box={x=10,y=20,w=200,h=100,s=1}
local function actions(module,name)
  local out={};for _,event in ipairs(S.events)do if event.kind=="action" and event.args[1]==module and event.args[2]==name then out[#out+1]=event.args end end;return out
end
local function run(name,body)
  reset()
  local ok,why=xpcall(body,debug.traceback)
  if not ok then error(name..": "..why,0)end
  equal(S.clips,0,"clip stack");equal(S.fonts,0,"font stack");equal(S.colors,0,"color stack");equal(S.vars,0,"style stack")
  equal(#S.disabled,0,"disabled stack");equal(S.children,0,"child stack");equal(S.tables,0,"table stack");equal(S.windows,0,"window stack")
  equal(ui.window,originalWindow,"UI registration remains untouched")
  passed=passed+1
end

run("exact geometry and explicit anchors",function()
  local n=node("Button","Anchored",5,6,50,20);n.anchors={leftToLeft=true,rightToLeft=false,topToTop=true,bottomToTop=true,left=8,right=12,top=4,explicit={left=true,right=true,top=true}}
  local r=R.Geometry(n,{x=100,y=200,w=300,h=160,s=2})
  equal(r.x,116);equal(r.y,208);equal(r.w,260);equal(r.h,40)
end)

run("fixed control axes ignore stale offsets without disturbing stretch or unsized axes",function()
  local f={AutoStretch=false}
  local n=node("Button","Fixed",5,6,50,20,f)
  n.anchors={rightToLeft=false,bottomToTop=false,left=8,right=12,top=4,bottom=9,
    explicit={left=true,right=true,top=true,bottom=true}}
  local function expect(x,y,w,h)
    local r=R.Geometry(n,{x=100,y=200,w=300,h=160,s=2})
    equal(r.x,x);equal(r.y,y);equal(r.w,w);equal(r.h,h)
  end
  expect(110,212,100,40)
  f.AutoStretchHorizontal=true;expect(116,212,260,40)
  f.AutoStretchHorizontal=false;f.AutoStretchVertical=true;expect(110,208,100,134)
  f.AutoStretchVertical=false;f.AutoStretch=true;expect(116,208,260,134)
  f.AutoStretch=false;n.rect.w=0;expect(116,212,260,40)
  n.rect.w,n.rect.h=1,1;expect(116,208,260,134)
end)

run("retained flat groups preserve live visibility and underlay order",function()
  local I=fixture()
  local front=node("Button","Front",5,6,32,18)
  front.anchors={leftToLeft=false,left=43,explicit={left=true}}
  local under=node("Button","Under",0,0,32,18)
  local trailing=node("Button","Trailing",35,0,32,18)
  local root=plan(front,under,trailing)
  R.RetainLayout(root)
  local original=api.windows.ClickChild
  api.windows.ClickChild=function(screen,id,...)
    if id=="Under" then S.visibleChildren.Trailing=false end
    return original(screen,id,...)
  end
  S.under.Under=true
  S.click["##pack:Under"]=true
  local function hits()
    local out={}
    for _,e in ipairs(S.events)do if e.kind=="hit" then out[#out+1]=e.args end end
    return out
  end
  R.DrawChildren("Test",root,I,box)
  local first=hits()
  equal(#first,2)
  equal(first[1][1],"##pack:Under")
  equal(first[2][1],"##pack:Front")
  equal(first[2][2],167)
  S.events={};S.click={};S.under.Under=false;S.visibleChildren.Trailing=true
  R.DrawChildren("Test",root,I,{x=20,y=30,w=250,h=100,s=2})
  local second=hits()
  equal(#second,3)
  equal(second[1][1],"##pack:Front")
  equal(second[1][2],184)
  equal(second[1][3],42)
  equal(second[1][4],64)
  equal(second[3][1],"##pack:Trailing")
  api.windows.ClickChild=original
end)

run("retained fixed source groups sample visibility before painting and respect replaced IDs",function()
  local I=fixture({version=2,portable=1,windows={},images={},animations={},templates={}})
  local previous=rawget(_G,"hailstone_skin_model_presenters")
  local id,under=R.Bindings.Id,api.windows.ChildUnder
  local shown,ids=false,{}
  local adapter={BorrowsDrawRects=true,Handles=function()return true end,CanDraw=function()return true end}
  function adapter.Shown(_,n)return n.name~="Second" or shown end
  function adapter.DrawControl(_,n)
    ids[#ids+1]=n.name
    if n.name=="First" then shown=true end
    return true
  end
  rawset(_G,"hailstone_skin_model_presenters",adapter)
  local root=plan(node("Label","First"),node("Label","Second"),node("Label","Third"))
  R.RetainLayout(root)
  R.Draw("TargetWindow",root,I,box,adapter)
  equal(table.concat(ids,","),"First,Third","a sibling made visible during paint enters the following paint")
  ids={}
  R.Bindings.Id=function(n)return n.name=="Third" and "A_TargetBoxStaticAnimX" or id(n) end
  api.windows.ChildUnder=function(_,name)return name=="A_TargetBoxStaticAnimX" end
  R.Draw("TargetWindow",root,I,box,adapter)
  equal(table.concat(ids,","),"Third,First,Second","external ID overrides can introduce underlay candidates")
  R.Bindings.Id,api.windows.ChildUnder=id,under
  rawset(_G,"hailstone_skin_model_presenters",previous)
end)

run("a retained passive flow can project paint without changing layout or stale failure state",function()
  local instance=fixture({version=2,portable=1,windows={},images={},animations={},templates={}})
  local prior=rawget(_G,"hailstone_skin_model_presenters")
  local first=node("Label","First",0,0,20,12)
  local second=node("Label","Second",0,0,20,12)
  local third=node("Label","Third",0,0,20,12)
  local tiles=node("TileLayoutBox","Tiles",0,0,150,60)
  tiles.children={first,second,third}
  local doc=plan(tiles);R.RetainLayout(doc)
  local draws,updates,subset={},0,{}
  local visible,fail=true,false
  local adapter={BorrowsDrawRects=true,Handles=function()return true end,CanDraw=function()return true end}
  function adapter.Shown(_,n)return n~=second or visible end
  function adapter.UpdateFlowVisibility(_,nodes,shown)
    equal(nodes,tiles.children);updates=updates+1
    local changed=false
    for i,n in ipairs(nodes)do
      local value=n~=second or visible
      if shown[i]~=value then changed=true;shown[i]=value end
      if fail and n==second then error("partial visibility read") end
    end
    return true,changed
  end
  function adapter.FilterPaintPositions(_,positions)
    for i=#subset,1,-1 do subset[i]=nil end
    for _,spot in ipairs(positions)do if spot.node~=second then subset[#subset+1]=spot end end
    return subset
  end
  function adapter.DrawControl(_,n,at)
    if n.type~="Label" then return end
    draws[n]=at.x;return true
  end
  rawset(_G,"hailstone_skin_model_presenters",adapter)
  check(R.Draw("GroupWindow",doc,instance,box,adapter));local occupied=draws[third]
  equal(updates,1);equal(draws[second],nil);check(occupied>draws[first])
  visible=false;fail=true
  equal(pcall(R.Draw,"GroupWindow",doc,instance,box,adapter),false);equal(S.clips,0)
  fail=false;draws={};check(R.Draw("GroupWindow",doc,instance,box,adapter))
  check(draws[third]<occupied,"partial visibility writes must not leave the old tile geometry in use")
  local native=R.Bindings.Shown;local before=updates
  R.Bindings.Shown=function(_,n)return true end
  draws={};check(R.Draw("GroupWindow",doc,instance,box,adapter))
  equal(updates,before,"a replaced public visibility provider retains authority");equal(draws[third],occupied)
  check(draws[second]~=nil,"a replacement must also receive controls omitted by the former paint filter")
  R.Bindings.Shown=native
  draws={};R.DrawChildren("GroupWindow",doc,instance,box)
  check(draws[first]~=nil);equal(updates,before,"plain traversal never inherits filtering from an earlier draw")
  rawset(_G,"hailstone_skin_model_presenters",prior)
end)

run("flat source flows preserve mutable visibility and conditional underlay order",function()
  local I=fixture({version=2,portable=1,windows={},images={},animations={},templates={}})
  local old=rawget(_G,"hailstone_skin_model_presenters")
  local originalUnder=api.windows.ChildUnder
  local queries,draws,hidden,hideOnFirst,under={},{},false,false,false
  local adapter={BorrowsDrawRects=true,CanDraw=function()return true end,Handles=function()return true end}
  function adapter.Shown(_,n)
    if n.type~="Label" then return nil end
    queries[#queries+1]=n.name
    return not (n.name=="Second" and hidden)
  end
  function adapter.DrawControl(_,n,at)
    if n.type~="Label" then return nil end
    draws[#draws+1]={id=n.name,x=at.x,rect=at}
    if hideOnFirst and n.name=="First" then hidden=true end
    return true
  end
  rawset(_G,"hailstone_skin_model_presenters",adapter)
  api.windows.ChildUnder=function(_,id)return under and id=="A_TargetBoxStaticAnim2"end
  local function layout(last)
    local tiles=node("TileLayoutBox","Tiles",0,0,120,50)
    tiles.children={node("Label","First",0,0,20,12),node("Label","Second",0,0,20,12),node("Label",last,0,0,20,12)}
    local root=plan(tiles);R.RetainLayout(root)
    return root
  end
  local root=layout("Last")
  hideOnFirst=true
  R.Draw("TargetWindow",root,I,box,adapter)
  equal(table.concat(queries,","),"First,Second,Last,First,Second,Last")
  equal(#draws,2);equal(draws[1].id,"First");equal(draws[2].id,"Last")
  local prior=draws[2].x
  equal(draws[1].rect,draws[2].rect,"each owned leaf uses the same synchronous paint rectangle")
  queries,draws={},{}
  R.Draw("TargetWindow",root,I,box,adapter)
  equal(table.concat(queries,","),"First,Second,Last,First,Last")
  check(draws[2].x<prior,"the hidden second tile releases its space on the next paint")
  root=layout("A_TargetBoxStaticAnim2");hidden,hideOnFirst,under=false,false,true
  queries,draws={},{}
  R.Draw("TargetWindow",root,I,box,adapter)
  equal(draws[1].id,"A_TargetBoxStaticAnim2");equal(draws[2].id,"First")
  under=false;draws={}
  R.Draw("TargetWindow",root,I,box,adapter)
  equal(draws[1].id,"First");equal(draws[3].id,"A_TargetBoxStaticAnim2")
  api.windows.ChildUnder=originalUnder
  rawset(_G,"hailstone_skin_model_presenters",old)
end)

run("spell and hotbutton draws reuse host records and keep fresh values",function()
  local I=fixture()
  local gem=plan(node("SpellGem","Gem",5,6,28,18))
  local hot=plan(node("HotButton","HB_Button1",0,0,24,18))
  local originalGem,originalOverlay,originalHot=api.spells.GemInfo,api.spells.GemOverlay,api.hotbars.Info
  local records,legacy,step={},0,1
  api.spells.GemInfo=function(_,id,into,y0,y1)
    equal(id,"Gem");equal(y0,26);equal(y1,44)
    if records.gem then equal(into,records.gem) else records.gem=into end
    into.top=step==1 and 34 or nil
    into.coolR,into.coolG,into.coolB,into.coolA=0.2,0.3,0.4,0.5
    return into
  end
  api.spells.GemOverlay=function()legacy=legacy+1 end
  api.hotbars.Info=function(_,id,into)
    equal(id,"HB_Button1")
    if records.hot then equal(into,records.hot) else records.hot=into end
    into.label="Live "..step;into.enabled=true
    return into
  end
  local function hasCooldown()
    for _,e in ipairs(S.events)do
      if e.kind=="fill" and e.args[5]==0.2 then
        equal(e.args[2],34);equal(e.args[4],44);equal(e.args[8],0.5)
        return true
      end
    end
    return false
  end
  R.DrawChildren("Test",gem,I,box);check(hasCooldown())
  R.DrawChildren("Test",hot,I,box);equal(S.texts[#S.texts][7],"Live 1")
  S.events={};step=2
  R.DrawChildren("Test",gem,I,box);check(not hasCooldown())
  R.DrawChildren("Test",hot,I,box);equal(S.texts[#S.texts][7],"Live 2")
  equal(legacy,0,"native GemInfo supplied the live cooldown")
  api.spells.GemInfo=function()return {}end
  R.DrawChildren("Test",gem,I,box)
  equal(legacy,1,"older GemInfo callers keep their cooldown fallback")
  api.spells.GemInfo,api.spells.GemOverlay,api.hotbars.Info=originalGem,originalOverlay,originalHot
end)
run("atlas crop and animated frame",function()
  local I=fixture({version=2,windows={},images={atlas={path="uifiles/test/atlas.tga"}},animations={A={frames={{image="atlas",rect={x=16,y=8,w=16,h=8},duration=100},{image="atlas",rect={x=32,y=0,w=16,h=8},duration=100}},cycle=true}}})
  S.time=0.05;check(R.Animation(I,"A",box));equal(S.draws[1][6],0.25);equal(S.draws[1][7],0.25);equal(S.draws[1][8],0.5);equal(S.draws[1][9],0.5)
  S.frame=2;S.time=0.15;R.Animation(I,"A",box);equal(S.draws[2][6],0.5)
end)
run("shared sprites schedule each window at the next authored frame",function()
  local I=fixture({version=2,portable=1,windows={},images={atlas={path="uifiles/test/atlas.tga"}},
    animations={Cycle={cycle=true,frames={
      {image="atlas",rect={x=0,y=0,w=16,h=16},duration=80},
      {image="atlas",rect={x=16,y=0,w=16,h=16},duration=120}}}}})
  local oldTime,oldFrame=ui.GetTime,ui.GetFrameCount
  local deadlines={}
  ui.GetFrameCount,ui.GetTime=function()error("frame stamp")end,function()error("volatile clock")end
  ui.Clock=function()return S.time end
  ui.RedrawIn=function(delay)deadlines[#deadlines+1]=delay end
  ui.MemoFrame=function()return S.frame end
  S.time=0.06
  check(R.Animation(I,"Cycle",box));check(R.Animation(I,"Cycle",box))
  equal(#deadlines,2);check(math.abs(deadlines[1]-.02)<1e-8);equal(deadlines[1],deadlines[2])
  S.frame,S.time=11,.08
  check(R.Animation(I,"Cycle",box));check(math.abs(deadlines[3]-.12)<1e-8)
  equal(S.draws[3][6],.25,"a skipped Lua draw still selects the current frame")
  check(R.Animation(I,"Cycle",box,nil,0));equal(#deadlines,3,"explicit sprite index has no clock")
  ui.Clock,ui.RedrawIn,ui.MemoFrame=nil,nil,nil
  ui.GetTime,ui.GetFrameCount=oldTime,oldFrame
end)
run("source nine-slice frame",function()
  local I=fixture({version=2,windows={},images={atlas={path="uifiles/test/atlas.tga"}},animations={A={frames={{image="atlas",rect={x=0,y=0,w=8,h=8}}}}},templates={F={fields={TopLeft="A",Top="A",TopRight="A",Left="A",Middle="A",Right="A",BottomLeft="A",Bottom="A",BottomRight="A"}}}})
  check(R.Frame(I,"F",box));equal(#S.draws,9);equal(S.draws[2][2],18);equal(S.draws[2][4],202)
  local draw=ui.DrawImage
  ui.DrawImage=function() error("synthetic frame draw failure") end
  local ok,why=pcall(R.Frame,I,"F",box)
  ui.DrawImage=draw
  check(not ok and tostring(why):find("synthetic frame draw failure",1,true))
  equal(S.clips,0,"frame draw failure releases the clip")
end)
run("authored chrome measurements honor scale, font and frame",function()
  local path="lib/compiled/Test.lua"
  local I,index=fixture({version=2,windows={Test=path},images={},templates={
    Window={fields={Titlebar="Title"}},Title={fields={Left="TitleLeft"}},
  },animations={TitleLeft={frames={{rect={w=8,h=7}}}}}})
  local authored=plan()
  authored.fields.Style_Titlebar=true;authored.art.drawTemplate="Window"
  files[path]=authored
  local resolved=assert(R.Resolve("Test",I))
  local first=R.ChromeInsets(resolved,I,1)
  equal(first.titleArtHeight,7);equal(first.titleHeight,17)
  equal(R.ChromeInsets(resolved,I,1),first,"authored design measurements are reused")
  equal(R.ChromeInsets(resolved,I,2).titleHeight,34)
  equal(R.ChromeInsets(resolved,I,1,{font=6}).titleHeight,24)
  S.frame=S.frame+1
  index.animations.TitleLeft.frames[1].rect.h=26
  equal(R.ChromeInsets(resolved,I,1).titleHeight,26)
end)
run("installed artwork keeps static chrome metrics between frames",function()
  local path="lib/compiled/Test.lua"
  local I=fixture({version=2,portable=1,windows={Test=path},images={},templates={
    Window={fields={Titlebar="Title"}},Title={fields={Left="TitleLeft"}},
  },animations={TitleLeft={frames={{rect={w=8,h=7}}}}}})
  local authored=plan()
  authored.fields.Style_Titlebar=true;authored.art.drawTemplate="Window"
  files[path]=authored
  local node=assert(R.Resolve("Test",I))
  local first=R.ChromeInsets(node,I,1)
  S.frame=S.frame+1
  equal(R.ChromeInsets(node,I,1),first)
  equal(R.ChromeInsets(node,I,2).titleHeight,34)
  equal(R.ChromeInsets(node,I,1,{font=6}).titleHeight,24)
end)
run("nested draw traversal restores scoped presenter on error",function()
  local I=fixture()
  local outer,inner=node("Label","Outer"),node("Label","Inner")
  local original=rawget(_G,"hailstone_skin_model_presenters")
  local calls={}
  rawset(_G,"hailstone_skin_model_presenters",{
    Handles=function(screen) calls[#calls+1]=screen;return true end,
    DrawControl=function(screen)
      if screen=="Test" then
        R.DrawChildren("InventoryWindow",plan(inner),I,box)
      else error("shaped child draw failed") end
    end,
  })
  local ok,why=pcall(R.DrawChildren,"Test",plan(outer),I,box)
  R.Bindings.Shown("Test",outer)
  rawset(_G,"hailstone_skin_model_presenters",original)
  check(not ok and tostring(why):find("shaped child draw failed",1,true))
  equal(table.concat(calls,","),"Test,InventoryWindow,Test")
end)
run("placement scratch never changes a retained draw or visitor rectangle",function()
  local I=fixture()
  local root=plan(node("Label","Retained",15,18,24,12))
  local original=rawget(_G,"hailstone_skin_model_presenters")
  local painted,visited
  rawset(_G,"hailstone_skin_model_presenters",{
    Handles=function(screen) return screen=="Test" end,
    DrawControl=function(screen,node,at) painted=at;return true end,
  })
  R.DrawChildren("Test",root,I,{x=50,y=71,w=200,h=100,s=1})
  R.VisitChildren("Test",root,I,{x=60,y=91,w=200,h=100,s=1},function(_,at,clip)
    visited=at
    equal(clip.x,75)
    local w,h=R.MeasureChildren("Test",root,I,{x=13,y=25,w=200,h=100,s=2})
    equal(w,78);equal(h,60)
  end)
  rawset(_G,"hailstone_skin_model_presenters",original)
  root.children[1].rect.x=57
  R.DrawChildren("Test",root,I,{x=8,y=2,w=200,h=100,s=1})
  equal(painted.x,65);equal(painted.y,89)
  equal(visited.x,75);equal(visited.y,109)
end)
run("an external air-meter painter keeps each control rectangle",function()
  local I=fixture({version=2,portable=1,windows={},images={},animations={},templates={}})
  local layout=plan(node("Label","First",1,2,11,8),node("Label","Second",20,2,11,8))
  R.RetainLayout(layout)
  local adapter={BorrowsDrawRects=true,NativeControlsOnly=true,CanDraw=function()return true end}
  local owner=rawget(_G,"hailstone_skin_model_presenters")
  local seen={}
  _G.hailstone_skin_model_presenters={Handles=function(screen)return screen=="BreathWindow" end,
    DrawControl=function(_,n,at)seen[n.name]=at;return true end}
  check(R.Draw("BreathWindow",layout,I,box,adapter))
  check(seen.First~=seen.Second);equal(seen.First.x,box.x+1);equal(seen.Second.x,box.x+20)
  _G.hailstone_skin_model_presenters=owner
end)
run("synchronous source draws reuse placements across frames and keep clips local",function()
  local I=fixture({version=2,portable=1,windows={},images={},animations={},
    templates={Inner={type="WindowDrawTemplate",fields={}}}})
  local panel=node("Screen","Inner",0,0,120,80,{Style_Border=true})
  panel.art.drawTemplate="Inner"
  panel.children={node("Label","First",12,5,30,12),node("Label","Last",46,5,30,12)}
  local root=plan(panel);R.RetainLayout(root)
  local original=rawget(_G,"hailstone_skin_model_presenters")
  local previous=R.WindowChrome
  local panelRect,leafRect,outerX,backgrounds=nil,nil,0,0
  local adapter={BorrowsDrawRects=true,CanDraw=function()return true end,Handles=function(screen)return screen=="Test" end}
  adapter.DrawControl=function(_,n,at)
    if n.type=="Label" then
      if leafRect then equal(leafRect,at,"reuse the fixed group rectangle") else leafRect=at end
      equal(at.x,outerX+n.rect.x)
      return true
    end
  end
  R.WindowChrome=function(_,_,at)
    if panelRect then equal(panelRect,at,"reuse the nested group rectangle") else panelRect=at end
    equal(at.paintedChromeNode,nil,"underlay bookkeeping is cleared between draws")
    backgrounds=backgrounds+1
  end
  rawset(_G,"hailstone_skin_model_presenters",adapter)
  for i=1,3 do
    outerX=10*i
    check(R.Draw("Test",root,I,{x=outerX,y=20,w=200,h=100,s=1},adapter))
  end
  equal(backgrounds,3,"the underlay paints once on every frame")
  rawset(_G,"hailstone_skin_model_presenters",original)
  R.WindowChrome=previous
end)
run("passive status clipping preserves overflowing captions and active children",function()
  local I=fixture({version=2,portable=1,windows={},images={},animations={},templates={}})
  local panel=node("Screen","Panel",20,0,70,40)
  panel.children={node("Label","Visible",0,1,8,9),node("Label","Outside",60,1,10,8),
    node("Gauge","Caption",59,2,9,9,{TextOffsetX=-18}),
    node("Label","Held",64,3,9,9),node("Gauge","Far",80,2,9,9,{TextOffsetX=-2})}
  local root=plan(panel);R.RetainLayout(root)
  local seen,queried,under={},{},0
  local oldVisible,oldUnder=api.windows.ChildShown,api.windows.ChildUnder
  api.windows.ChildShown=function(_,id)queried[id]=(queried[id] or 0)+1;return true end
  api.windows.ChildUnder=function()under=under+1;return false end
  local adapter={BorrowsDrawRects=true,CanDraw=function()return true end,
    Handles=function(screen)return screen=="ExtendedTargetWnd"end,
    CullClipped=function(_,n)return n.name~="Held" and n.type~="Screen" end,
    DrawControl=function(_,n)if n.type~="Screen" then seen[n.name]=true;return true end end}
  local previous=rawget(_G,"hailstone_skin_status_presenters")
  rawset(_G,"hailstone_skin_status_presenters",adapter)
  check(R.Draw("ExtendedTargetWnd",root,I,box,adapter,nil,{x=25,y=20,w=52,h=40,s=1}))
  check(seen.Visible);check(seen.Caption,"caption reaches the scroll viewport");check(seen.Held)
  equal(seen.Outside,nil);equal(seen.Far,nil)
  equal(queried.Outside,nil,"offscreen absolute leaves need no model reads")
  equal(queried.Far,nil);equal(queried.Visible,1);equal(under,0,"extended targets use source layering")
  rawset(_G,"hailstone_skin_status_presenters",previous)
  api.windows.ChildShown,api.windows.ChildUnder=oldVisible,oldUnder
end)
run("passive fixed Group rows preserve clipping, input visibility and borrowed geometry",function()
  local I=fixture({version=2,portable=1,windows={},images={},animations={},templates={}})
  local prior=rawget(_G,"hailstone_skin_status_presenters")
  local button=node("Button","Change",0,0,8,8)
  local clip=node("Screen","MemberClip",5,3,20,18)
  local member=node("Gauge","Member",2,2,40,10)
  local hidden=node("Gauge","Hidden",9,3,12,8)
  local added=node("Gauge","Added",5,8,12,8)
  for _,n in ipairs({button,clip,member,hidden,added})do n._packColorsNormalized=true end
  clip.children={member}
  local doc=plan(button,clip,hidden,added);R.RetainLayout(doc)
  local reads,visible,rows,generic={},{},{},{}
  local adapter={BorrowsDrawRects=true,CanDraw=function()return true end,Handles=function()return true end}
  function adapter.PassiveGroupReads()if not reads.groupPainting then return reads end end
  function adapter.PassiveGroupRow(n)return n.type=="Gauge" and true end
  function adapter.GroupSlotShown(_,slot)return visible[slot.name]~=false end
  function adapter.Shown(_,n)return visible[n.name]~=false end
  function adapter.CullClipped(_,n)return n.type=="Gauge" end
  function adapter.PaintGroupRow(n,rect)
    rows[#rows+1]=n.name..":"..rect.x
    rect.x=-1000 -- A painter can only borrow this invocation's draw rectangle.
  end
  function adapter.DrawControl(_,n)
    if n==button then
      visible.Hidden,visible.Added=false,true
      reads.groupGeneration=(reads.groupGeneration or 0)+1
    end
    generic[#generic+1]=n.name
    return n.type~="Screen"
  end
  rawset(_G,"hailstone_skin_status_presenters",adapter)
  local function paint(root,at,viewport)
    visible.Hidden,visible.Added=true,false
    rows,generic={},{}
    check(R.Draw("GroupWindow",root,I,at,adapter,nil,viewport))
    return table.concat(rows,","),table.concat(generic,",")
  end
  equal(paint(doc,box),"Member:17")
  equal(paint(doc,box),"Member:17","cached geometry survives a mutating painter")
  equal(paint(doc,{x=25,y=10,w=200,h=100,s=2}),"Member:39")
  equal(paint(doc,box,{x=45,y=20,w=20,h=50}),"","member clips to its wrapper")
  local flat=plan(button,hidden,added);R.RetainLayout(flat)
  equal(paint(flat,box),"Added:15","a flat sibling can become visible after an action")
  local previousPaint=R.PaintControl
  R.PaintControl=function(...)return previousPaint(...)end
  local borrowed,ordinary=paint(doc,box)
  equal(borrowed,"");check(ordinary:find("Member",1,true),"public overridden painter is respected")
  R.PaintControl=previousPaint
  rawset(_G,"hailstone_skin_status_presenters",prior)
end)
run("Duxa fixed Player preserves underlay order, clipped gauges and live sibling input",function()
  local instance=fixture({version=2,portable=1,windows={},images={},animations={},templates={}})
  instance.profile.id="DuxaUI-stock"
  local press=node("Button","Press",0,0,4,4)
  local wrapper=node("Screen","GaugeClip",10,3,15,12)
  local gauge=node("Gauge","LongGauge",-2,0,50,8)
  wrapper.children={gauge}
  local hidden=node("Label","HideLater")
  local indicator=node("StaticAnimation","A_AttackIndicatorAnimTop")
  local added=node("Label","ShowLater")
  local root=plan(press,wrapper,hidden,indicator,added)
  for _,n in ipairs({press,wrapper,gauge,hidden,indicator,added}) do n._packColorsNormalized=true end
  R.RetainLayout(root)
  local old=rawget(_G,"hailstone_skin_presenters")
  local view={revision=1}
  local sequence={}
  local sdk={BorrowsDrawRects=true,CanDraw=function()return true end,Handles=function(s)return s=="PlayerWindow" end}
  function sdk.FixedPlayerReads() if not view.paintingPlayer then return view end end
  function sdk.DrawControl(_,n,rect)
    sequence[#sequence+1]=n.name
    if n==press then
      S.visibleChildren.HideLater,S.visibleChildren.ShowLater=false,true
      view.revision=view.revision+1
    elseif n==gauge then sequence[#sequence+1]=tostring(rect.x).."/"..tostring(rect.w) end
    rect.x=-1000
    return n~=wrapper
  end
  rawset(_G,"hailstone_skin_presenters",sdk)
  local function draw(at)
    S.visibleChildren.HideLater,S.visibleChildren.ShowLater=true,false
    sequence={}
    check(R.Draw("PlayerWindow",root,instance,at,sdk))
    return table.concat(sequence,",")
  end
  S.under.A_AttackIndicatorAnimTop=true
  equal(draw(box),"A_AttackIndicatorAnimTop,Press,LongGauge,18/50")
  equal(draw(box),"A_AttackIndicatorAnimTop,Press,LongGauge,18/50","borrowed painter rect survives mutation")
  S.under.A_AttackIndicatorAnimTop=false
  equal(draw({x=30,y=10,w=200,h=100,s=2}),"Press,LongGauge,46/100,A_AttackIndicatorAnimTop")
  -- A caller replacing the root's authored list can register its new layout.
  root.children={indicator,press}
  R.RetainLayout(root)
  equal(draw(box),"A_AttackIndicatorAnimTop,Press")
  rawset(_G,"hailstone_skin_presenters",old)
end)
run("packaged target layer queries are confined to the live con indicator",function()
  local I=fixture({version=2,portable=1,windows={},images={},animations={},templates={}})
  local root=plan(node("Label","Label",0,0,15,15),node("StaticAnimation","A_TargetBoxStaticAnim1",0,0,15,15))
  R.RetainLayout(root)
  local seen,queries={},0
  local old=api.windows.ChildUnder
  api.windows.ChildUnder=function(_,id)equal(id,"A_TargetBoxStaticAnim1");queries=queries+1;return S.indicator end
  local adapter={BorrowsDrawRects=true,CanDraw=function()return true end,Handles=function()return true end,
    DrawControl=function(_,n)seen[#seen+1]=n.name;return true end}
  local previous=rawget(_G,"hailstone_skin_status_presenters")
  rawset(_G,"hailstone_skin_status_presenters",adapter)
  S.indicator=true;R.Draw("TargetWindow",root,I,box,adapter)
  S.indicator=false;R.Draw("TargetWindow",root,I,box,adapter)
  equal(queries,2);equal(table.concat(seen,"/"),"A_TargetBoxStaticAnim1/Label/Label/A_TargetBoxStaticAnim1")
  rawset(_G,"hailstone_skin_status_presenters",previous);api.windows.ChildUnder=old
end)
run("disabled buttons cannot act",function()
  local I=fixture();S.states.Save={enabled=false};S.click["##pack:Save"]=true;S.mouse[1]={["##pack:Save"]=true}
  check(R.Draw("Test",plan(node("Button","Save")),I,box));equal(#actions("windows","ClickChild"),0)
end)
run("source button captions follow authored state colors and live overrides",function()
  local I=fixture()
  local n=node("Button","Follow",0,0,45,16,{
    UseCustomMouseoverColor=true,UseCustomPressedColor=true,UseCustomDisabledColor=true})
  n.colors={TextColor={0,1,0,1},MouseoverColor={1,1,1,1},PressedColor={1,0,0,1},DisabledColor={0,0,1,1}}
  local function expect(enabled,hover,pressed,r,g,b)
    S.states.Follow={enabled=enabled};S.hover=hover;S.active["##pack:Follow"]=pressed;S.texts={}
    R.DrawButton("GroupWindow",n,box,I)
    local text=S.texts[1];equal(text[7],"Follow");equal(text[3],r);equal(text[4],g);equal(text[5],b)
  end
  expect(true,false,false,0,1,0);expect(true,true,false,1,1,1)
  expect(true,true,true,1,0,0);expect(false,true,false,0,0,1)
  n.fields.UseCustomMouseoverColor=false;expect(true,true,false,0,1,0)
  local old=api.windows.ChildColor
  api.windows.ChildColor=function(_,_,part)if part=="hover" then return .2,.4,.6 end end
  expect(true,true,false,.2,.4,.6)
  api.windows.ChildColor=old
  n.colors.TextColor=nil;expect(true,false,false,table.unpack(I.palette.text,1,3))
end)
run("buttons act on the exact instance",function()
  local I=fixture();S.click["##pack:Save"]=true
  R.Draw("ItemDisplayWindow#3",plan(node("Button","Save")),I,box)
  local a=actions("windows","ClickChild");equal(#a,1);equal(a[1][3],"ItemDisplayWindow#3");equal(a[1][4],"Save");equal(a[1][5],"left")
end)
run("explicit empty labels replace source text",function()
  local I=fixture();S.text.Caption={"",true};R.Draw("Test",plan(node("Label","Caption")),I,box);equal(#S.texts,0)
end)
run("edit text and default zero capacity",function()
  local I=fixture();S.input="new text";R.Draw("Test",plan(node("Editbox","Edit",0,0,100,20,{MaxChars=0})),I,box)
  equal(actions("windows","SetText")[1][5],"new text")
  for _,e in ipairs(S.events)do if e.kind=="input"then equal(e.args[2],4096)end end
end)
run("slider uses model step count and source geometry",function()
  local I=fixture();S.states.Slider={value=1,count=11};S.active["##slider:Slider"]=true;S.mx=110;S.my=20
  R.Draw("Test",plan(node("Slider","Slider",0,0,100,20)),I,box);equal(actions("windows","SetSlider")[1][5],10)
end)
run("combobox dispatches selected zero-based row",function()
  local I=fixture();S.combo=true;S.click["B##2"]=true
  R.Draw("Test",plan(node("Combobox","Pick")),I,box);equal(actions("windows","ComboSelect")[1][5],1)
end)
run("large list is virtual and retains disabled row rules",function()
  local I=fixture();S.rows=1000;S.scroll=1600;S.rowDisabled=true;S.click["##row:99"]=true
  R.Draw("Test",plan(node("Listbox","List",0,0,200,64)),I,box)
  check(S.reads<15,"visible-row budget");equal(S.headers,1);equal(#actions("windows","ListClick"),0)
end)
run("tab page actions and selected contents",function()
  local I=fixture();local tabs=node("TabBox","Tabs",0,0,200,100)
  tabs.children={node("Page","One"),node("Page","Two")};tabs.children[2].children={node("Label","Second")};S.click["##tab:Tabs:2"]=true
  R.Draw("Test",plan(tabs),I,box);equal(actions("windows","SetTabPage")[1][5],1)
  check(#S.texts>=3)
end)
run("STML links keep host screen child message and identity",function()
  local I=fixture();S.stmlLink=true;R.Draw("Test",plan(node("STMLbox","Description")),I,box)
  local a=actions("windows","StmlLink")[1];equal(a[3],"Test");equal(a[4],"Description");equal(a[5],27);equal(a[6],"item:123")
end)
run("item held phases preserve slot zero and avoid release double action",function()
  local I=fixture();local slot=node("InvSlot","Charm");slot.slot=0;local p=plan(slot)
  S.mouse[0]={["##slot:Charm"]=true};S.down[0]=true;R.Draw("InventoryWindow",p,I,box)
  S.mouse={};S.time=0.4;R.Draw("InventoryWindow",p,I,box)
  S.down[0]=false;S.released[0]=true;S.time=0.5;R.Draw("InventoryWindow",p,I,box)
  local a=actions("inventory","ClickSlot");equal(#a,2);equal(a[1][3],0);equal(a[1][5],"leftheld");equal(a[2][5],"left")
end)
run("unsupported graphs fall back before any action",function()
  local I=fixture();local p=plan(node("Button","Save"),node("HtmlComponent","Browser"));S.click["##pack:Save"]=true
  local ok,why=R.Draw("Test",p,I,box);equal(ok,false);check(why:find("adapter",1,true));equal(#actions("windows","ClickChild"),0)
  local count=0;local wrapped=R.Wrap("Test",function()count=count+1;return 17 end,I.profile,"Unknown")
  equal(wrapped(),17);equal(count,1);check(#R.Diagnostics(I)>0)
end)
run("lazy bucket inheritance and sparse defaults",function()
  local path="lib/compiled/windows/ab123456.lua";local bucket="lib/compiled/buckets/0b.lua"
  local I,index=fixture({version=2,storage="buckets-v1",windows={Base=path},defaults={Button={MaxChars=12}},images={},animations={},templates={}})
  files[bucket]={};parentFiles[bucket]={[path]=plan(node("Button","Save"))}
  local p=R.Resolve("Base",I);check(p);equal(p.children[1].fields.MaxChars,12);equal(R.Resolve("Base",I),p)
end)
run("parent index fills missing screen and resources",function()
  serial=serial+1;local p=plan(node("Button","Save"));local path="lib/compiled/windows/aa1234.lua"
  files={["lib/compiled/index.lua"]={version=2,windows={},images={A={path="uifiles/selected/a.png"}}},[path]=p}
  parentFiles={["lib/compiled/index.lua"]={version=2,windows={OnlyParent=path},images={B={path="uifiles/default/b.png"}}}}
  local I=R.New({id="inherited"..serial,index="lib/compiled/index.lua"});equal(R.Resolve("OnlyParent",I),p)
  equal(I.index.images.A.path,"uifiles/selected/a.png");equal(I.index.images.B.path,"uifiles/default/b.png")
end)
run("fallback theme draws selected frame and button artwork",function()
  local I=fixture({version=2,windows={},images={atlas={path="uifiles/test/atlas.tga"}},animations={A={frames={{image="atlas",rect={x=0,y=0,w=8,h=8}}}}},templates={W={fields={Background="A"}},B={fields={Normal="A",Pressed="A"}},G={fields={Background="A",Fill="A"}}},style={frame={template="W"},button={template="B"},gauge={template="G"}}})
  local T={};R.StyleTheme(T,I);T.Panel(0,0,200,100,1);S.click.Press=true;check(T.Button("Press",0,0,80,20,1,"Action",{}));T.Bar("hp",0,30,100,40,1,0.5,nil,{center="Half"})
  check(#S.draws>=4,"selected art, not just colors");equal(#S.texts,2)
end)
run("standalone model window has balanced lifetime",function()
  local I=fixture();R.Draw("Test",plan(node("Label","Caption")),I);equal(#actions("windows","Placed"),1)
end)

run("compact tuple plans retain source fields anchors and byte colors",function()
  local path="lib/compiled/windows/ab123456.lua"
  local I=fixture({version=2,encoding="node-tuples-v1",windows={Test=path},defaults={Button={Enabled=false}},images={},animations={},templates={}})
  files[path]={"Screen","Test",false,"source",{0,0,200,100},{true,true,true,true,0,0,0,0,0},"Title",3,{}, {},"",{}, {
    {"Button","SourceButton","Save","child-source",{1,2,80,20},{true,true,true,false,4,0,8,12,13},"Save",5,
      {TextColor={255,128,0,255}},{"A","B","C","D"},0,{Checked=true},{},0,7}}}
  local p=R.Resolve("Test",I);check(p);equal(p.name,"Test");local n=p.children[1]
  equal(n.name,"Save");equal(n.source,"child-source");equal(n.rect.w,80);equal(n.fields.Enabled,false);equal(n.fields.Checked,true)
  check(n.anchors.explicit.top);check(n.anchors.explicit.left);check(n.anchors.explicit.right);equal(n.anchors.explicit.bottom,false)
  equal(n.colors.TextColor[1],1);equal(n.colors.TextColor[2],128/255);equal(n.art.drawTemplate,"D");equal(n.slot,0);equal(n.gaugeEqType,7)
end)

local function artFixture()
  local index={version=2,windows={},images={atlas={path="uifiles/test/atlas.tga"}},animations={},templates={},style={}}
  for n,name in ipairs({"A","B","C","D","E","F","G"}) do index.animations[name]={frames={{image="atlas",rect={x=(n-1)*8,y=0,w=8,h=8}}}} end
  local I=fixture(index);return I,index
end
run("tab frames, labels and icons track a click without hiding a later page",function()
  local I,index=artFixture()
  index.templates.Tabs={fields={Middle="A"}}
  index.templates.Body={fields={Middle="B"}}
  local tabs=node("TabBox","Tabs",0,0,54,65,{TabBorderTemplate="Tabs",PageBorderTemplate="Body",TabWidth=32})
  local a=node("Page","One",0,0,0,0,{TabText="Primary"})
  local b=node("Page","Two",0,0,0,0,{TabText="Secondary"})
  local c=node("Page","Icon",0,0,0,0,{TabIcon="C",TabIconActive="D"});c.text=""
  c.children={node("Label","Child")}
  for _,p in ipairs({a,b})do p.colors={TabTextColor={.2,.3,.4,1},TabTextActiveColor={1,.5,0,1}} end
  tabs.children={a,b,c}
  S.io.fontRevision=7
  S.click["##tab:Tabs:2"]=true
  local root=plan(tabs)
  R.Draw("Test",root,I,box)
  equal(#S.texts,2);equal(S.texts[1][7],"Primary");equal(S.texts[2][7],"Secondary")
  equal(S.texts[1][3],.2);equal(S.texts[2][3],1,"only new selection has active color")
  equal(#S.draws,5);equal(S.draws[4][6],16/64,"inactive icon");equal(S.draws[5][6],8/64,"page border")
  local hits={}
  for _,event in ipairs(S.events)do if event.kind=="hit"then hits[#hits+1]=event.args end end
  equal(#hits,3);equal(hits[3][2],46);equal(hits[3][4],18)
  S.events={};S.draws={};S.texts={};S.click={["##tab:Tabs:3"]=true}
  R.Draw("Test",root,I,box)
  equal(actions("windows","SetTabPage")[1][5],2)
  equal(S.draws[4][6],24/64,"selected icon");equal(S.texts[3][7],"Child");equal(S.texts[3][2],42)
  S.tab=2;S.events={};S.draws={};S.texts={};tabs.fields.ShowTabs=false
  R.Draw("Test",root,I,box)
  equal(#S.texts,1);equal(S.texts[1][2],20);equal(#S.draws,1);equal(#actions("windows","SetTabPage"),0)
  local y
  R.VisitChildren("Test",root,I,box,function(n,at)if n.name=="Child"then y=at.y end end)
  equal(y,20,"coverage and drawing agree on the hidden header")
end)
local function withShippedSkin(skin,revision,checkSkin)
  local previousBase,previousDofile=api.interfaces.LoadBase,dofile
  api.interfaces.LoadBase=function(path)return realDofile("layouts/default/"..path:sub(13))end
  dofile=function(path)
    if path:sub(1,12)=="lib/layouts/"then return realDofile("layouts/"..skin.."/"..path:sub(13))end
    return previousDofile(path)
  end
  local profile=realDofile("ui/"..skin.."/lib/pack_profile.lua");profile.revision=revision
  checkSkin(R.New(profile))
  api.interfaces.LoadBase,dofile=previousBase,previousDofile
end
run("Duxa missing book panels use only matching inherited sheets and crops",function()
  withShippedSkin("DuxaUI-stock","inherited-book",function(I)
    S.interfaceImages,S.assetInfo={},{}
    for i=1,4 do
      local name="A_Book"..i
      local source=I.index.animations[name].frames[1]
      local original=I.index.images[source.image]
      local part=I.index.animations["Default_SpellBook"..i].frames[1]
      local sheet=I.index.images[part.image]
      S.assetInfo[original.path]=false
      S.interfaceImages[sheet.interface_path]={"base"..i,sheet.width,sheet.height}
      check(R.Animation(I,name,box))
      local d=S.draws[#S.draws]
      equal(d[1],"base"..i);equal(d[6],source.rect.x/sheet.width);equal(d[7],source.rect.y/sheet.height)
      equal(d[8],(source.rect.x+source.rect.w)/sheet.width);equal(d[9],(source.rect.y+source.rect.h)/sheet.height)
      local x=part.rect.x
      S.frame=S.frame+1;part.rect.x=x+1
      check(not R.Animation(I,name,box),"a changed crop invalidates the substitution")
      part.rect.x=x
      S.frame=S.frame+1;S.interfaceImages[sheet.interface_path][2]=sheet.width*2
      check(not R.Animation(I,name,box, nil,0),"refuse sheets with different actual dimensions")
      S.frame=S.frame+1;S.assetInfo[original.path]={"source"..i,original.width,original.height}
      check(R.Animation(I,name,box));equal(S.draws[#S.draws][1],"source"..i)
    end
  end)
end)
run("combo art follows popup state without adding a hit target or losing host selection",function()
  local I,index=artFixture()
  index.templates.Arrow={fields={Normal="A",Flyby="B",Pressed="C",PressedFlyby="D",Disabled="E"}}
  index.templates.Window={fields={VSBTemplate={UpButton={Normal="F"}}}}
  ui.ComboFlags={NoArrowButton=32}
  ui.StyleVar.FramePadding,ui.StyleVar.ScrollbarSize=13,14
  local oldVar,oldFont,oldCombo=ui.PushStyleVar,ui.PushFont,ui.BeginCombo
  local styles,face,preview,flags,limits={}
  ui.PushStyleVar=function(id,x,y)styles[id]={x,y};oldVar(id,x,y)end
  ui.PushFont=function(n)face=n;oldFont(n)end
  ui.BeginCombo=function(id,p,f)preview,flags=p,f;return oldCombo(id)end
  ui.SetNextWindowSizeConstraints=function(...)limits={...}end
  local combo=node("Combobox","Pick",0,0,72,22,{Button="Arrow",DrawTemplate="Window",ListHeight=84})
  combo.font=5;combo.colors.TextColor={.4,.6,.7,1}
  local root=plan(combo)
  local function render(hover,pressed,open,enabled,u)
    S.hover=hover;S.active["##combo:Pick"]=pressed;S.combo=open;S.states.Pick={enabled=enabled}
    S.events,S.draws,S.texts={},{},{}
    check(R.Draw("Test",root,I,box))
    equal(face,5);equal(flags,32);equal(preview,"")
    equal(styles[13][2],4);equal(styles[14][1],8);equal(limits[1],72);equal(limits[4],84)
    equal(#S.draws,1)
    equal(S.draws[1][6],u/64);equal(S.draws[1][2],74);equal(S.draws[1][3],27)
    equal(#S.texts,1);equal(S.texts[1][7],"A");equal(S.texts[1][3],enabled and .4 or I.palette.disabled[1])
    for _,event in ipairs(S.events)do check(event.kind~="hit","native combo is the only control")end
  end
  render(false,false,false,true,0)
  render(true,false,false,true,8)
  render(true,true,false,true,24)
  S.click["B##2"]=true
  render(true,false,true,true,16)
  equal(actions("windows","ComboSelect")[1][5],1)
  render(true,false,true,false,32)
  equal(#actions("windows","ComboSelect"),0)
  S.frame=S.frame+1;S.assetInfo={[index.images.atlas.path]=false};S.draws={}
  check(R.Draw("Test",root,I,box));equal(flags,0);equal(preview,"A");equal(#S.draws,0)
  ui.PushStyleVar,ui.PushFont,ui.BeginCombo=oldVar,oldFont,oldCombo
  ui.ComboFlags,ui.SetNextWindowSizeConstraints=nil,nil
  ui.StyleVar.FramePadding,ui.StyleVar.ScrollbarSize=nil,nil
end)
run("edit and list controls select their source font and retain native scrollbar colors",function()
  local I=artFixture()
  local pushed,faces={},{}
  local oldFont,oldColor=ui.PushFont,ui.PushStyleColor
  ui.PushFont=function(n)faces[#faces+1]=n;oldFont(n)end
  ui.PushStyleColor=function(key,...)pushed[key]={...};oldColor(key,...)end
  ui.Col.ScrollbarBg,ui.Col.ScrollbarGrab,ui.Col.ScrollbarGrabHovered,ui.Col.ScrollbarGrabActive=21,22,23,24
  local edit=node("Editbox","Search");edit.font=2
  local list=node("Listbox","Results",0,22,140,65);list.font=4
  check(R.Draw("Test",plan(edit,list),I,box))
  equal(faces[1],2);equal(faces[2],4);equal(#faces,2)
  for i=21,23 do check(pushed[i][1]<pushed[i+1][1]);equal(pushed[i][4],1)end
  ui.Col.ScrollbarBg,ui.Col.ScrollbarGrab,ui.Col.ScrollbarGrabHovered,ui.Col.ScrollbarGrabActive=nil,nil,nil,nil
  ui.PushFont,ui.PushStyleColor=oldFont,oldColor
end)
run("chat scrollbar responds to line, page and drag gestures and falls back to native scrolling",function()
  local I,index=artFixture()
  ui.WindowFlags={NoScrollbar=8}
  local rail={UpButton={Normal="A",Pressed="B"},DownButton={Normal="C",Pressed="D"},
    Thumb={Top="E",Middle="F",Bottom="G"},MiddleTextureInfo="atlas",MiddleTint={R=128,G=128,B=128}}
  index.templates.Chat={fields={VSBTemplate=rail}}
  local output=node("STMLbox","CWChatOutput",0,0,200,100,{DrawTemplate="Chat",Style_VScroll=true})
  local rec={scrollMax=200,scrollY=100,fontHeight=12}
  local function stroke(y,down,clicked)
    S.events,S.draws={},{}
    S.my=y;S.active["##source-chat-scroll"]=down;S.mouseClicked=clicked and ui.Mouse.Left
    local x,top,w,h,flags,value=R.ChatRegion(I,output,box,rec)
    equal(x,10);equal(top,20);equal(w,192);equal(h,100);equal(flags,8)
    equal(S.draws[1][2],202);equal(S.draws[1][3],28)
    equal(S.draws[1][10],128/255)
    return value
  end
  equal(stroke(22,true,true),88);equal(S.draws[4][6],8/64,"pressed up")
  equal(stroke(113,true,true),112);equal(S.draws[5][6],24/64,"pressed down")
  equal(stroke(50,true,true),0);equal(stroke(90,true,true),200)
  equal(stroke(60,true,true),100);equal(rec.grab,4)
  S.hover=false
  equal(stroke(118,true,false),200);equal(stroke(0,true,false),0)
  equal(stroke(80,false,false),nil);equal(rec.grab,nil)
  rec.scrollMax=0
  equal(stroke(32,false,false),nil);equal(#S.draws,5)
  for _,event in ipairs(S.events)do check(event.kind~="hit")end
  local layouts,submitted=0,0
  ui.CompileImageLayout=function(records)
    layouts=layouts+1
    equal(#records,3);equal(records[1][1],0);equal(records[3][2],64)
    equal(records[3][4],84);equal(records[3][7],8/64);equal(records[3][8],20/32)
    return records
  end
  ui.DrawImageLayout=function(layout,textures,x,y)
    submitted=submitted+1;equal(x,202);equal(y,28);equal(#textures,#layout)
    for i=1,#layout do equal(textures[i],S.imageHandle) end
    return true
  end
  for frame=2,3 do
    S.frame=frame;S.imageHandle="new lease "..frame
    R.ChatRegion(I,output,box,rec)
  end
  equal(layouts,1);equal(submitted,2)
  ui.CompileImageLayout,ui.DrawImageLayout=nil,nil
  local function native()
    local _,_,w,_,flags=R.ChatRegion(I,output,box,rec)
    equal(w,200);equal(flags,0)
  end
  ui.WindowFlags=nil;native()
  ui.WindowFlags={NoScrollbar=8}
  S.frame=S.frame+1;S.assetInfo={[index.images.atlas.path]=false};native()
  ui.WindowFlags=nil
end)
run("chat entry draws the requested border without making the input background opaque",function()
  local I,index=artFixture()
  index.templates.Edit={fields={Border={Left="A",Middle="B",Right="C"}}}
  local edit=node("Editbox","CWChatInput",0,0,100,22,{DrawTemplate="Edit",Style_Transparent=true})
  local token,vars,clear=R.BeginChatInput(I,edit,box)
  equal(clear,ui.Col.FrameBg);equal(S.colors,token.colors+1);equal(S.fonts,1)
  equal(#S.draws,2);equal(S.draws[1][6],0);equal(S.draws[2][6],16/64)
  R.EndChatInput(token,vars,clear)
  edit.fields.Style_Border=false
  R.EndChatInput(R.BeginChatInput(I,edit,box))
  equal(#S.draws,2)
end)
run("shipped Vert song controls and Sparxx mana track their authored locations and sizes",function()
  local function verify(skin,screen,kind,pattern,expected)
    withShippedSkin(skin,"fixed-axes",function(I)
      local root=assert(R.Resolve(screen,I),skin)
      for _,s in ipairs({1,1.25})do
        local viewport={x=29,y=31,w=500*s,h=600*s,s=s}
        local seen=0
        R.VisitChildren(screen,root,I,viewport,function(n,at)
          if n.type==kind and n.name:match(pattern)then
            equal(at.x,viewport.x+n.rect.x*s,n.name);equal(at.y,viewport.y+n.rect.y*s,n.name)
            equal(at.w,n.rect.w*s,n.name);equal(at.h,n.rect.h*s,n.name)
            seen=seen+1
          end
        end)
        equal(seen,expected,skin)
      end
    end)
  end
  verify("vert-stock","ShortDurationBuffWindow","Button","^Buff%d+$",20)
  verify("Sparxx-stock","PlayerWindow","Gauge","^PlayerMana$",1)
end)
run("inventory slots align to the strip, raise the selection and ellipsize in the strip font",function()
  local I,index=artFixture()
  index.templates.Header={fields={Middle="A"}}
  index.templates.Frame={fields={TopLeft="B",Top="C",TopRight="D"}}
  local tabs=node("TabBox","IW_Subwindows",0,0,292,100,{TabBorderTemplate="Header",PageBorderTemplate="Frame"})
  for i=1,6 do
    local page=node("Page","Page"..i,0,0,0,0,{TabText=i==1 and "Longer" or "ABC"})
    page.font=1;tabs.children[i]=page
  end
  local root=plan(tabs)
  local push=ui.PushFont
  ui.PushFont=function(face)equal(face,3);push(face)end
  local function draw()
    S.events={};S.texts={};S.draws={}
    R.DrawChildren("InventoryWindow",root,I,{x=10,y=20,w=500,h=100,s=1})
  end
  S.io.fontRevision=3;S.hover=true;S.tab=0
  draw()
  equal(S.texts[1][7],"Lo...");equal(S.texts[2][7],"ABC")
  equal(S.texts[1][2],24);equal(S.texts[2][2],26)
  equal(S.draws[1][2],18);equal(S.draws[1][3],20);equal(S.draws[2][3],22)
  local hits,tipped=0,false
  for _,event in ipairs(S.events)do
    if event.kind=="hit"then
      equal(event.args[2],18+46*hits);equal(event.args[4],46);hits=hits+1
    elseif event.kind=="tooltip" and event.args[1]=="Longer"then tipped=true end
  end
  equal(hits,6);check(tipped)
  equal(S.draws[#S.draws][2],64,"top edge begins after selected tab")
  equal(S.draws[#S.draws][3],40,"frame joins raised tab above body")
  tabs.rect.w=466;S.tab=1
  draw()
  equal(S.texts[1][7],"Longer");equal(S.texts[1][2],26);equal(S.texts[2][2],24)
  equal(S.draws[#S.draws-1][4],93);equal(S.draws[#S.draws][2],168)
  ui.PushFont=push
end)
run("inventory page borders move both the painted hit box and coverage traversal",function()
  local I,index=artFixture()
  index.templates.Edges={fields={Left="A",Right="B"}}
  index.templates.Pane={fields={Border={Left="A",Right="B",Top="C",Bottom="D"}}}
  local tabs=node("TabBox","IW_Subwindows",0,0,180,120,{PageBorderTemplate="Edges"})
  local page=node("Page","Inventory",0,0,0,0,{TabText="Inventory"})
  local button=node("Button","Action",0,0,20,16)
  tabs.children={page};page.children={button}
  local root=plan(tabs)
  local function verify(x,y,scale)
    S.events={};S.tab=0
    local at={x=10,y=20,w=180*scale,h=120*scale,s=scale}
    local painted,visited=false,false
    R.DrawChildren("InventoryWindow",root,I,at)
    for _,event in ipairs(S.events)do
      if event.kind=="hit" and event.args[4]==20*scale then
        equal(event.args[2],x);equal(event.args[3],y);painted=true
      end
    end
    R.VisitChildren("InventoryWindow",root,I,at,function(child,r)
      if child==button then equal(r.x,x);equal(r.y,y);visited=true end
    end)
    check(painted and visited)
  end
  verify(18,44,1);verify(26,68,2)
  index.templates.Edges.fields.Right=nil
  verify(10,44,1)
  tabs.fields.PageBorderTemplate="Page_Border_Null"
  local pane=node("Screen","Framed",0,0,160,80,{DrawTemplate="Pane",Style_Border=true})
  pane.children={button};page.children={pane}
  verify(18,48,1)
end)
run("every installed inventory tab strip retains the selected skin's text and hit targets",function()
  local catalog=assert(io.open("skins.json","r"))
  local data=catalog:read("a");catalog:close()
  local checked=0
  local function verify(skin,I)
    local function findTabs(n)
      if n.type=="TabBox" and n.name=="IW_Subwindows" then return n end
      for _,child in ipairs(n.children)do
        local found=findTabs(child);if found then return found end
      end
    end
    local source=assert(findTabs(R.Resolve("InventoryWindow",I)),skin)
    -- Isolate the shipped strip from the page bodies and their item models.
    local tabs=node("TabBox",source.name,0,0,1024,100,source.fields)
    tabs.anchors={explicit={left=false,right=false,top=false,bottom=false}}
    for i,p in ipairs(source.children)do
      local page=node("Page",p.name,0,0,0,0,p.fields)
      page.colors,page.font,page.text=p.colors,p.font,p.text
      tabs.children[i]=page
    end
    S.interfaceImages={}
    for _,entry in pairs(I.index.images)do
      if entry.interface_path then
        S.interfaceImages[entry.interface_path]={entry.interface_path,entry.width,entry.height}
      end
    end
    S.hover=false;S.io.fontRevision=4
    for _,selected in ipairs({1,#tabs.children})do
      S.draws={};S.events={};S.texts={};S.tab=selected-1
      R.DrawChildren("InventoryWindow",plan(tabs),I,{x=box.x,y=box.y,w=1024,h=100,s=1})
      local count=0
      for _,event in ipairs(S.events)do
        if event.kind=="hit"then
          count=count+1;check(event.args[4]>0 and event.args[2]+event.args[4]<=box.x+1024,skin)
        end
      end
      equal(count,#tabs.children,skin)
      equal(#S.texts,#tabs.children,skin)
      for i,page in ipairs(tabs.children)do
        equal(S.texts[i][7],page.fields.TabText,skin)
        local expected=selected==i and page.colors.TabTextActiveColor or page.colors.TabTextColor
        for c=1,4 do equal(S.texts[i][2+c],expected[c],skin) end
      end
    end
    checked=checked+1
  end
  for skin in data:gmatch('"source"%s*:%s*"([^"]+)"')do
    withShippedSkin(skin,"inventory-tabs",function(I)verify(skin,I)end)
  end
  equal(checked,20)
end)
run("dynamic static artwork hides replaces and draws live atlas cells",function()
  local I=artFixture();local n=node("StaticAnimation","Indicator");n.art.animation="A";local p=plan(n)
  S.art["Indicator:decal"]=table.pack(false);R.Draw("Test",p,I,box);equal(#S.draws,0,"explicitly hidden")
  S.art={};R.Draw("Test",p,I,box);equal(S.draws[1][6],0,"nil uses selected compiled default")
  S.draws={};S.art["Indicator:decal"]=table.pack("B");R.Draw("Test",p,I,box);equal(S.draws[1][6],8/64,"live animation")
  S.draws={};local texture={};S.art["Indicator:decal"]=table.pack(texture,0.2,0.3,0.4,0.5)
  R.Draw("Test",p,I,box);equal(S.draws[1][1],texture);equal(S.draws[1][7],0.3);equal(S.draws[1][9],0.5)
  S.draws={};S.art["Indicator:decal"]=table.pack("MissingDynamicState");R.Draw("Test",p,I,box)
  equal(#S.draws,0,"missing new state must not freeze the previous authored state");check(#R.Diagnostics(I)>0)
end)
run("host underlay ordering preserves authored child geometry",function()
  local I=fixture();S.under.B=true;S.rects.A={12,14,30,16,true,6,8}
  R.Draw("Test",plan(node("Label","A"),node("Label","B"),node("Label","C")),I,box)
  equal(S.texts[1][7],"B");equal(S.texts[2][7],"A");equal(S.texts[3][7],"C")
  equal(S.texts[2][1],10);equal(S.texts[2][2],20)
end)
run("only an explicit dynamic adapter may borrow host child geometry",function()
  local I=fixture();S.rects.A={12,14,30,16,true,6,8}
  local original=R.Bindings.UseHostRect
  R.Bindings.UseHostRect=function(screen,n) return screen=="Test" and n.name=="A" end
  R.Draw("Test",plan(node("Label","A")),I,box)
  R.Bindings.UseHostRect=original
  equal(S.texts[1][1],22);equal(S.texts[1][2],34)
end)
run("custom source drawing requires a presenter preflight",function()
  local I=fixture();local p=plan(node("Button","Unsupported"))
  local events=#S.events
  equal(R.Draw("Test",p,I,box,true),false)
  local called=0
  local denied={CanDraw=function()called=called+1;return false,"data unavailable" end}
  local ok,why=R.Draw("Test",p,I,box,denied)
  equal(ok,false);equal(why,"data unavailable");equal(called,1);equal(#S.events,events)
end)
run("paint-only source controls never register input or actions",function()
  local I=fixture();local n=node("Button","Paint")
  R.PaintControl("Test",n,box,I,{caption="Paint only",hovered=true})
  for _,event in ipairs(S.events)do check(event.kind~="hit" and event.kind~="action") end
  equal(S.texts[#S.texts][7],"Paint only")
end)
run("frame side-only templates retain source cap dimensions",function()
  local I,index=artFixture();index.templates.F={fields={Left="A",Middle="B",Right="C"}}
  check(R.Frame(I,"F",box));equal(#S.draws,3);equal(S.draws[1][4]-S.draws[1][2],8);equal(S.draws[3][4]-S.draws[3][2],8)
end)
run("theme panels retain attack glow width and fade alpha",function()
  local I=fixture();local T={};R.StyleTheme(T,I);T.Panel(10,20,110,80,2,{glow={1,0.2,0.1,0.5},glowWidth=3,alpha=0.25})
  local e=S.events[#S.events];equal(e.kind,"border");equal(e.args[10],6);equal(e.args[8],0.125);equal(e.args[1],7)
end)
run("theme gauge keys select distinct selected-source templates",function()
  local I,index=artFixture();index.style.gauges={}
  local roles={hp="A",mana="B",endurance="C",experience="D",casting="E",target="F"}
  for role,anim in pairs(roles)do index.templates[role]={fields={Background=anim,Fill=anim}};index.style.gauges[role]={template=role}end
  local T={};R.StyleTheme(T,I)
  for n,key in ipairs({"hp","mana","endurance","xp","cast","target"})do
    S.draws={};T.Bar(key,0,0,100,10,1,0.5,nil,{});equal(S.draws[1][6],(n-1)*8/64,key)
  end
  S.draws={};T.Bar("aa",0,0,100,10,1,0.5,nil,{});equal(S.draws[1][6],24/64)
end)
run("sprite tint accepts normalized, byte, named, missing and non-finite components",function()
  local I=artFixture()
  local function tint(value,r,g,b,a)
    S.draws={};check(R.Animation(I,"A",box,value));local args=S.draws[1]
    equal(args[10],r);equal(args[11],g);equal(args[12],b);equal(args[13],a)
  end
  tint({0,.25,1,.5},0,.25,1,.5)
  tint({[1]=0,[2]=0,[3]=0,[4]=1,R="255",G="32",B=16,Alpha=128},1,32/255,16/255,128/255)
  tint({1,.5,0},1,.5,0,1)
  tint({0/0,math.huge,-math.huge,1},0,0,0,1)
  tint({-.5,.25,0,1},-.5,.25,0,1)
end)
run("primitive decorations preserve original item and action identity",function()
  local I,index=artFixture();index.templates.B={fields={Normal="A",Pressed="B",Flyby="C"}}
  index.templates.C={fields={Normal="D",Pressed="E"}};index.templates.S={fields={Background="A",Thumb={Normal="B",Flyby="C",Pressed="D",PressedFlyby="E"}}}
  index.style.button={template="B"};index.style.checkbox={template="C"};index.style.slider={template="S"}
  S.last="OriginalItem";S.x=123;S.y=456
  check(R.DecorateWidget(I,"Button",box,{caption="Save##hidden",hovered=true}));equal(S.draws[1][6],16/64);equal(S.texts[1][7],"Save")
  S.draws={};check(R.DecorateWidget(I,"Checkbox",box,{checked=true,caption="Choice"}));equal(S.draws[1][6],32/64)
  S.draws={};check(R.DecorateWidget(I,"SliderInt",box,{fraction=0.75,hovered=true,active=true,valueText="75"}));equal(S.draws[2][6],32/64)
  equal(S.last,"OriginalItem");equal(S.x,123);equal(S.y,456);equal(#actions("windows","ClickChild"),0)
  for _,e in ipairs(S.events)do check(e.kind~="hit","decoration must not create input targets") end
end)
run("texture handles are reacquired after another frame evicts the sheet",function()
  local I=artFixture();local old,new={},{}
  S.imageHandle=old;R.Animation(I,"A",box);equal(S.draws[1][1],old)
  S.imageHandle=new;R.Animation(I,"A",box);equal(S.draws[2][1],old,"same-frame lookup is shared")
  S.frame=S.frame+1;R.Animation(I,"A",box);equal(S.draws[3][1],new,"reopened/evicted texture must recover")
  local lookups=0;for _,e in ipairs(S.events)do if e.kind=="asset" then lookups=lookups+1 end end;equal(lookups,2)
end)
run("draggable action buttons do not also activate when released",function()
  local I=fixture();local p=plan(node("Button","Ability"));S.active["##pack:Ability"]=true;S.drag=true;S.pickupMade=true
  R.Draw("ActionsWindow",p,I,box);equal(#actions("cursor","PickUp"),1)
  S.active={};S.drag=false;S.click["##pack:Ability"]=true;R.Draw("ActionsWindow",p,I,box)
  equal(#actions("windows","ClickChild"),0)
end)
run("item long right press retains held display and outside release phases",function()
  local I=fixture();local p=plan(node("InvSlot","Item"));S.mouse[1]={["##slot:Item"]=true};S.down[1]=true
  R.Draw("Bag3",p,I,box);S.mouse={};S.time=0.6;R.Draw("Bag3",p,I,box)
  S.down[1]=false;S.released[1]=true;S.hover=false;R.Draw("Bag3",p,I,box)
  local a=actions("windows","ClickChild");equal(#a,3);equal(a[1][3],"Bag3");equal(a[1][5],"rightdown");equal(a[2][5],"rightheld");equal(a[3][5],"rightupheld");equal(a[3][6],true)
end)
run("spell gem right hold and hotbutton disabled state preserve semantics",function()
  local I=fixture();local p=plan(node("SpellGem","CSPW_Spell0"));S.mouse[1]={["##gem:CSPW_Spell0"]=true};S.down[1]=true
  R.Draw("CastSpellWnd",p,I,box);S.mouse={};S.time=0.6;R.Draw("CastSpellWnd",p,I,box)
  S.down[1]=false;S.released[1]=true;R.Draw("CastSpellWnd",p,I,box)
  local a=actions("spells","GemClick");equal(#a,3);equal(a[1][3],"CSPW_Spell0");equal(a[2][4],"rightheld");equal(a[3][4],"rightupheld")
  S.hotInfo={enabled=false,label="Disabled",cooldown=0.5};S.click["##hot:HB_Button1"]=true
  R.Draw("HotButtonWnd2",plan(node("HotButton","HB_Button1")),I,box);equal(#actions("hotbars","Click"),0)
end)
run("theme buttons retain the inherited overlap-aware hit function",function()
  local I=fixture();local calls=0;local T={Hit=function(id,x0,y0,x1,y1)calls=calls+1;equal(id,"KeepHit");return true end}
  local original=T.Hit;R.StyleTheme(T,I);check(T.Button("KeepHit",0,0,80,20,1,"Action",{}));equal(calls,1);equal(T.Hit,original)
end)
run("hotbuttons distinguish a quick right release from one held activation",function()
  local I=fixture();local p=plan(node("HotButton","HB_Button1"))
  S.mouse[1]={["##hot:HB_Button1"]=true};S.down[1]=true
  R.Draw("HotButtonWnd2",p,I,box);equal(#actions("hotbars","Click"),0)
  S.mouse={};S.time=0.1;S.down[1]=false;S.released[1]=true
  R.Draw("HotButtonWnd2",p,I,box)
  local a=actions("hotbars","Click");equal(#a,1);equal(a[1][5],"right")
  S.events={};S.released={};S.mouse[1]={["##hot:HB_Button1"]=true};S.down[1]=true;S.time=1
  R.Draw("HotButtonWnd2",p,I,box);S.mouse={};S.time=1.6;R.Draw("HotButtonWnd2",p,I,box)
  S.time=1.8;R.Draw("HotButtonWnd2",p,I,box)
  S.down[1]=false;S.released[1]=true;R.Draw("HotButtonWnd2",p,I,box)
  a=actions("hotbars","Click");equal(#a,1);equal(a[1][5],"rightheld")
end)
run("hotbuttons keep icon tint cooldown direction and mapped key text",function()
  local I=fixture();local p=plan(node("HotButton","HB_Button1",0,0,40,40))
  local tex={};S.hotInfo={tex=tex,tint={0.2,0.3,0.4,0.5},cooldown=0.25,overlay="7"}
  S.text.HB_Button1={"Ctrl+1",true};R.Draw("HotButtonWnd2",p,I,box)
  local drawn;for _,v in ipairs(S.draws) do if v[1]==tex then drawn=v end end
  check(drawn);equal(drawn[10],0.2);equal(drawn[11],0.3);equal(drawn[12],0.4);equal(drawn[13],0.5)
  local cooldown=false;for _,e in ipairs(S.events) do
    if e.kind=="fill" and e.args[2]==30 and e.args[4]==60 then cooldown=true end
  end
  check(cooldown,"cooldown covers the bottom 75 percent")
  local key=false;for _,v in ipairs(S.texts) do if v[7]=="Ctrl+1" then key=true end end
  check(key,"configured hotkey caption survives source presentation")
end)
run("packed hotbars omit only idle hits and keep dynamic faces, holds and drops",function()
  local I=fixture();local p=plan(node("HotButton","HB_Button1",0,0,40,40))
  p._packColorsNormalized=true
  local adapter={CanDraw=function()return true end}
  local id="##hot:HB_Button1"
  local function draw()
    S.last=nil;S.draws={};S.texts={}
    check(R.Draw("HotButtonWnd2",p,I,box,adapter))
    return S.last
  end
  S.hover=false
  equal(draw(),id,"clients without a window hover query keep their controls")
  ui.IsWindowHovered=function()return S.hover end
  S.hotInfo={tex={},enabled=true,cooldown=.5}
  S.text.HB_Button1={"Ctrl+1",true}
  equal(draw(),nil);equal(S.draws[1][1],S.hotInfo.tex);equal(S.texts[1][7],"Ctrl+1")
  S.hotInfo.tex={};S.text.HB_Button1={"Alt+2",true}
  equal(draw(),nil);equal(S.draws[1][1],S.hotInfo.tex);equal(S.texts[1][7],"Alt+2")
  S.io.nav_active=true;equal(draw(),id);S.io.nav_active=false
  S.hover=true;S.mouse[1]={[id]=true};S.down[1]=true
  equal(draw(),id)
  S.hover=false;S.mouse={};S.time=.6
  equal(draw(),id);equal(actions("hotbars","Click")[1][5],"rightheld")
  S.down={};S.released[1]=true
  equal(draw(),id);equal(#actions("hotbars","Click"),1)
  S.released={};equal(draw(),nil)
  S.hover=true;S.active[id]=true;S.down[0]=true;equal(draw(),id)
  S.hover=false;S.drag=true;S.pickupMade=true
  equal(draw(),id);equal(#actions("cursor","PickUp"),1)
  S.down={};S.active={};S.drag=false;S.released[0]=true
  equal(draw(),id);equal(#actions("hotbars","Click"),1)
  S.hover=true;equal(draw(),id);equal(actions("hotbars","Click")[2][5],"left")
  S.hover=false;S.released={};equal(draw(),nil)
  p._packColorsNormalized=nil;equal(draw(),id)
  ui.IsWindowHovered=nil
end)
run("hotbutton faces centre wrapped captions and keep keys above live item counts",function()
  local I=fixture();local p=plan(node("HotButton","HB_Button1",0,0,40,40))
  S.hotInfo={label="Melee Attack",social=true,color={.2,.7,.9}}
  S.text.HB_Button1={"1",true}
  R.Draw("HotButtonWnd2",p,I,box)
  equal(#S.texts,3)
  local first,second,key=table.unpack(S.texts)
  equal(first[7],"Melee");equal(first[1],12.5);equal(first[2],26);equal(first[3],.2)
  equal(second[7],"Attack");equal(second[2],40)
  equal(key[7],"1");equal(key[1],39);equal(key[2],21);equal(key[3],1)
  S.texts={};S.hotInfo={label="Find"};S.text.HB_Button1={"",true}
  R.Draw("HotButtonWnd2",p,I,box)
  equal(#S.texts,1);equal(S.texts[1][1],16);equal(S.texts[1][2],33)
  S.texts={};S.hotInfo={tex={},stackCount=21}
  R.Draw("HotButtonWnd2",p,I,box)
  equal(#S.texts,1);equal(S.texts[1][7],"21");equal(S.texts[1][2],46)
end)
run("per-instance authored hotbar layouts resolve before the shared family",function()
  local generic,specific=plan(node("Button","Wide")),plan(node("Button","Tall"))
  local a,b="lib/compiled/windows/generic.lua","lib/compiled/windows/specific.lua"
  local I=fixture({version=2,windows={HotButtonWnd=a,HotButtonWnd2=b}})
  files[a]=generic;files[b]=specific
  equal(R.Resolve("HotButtonWnd2",I),specific);equal(R.Resolve("HotButtonWnd3",I),generic)
end)
run("after-control enrichment stays clipped and unwinds failures",function()
  local I=fixture();local previous=R.Bindings.AfterControl
  R.Bindings.AfterControl=function(screen,n,b,owner,renderer)
    equal(screen,"Test");equal(n.name,"Slot");equal(owner,I);equal(renderer,R);check(S.clips>0)
    error("enrichment failure")
  end
  local ok,why=pcall(R.Draw,"Test",plan(node("InvSlot","Slot")),I,box)
  R.Bindings.AfterControl=previous
  equal(ok,false);check(why:find("enrichment failure",1,true));equal(S.clips,0)
end)
run("nested draw errors unwind only their own clips",function()
  local I=fixture();local previous=R.Bindings.AfterControl
  local panel=node("Screen","InnerPanel",0,0,60,40)
  panel.children={node("Label","Fail",0,0,20,12)}
  local inside=plan(panel);R.RetainLayout(inside)
  local outside=plan(node("Label","Outer"),node("Label","Next"));R.RetainLayout(outside)
  R.Bindings.AfterControl=function(screen,n)
    if n.name=="Fail" then error("nested paint failure") end
    if n.name=="Outer" then
      local outerClips=S.clips
      local ok,why=pcall(R.DrawChildren,screen,inside,I,box)
      equal(ok,false);check(why:find("nested paint failure",1,true))
      equal(S.clips,outerClips,"the enclosing control remains clipped")
    end
  end
  ui.PushClipRect(0,0,300,200,true)
  R.Draw("Test",outside,I,box)
  equal(S.clips,1,"the caller owns its pre-existing clip")
  ui.PopClipRect();R.Bindings.AfterControl=previous
  equal(S.texts[#S.texts][7],"Next","outer siblings still draw")
  R.DrawChildren("Test",inside,I,box)
end)
run("source measurement does not require a frame clock",function()
  local I=fixture();local previous=ui.GetFrameCount
  local p=plan(node("Label","Measured",10,5,40,16));R.RetainLayout(p)
  ui.GetFrameCount=nil
  local w,h=R.MeasureChildren("Test",p,I,box)
  ui.GetFrameCount=previous
  equal(w,50);equal(h,21)
end)
run("unavailable native gauges paint nothing while special bands retain fill",function()
  local I=fixture();local g=node("Gauge","Missing");g.gaugeEqType=16;S.noChildGauge=true;S.unavailableGauge=true
  R.Draw("Test",plan(g),I,box);equal(#S.draws,0);equal(#S.texts,0)
  for _,e in ipairs(S.events) do check(e.kind~="fill" and e.kind~="border","unavailable track must remain hidden") end
  S.unavailableGauge=false;S.specialGauge=true;S.events={};R.Draw("Test",plan(g),I,box)
  local painted=false;for _,e in ipairs(S.events) do if e.kind=="fill" and e.args[5]==0.5 then painted=true end end
  check(painted,"native special negative values already supply a visible fill")
end)
run("gauge offsets caps fill lines and caption use source geometry",function()
  local I,index=artFixture();index.templates.G={fields={Background="A",Fill="B",Lines="C",LinesFill="D",EndCapLeft="E",EndCapRight="F"}}
  local gauge=node("Gauge","HP",0,0,100,30,{GaugeOffsetX=3,GaugeOffsetY=16,TextOffsetX=7,TextOffsetY=2,DrawLinesFill=true})
  gauge.art.drawTemplate="G";R.Draw("Test",plan(gauge),I,box)
  equal(S.draws[1][2],13);equal(S.draws[1][3],36);equal(S.draws[1][5]-S.draws[1][3],8)
  equal(#S.draws,6);equal(S.texts[1][1],17);equal(S.texts[1][2],22)
end)
run("gauge fill trims pixels and UVs without introducing a clip command",function()
  local I,index=artFixture();index.templates.Fill={fields={Fill="B",LinesFill="C"}}
  local gauge=node("Gauge","HP",0,0,100,30,{DrawLinesFill=true});gauge.art.drawTemplate="Fill"
  R.PaintControl("Test",gauge,box,I,{fraction=.25,caption=""})
  equal(#S.draws,2)
  equal(S.draws[1][2],10);equal(S.draws[1][4],60)
  equal(S.draws[1][6],8/64);equal(S.draws[1][8],10/64)
  equal(S.draws[2][6],16/64);equal(S.draws[2][8],18/64)
  gauge.fields.Vertical=true;S.draws={}
  R.PaintControl("Test",gauge,box,I,{fraction=.25,caption=""})
  equal(#S.draws,2)
  equal(S.draws[1][3],26);equal(S.draws[1][5],28)
  equal(S.draws[1][7],6/32);equal(S.draws[1][9],8/32)
  for _,event in ipairs(S.events)do check(event.kind~="clip","remaining clipping belongs to the host control") end
end)
run("authored three-piece gauges preserve caps and crop the live center",function()
  local animations={}
  for name,size in pairs({Left={0,32},Right={32,2},Track={34,120},Fill={34,120},Outer={0,154}})do
    animations[name]={frames={{image="Sheet",rect={x=size[1],y=0,w=size[2],h=31}}}}
  end
  local I=fixture({version=2,windows={},images={Sheet={path="sheet"}},animations=animations,templates={}})
  S.assetInfo={sheet={"sheet",256,32}}
  local n=node("Gauge","Gauge1",0,0,156,31,{GaugeOffsetX=2,DrawLinesFill=true})
  local art={EndCapLeft="Left",EndCapRight="Right",Background="Track",Fill="Fill",Lines="Outer",LinesFill="Fill"}
  n.art.drawTemplate=art
  local function sample(w,scale,fraction)
    local box={x=10,y=20,w=w,h=31*scale,s=scale}
    S.draws={};R.PaintControl("GroupWindow",n,box,I,{fraction=fraction,caption=""})
    return S.draws
  end
  local draws=sample(156,1,.5)
  equal(#draws,6);equal(draws[1][2],44);equal(draws[1][4],164)
  equal(draws[2][2],44);equal(draws[2][4],104);equal(draws[2][6],34/256);equal(draws[2][8],94/256)
  equal(draws[3][2],44);equal(draws[3][4],104,"fill overlay uses the center")
  equal(draws[4][2],12);equal(draws[4][4],166,"full-width overlay retains its position")
  equal(draws[5][2],12);equal(draws[5][4],44);equal(draws[6][2],164);equal(draws[6][4],166)
  draws=sample(400,2,.25)
  equal(draws[1][2],78);equal(draws[1][4],406);equal(draws[2][4],160)
  draws=sample(19,1,1)
  equal(#draws,3,"no negative center when the caps fill the viewport")
  equal(draws[2][4],draws[3][2]);equal(draws[3][4],29)
  art.Background="Outer";draws=sample(156,1,.5)
  equal(draws[1][2],12);equal(draws[2][2],12,"full-width source tracks retain overlays")
  art.Background="Track";n.fields.Vertical=true;draws=sample(156,1,.5)
  equal(draws[2][2],12);equal(draws[2][4],166);equal(draws[2][3],35.5)
end)
run("compiled gauge pieces match live source art through animation and atlas loss",function()
  local animations={}
  for name,span in pairs({Left={0,4},Track={4,12},Right={16,4}}) do
    animations[name]={frames={{image="Sheet",rect={x=span[1],y=0,w=span[2],h=8}}}}
  end
  animations.Fill={cycle=true,frames={
    {image="Sheet",rect={x=4,y=8,w=12,h=8},duration=100},
    {image="Sheet",rect={x=20,y=8,w=12,h=8},duration=100}}}
  local I=fixture({version=2,portable=1,windows={},images={Sheet={path="sheet"}},animations=animations,
    templates={Gauge={fields={Background="Track",Fill="Fill",Lines="Track",EndCapLeft="Left",EndCapRight="Right"}}}})
  local gauge=node("Gauge","HP",0,0,20,8)
  gauge.art.drawTemplate="Gauge"
  local function recordPaint(compiled,at,fraction)
    gauge._packColorsNormalized=compiled
    S.draws,S.events={},{}
    R.PaintGauge("Test",gauge,at,I,{fraction=fraction,caption="",tint={64,192,128,224}})
    local calls={}
    for _,draw in ipairs(S.draws) do calls[#calls+1]=table.concat(draw,",",1,draw.n) end
    for _,event in ipairs(S.events) do
      if event.kind=="fill" then calls[#calls+1]="rect "..table.concat(event.args,",",1,event.args.n) end
    end
    return table.concat(calls,"\n"),#S.draws
  end
  for i,frame in ipairs({
    {40,1,0.25,{"first",64,32},5},{40,1.5,0.75,{"replacement",128,64},5},
    {3,2,1,{"replacement",128,64},2},{40,1,0.5,false,0},{40,1,0,{"recovered",64,32},4},
  }) do
    S.frame,S.time=i,i%2==0 and 0.15 or 0.05
    S.assetInfo={sheet=frame[4]}
    local at={x=10+i,y=-5+i,w=frame[1],h=18,s=frame[2]}
    local expected=recordPaint(false,at,frame[3])
    local actual,count=recordPaint(true,at,frame[3])
    equal(count,frame[5]);equal(actual,expected,"same quads and fallback at frame "..i)
    if not frame[4] then check(actual:find("rect",1,true),"an unavailable atlas still paints the track and fill") end
  end
end)
run("partial gauge templates preserve transparent draw layers",function()
  local I,index=artFixture()
  index.templates.TrackOnly={fields={Background="A"}}
  index.templates.FillOnly={fields={Fill="B"}}
  index.templates.FrameOnly={fields={Lines="C"}}
  for _, template in ipairs({"TrackOnly", "FillOnly", "FrameOnly"}) do
    local gauge=node("Gauge",template,0,0,80,16)
    gauge.art.drawTemplate=template
    S.events,S.draws={},{}
    R.PaintControl("Test",gauge,box,I,{fraction=0.6,caption=""})
    equal(#S.draws,1,"only the authored gauge layer is drawn")
    for _, event in ipairs(S.events) do check(event.kind~="fill","omitted layers remain transparent") end
  end
  local gauge=node("Gauge","Name",0,0,80,16)
  S.events,S.draws={},{}
  R.PaintControl("Test",gauge,box,I,{caption="Group member",textOnly=true})
  equal(#S.draws,0)
  equal(#S.events,0)
  equal(S.texts[#S.texts][7],"Group member")
end)
run("paint-only gauges can reuse an exact live host reading",function()
  local I=fixture();local previous=R.Bindings.Gauge
  R.Bindings.Gauge=function()error("gauge must use supplied reading")end
  local gauge=node("Gauge","HP")
  local before=#S.events
  R.PaintGauge("Test",gauge,box,I,{caption="hidden"})
  equal(#S.events,before);equal(#S.texts,0)
  R.PaintGauge("Test",gauge,box,I,{fraction=.5,caption="Live",tint={1,0,0,1}})
  equal(S.texts[1][7],"Live")
  R.Bindings.Gauge=previous
end)
run("health boxes shade downward and keep unavailable status distinct",function()
  local I=fixture()
  local function shade(fraction, tint)
    S.events={}
    R.PaintHealthBox(I,box,fraction,tint)
    local paint=S.events[1]
    equal(paint.kind,"gradient")
    equal(paint.args[1],box.x);equal(paint.args[4],box.y+box.h)
    equal(S.events[2].kind,"border")
    return paint.args
  end
  local healthy=shade(1)
  local wounded=shade(0)
  local neutral=shade(nil)
  local remote=shade(nil,{0.5,0,0.5,1})
  check(healthy[6]>healthy[5] and healthy[6]>healthy[10],"healthy green darkens down the box")
  check(wounded[5]>wounded[6] and wounded[5]>wounded[9],"low HP red darkens down the box")
  equal(neutral[5],neutral[9]);equal(neutral[6],neutral[10])
  check(remote[7]>remote[6] and remote[7]>remote[11],"explicit status tint takes precedence")
end)
run("linear layout skips hidden children and fills remaining client extent",function()
  local I=fixture();local flow=node("HorizontalLayoutBox","Flow",0,0,200,50,{Spacing=5,PaddingLeft=4,PaddingRight=6,PaddingTop=2,PaddingBottom=3,Style_Dividers=false})
  flow.children={node("Button","A",99,99,40,20),node("Button","Hidden",0,0,40,20),node("Button","B",99,99,30,20)}
  R.Draw("Test",plan(flow),I,box)
  local hits={};for _,e in ipairs(S.events)do if e.kind=="hit"then hits[#hits+1]=e.args end end
  equal(#hits,2);equal(hits[1][2],14);equal(hits[1][3],22);equal(hits[1][5],45)
  equal(hits[2][2],59);equal(hits[2][4],145)
end)
run("tile flow wraps and honors reverse source anchors",function()
  local I=fixture();local flow=node("TileLayoutBox","Tiles",0,0,100,70,{Spacing=5,SecondarySpacing=7,AnchorToLeft=false,AnchorToTop=false,FirstPieceTemplate=true})
  flow.children={node("Button","A",0,0,40,20),node("Button","B",0,0,90,90),node("Button","C",0,0,12,10)}
  R.Draw("Test",plan(flow),I,box)
  local hits={};for _,e in ipairs(S.events)do if e.kind=="hit"then hits[#hits+1]=e.args end end
  equal(#hits,3,"the first real gem or buff remains visible")
  equal(hits[1][1],"##pack:A");equal(hits[1][2],70);equal(hits[1][3],70);equal(hits[2][2],25)
  equal(hits[2][4],40);equal(hits[3][2],70);equal(hits[3][3],43)
end)
run("explicitly hidden prototypes still supply cell size without occupying space",function()
  local I=fixture();local flow=node("TileLayoutBox","Tiles",0,0,100,70,{Spacing=5,FirstPieceTemplate=true})
  flow.children={node("Button","Prototype",0,0,40,20),node("Button","A",0,0,90,90),node("Button","B",0,0,12,10)}
  S.visibleChildren.Prototype=false
  R.Draw("Test",plan(flow),I,box)
  local hits={};for _,e in ipairs(S.events)do if e.kind=="hit"then hits[#hits+1]=e.args end end
  equal(#hits,2);equal(hits[1][1],"##pack:A");equal(hits[1][2],10);equal(hits[1][4],40)
  equal(hits[2][2],55);equal(hits[2][4],40)
end)
run("source layout strategies use padding and fail before unsupported parent resizing",function()
  local I,index=fixture();index.templates.Flow={type="LayoutVertical",fields={Padding=3}}
  local flow=node("LayoutBox","Flow",0,0,100,70,{Layout="Flow",Spacing=4})
  flow.children={node("Label","A",33,33,30,10),node("Label","B",33,33,30,10)}
  R.Draw("Test",plan(flow),I,box);equal(S.texts[1][1],13);equal(S.texts[1][2],23);equal(S.texts[2][2],37)
  index.templates.Resize={type="LayoutHorizontal",fields={ResizeVertical=true}};flow.fields.Layout="Resize"
  local p=plan(flow);local ok,why=R.CanDraw(p,I,"Test");equal(ok,false);check(why:find("Parent-size",1,true))
end)
run("linear dividers resize neighbors without changing host action targets",function()
  local I=fixture();local flow=node("HorizontalLayoutBox","Flow",0,0,200,40,{Spacing=5,ResizeLast=true,Style_Dividers=true})
  flow.children={node("Button","A",0,0,50,40,{MinHSize=20}),node("Button","B",0,0,50,40,{MinHSize=30})}
  local p=plan(flow);R.RetainLayout(p);S.active["##divider:Flow:1"]=true;S.mx=60;S.down[0]=true;R.Draw("Test",p,I,box)
  S.mx=85;R.Draw("Test",p,I,box);S.active={};S.down={};S.events={};R.Draw("Test",p,I,box)
  local hits={};for _,e in ipairs(S.events)do if e.kind=="hit"then hits[#hits+1]=e.args end end
  equal(hits[1][1],"##pack:A");equal(hits[1][4],75);equal(hits[2][1],"##pack:B");equal(hits[2][4],120)
  equal(#actions("windows","ClickChild"),0)
end)
run("retained nested flow honors visible siblings, origination, projection and scale",function()
  local I=fixture()
  local target=node("Label","Tracked",0,0,30,10)
  local sibling=node("Label","Sibling",0,0,30,10)
  local flow=node("TileLayoutBox","Tiles",0,0,60,40,{Spacing=5,SecondarySpacing=7})
  flow.children={sibling,target}
  local panel=node("Screen","Panel",3,4,60,40);panel.children={flow}
  local decorative=node("Label","Decorative",0,70,20,10)
  local p=plan(panel,decorative);R.RetainLayout(p)
  local wanted={[panel]=true,[flow]=true,[target]=true}
  local function visible(startX,startY,scale)
    local visits={}
    R.VisitChildren("Test",p,I,{x=startX,y=startY,w=200,h=100,s=scale},function(n,at)
      visits[n]=at
    end,{nodes=wanted})
    equal(visits[decorative],nil);equal(visits[sibling],nil)
    return visits[target]
  end
  local first=visible(10,20,1);equal(first.x,13);equal(first.y,41)
  local moved=visible(50,70,1);equal(moved.x,53);equal(moved.y,91)
  equal(first.x,13);equal(first.y,41,"visitors own independent rectangles")
  S.visibleChildren.Sibling=false -- same-frame visibility changes still repack flow
  local repacked=visible(50,70,1);equal(repacked.x,53);equal(repacked.y,74)
  local scaled=visible(50,70,2);equal(scaled.x,56);equal(scaled.y,78);equal(scaled.w,60)
end)
run("retained graph coverage agrees with fresh layout in the shipped nested target skins",function()
  local previousBase,previousDofile=api.interfaces.LoadBase,dofile
  api.interfaces.LoadBase=function(path)return realDofile("layouts/default/"..path:sub(13))end
  local originalGeometry=R.Geometry
  for _,skin in ipairs({"Graphite-stock","lodidodi-stock","sars-stock"})do
    dofile=function(path)
      if path:sub(1,12)=="lib/layouts/" then return realDofile("layouts/"..skin.."/"..path:sub(13)) end
      return previousDofile(path)
    end
    local I=R.New(realDofile("ui/"..skin.."/lib/pack_profile.lua"))
    local p=R.Resolve("ExtendedTargetWnd",I);check(p~=nil,skin)
    local marked={}
    local firstGauge
    local function mark(n)
      local eq=tonumber(n.gaugeEqType or n.eqType)
      local wanted=n.type=="Gauge" and (n.name:match("^ETW_Gauge%d+$") or eq and eq>=42 and eq<62)
      if wanted and not firstGauge then firstGauge=n.name end
      for _,child in ipairs(n.children or {})do if mark(child) then wanted=true end end
      marked[n]=wanted
      return wanted
    end
    check(mark(p),skin.." authored targets")
    local function snapshot(viewport)
      local out={}
      R.VisitChildren("ExtendedTargetWnd",p,I,viewport,function(n,at,clip)
        out[#out+1]={n,at.x,at.y,at.w,at.h,clip.x,clip.y,clip.w,clip.h}
      end,{nodes=marked})
      local w,h=R.MeasureChildren("ExtendedTargetWnd",p,I,viewport)
      return out,w,h
    end
    for n=1,3 do
      local viewport={x=n*13,y=n*20,w=350-n*11,h=450,s=n==3 and 1.25 or 1}
      S.visibleChildren[firstGauge]=n~=2
      local retained,w,h=snapshot(viewport)
      R.Geometry=function(...)return originalGeometry(...)end
      local fresh,fw,fh=snapshot(viewport)
      R.Geometry=originalGeometry
      equal(#retained,#fresh,skin);check(#retained>0,skin);equal(w,fw,skin);equal(h,fh,skin)
      for j,row in ipairs(retained)do for k,value in ipairs(row)do
        if type(value)=="number"then check(math.abs(value-fresh[j][k])<1e-8,skin)
        else equal(value,fresh[j][k],skin) end
      end end
    end
  end
  api.interfaces.LoadBase,dofile=previousBase,previousDofile
end)
run("compiled data survives code updates and retains the current caller",function()
  local path="lib/compiled/windows/ab123456.lua"
  local index={version=2,windows={Test=path},images={},animations={},templates={}}
  local I=fixture(index);files[path]=plan(node("Button","SavedLayout"));S.caller="plugin.fixture"
  local first=R.Resolve("Test",I);check(first);equal(first.children[1].name,"SavedLayout")
  -- No generated file is available to dofile; replacing the presentation module
  -- leaves the independent LoadData store and its selected layout untouched.
  local updated=syntheticRenderer(realDofile("shared/renderer.lua"))
  local after=updated.New({id=I.profile.id,index="lib/compiled/index.lua",revision="new-code"})
  equal(updated.Resolve("Test",after).children[1].name,"SavedLayout")
  S.click["##pack:SavedLayout"]=true;updated.Draw("Test",updated.Resolve("Test",after),after,box)
  equal(actions("windows","ClickChild")[1][4],"SavedLayout")
  local sawOwn,sawBase=false,false
  for _,event in ipairs(S.events) do
    if event.kind=="data" and event.args[3]=="plugin.fixture" then
      if event.args[2] then sawBase=true else sawOwn=true end
    end
  end
  check(sawOwn);check(sawBase);equal(S.caller,"plugin.fixture")
end)
run("inventory slot parsing is bounded and preserves raw source identity",function()
  local B=R.Bindings
  for n=0,32 do equal(B.InventorySlot(n),n);equal(B.InventorySlot("inventory/Equip "..n),n);equal(B.InventorySlot(tostring(n)),n) end
  for n=0,9 do equal(B.InventorySlot("inventory/General "..n),23+n) end
  local bad=table.pack(nil,false,{},-1,33,1.5,math.huge,0/0,"", "-1","33","1.5","1e1",
    "inventory/Equip -1","inventory/Equip 33","inventory/Equip 1 suffix","inventory/Equip1",
    "inventory/General 10","inventory/General -1","bank/Equip 0"," inventory/Equip 0","inventory/Equip 0 ")
  for n=1,bad.n do equal(B.InventorySlot(bad[n]),nil,"invalid source slot") end
  local slot=node("InvSlot","InvSlot32");slot.slot="inventory/Equip 32";S.inventoryItem={name="Carried item"}
  equal(B.Item("InventoryWindow",slot),S.inventoryItem)
  B.ItemClick("InventoryWindow",slot,"rightupheld",true)
  local a=actions("inventory","ClickSlot")[1];equal(a[3],32);equal(a[5],"rightupheld");equal(a[6],true)
  equal(slot.slot,"inventory/Equip 32","the raw compiled field is not rewritten")
  slot.slot="inventory/Equip 33";B.ItemClick("InventoryWindow",slot,"left",false);equal(#actions("inventory","ClickSlot"),1)
end)
run("themed icon wells use source artwork UV opacity and square semantic rings",function()
  local I,index=artFixture();index.animations.A_InvSlot=index.animations.B
  local T={};R.StyleTheme(T,I);local texture={};S.last="ExistingSlot";S.x=91;S.y=92
  check(T.Icon(10,20,40,2,texture,0.1,0.2,0.7,0.8,{1,0.3,0.2,0.6},{alpha=0.5,wellAlpha=0.25}))
  equal(S.draws[1][6],8/64);equal(S.draws[1][13],0.25,"well opacity")
  equal(S.draws[2][1],texture);equal(S.draws[2][2],13);equal(S.draws[2][6],0.1);equal(S.draws[2][9],0.8);equal(S.draws[2][13],0.5,"icon opacity")
  local ring=S.events[#S.events];equal(ring.kind,"border");equal(ring.args[8],0.3);equal(ring.args[9],0,"source square geometry");equal(ring.args[10],3)
  equal(S.last,"ExistingSlot");equal(S.x,91);equal(S.y,92);equal(#actions("windows","ClickChild"),0)
end)
run("icon frame fallback and hover cues retain existing input registration",function()
  local I,index=artFixture();index.templates.B={fields={Normal="C"}};index.style.button={template="B"}
  local T={};R.StyleTheme(T,I);S.last="HoveredSlot";S.hover=true
  equal(T.Icon(0,0,40,1,nil,nil,nil,nil,nil,nil,{}),false);equal(S.draws[1][6],16/64)
  T.HoverFx(0,0,40,40,1,8);local e=S.events[#S.events];equal(e.kind,"border");equal(e.args[9],0);equal(S.last,"HoveredSlot")
  S.active.HoveredSlot=true;T.HoverFx(0,0,40,40,1,8);e=S.events[#S.events];equal(e.kind,"fill");equal(e.args[8],0.25);equal(e.args[9],0)
  for _,event in ipairs(S.events)do check(event.kind~="hit","theme drawing must not register an item")end
end)
run("source checkbox decals retain checked hover and disabled states",function()
  local I,index=artFixture();index.templates.Check={fields={NormalDecal="A",PressedDecal="B",DisabledDecal="C",PressedDisabledDecal="D",
    FlybyDecal="E",PressedFlybyDecal="F"}};index.style.checkbox={template="Check"}
  local cases={{checked=false,expected=0},{checked=true,expected=8},{enabled=false,expected=16},
    {enabled=false,checked=true,expected=24},{hovered=true,expected=32},{hovered=true,checked=true,expected=40}}
  for _,opts in ipairs(cases)do
    S.draws={};opts.caption="Setting";R.DecorateWidget(I,"Checkbox",box,opts)
    equal(#S.draws,1);equal(S.draws[1][6],opts.expected/64)
  end
  index.templates.Check.fields.PressedFlybyDecal="";S.draws={}
  R.DecorateWidget(I,"Checkbox",box,{checked=true,hovered=true});equal(S.draws[1][6],8/64,"empty schema hover default retains checked artwork")
end)
run("button state art and window frame are independent scaled layers",function()
  local I,index=artFixture()
  index.templates.Frame={type="WindowDrawTemplate",fields={Background="A",
    Border={Left="B",Right="B",Top="B",Bottom="B"}}}
  index.templates.Face={type="ButtonDrawTemplate",fields={Normal="C",Pressed="D",NormalDecal="E"}}
  local n=node("Button","Layered",2,3,62,24,{Style_Border=true,DecalOffset={X=4,Y=5},DecalSize={CX=7,CY=8}})
  n.art.drawTemplate="Frame";n.art.template="Face"
  S.states.Layered={checked=true};S.hover=false;S.click["##pack:Layered"]=true
  R.Draw("Test",plan(n),I,{x=10,y=20,w=400,h=200,s=2})
  equal(#S.draws,7);equal(S.draws[1][6],0,"backdrop")
  local face=S.draws[2];equal(face[6],24/64,"checked button face")
  equal(face[2],30);equal(face[3],42);equal(face[4],122);equal(face[5],58)
  for i=3,6 do equal(S.draws[i][6],8/64,"window edge")end
  local decal=S.draws[7];equal(decal[6],32/64)
  equal(decal[2],22);equal(decal[3],36);equal(decal[4],36);equal(decal[5],52)
  local hit
  for _,e in ipairs(S.events)do if e.kind=="hit"then hit=e.args end end
  equal(hit[4],124);equal(hit[5],48);equal(#actions("windows","ClickChild"),1)
  n.art.template=nil;n.fields.ButtonDrawTemplate={Normal="F",Flyby="G"}
  n.fields.Style_Transparent=true;n.fields.Style_Border=false
  S.draws={};S.states.Layered=nil;S.click={};S.hover=true
  R.Draw("Test",plan(n),I,box)
  equal(#S.draws,1);equal(S.draws[1][6],48/64,"inline hover without window layers")
  equal(S.draws[1][2],12);equal(S.draws[1][4],74)
end)
run("decal-only buttons and live role cells leave empty pixels clear",function()
  local I,index=artFixture()
  index.templates.Generic={fields={Normal="A"}};index.style.button={template="Generic"}
  local n=node("Button","Role",0,0,28,30,{DecalSize={CX=8,CY=9},DecalOffset={X=2,Y=3}})
  local texture={}
  S.art["Role:decal"]=table.pack(texture,0.3,0.4,0.5,0.6)
  R.PaintControl("ExtendedTargetWnd",n,box,I)
  equal(#S.draws,1);local cell=S.draws[1]
  equal(cell[1],texture);equal(cell[2],12);equal(cell[3],23);equal(cell[4],20);equal(cell[5],32)
  equal(cell[6],0.3);equal(cell[9],0.6)
  S.draws={};n.fields.ButtonDrawTemplate={NormalDecal="B",PressedDecal="C"}
  S.art["Role:decal"]=table.pack(false)
  R.PaintControl("ExtendedTargetWnd",n,box,I);equal(#S.draws,0)
  S.art={};R.PaintControl("ExtendedTargetWnd",n,box,I,{checked=true})
  equal(#S.draws,1);equal(S.draws[1][6],16/64)
  S.art["Role:decal"]=table.pack("D");R.PaintControl("ExtendedTargetWnd",n,box,I)
  equal(#S.draws,2);equal(S.draws[2][6],24/64)
  R.PaintControl("ExtendedTargetWnd",n,box,I,{skipDecal=true});equal(#S.draws,2)
  for _,e in ipairs(S.events)do check(e.kind~="hit" and e.kind~="action","row owns input")end
  S.draws={};S.click["##pack:Role"]=true
  R.Draw("Test",plan(n),I,box);equal(#S.draws,1);equal(S.draws[1][6],24/64)
  equal(#actions("windows","ClickChild"),1)
  for _,e in ipairs(S.events)do check(e.kind~="fill" and e.kind~="border","no invented frame under decals")end
  n.fields.ButtonDrawTemplate={Normal="MissingBase"};S.art={};S.draws={};S.events={}
  R.Draw("Test",plan(n),I,box)
  local fill,border
  for _,e in ipairs(S.events)do fill=fill or e.kind=="fill";border=border or e.kind=="border" end
  check(fill and border,"a broken base reference still needs fallback artwork")
end)
run("extended target role cells use checked vertical grid coordinates and renew the texture",function()
  local I=artFixture()
  local n=node("Button","Role",0,0,32,32,{ButtonDrawTemplate={},DecalSize={CX=12,CY=12}})
  local path="uifiles/default/TargetRole.tga"
  S.assetInfo={[path]={"roles",64,128}}
  local function paint(index)
    S.art["Role:decal"]=table.pack("A_TargetRoleIcon#"..index)
    R.PaintControl("ExtendedTargetWnd",n,box,I)
  end
  paint(0);paint(9);paint(31)
  equal(#S.draws,3)
  equal(S.draws[1][6],0);equal(S.draws[1][7],0)
  equal(S.draws[2][6],1/4);equal(S.draws[2][7],1/8)
  equal(S.draws[3][6],3/4);equal(S.draws[3][7],7/8)
  equal(S.draws[3][8],1);equal(S.draws[3][9],1)
  paint(32);paint("-2");paint("0.5");paint("1x")
  S.frame=S.frame+1;S.assetInfo[path]={"wrong",128,128};paint(1)
  S.frame=S.frame+1;S.assetInfo[path]=false;paint(1)
  equal(#S.draws,3);check(I.messages["role-index"]);check(I.messages["role-grid"])
  S.frame=S.frame+1;S.assetInfo[path]={"new",64,128};paint(1)
  equal(#S.draws,4);equal(S.draws[4][1],"new")
end)
run("button base and decal layers remain independent with model overrides",function()
  local I,index=artFixture();index.templates.Button={fields={Normal="A",Pressed="B",Disabled="C",PressedDisabled="D",NormalDecal="E",PressedDecal="F"}}
  local n=node("Button","Setting");n.art.drawTemplate="Button";S.hover=false;S.states.Setting={checked=true}
  R.Draw("Test",plan(n),I,box);equal(#S.draws,2);equal(S.draws[1][6],8/64);equal(S.draws[2][6],40/64)
  S.draws={};S.states.Setting={enabled=false,checked=true};R.Draw("Test",plan(n),I,box);equal(S.draws[1][6],24/64)
  S.draws={};S.states.Setting={checked=false};S.art["Setting:decal"]=table.pack(false)
  R.Draw("Test",plan(n),I,box);equal(#S.draws,1,"explicit model-hidden decal must not show the source default")
  S.draws={};S.art["Setting:decal"]=nil;S.art["Setting:background"]=table.pack("G")
  R.Draw("Test",plan(n),I,box);equal(#S.draws,2);equal(S.draws[1][6],48/64);equal(S.draws[2][6],32/64)
end)
run("nonsquare button decals retain source offset size scale and state",function()
  local I,index=artFixture()
  index.templates.Coin={fields={Normal="A",Pressed="B",Disabled="C",Flyby="D",NormalDecal="E",PressedDecal="F",DisabledDecal="G"}}
  local n=node("Button","Money",5,6,70,24,{DecalOffset={X=1,Y=3},DecalSize={CX=18,CY=18}})
  n.art.drawTemplate="Coin"
  for _,case in ipairs({{base=0,decal=32},{checked=true,base=8,decal=40},{enabled=false,base=16,decal=48},{hover=true,base=24,decal=32}})do
    S.draws={};S.events={};S.hover=case.hover==true;S.states.Money={enabled=case.enabled,checked=case.checked}
    R.Draw("Test",plan(n),I,{x=10,y=20,w=400,h=200,s=2})
    equal(#S.draws,2);local base,decal=S.draws[1],S.draws[2]
    equal(base[2],20);equal(base[3],32);equal(base[4]-base[2],140);equal(base[5]-base[3],48)
    equal(decal[2],22);equal(decal[3],38);equal(decal[4]-decal[2],36);equal(decal[5]-decal[3],36)
    equal(base[6],case.base/64);equal(decal[6],case.decal/64)
    local target;for _,e in ipairs(S.events)do if e.kind=="hit"then target=e.args end end
    equal(target[4],140);equal(target[5],48,"decal bounds must not shrink the input target")
  end
end)
run("live button atlas cells use decal bounds and retain model hide semantics",function()
  local I,index=artFixture();index.templates.Coin={fields={Normal="A",NormalDecal="E"}}
  local n=node("Button","Money",5,6,70,24,{DecalOffset={X=1,Y=3},DecalSize={CX=18,CY=18}})
  n.art.drawTemplate="Coin";local texture={};S.hover=false
  S.art["Money:decal"]=table.pack(texture,0.2,0.3,0.4,0.5)
  R.Draw("Test",plan(n),I,box);equal(#S.draws,2)
  local decal=S.draws[2];equal(decal[1],texture);equal(decal[2],16);equal(decal[3],29)
  equal(decal[4],34);equal(decal[5],47);equal(decal[6],0.2);equal(decal[9],0.5)
  S.draws={};S.art["Money:decal"]=table.pack(false);R.Draw("Test",plan(n),I,box)
  equal(#S.draws,1,"explicitly hidden live decal must not resurrect the source default")
  S.draws={};S.art["Money:decal"]=table.pack("F");R.Draw("Test",plan(n),I,box)
  equal(S.draws[2][2],16);equal(S.draws[2][4],34);equal(S.draws[2][6],40/64)
  n.fields.DecalSize={CX=0,CY=0};S.draws={};R.Draw("Test",plan(n),I,box)
  equal(#S.draws,1,"explicit zero-sized prototype decals remain hidden")
end)
run("live item icons replace grid prototype backdrops and preserve state layers",function()
  local I,index=artFixture()
  index.animations.RedIconBackground=index.animations.A;index.animations.A_InvSlot=index.animations.B
  index.animations.BuffIcons={grid=true,frames={}}
  index.templates.Item={fields={Normal="RedIconBackground",NormalDecal="BuffIcons",Flyby="C",Pressed="D"}}
  local n=node("Button","IconButton",0,0,44,44,{DecalOffset={X=2,Y=2},DecalSize={CX=40,CY=40}})
  n.art.drawTemplate="Item";local texture={};S.art["IconButton:decal"]=table.pack(texture,0.1,0.2,0.3,0.4);S.hover=false
  R.Draw("Test",plan(n),I,box);equal(#S.draws,2);equal(S.draws[1][6],8/64,"selected neutral item well replaces prototype red")
  equal(S.draws[2][1],texture);equal(S.draws[2][2],12);equal(S.draws[2][3],22);equal(S.draws[2][4],52);equal(S.draws[2][5],62)
  S.draws={};S.hover=true;R.Draw("Test",plan(n),I,box);equal(S.draws[1][6],16/64,"authored hover overlay stays independent")
  S.draws={};S.hover=false;S.states.IconButton={checked=true};R.Draw("Test",plan(n),I,box)
  equal(S.draws[1][6],24/64,"authored checked overlay stays independent")
  S.draws={};S.states={};S.art["IconButton:background"]=table.pack("RedIconBackground");R.Draw("Test",plan(n),I,box)
  equal(#S.draws,2);equal(S.draws[1][6],0,"explicit host red background is real state, not a placeholder")
  S.draws={};S.art["IconButton:background"]=nil;S.art["IconButton:decal"]=nil;R.Draw("Test",plan(n),I,box)
  equal(S.draws[1][6],0,"source artwork remains authoritative without a live replacement")
end)
run("button captions retain source alignment and offsets separately from decals",function()
  local I=artFixture();S.text.Money={"123",true};S.hover=false
  local n=node("Button","Money",0,0,70,24,{TextAlignCenter=true,TextAlignVCenter=true,TextOffsetX=2,TextOffsetY=-1})
  R.Draw("Test",plan(n),I,box);equal(S.texts[1][1],10+(70-21)/2+2);equal(S.texts[1][2],24)
  S.texts={};n.fields.TextAlignRight=true;R.Draw("Test",plan(n),I,box)
  equal(S.texts[1][1],61,"right alignment overrides the schema's centered default")
end)
run("prepared wrapped button captions reuse the exact input and action path once",function()
  local I,index=artFixture();index.templates.Buy={fields={Normal="A",Pressed="B"}}
  local id="IDW_Appearance_Socket_Buy_Button"
  local n=node("Button",id,0,0,100,40);n.art.drawTemplate="Buy";n.sourceItemCaption="Buy\nAppearance Slot"
  S.text[id]={"Unwrapped live caption",true};S.click["##pack:"..id]=true;S.hover=false
  local original=R.Bindings.DrawControl
  R.Bindings.DrawControl=function(screen,child,at,instance,renderer)
    if child.sourceItemCaption~=nil then renderer.DrawButton(screen,child,at,instance,child.sourceItemCaption);return true end
    return original(screen,child,at,instance,renderer)
  end
  R.Draw("ItemDisplayWindow#3",plan(n),I,box)
  R.Bindings.DrawControl=original
  equal(#S.texts,1);equal(S.texts[1][7],n.sourceItemCaption,"explicit line breaks must reach native text painting")
  local clicked=actions("windows","ClickChild");equal(#clicked,1);equal(clicked[1][3],"ItemDisplayWindow#3");equal(clicked[1][4],id);equal(clicked[1][5],"left")
  local hits=0;for _,event in ipairs(S.events)do if event.kind=="hit"then hits=hits+1 end end
  equal(hits,1,"the presenter wrapper must not recursively register another button")
  equal(S.draws[1][6],0,"the prepared caption retains source button artwork")
  S.texts={};S.click={};R.DrawButton("ItemDisplayWindow#3",n,box,I,"");equal(#S.texts,0,"empty override hides the host caption")
  R.DrawButton("ItemDisplayWindow#3",n,box,I);equal(S.texts[1][7],"Unwrapped live caption","nil keeps the normal live caption")
end)
run("dynamic presenters measure and paint the selected source font without input changes",function()
  local I=artFixture();local n=node("Label","Detail",0,0,80,20,{AlignRight=true});n.font=5;n.colors.TextColor={0.2,0.3,0.4,1}
  local original=ui.PushFont;local selected
  ui.PushFont=function(value)selected=value;original(value)end
  local w,h=R.MeasureText(I,n,"Detail");equal(w,42);equal(h,14);equal(selected,5)
  S.mx=15;S.my=25;R.PaintText("Test",n,{x=10,y=20,w=80,h=20,s=1},I,"Value")
  equal(selected,5);equal(S.texts[1][1],55);equal(S.texts[1][3],0.2);equal(S.texts[1][7],"Value")
  for _,e in ipairs(S.events)do check(e.kind~="hit","paint-only text must not steal input")end
  S.texts={};S.states.Detail={enabled=false};R.PaintText("Test",n,box,I,"Disabled")
  equal(S.texts[1][3],I.palette.disabled[1])
  local priorPos,priorHover=ui.GetMousePos,rawget(ui,"IsWindowHovered")
  local reads=0
  ui.GetMousePos=function()reads=reads+1;return 15,25 end
  ui.IsWindowHovered=function()return false end
  R.PaintText("Test",n,box,I,"Covered")
  equal(reads,0,"passive group labels should not poll the pointer")
  equal(S.texts[#S.texts][7],"Covered","the label still paints behind other windows")
  ui.IsWindowHovered=function()return true end
  R.PaintText("Test",n,box,I,"Foreground")
  equal(reads,1,"a hovered label can still show its tooltip")
  ui.GetMousePos,ui.IsWindowHovered=priorPos,priorHover
  ui.PushFont=original
  local previous=ui.CalcTextSize;ui.CalcTextSize=function()error("synthetic measurement failure")end
  check(not pcall(R.MeasureText,I,n,"Failure"));equal(S.fonts,0,"measurement errors must restore the font stack")
  ui.CalcTextSize=previous
end)
run("dialog frame-only chrome cannot paint a background middle or titlebar",function()
  local I,index=artFixture()
  index.templates.Border={fields={TopLeft="A",Top="A",TopRight="A",Left="A",Middle="C",Right="A",BottomLeft="A",Bottom="A",BottomRight="A"}}
  index.templates.Title={fields={Middle="D"}}
  index.templates.Window={fields={Background="B",Border="Border",Titlebar="Title"}}
  index.style.frame={template="Window"}
  check(R.Chrome(I,box,{frameOnly=true,titleHeight=30}));equal(#S.draws,8)
  for _,draw in ipairs(S.draws)do equal(draw[6],0,"only source edge pieces")end
  for _,event in ipairs(S.events)do check(event.kind~="fill","outer frame must not wipe existing controls")end
  local token=R.PushStyle(I);equal(token.vars,7,"window popup tab grab and scrollbar geometry are square");R.PopStyle(token)
end)
run("batched styles reuse their vectors, update live colors and pop native counts",function()
  local I=artFixture()
  local colors,vars
  ui.PushStyleColors=function(values) colors=values;S.colors=S.colors+2;return 2 end
  ui.PushStyleVars=function(values) vars=values;S.vars=S.vars+3;return 3 end
  local token=R.PushStyle(I)
  check(#colors>=5);equal(#vars,21);equal(vars[2],0);equal(vars[3],false)
  equal(token.colors,2);equal(token.vars,3);R.PopStyle(token);equal(S.colors,0);equal(S.vars,0)
  local beforeColors,beforeVars=colors,vars
  R.PopStyle(R.PushStyle(I));equal(colors,beforeColors);equal(vars,beforeVars)
  local old=I.palette.text[1]
  I.palette.text[1]=old/2
  R.PopStyle(R.PushStyle(I))
  check(colors~=beforeColors);equal(colors[2],old/2)
  I.palette.text[1]=old
  ui.PushStyleColors,ui.PushStyleVars=nil,nil
end)
run("chrome title and fallback border obey explicit fades",function()
  local I,index=artFixture()
  index.templates.Window={fields={Titlebar={Middle="B"},Background="A"}}
  check(R.Chrome(I,box,{template="Window",alpha=.375,titleHeight=16}))
  equal(#S.draws,2)
  for _,d in ipairs(S.draws)do equal(d[13],.375) end
  local border
  for _,event in ipairs(S.events)do if event.kind=="border" then border=event.args end end
  equal(border[8],I.palette.border[4]*.375)
end)
run("dialog background-only chrome excludes frame titlebar and fallback borders",function()
  local I,index=artFixture()
  index.templates.Border={fields={Top="A",Middle="C"}};index.templates.Title={fields={Middle="D"}}
  index.templates.Window={fields={Background="B",Border="Border",Titlebar="Title"}};index.style.frame={template="Window"}
  check(R.Chrome(I,box,{backgroundOnly=true,titleHeight=30}));equal(#S.draws,1);equal(S.draws[1][6],8/64)
  for _,event in ipairs(S.events)do check(event.kind~="border","body must not draw a duplicate frame")end
  local missing=fixture();S.events={};R.Chrome(missing,box,{backgroundOnly=true})
  equal(#S.events,1);equal(S.events[1].kind,"fill","missing image still has a coherent plain background")
end)
run("unindexed item atlases are never stretched over ordinary buttons",function()
  local I,index=artFixture();index.animations.Icons={grid=true,frames={{image="atlas",rect={x=0,y=0,w=64,h=32}}},fields={CellWidth=8,CellHeight=8}}
  equal(R.Animation(I,"Icons",box),false);equal(#S.draws,0);check(#R.Diagnostics(I)>0)
  index.templates.B={fields={Normal="A",NormalDecal="Icons"}};index.style.button={template="B"}
  R.DecorateWidget(I,"Button",box,{caption="Save"});equal(#S.draws,1);equal(S.draws[1][6],0)
end)
run("existing host models and familiar source IDs cannot authorize unaudited behavior",function()
  local I,index=fixture();local p=plan(node("Button","Save"));S.click["##pack:Save"]=true
  local ok,why=R.Draw("GroupWindow",p,I,box);equal(ok,false);check(why:find("not audited",1,true));equal(#actions("windows","ClickChild"),0)
  equal(R.testProductionCompatible("InventoryWindow",p),false)
  equal(R.CanDraw(plan(node("Label","GroupMember1")),I,"GroupWindow"),false,"a label may own target clicks")
  local path="lib/compiled/windows/ab123456.lua";index.windows.GroupWindow=path;files[path]=p
  local called=0;local wrapped=R.Wrap("Group",function()called=called+1;return 41 end,I.profile,"GroupWindow")
  equal(wrapped(),41);equal(called,1);equal(#actions("windows","ClickChild"),0)
end)
run("audited read-only air meter retains real air percentage and critical warning",function()
  local I=fixture();local gauge=node("Gauge","Gauge",0,0,100,10);gauge.gaugeEqType=8
  local p=plan(gauge);p.name="BreathWindow";p.item="BreathWindow"
  S.noChildGauge=true;S.air=0.2;check(R.CanDraw(p,I,"BreathWindow"));check(R.Draw("BreathWindow",p,I,box));equal(S.texts[1][7],"20%")
  equal(S.texts[1][8],10,"critical percentage fits the source's narrow air gauge")
  local first;for _,event in ipairs(S.events)do if event.kind=="fill"then first=event.args end end
  check(first);local initial=first[8];S.events={};S.time=math.pi/10;R.Draw("BreathWindow",p,I,box)
  for _,event in ipairs(S.events)do if event.kind=="fill"then check(event.args[8]<=initial)end end
  p.children[2]=node("Button","CustomAction");equal(R.testProductionCompatible("BreathWindow",p),false)
  p.children[2]=nil;p.fields.DefaultControl="CustomAction";equal(R.testProductionCompatible("BreathWindow",p),false)
  p.fields.DefaultControl=nil;gauge.gaugeEqType=1;equal(R.testProductionCompatible("BreathWindow",p),false)
end)
run("theme bar explicit opacity multiplies artwork and caption once",function()
  local I,index=artFixture();index.templates.G={fields={Background="A",Fill="B"}};index.style.gauge={template="G"}
  local T={};R.StyleTheme(T,I);T.Bar("breath",0,0,100,10,1,0.5,{1,0.2,0.3,1},{alpha=0.4,center="Half"})
  equal(S.draws[1][13],0.4);equal(S.draws[2][13],0.4);equal(S.texts[1][6],0.4)
  equal(I.palette.text[4],1,"shared palette alpha is not mutated")
end)
run("audited casting and aggro graphs accept only verified live value types",function()
  local I,index=fixture()
  local cast=node("Gauge","Gauge");cast.gaugeEqType=7
  local name=node("Label","Casting_SpellName");name.eqType=134
  local p=plan(cast,name);check(R.CanDraw(p,I,"CastingWindow"));check(R.Draw("CastingWindow",p,I,box))
  local gauge=node("Gauge","AggroGauge");gauge.gaugeEqType=149
  local controls={gauge}
  for _,kind in ipairs({302,303,305,307})do local label=node("Label","Value"..kind);label.eqType=kind;controls[#controls+1]=label end
  controls[#controls+1]=node("Label","LiteralPercent");controls[#controls].eqType="";controls[#controls].text="%"
  local aggro=plan(table.unpack(controls));check(R.CanDraw(aggro,I,"AggroMeterWnd"));check(R.Draw("AggroMeterWnd",aggro,I,box))
  controls[2].eqType=999;equal(R.testProductionCompatible("AggroMeterWnd",aggro,I),false)
  name.eqType=305;equal(R.testProductionCompatible("CastingWindow",p,I),false)
  name.eqType=134;p.children[3]=node("Editbox","UnauditedInput");equal(R.testProductionCompatible("CastingWindow",p,I),false)
  p.children[3]=nil;local art=node("StaticAnimation","SpellAtlas");art.art.animation="Grid"
  index.animations.Grid={grid=true};p.children[3]=art;equal(R.testProductionCompatible("CastingWindow",p,I),false)
  check(R.CanDraw(plan(name),I,"CastingWindow"),"authored label-only cast layout still reads its live spell name")
  local percentage=node("Label","Percent");percentage.eqType=305;check(R.CanDraw(plan(percentage),I,"AggroMeterWnd"))
  equal(R.CanDraw(plan(node("Label","Literal")),I,"CastingWindow"),false,"literal-only status cannot replace live data")
end)
run("audited aura list routes removal and reserves Alt right click for the frame menu",function()
  local I=fixture();local p=plan(node("Listbox","AuraList",0,0,180,80));S.rows=1
  S.mouse[1]={["##row:0"]=true};check(R.CanDraw(p,I,"AuraWindow"));check(R.Draw("AuraWindow",p,I,box))
  local calls=actions("windows","ListClick");equal(#calls,1);equal(calls[1][3],"AuraWindow");equal(calls[1][4],"AuraList");equal(calls[1][5],0);equal(calls[1][6],"right")
  S.events={};S.io.alt=true;R.Draw("AuraWindow",p,I,box);equal(#actions("windows","ListClick"),0)
  S.noList=true;local ok,why=R.CanDraw(p,I,"AuraWindow");equal(ok,false);check(why:find("data unavailable",1,true))
  S.noList=false;p.children[1].name="UnknownAuraList";equal(R.testProductionCompatible("AuraWindow",p,I),false)
end)
run("audited respawn keeps selection timer disabled rows and exact button identity",function()
  local I=fixture();local gauge=node("Gauge","TimeGauge");gauge.gaugeEqType=28
  local select=node("Button","SelectButton");local list=node("Listbox","OptionsList",0,25,200,50)
  local p=plan(gauge,list,select);S.rows=1;S.rowDisabled=true;S.click["##row:0"]=true;S.states.SelectButton={enabled=false};S.click["##pack:SelectButton"]=true
  check(R.Draw("RespawnWnd",p,I,box));equal(#actions("windows","ListClick"),0);equal(#actions("windows","ClickChild"),0)
  S.rowDisabled=false;S.states.SelectButton={enabled=true};S.events={};R.Draw("RespawnWnd",p,I,box)
  local a=actions("windows","ClickChild");equal(#a,1);equal(a[1][3],"RespawnWnd");equal(a[1][4],"SelectButton");equal(a[1][5],"left")
  p.children[4]=node("Button","UnknownRespawnButton");equal(R.testProductionCompatible("RespawnWnd",p,I),false)
end)
run("audited label action aliases dispatch only documented phases",function()
  local I=fixture();local gauge=node("Gauge","TimeGauge");gauge.gaugeEqType=28
  local p=plan(gauge,node("Listbox","OptionsList"),node("Label","SelectButton"));S.click["##label:SelectButton"]=true;S.mouse[1]={["##label:SelectButton"]=true}
  check(R.Draw("RespawnWnd",p,I,box));local a=actions("windows","ClickChild");equal(#a,1);equal(a[1][4],"SelectButton");equal(a[1][5],"left")
end)
run("list double-click is registered and a drag cannot also activate a row",function()
  local I=fixture();local p=plan(node("Listbox","List",0,0,200,80));S.rows=1;S.click["##row:0"]=true;S.double=true
  R.Draw("Test",p,I,box);local a=actions("windows","ListClick");equal(#a,2);equal(a[1][6],"left");equal(a[2][6],"double")
  local flags;for _,event in ipairs(S.events)do if event.kind=="selectable" and event.args[1]=="##row:0" then flags=event.args[2]end end
  check(flags&ui.SelectableFlags.AllowDoubleClick~=0)
  S.events={};S.active["##row:0"]=true;S.drag=true;S.pickupMade=true;R.Draw("Test",p,I,box)
  equal(#actions("windows","ListClick"),0);equal(#actions("cursor","PickUp"),1)
end)
run("selected source identity cannot silently borrow an uncompiled parent's index",function()
  serial=serial+1;files={["lib/compiled/index.lua"]={version=2,skin="default",windows={Test="lib/compiled/windows/a.lua"}}}
  parentFiles={["lib/compiled/index.lua"]=files["lib/compiled/index.lua"]}
  local missing=R.New({id="missing-selected"..serial,source="aya-stock",index="lib/compiled/index.lua"})
  equal(next(missing.index.windows),nil);check(R.Diagnostics(missing)[1]:find("does not match the selected interface",1,true))
  files["lib/compiled/index.lua"]={version=2,skin="AYA-STOCK",windows={},images={},animations={},templates={}}
  local own=R.New({id="correct-selected"..serial,source="aya-stock",index="lib/compiled/index.lua"})
  check(own.index.windows.Test,"a verified selected index can still inherit sparse Default maps")
end)
run("invalid atlas crops never wrap arbitrary texture pixels",function()
  local I,index=artFixture();index.animations.Bad={frames={{image="atlas",rect={x=60,y=0,w=8,h=8}}}}
  equal(R.Animation(I,"Bad",box),false);equal(#S.draws,0);check(#R.Diagnostics(I)>0)
  for _,crop in ipairs({{x=-1,y=0,w=8,h=8},{x=0,y=0,w=0,h=8},{x=0,y=0,w=8,h=math.huge}})do
    index.animations.Bad.frames[1].rect=crop;equal(R.Animation(I,"Bad",box),false)
  end
  check(R.Animation(I,"A",box));equal(#S.draws,1,"valid atlas drawing remains usable")
end)
local function textPrompt()
  S.text.Prompt={"Enter a name",true};S.text.Entry={"",true};S.applyText=true
  return plan(node("Label","Prompt"),node("Editbox","Entry",0,25,160,20),node("Button","OK",0,50,70,20),node("Button","Cancel",80,50,70,20))
end
run("text entry focuses each opening and writes text before Enter validation",function()
  local I=fixture();local p=textPrompt();S.minimum=3;S.maximum=5;S.input="xy";S.enter=true
  R.TrackWindow("TextEntryWnd",true,I);check(R.Draw("TextEntryWnd",p,I,box));equal(S.accepted,nil,"backend minimum is not bypassed")
  local focus=0;local setAt,clickAt
  for n,event in ipairs(S.events)do
    if event.kind=="focus"then focus=focus+1 end
    if event.kind=="input"then equal(event.args[2],256);check(event.args[3]&ui.InputTextFlags.EnterReturnsTrue~=0)end
    if event.kind=="action" and event.args[2]=="SetText"then setAt=n end
    if event.kind=="action" and event.args[2]=="ClickChild"then clickAt=n end
  end
  equal(focus,1);check(setAt<clickAt);equal(actions("windows","ClickChild")[1][4],"Entry")
  S.events={};S.input="valid_name";R.TrackWindow("TextEntryWnd",true,I);R.Draw("TextEntryWnd",p,I,box)
  equal(S.accepted,true);equal(S.text.Entry[1],"valid","model owns the request maximum")
  for _,event in ipairs(S.events)do check(event.kind~="focus","focus is not stolen every frame")end
  R.TrackWindow("TextEntryWnd",false,I);R.TrackWindow("TextEntryWnd",true,I);S.events={};S.enter=false;S.input=nil
  R.Draw("TextEntryWnd",p,I,box);focus=0;for _,event in ipairs(S.events)do if event.kind=="focus"then focus=focus+1 end end;equal(focus,1)
end)
run("text entry obeys disabled OK and never dispatches Enter from another model",function()
  local I=fixture();local p=textPrompt();S.minimum=2;S.click["##pack:OK"]=true;S.enter=false
  check(R.Draw("TextEntryWnd",p,I,box));equal(#actions("windows","ClickChild"),0);equal(S.accepted,nil)
  p.children[2].fields.Style_Multiline=true;equal(R.testProductionCompatible("TextEntryWnd",p,I),false)
  p.children[2].fields.Style_Multiline=false;S.text.Entry={"",false};equal(R.CanDraw(p,I,"TextEntryWnd"),false,"a familiar ID without supplied model text is unavailable")
end)
run("a kept entry does not steal focus and a reopened entry gets it",function()
  local I=fixture();local p=textPrompt()
  local previous=ui.GetFrameCount
  ui.GetFrameCount=function()error("visibility stamped a frame")end
  ui.MemoFrame=function()return S.frame end
  ui.IsWindowAppearing=function()return S.appearing end
  local function draw(appearing)
    S.events={};S.appearing=appearing
    R.TrackWindow("TextEntryWnd",true,I);check(R.Draw("TextEntryWnd",p,I,box))
    for _,event in ipairs(S.events)do if event.kind=="focus"then return true end end
    return false
  end
  check(draw(true));S.frame=50;check(not draw(false));S.frame=80;check(draw(true))
  R.TrackWindow("TextEntryWnd",false,I);check(draw(false))
  ui.GetFrameCount,ui.IsWindowAppearing,ui.MemoFrame=previous,nil,nil
end)
run("text entry refocuses after a hidden presenter skips HUD entirely",function()
  local I=fixture();local p=textPrompt()
  local function frame(n)
    S.frame=n;S.events={};R.TrackWindow("TextEntryWnd",true,I);check(R.Draw("TextEntryWnd",p,I,box))
    local focused=0;for _,event in ipairs(S.events)do if event.kind=="focus"then focused=focused+1 end end
    return focused
  end
  equal(frame(10),1);equal(frame(11),0)
  -- The original callback returns before HUD on frames 12 and 13.
  equal(frame(14),1);equal(frame(15),0)
end)
local function confirmation()
  S.text.TextOutput={"<c \"#ffffff\">Question</c>",true}
  S.visibleChildren={Yes_Button=true,No_Button=true,OK_Button=false,Cancel_Button=false}
  return plan(node("STMLbox","TextOutput",0,0,200,60),node("Button","Yes_Button",0,65,60,20),
    node("Button","No_Button",70,65,60,20),node("Button","OK_Button",0,65,60,20),node("Button","Cancel_Button",140,65,60,20))
end
run("confirmation uses backend modes without any implicit Enter acceptance",function()
  local I=fixture();local p=confirmation();S.enter=true
  check(R.Draw("ConfirmationDialogBox",p,I,box));equal(S.answered,nil);equal(#actions("windows","ClickChild"),0)
  S.click["##pack:Yes_Button"]=true;R.Draw("ConfirmationDialogBox",p,I,box);equal(S.answered,true);equal(S.answer,true)
  S.events={};S.answered=nil;S.answer=nil;S.visibleChildren={Yes_Button=false,No_Button=false,OK_Button=true,Cancel_Button=false}
  S.click["##pack:OK_Button"]=true;R.Draw("ConfirmationDialogBox",p,I,box)
  local a=actions("windows","ClickChild");equal(#a,1);equal(a[1][4],"OK_Button");equal(S.answer,false,"OK intentionally uses the backend false answer")
  S.text.TextOutput={"",false};S.events={};equal(R.Draw("ConfirmationDialogBox",p,I,box),false,"expired/closed model cannot remain as a blank source question")
  equal(#actions("windows","ClickChild"),0)
end)
run("confirmation rejects missing mode controls or a visible unsupported Cancel",function()
  local I=fixture();local p=confirmation();S.visibleChildren.Cancel_Button=true
  equal(R.CanDraw(p,I,"ConfirmationDialogBox"),false)
  S.visibleChildren.Cancel_Button=false;p.children[4]=nil;p.children[5]=nil
  equal(R.testProductionCompatible("ConfirmationDialogBox",p,I),false)
end)
run("STML uses the real link-table contract and resets new questions to the top",function()
  local I=fixture();local p=confirmation();S.stmlLink=true;S.scroll=150
  check(R.Draw("ConfirmationDialogBox",p,I,box));equal(S.scroll,0)
  local a=actions("windows","StmlLink")[1];equal(a[3],"ConfirmationDialogBox");equal(a[4],"TextOutput");equal(a[5],27);equal(a[6],"item:123")
  S.stmlView.cum={1,2};S.stmlView.cumKey=13;S.text.TextOutput={"A different question",true};S.scroll=80
  R.Draw("ConfirmationDialogBox",p,I,box);equal(S.scroll,0);equal(S.stmlView.cum,nil)
end)
run("STML draw failures restore child font and clipping before propagating",function()
  local I=fixture();S.stmlError=true
  local ok,why=pcall(R.Draw,"Test",plan(node("STMLbox","Description")),I,box)
  equal(ok,false);check(why:find("synthetic STML draw failure",1,true));equal(S.children,0);equal(S.fonts,0);equal(S.clips,0)
end)
run("narrow STML source rows remove implicit padding and wrap to the real child viewport",function()
  local I=fixture();local p=plan(node("STMLbox","SocketDescription",0,0,90,18))
  S.childAvail={74,18};S.text.SocketDescription={"General: empty",true}
  R.Draw("Test",p,I,box)
  check(S.beginChildZeroPadding,"a source text row must not lose16 pixels to inherited child padding")
  equal(S.stmlArgs[1],74,"wrapping uses content width after actual scrollbars, not the90-pixel source box")
  equal(S.stmlArgs[2],18,"the full source row remains available for a native14-pixel font")
  check(S.stmlArgs[2]>=select(2,ui.CalcTextSize("Wg il")),"one native text line must fit without tiny scrollbars")
  local key=S.stmlArgs[3];S.scroll=37;S.childAvail={58,18};R.Draw("Test",p,I,box)
  equal(S.scroll,37,"resizing preserves the reader's scroll position");check(S.stmlArgs[3]~=key,"width changes invalidate cached line heights")
  key=S.stmlArgs[3];R.Draw("Test",p,I,box);equal(S.stmlArgs[3],key,"stable viewport and font reuse wrapped heights")
  local previous=ui.CalcTextSize;ui.CalcTextSize=function(value)return #value*8,16 end
  R.Draw("Test",p,I,box);check(S.stmlArgs[3]~=key,"actual font metrics invalidate wrapped heights")
  ui.CalcTextSize=previous
end)
run("STML retains a bounded viewport when WindowPadding is unavailable",function()
  local padding=ui.StyleVar.WindowPadding;ui.StyleVar.WindowPadding=nil
  local I=fixture();S.childAvail={46,14};R.Draw("Test",plan(node("STMLbox","Description",0,0,80,30)),I,box)
  equal(S.stmlArgs[1],46);equal(S.stmlArgs[2],14)
  ui.StyleVar.WindowPadding=padding
end)
run("named vertical strategy retains anchor-sized zero-Size gem containers",function()
  local I=fixture({version=2,windows={},images={},animations={},templates={Vertical={type="LayoutVertical",fields={Padding=2,ResizeHorizontal=true,ResizeVertical=true}}}})
  local root=plan();root.fields.Layout="Vertical"
  local tile=node("TileLayoutBox","Gems",0,0,0,0,{AutoStretch=true,Spacing=2,SecondarySpacing=2,HorizontalFirst=true,FirstPieceTemplate=true})
  tile.anchors={leftToLeft=true,rightToLeft=false,topToTop=true,bottomToTop=false,explicit={}}
  tile.children={node("Button","Gem0",0,0,20,10),node("Button","Gem1",0,0,20,10),node("Button","Gem2",0,0,20,10)}
  root.children={tile}
  local at={x=10,y=20,w=100,h=60,s=1}
  local w,h=R.MeasureChildren("Test",root,I,at);equal(w,98);equal(h,58)
  R.DrawChildren("Test",root,I,at)
  local hits={};for _,e in ipairs(S.events)do if e.kind=="hit"then hits[e.args[1]]=e.args end end
  equal(hits["##pack:Gem0"][2],12);equal(hits["##pack:Gem0"][3],22)
  equal(hits["##pack:Gem1"][2],34);equal(hits["##pack:Gem2"][2],56)
  equal(hits["##pack:Gem0"][4],20);equal(hits["##pack:Gem0"][5],10)
  equal(tile.rect.w,0,"source geometry is not rewritten");equal(tile.rect.h,0)
end)
run("named strategies resize requested axes and retain excluded anchored children",function()
  local I=fixture({version=2,windows={},images={},animations={},templates={Horizontal={type="LayoutHorizontal",fields={Padding=2,ResizeHorizontal=false,ResizeVertical=true}}}})
  local root=plan();root.fields={Layout="Horizontal",Spacing=4}
  root.children={node("Button","A",0,0,30,10,{AutoStretchVertical=true}),node("Button","B",0,0,40,20),
    node("Button","OutsideFlow",1,3,8,9,{UseInLayoutHorizontal=false})}
  R.DrawChildren("Test",root,I,{x=10,y=20,w=100,h=60,s=1})
  local hits={};for _,e in ipairs(S.events)do if e.kind=="hit"then hits[e.args[1]]=e.args end end
  equal(hits["##pack:A"][2],12);equal(hits["##pack:A"][3],22);equal(hits["##pack:A"][4],30);equal(hits["##pack:A"][5],56)
  equal(hits["##pack:B"][2],46);equal(hits["##pack:B"][5],20,"fixed child height is retained")
  equal(hits["##pack:OutsideFlow"][2],11);equal(hits["##pack:OutsideFlow"][3],23)
  S.events={};I.index.templates.Horizontal.fields.ResizeVertical=false
  R.DrawChildren("Test",root,I,{x=10,y=20,w=100,h=60,s=1})
  for _,e in ipairs(S.events)do if e.kind=="hit"and e.args[1]=="##pack:A"then equal(e.args[5],10,"disabled resize axis keeps authored height")end end
end)
run("named vertical strategy shares only its remaining span among stretch children",function()
  local I=fixture({version=2,windows={},images={},animations={},templates={Vertical={type="LayoutVertical",fields={Padding=2,ResizeHorizontal=true,ResizeVertical=true}}}})
  local root=plan();root.fields={Layout="Vertical",Spacing=4}
  root.children={node("Button","A",0,0,0,0,{AutoStretch=true}),node("Button","B",0,0,0,0,{AutoStretch=true}),node("Button","Fixed",0,0,30,10)}
  R.DrawChildren("Test",root,I,{x=10,y=20,w=100,h=80,s=1})
  local hits={};for _,e in ipairs(S.events)do if e.kind=="hit"then hits[e.args[1]]=e.args end end
  equal(hits["##pack:A"][5],29);equal(hits["##pack:B"][5],29)
  equal(hits["##pack:A"][4],96);equal(hits["##pack:Fixed"][4],30)
  equal(hits["##pack:B"][3],55);equal(hits["##pack:Fixed"][3],88)
end)
run("source gauge caption offsets retain the enclosing client clip",function()
  local I=fixture();S.text={}
  local g=node("Gauge","OffsetGauge",20,25,90,18,{TextOffsetX=-3,TextOffsetY=-2})
  R.Draw("Test",plan(g),I,box)
  local clip
  for _,e in ipairs(S.events) do
    if e.kind=="clip" and e.args[1]==27 and e.args[2]==43 then clip=e.args;break end
  end
  check(clip,"the logical gauge clip must include the negative caption offset")
  equal(clip[3],120);equal(clip[4],63);equal(clip[5],true,"parent window clipping remains authoritative")
end)
run("source gauges retain authored caption color independently of fill tint",function()
  local I=fixture();local g=node("Gauge","ColoredGauge")
  g.colors.TextColor={0,0,0,1};g.colors.FillTint={0,1,0,1}
  R.Draw("Test",plan(g),I,box)
  equal(#S.texts,1);equal(S.texts[1][3],0);equal(S.texts[1][4],0);equal(S.texts[1][5],0)
  equal(S.texts[1][7],"50%")
end)
run("inherited inventory gestures can select per-cell source artwork without creating input",function()
  local I=artFixture();local T={};R.StyleTheme(T,I)
  local n=node("InvSlot","SourceEar");n.art.background="A";I.sourceSlotNode=n
  T.Icon(10,20,40,1,nil,0,0,1,1,nil,{wellAlpha=1})
  equal(#S.draws,1);equal(S.draws[1][6],0);equal(S.draws[1][8],8/64)
  for _,e in ipairs(S.events)do check(e.kind~="hit" and e.kind~="action","visual scope cannot consume inventory input")end
  I.sourceSlotNode=nil
end)
run("embedded source hotbuttons use their declared canonical bar for actions and drags",function()
  local I=fixture();local old=R.Bindings.HotTarget
  R.Bindings.HotTarget=function(screen,n)equal(screen,"Test");equal(n.name,"Embedded");return "HotButtonWnd9","HB_Button2" end
  S.click["##hot:Embedded"]=true
  local ok,why=pcall(R.Draw,"Test",plan(node("HotButton","Embedded")),I,box)
  R.Bindings.HotTarget=old;check(ok,why)
  local a=actions("hotbars","Click");equal(#a,1);equal(a[1][3],"HotButtonWnd9");equal(a[1][4],"HB_Button2")
  R.Bindings.HotTarget=function()return "HotButtonWnd9","HB_Button2" end
  S.events={};S.click={};S.active["##hot:Embedded"]=true;S.drag=true;S.pickupMade=true
  ok,why=pcall(R.Draw,"Test",plan(node("HotButton","Embedded")),I,box)
  R.Bindings.HotTarget=old;check(ok,why)
  a=actions("cursor","PickUp");equal(#a,1);equal(a[1][3],"HotButtonWnd9");equal(a[1][4],"HB_Button2")
  equal(#actions("hotbars","Click"),0)
end)
run("decorative nested screens paint their own template while clipping masks stay bare",function()
  local I=fixture({version=2,windows={},images={},animations={},templates={Inner={type="WindowDrawTemplate",fields={}}}})
  local previous=R.WindowChrome;local calls={}
  R.WindowChrome=function(n,title,at,owner,opts)
    calls[#calls+1]={node=n,title=title,at=at,owner=owner,opts=opts}
    check(S.clips>0,"nested chrome stays inside the source parent clip")
  end
  local panel=node("Screen","InnerPanel",5,6,80,50,{Style_Border=true,Style_Transparent=false})
  panel.art.drawTemplate="Inner";panel.children={node("Label","Child",0,0,30,12)}
  local mask=node("Screen","GaugeMask",90,0,25,10,{Style_Border=false,Style_Transparent=true})
  mask.art.drawTemplate="Inner";mask.children={node("Gauge","Oversized",0,0,8000,8)}
  local unstyled=node("Screen","LayoutOnly",0,70,30,12,{Style_Border=true})
  R.DrawChildren("Test",plan(panel,mask,unstyled),I,box)
  equal(#calls,1);equal(calls[1].node.name,"InnerPanel");equal(calls[1].node.art.drawTemplate,"Inner")
  equal(calls[1].at.x,15);equal(calls[1].at.y,26);equal(calls[1].opts.close,false)
  equal(mask.rect.w,25);equal(mask.children[1].rect.w,8000,"mask geometry remains authored")
  local unchanged=calls[1].node
  calls={};R.DrawChildren("Test",plan(panel),I,box)
  equal(calls[1].node,unchanged,"nested decoration reuses the same chrome plan")
  S.events={};calls={};panel.fields.Style_Transparent=true
  R.DrawChildren("Test",plan(panel),I,box)
  equal(#calls,1,"transparent background can still have its authored border")
  equal(calls[1].node.fields.Style_Transparent,true);equal(calls[1].node.fields.Style_Border,true)
  R.WindowChrome=previous
end)
run("selected source pages paint once before their children without changing tab actions",function()
  local I=fixture({version=2,windows={},images={},animations={},templates={Inner={type="WindowDrawTemplate",fields={}}}})
  local previous=R.WindowChrome;local count=0
  R.WindowChrome=function()count=count+1 end
  local page=node("Page","Page",0,0,100,80,{Style_Border=true,Style_Transparent=true})
  page.art.drawTemplate="Inner";page.children={node("Label","Child",2,3,30,12)}
  local tab=node("TabBox","Tabs",0,0,100,100);tab.children={page}
  R.DrawChildren("Test",plan(tab),I,box);equal(count,1)
  count=0;R.DrawChildren("Test",page,I,box);equal(count,1)
  equal(#actions("windows","SetTabPage"),0,"painting never selects a page")
  R.WindowChrome=previous
end)
run("opaque nested window backgrounds underlay target siblings and paint only once",function()
  local I=fixture({version=2,windows={},images={},animations={},templates={Inner={type="WindowDrawTemplate",fields={Background="opaque.tga"}}}})
  local prior=R.WindowChrome;local painted=0;local textCount
  R.WindowChrome=function()painted=painted+1;textCount=#S.texts;record("nested-background")end
  local label=node("Label","TargetName",3,0,108,14);label.text="Guard Bob"
  local container=node("Screen","BuffWindow",0,0,0,0,{Style_Border=false,Style_Titlebar=false,Style_Transparent=false})
  container.art.drawTemplate="Inner"
  container.anchors={rightToLeft=false,bottomToTop=false,explicit={left=true,top=true,right=true,bottom=true}}
  container.children={node("Button","Buff0",0,30,24,24)}
  R.DrawChildren("Test",plan(label,container),I,box)
  equal(painted,1,"the source background is retained without a second foreground repaint")
  equal(textCount,0,"the opaque background is painted before preceding source labels")
  local found=false;for _,t in ipairs(S.texts)do if t[7]=="Guard Bob"then found=true end end
  check(found,"target label retains its authored text")
  local hits={};for _,e in ipairs(S.events)do if e.kind=="hit"then hits[#hits+1]=e.args[1]end end
  equal(hits[1],"##pack:Buff0","container inputs and children retain their source order")
  R.WindowChrome=prior
end)
run("nested chrome underlay failures restore clipping and leave source geometry unchanged",function()
  local I=fixture({version=2,windows={},images={},animations={},templates={Inner={type="WindowDrawTemplate",fields={}}}})
  local prior=R.WindowChrome;local p=node("Screen","Panel",4,5,60,20,{Style_Border=true})
  p.art.drawTemplate="Inner";R.WindowChrome=function()error("synthetic chrome failure")end
  local ok,why=pcall(R.DrawChildren,"Test",plan(p),I,box)
  R.WindowChrome=prior
  equal(ok,false);check(tostring(why):find("synthetic chrome failure",1,true)~=nil)
  equal(S.clips,0);equal(p.rect.x,4);equal(p.paintedChromeNode,nil,"paint bookkeeping stays on ephemeral rectangles")
  R.DrawChildren("Test",plan(p),I,box)
end)
run("presenter coverage uses anchored geometry and parent clips without drawing or actions",function()
  local I=fixture();local anchored=node("SpellGem","Anchored",0,0,0,0)
  anchored.anchors={leftToLeft=true,topToTop=true,rightToLeft=false,bottomToTop=false,
    explicit={left=true,top=true,right=true,bottom=true}}
  local panel=node("Screen","Clip",50,0,20,20)
  panel.children={node("Button","Outside",30,0,10,10),node("Gauge","Long",15,0,8000,8)}
  local root=plan(anchored,node("Button","Zero",0,0,0,0),node("Button","Hidden"),panel)
  local seen={};R.VisitChildren("Test",root,I,{x=0,y=0,w=100,h=80,s=1},function(n,r,v)seen[n.name]={r,v}end)
  equal(seen.Anchored[1].w,100);equal(seen.Anchored[1].h,80)
  equal(seen.Zero,nil);equal(seen.Hidden,nil);equal(seen.Outside,nil)
  equal(seen.Long[1].w,8000);equal(seen.Long[2].w,5,"intrinsic width cannot escape its clipping parent")
  equal(#S.draws,0);equal(#S.texts,0)
  for _,e in ipairs(S.events)do check(e.kind~="hit"and e.kind~="action","coverage traversal is read only")end
end)
run("empty paint suppression preserves flow membership and restores the draw scope",function()
  local I=fixture();local flow=node("TileLayoutBox","Tile",0,0,100,36,{HorizontalFirst=true})
  local first=node("Label","First",0,0,40,14)
  local last=node("Label","Last",0,0,40,14)
  flow.children={first,last}
  local p=plan(flow);R.RetainLayout(p)
  local position
  R.VisitChildren("Test",p,I,box,function(n,r)if n==last then position=r.x end end)
  R.Draw("Test",p,I,box,nil,function(_,n)return n==first end)
  equal(#S.texts,1);equal(S.texts[1][1],position);equal(S.texts[1][7],"Last")
  local ok,why=pcall(R.Draw,"Test",p,I,box,nil,function(_,n)
    if n==last then error("filter failure")end
  end)
  equal(ok,false);check(why:find("filter failure",1,true));equal(S.clips,0)
  S.texts={};R.Draw("Test",p,I,box)
  equal(#S.texts,2,"a later draw owns its own filter")
end)
run("node-only coverage matches the full clipped traversal in fixed and flowed groups",function()
  local I=fixture();local at={x=30,y=50,w=70,h=34,s=1}
  local fixed=node("Screen","Fixed",0,0,50,30)
  local tile=node("TileLayoutBox","Flow",30,0,40,28,{HorizontalFirst=true,Spacing=0,SecondarySpacing=0})
  fixed.children={node("Button","Pinned",0,0,25,14),node("Button","Overhang",40,4,20,10),
    node("Button","Clipped",50,0,20,10),node("Button","Hidden",1,1,20,10)}
  tile.children={node("Button","FlowA",0,0,20,14),node("Button","FlowB",0,0,20,14),node("Button","FlowC",0,0,20,14)}
  local p=plan(fixed,tile);R.RetainLayout(p)
  local only={[fixed]=true,[tile]=true,[fixed.children[2]]=true,[fixed.children[3]]=true,
    [fixed.children[4]]=true,[tile.children[3]]=true}
  local full,compact={},{}
  R.VisitChildren("Test",p,I,at,function(n)full[#full+1]=n.name end,{nodes=only})
  R.VisitChildren("Test",p,I,at,function(n,absolute,clip)
    equal(absolute,nil);equal(clip,nil);compact[#compact+1]=n.name
  end,{nodes=only,nodesOnly=true})
  equal(table.concat(compact,","),table.concat(full,","))
  equal(table.concat(compact,","),"Fixed,Overhang,Flow,FlowC")
  R.VisitChildren("Test",fixed,I,at,function()error("zero-width coverage must be empty")end,
    {clip={x=35,y=50,w=0,h=34,s=1},nodesOnly=true})
end)
run("presenter coverage may include reachable inactive pages without changing selected tabs",function()
  local I=fixture();local a=node("Page","PageA");a.children={node("Button","SlotA",0,0,20,12)}
  local b=node("Page","PageB");b.children={node("Button","SlotB",0,0,20,12)}
  local tabs=node("TabBox","Tabs",0,0,80,60);tabs.children={a,b}
  local root=plan(tabs);local selected={}
  R.VisitChildren("Test",root,I,box,function(n)selected[n.name]=true end)
  check(selected.SlotA);equal(selected.SlotB,nil)
  local all={};R.VisitChildren("Test",root,I,box,function(n)all[n.name]=true end,{allPages=true})
  check(all.SlotA and all.SlotB);equal(#actions("windows","SetTabPage"),0);equal(#S.draws,0)
end)
run("scroll content coverage preserves authored geometry and nested clipping",function()
  local I=fixture();local below=node("Gauge","Below",10,140,0,20)
  below.anchors={leftToLeft=true,rightToLeft=false,topToTop=true,bottomToTop=true,
    left=10,right=5,top=140,bottom=160,explicit={left=true,right=true,top=true,bottom=true}}
  local panel=node("Screen","Panel",0,180,100,20)
  panel.children={node("Gauge","NestedClipped",0,30,80,15)}
  local root=plan(below,panel);local client={x=0,y=0,w=100,h=80,s=1}
  local seen={};R.VisitChildren("Test",root,I,client,function(n)seen[n.name]=true end)
  equal(seen.Below,nil)
  seen={};R.VisitChildren("Test",root,I,client,function(n,r)seen[n.name]=r end,
    {clip={x=0,y=0,w=100,h=400,s=1}})
  equal(seen.Below.w,85,"virtual clipping cannot stretch the source geometry box")
  equal(seen.Below.y,140);equal(seen.NestedClipped,nil,"fixed nested panels still clip their descendants")
  equal(#S.draws,0);equal(#S.texts,0)
end)
run("noninteger scaled exact-fit tiles keep five pieces per row or column",function()
  local scale=1.5*((720-12*1.5)/(550*1.5))
  for _,horizontal in ipairs{true,false}do
    local I=fixture();local tile=node("TileLayoutBox","ExactFit",0,0,200,200,
      {HorizontalFirst=horizontal,Spacing=0,SecondarySpacing=0})
    for n=1,6 do tile.children[n]=node("Button","Piece"..n,0,0,40,40)end
    -- Resolve a 200-design-pixel region against the far edge of a larger
    -- parent, just like a right/bottom anchored inventory tile. Subtraction
    -- introduces a different rounding path than multiplying each 40px piece.
    tile.rect.w,tile.rect.h=horizontal and 200 or 120,horizontal and 120 or 200
    tile.anchors=horizontal and{leftToLeft=false,left=200,rightToLeft=false,right=0,explicit={left=true,right=true}}
      or{topToTop=false,top=200,bottomToTop=false,bottom=0,explicit={top=true,bottom=true}}
    local at=R.Geometry(tile,{x=0,y=0,w=520*scale,h=520*scale,s=scale})
    S.events={};R.DrawChildren("Test",tile,I,at)
    local hits={};for _,e in ipairs(S.events)do if e.kind=="hit"then hits[e.args[1]]=e.args end end
    local axis=horizontal and 3 or 2
    local start=horizontal and at.y or at.x
    equal(hits["##pack:Piece5"][axis],start,"the fifth piece exactly fits the first span")
    equal(hits["##pack:Piece6"][axis],start+40*scale,"the sixth piece starts the next span")
    local seen={};R.VisitChildren("Test",tile,I,at,function(n,r)seen[n.name]=r end)
    equal(horizontal and seen.Piece5.y or seen.Piece5.x,start)
    equal(horizontal and seen.Piece6.y or seen.Piece6.x,start+40*scale,"paint and coverage share the exact-fit decision")
    -- A real subpixel deficit is much larger than the arithmetic error bound.
    if horizontal then at.w=at.w-0.0000001 else at.h=at.h-0.0000001 end
    seen={};R.VisitChildren("Test",tile,I,at,function(n,r)seen[n.name]=r end)
    equal(horizontal and seen.Piece5.y or seen.Piece5.x,start+40*scale,"genuine overflow still wraps")
  end
end)
run("verified shared artwork is used only when its selected original is missing",function()
  for _,entry in ipairs({
    {"uifiles/qqcustom-stock/CS_Buttons.bmp","uifiles/qqui-stock/CS_Buttons.bmp",256,256,4,4,124,20},
    {"uifiles/qqui-stock/Buff_Background.tga","uifiles/DuxaUI-stock/Buff_Background.tga",64,128,1,1,24,124},
  })do
    local original,shared,w,h=table.unpack(entry)
    local I=fixture({version=2,windows={},images={Sheet={path=original}},animations={Shared={frames={{image="Sheet",rect={x=entry[5],y=entry[6],w=entry[7],h=entry[8]}}}}}})
    S.assetInfo={[original]=false,[shared]={"shared",w,h}};S.draws={}
    check(R.Animation(I,"Shared",box));equal(S.draws[1][1],"shared");equal(S.draws[1][6],entry[5]/w)
    local reported=false;for _,message in ipairs(R.Diagnostics(I))do if message:find("compatible shared artwork",1,true)then reported=true end end
    check(reported,"fallback provenance remains explicit")
    S.frame=S.frame+1;S.assetInfo[original]={"original",w,h};S.events={};S.draws={}
    check(R.Animation(I,"Shared",box));equal(S.draws[1][1],"original")
    for _,event in ipairs(S.events)do if event.kind=="asset"then equal(event.args[1],original,"recovered originals take precedence")end end
  end
end)
run("shared artwork with incompatible dimensions never substitutes a sheet",function()
  local original,shared="uifiles/qqcustom-stock/CS_Buttons.bmp","uifiles/qqui-stock/CS_Buttons.bmp"
  local I=fixture({version=2,windows={},images={Sheet={path=original}}})
  S.assetInfo={[original]=false,[shared]={"wrong",512,256}}
  equal(R.Animation(I,"Sheet",box),false);equal(#S.draws,0)
end)
run("ambiguous same-name source atlases keep their diagnosed themed fallback",function()
  local original="uifiles/Graphite-stock/window_pieces21.tga"
  local I=fixture({version=2,windows={},images={Sheet={path=original}}});S.assetInfo={[original]=false}
  equal(R.Animation(I,"Sheet",box),false)
  local calls=0;for _,event in ipairs(S.events)do if event.kind=="asset"then calls=calls+1;equal(event.args[1],original)end end
  equal(calls,1);equal(#S.draws,0)
end)
run("packaged layouts load selected code and the approved default base",function()
  S.bundled=true
  local own="lib/layouts/windows/00112233445566778899aabb.lua"
  local base="lib/layouts/windows/01112233445566778899aabb.lua"
  local selected,shared=plan(),plan()
  files={["lib/layouts/index.lua"]={version=2,storage="buckets-v1",windows={Selected=own}},
    ["lib/layouts/buckets/00.lua"]={[own]=selected}}
  parentFiles={["lib/layouts/index.lua"]={version=2,storage="buckets-v1",windows={Inherited=base}},
    ["lib/layouts/buckets/01.lua"]={[base]=shared}}
  local I=R.New({id="packaged",index="lib/layouts/index.lua"})
  equal(R.Resolve("Selected",I),selected);equal(R.Resolve("Inherited",I),shared)
  local baseIndex,baseBucket=false,false
  for _,event in ipairs(S.events)do
    check(event.kind~="data","the bundled loader does not inspect external data")
    if event.kind=="base" then
      baseIndex=baseIndex or event.args[1]=="lib/layouts/index.lua"
      baseBucket=baseBucket or event.args[1]=="lib/layouts/buckets/01.lua"
    end
  end
  check(baseIndex and baseBucket,"both inherited index and bucket use the approved base")
end)
run("bundled artwork takes precedence and is looked up once per frame",function()
  local atlas="assets/"..string.rep("a",64)..".png"
  local original="uifiles/test/atlas.tga"
  local I=fixture({version=2,windows={},images={Sheet={path=original,interface_path=atlas}}})
  S.interfaceImages={[atlas]={"bundled",64,32}}
  check(R.Animation(I,"Sheet",box));check(R.Animation(I,"Sheet",box))
  equal(S.draws[1][1],"bundled");equal(S.draws[2][1],"bundled")
  local calls=0
  for _,event in ipairs(S.events)do
    check(event.kind~="asset","available bundled artwork needs no game-file lookup")
    if event.kind=="interfaceAsset"then calls=calls+1;equal(event.args[1],atlas)end
  end
  equal(calls,1)
  S.frame=S.frame+1;S.interfaceImages={};S.assetInfo={[original]={"game",64,32}};S.draws={}
  check(R.Animation(I,"Sheet",box));equal(S.draws[1][1],"game","missing bundled art retains game fallback")
end)
run("content-addressed artwork reacquires a live handle and falls back on misses",function()
  local atlas="assets/"..string.rep("b",64)..".png"
  local I=fixture({version=2,windows={},images={Sheet={interface_path=atlas,path="uifiles/test/original.tga"}}})
  local reads,handle=0,"first-resident"
  api.assets.InterfaceImageByHash=function(path)
    equal(path,atlas);reads=reads+1
    if handle then return handle,64,32 end
  end
  check(R.Animation(I,"Sheet",box));check(R.Animation(I,"Sheet",box));equal(reads,1)
  equal(S.draws[2][1],"first-resident")
  S.frame=S.frame+1;handle="reloaded"
  check(R.Animation(I,"Sheet",box));equal(S.draws[3][1],"reloaded");equal(reads,2)
  S.frame=S.frame+1;handle=nil;S.interfaceImages={[atlas]={"edited",64,32}}
  check(R.Animation(I,"Sheet",box));equal(S.draws[4][1],"edited");equal(reads,3)
  api.assets.InterfaceImageByHash=nil
end)
run("HUD artwork pages reacquire the correct texture and crop when a lease changes",function()
  local sheet="assets/"..string.rep("1",64)..".png"
  local page="assets/"..string.rep("2",64)..".png"
  local index={skin="test",version=2,portable=1,windows={},images={Atlas={interface_path=sheet}},
    animations={Icon={frames={{image="Atlas",rect={x=1,y=2,w=5,h=4}}}}}}
  local definition={skin="test",path=page,w=20,h=16,cells={[sheet]={2,3,8,8}}}
  files={["lib/layouts/index.lua"]=index,["lib/layouts/hud-page.lua"]=definition};parentFiles={}
  local function fresh(id)return R.New({id=id,source="test",index="lib/layouts/index.lua"})end
  local I=fresh("test-hud-page")
  S.interfaceImages={[sheet]={"original",8,8},[page]={"packed",20,16}}
  local function sample(instance,handle,u,v,r,b)
    check(R.Animation(instance,"Icon",box))
    local q=S.draws[#S.draws];equal(q[1],handle);equal(q[6],u);equal(q[7],v);equal(q[8],r);equal(q[9],b)
  end
  sample(I,"packed",3/20,5/16,8/20,9/16)
  S.frame=S.frame+1;S.interfaceImages[page]={"wrong dimensions",19,16}
  sample(I,"original",1/8,2/8,6/8,6/8)
  S.frame=S.frame+1;S.interfaceImages[page]={"new handle",20,16}
  sample(I,"new handle",3/20,5/16,8/20,9/16)
  api.assets.InterfaceImageByHash=function(path)equal(path,sheet);return "by hash",8,8 end
  sample(fresh("test-hud-hash"),"by hash",1/8,2/8,6/8,6/8)
  api.assets.InterfaceImageByHash=nil
  definition.cells[sheet][1]=15
  sample(fresh("test-invalid-page"),"original",1/8,2/8,6/8,6/8)
end)
run("packaged frame instructions keep tint animation and texture live",function()
  S.bundled=true
  local atlas="assets/"..string.rep("c",64)..".png"
  files={["lib/layouts/index.lua"]={version=2,portable=1,windows={},images={Atlas={interface_path=atlas}},
    animations={
      Edge={frames={{image="Atlas",rect={x=0,y=0,w=8,h=8}}}},
      Center={cycle=true,frames={
        {image="Atlas",rect={x=8,y=0,w=8,h=8},duration=100},
        {image="Atlas",rect={x=16,y=0,w=8,h=8},duration=100},
      }},
    },
    templates={Border={fields={Left="Edge",Middle="Center",Right="Edge"}}},
  }}
  parentFiles={}
  local I=R.New({id="retained-frame",index="lib/layouts/index.lua"})
  S.interfaceImages={[atlas]={"first",64,32}}
  S.time=0.05
  check(R.Frame(I,"Border",box));equal(#S.draws,3)
  equal(S.draws[2][1],"first");equal(S.draws[2][6],8/64)
  local geometry=I.frameInstructions.Border[1].quads
  check(geometry.contained)
  for _,event in ipairs(S.events)do check(event.kind~="clip","a contained frame keeps its parent clip")end
  local previousDraws=S.draws
  S.frame=S.frame+1;S.time=0.15;S.draws={}
  S.interfaceImages[atlas]={"replacement",128,32}
  local moved={x=box.x+20,y=box.y-15,w=box.w,h=box.h,s=1}
  check(R.Frame(I,"Border",moved,{0.25,0.5,0.75,0.5}));equal(#S.draws,3)
  equal(S.draws[2][1],"replacement");equal(S.draws[2][6],16/128);equal(S.draws[2][10],0.25)
  equal(#I.frameInstructions.Border,1,"moving a frame reuses its relative geometry")
  equal(I.frameInstructions.Border[1].quads,geometry)
  for n,draw in ipairs(S.draws) do
    equal(draw[2],previousDraws[n][2]+20);equal(draw[3],previousDraws[n][3]-15)
    equal(draw[4],previousDraws[n][4]+20);equal(draw[5],previousDraws[n][5]-15)
  end
  moved.w=moved.w+14
  S.draws={}
  check(R.Frame(I,"Border",moved,nil,1,true));equal(#S.draws,2)
  equal(S.draws[1][2],moved.x);equal(S.draws[2][4],moved.x+moved.w)
  equal(#I.frameInstructions.Border,2,"resizing and changing edges do invalidate geometry")
  S.events={};S.draws={}
  check(R.Frame(I,"Border",{x=0,y=0,w=6,h=12,s=1}))
  equal(#S.draws,2);equal(S.events[1].kind,"clip","oversized corners need a local scissor")
  equal(S.events[1].args[3],6)
  S.frame=S.frame+1;S.interfaceImages={};S.draws={}
  equal(R.Frame(I,"Border",moved),false,"missing atlas must not reuse the previous lease")
  equal(#S.draws,0)
end)
run("compiled frames renew sparse leases, invalidate UVs and keep optional hosts working",function()
  S.bundled=true
  local atlas={path="uifiles/test/frame.tga"}
  local fill={path="uifiles/test/fill.tga"}
  files={["lib/layouts/index.lua"]={version=2,portable=1,windows={},images={Edge=atlas,Fill=fill},
    animations={
      Cap={frames={{image="Edge",rect={x=4,y=0,w=8,h=8}}}},
      Tile={cycle=true,frames={
        {image="Fill",rect={x=8,y=0,w=8,h=8},duration=100},
        {image="Fill",rect={x=16,y=0,w=8,h=8},duration=100},
      }},
    },templates={Bar={fields={Left="Cap",Middle="Tile",Right="Cap"}}}}}
  parentFiles={}
  local I=R.New({id="compiled-draw-list",index="lib/layouts/index.lua"})
  local count,submits,last,leases,place=0,0
  ui.CompileImageLayout=function(records)
    count=count+1
    equal(#records,3)
    for _,rec in ipairs(records)do equal(#rec,8)end
    return records
  end
  ui.DrawImageLayout=function(layout,textures,x,y,r,g,b,a)
    submits=submits+1
    if leases then equal(leases,textures,"reuse the texture vector")end
    leases,last,place=textures,layout,{x,y,r,g,b,a}
    return true
  end
  local function frame(at,cap,tile,w)
    S.time=at;S.frame=S.frame+1
    S.assetInfo={[atlas.path]=cap and {cap,w or 64,32} or false,[fill.path]=tile and {tile,64,32} or false}
    return R.Frame(I,"Bar",{x=10+S.frame,y=30,w=96,h=24,s=1},{.1,.2,.3,.4})
  end
  check(frame(.05,"cap1","tile1"));equal(count,1);equal(submits,1);equal(#S.draws,0)
  equal(last[1][1],0);equal(last[1][3],8);equal(last[2][1],8);equal(last[2][3],88)
  equal(last[3][3],96);equal(last[3][4],24);equal(last[2][5],8/64)
  equal(leases[1],"cap1");equal(leases[2],"tile1");equal(leases[3],"cap1")
  check(frame(.08,"cap2","tile2"));equal(count,1);equal(submits,2)
  equal(leases[1],"cap2");equal(leases[2],"tile2");equal(place[1],10+S.frame);equal(place[6],.4)
  check(frame(.09,"cap3",nil));equal(leases[2],nil);equal(leases[3],"cap3");equal(count,1)
  check(frame(.15,nil,"tile4"));equal(leases[1],nil);equal(leases[3],nil);equal(count,2)
  equal(last[2][5],16/64)
  check(frame(.16,"cap5","tile5"));equal(count,3);equal(last[1][5],4/64)
  check(frame(.17,"cap6","tile6",128));equal(count,4);equal(last[1][5],4/128)
  check(not frame(.18,nil,nil));equal(submits,6);equal(#S.draws,0)
  ui.CompileImageLayout=function()return nil end
  check(frame(.19,"cap7","tile7"));equal(#S.draws,3);equal(submits,6)
  ui.CompileImageLayout=nil
  check(frame(.19,"cap8","tile8"));equal(#S.draws,6);equal(submits,6)
  ui.DrawImageLayout=nil
end)
run("older UI APIs keep game artwork without an InterfaceImage method",function()
  local method=rawget(api.assets,"InterfaceImage");rawset(api.assets,"InterfaceImage",nil)
  local ok,why=xpcall(function()
    local atlas="assets/"..string.rep("b",64)..".png"
    local I=fixture({version=2,windows={},images={Sheet={path="uifiles/test/atlas.tga",interface_path=atlas}}})
    check(R.Animation(I,"Sheet",box));equal(S.draws[1][1],"tex:uifiles/test/atlas.tga")
  end,debug.traceback)
  rawset(api.assets,"InterfaceImage",method);assert(ok,why)
end)
run("compiled sprite crops follow current atlas dimensions and recovery",function()
  local I=fixture({version=2,portable=1,images={Sheet={path="uifiles/test/skin.tga"}},
    animations={Edge={frames={{image="Sheet",rect={x=16,y=4,w=16,h=12}}}}}})
  local path="uifiles/test/skin.tga"
  for _,size in ipairs({64,16,32,64})do
    S.frame=S.frame+1;S.draws={};S.assetInfo={[path]={"frame"..S.frame,size,size}}
    equal(R.Animation(I,"Edge",box),size>=32)
    if size>=32 then
      equal(S.draws[1][1],"frame"..S.frame);equal(S.draws[1][6],16/size);equal(S.draws[1][9],16/size)
    else equal(#S.draws,0) end
  end
end)
print(string.format("Lua renderer: %d cases, %d assertions passed",passed,assertions))
