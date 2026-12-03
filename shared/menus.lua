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
return table.unpack(imported,2,imported.n)
