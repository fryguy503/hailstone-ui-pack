-- Only unsaved default positions come from source plans. hud.Window applies
-- the player's saved hud.pos before asking this solver for a starting place.
local context=dofile("lib/pack_context.lua")
if context.importingHud then return context.deferredHudLibrary("lib/layout.lua") end
local base=hs.UI.interfaces.LoadBase("lib/layout.lua")
if base._sourceContext==context then return base end
local solve=base.Solve
base._sourceContext=context
local hud={PlayerWindow=1,TargetWindow=2,GroupWindow=3,ExtendedTargetWnd=4,CastSpellWnd=5,
  BuffWindow=20,ShortDurationBuffWindow=21,CompassWindow=22,TargetOfTargetWindow=23,BreathWindow=24}
local function priority(screen)
  if hud[screen] then return hud[screen] end
  if screen=="HotButtonWnd" then return 6 end
  local hot=tonumber(screen:match("^HotButtonWnd(%d+)$"));if hot then return 6+hot/20 end
  local chat=tonumber(screen:match("^Chat(%d+)$"));if chat then return 30+chat/100 end
end
local function overlap(a,b)
  return math.max(0,math.min(a.x+a.w,b.x+b.w)-math.max(a.x,b.x))
    *math.max(0,math.min(a.y+a.h,b.y+b.h)-math.max(a.y,b.y))
end
local function coordinate(values,seen,value)
  if seen[value] then return end
  seen[value]=true
  values[#values+1]=value
end
local function place(W,H,gap,at,placed)
  local area=0
  for _,other in ipairs(placed) do area=area+overlap(at,other) end
  if area==0 then return end

  local w,h=at.w,at.h
  local limitX,limitY=math.max(0,W-w),math.max(0,H-h)
  local xs,ys,seenX,seenY={},{},{},{}
  coordinate(xs,seenX,at.x)
  coordinate(xs,seenX,0)
  coordinate(xs,seenX,limitX)
  coordinate(ys,seenY,at.y)
  coordinate(ys,seenY,0)
  coordinate(ys,seenY,limitY)
  for _,other in ipairs(placed) do
    coordinate(xs,seenX,math.max(0,math.min(other.x+other.w+gap,limitX)))
    coordinate(xs,seenX,math.max(0,math.min(other.x-w-gap,limitX)))
    coordinate(ys,seenY,math.max(0,math.min(other.y+other.h+gap,limitY)))
    coordinate(ys,seenY,math.max(0,math.min(other.y-h-gap,limitY)))
  end

  -- Preserve each axis's original first appearance and the obstacle sum order:
  -- equal area and distance keep the first candidate in source order.
  local bestX,bestY,distance=at.x,at.y,0
  local obstacles,widths={},{}
  for _,x in ipairs(xs) do
    local right,dx2,count=x+w,(x-at.x)^2,0
    if area>0 or dx2<distance then
      for _,other in ipairs(placed) do
        local width=math.min(right,other.x+other.w)-math.max(x,other.x)
        if width>0 then
          count=count+1
          obstacles[count],widths[count]=other,width
        end
      end
      for _,y in ipairs(ys) do
        local d=dx2+(y-at.y)^2
        if area>0 or d<distance then
          local covered,bottom=0,y+h
          for i=1,count do
            local other=obstacles[i]
            local height=math.min(bottom,other.y+other.h)-math.max(y,other.y)
            if height>0 then
              covered=covered+widths[i]*height
              if covered>area then break end
            end
          end
          if covered<area or covered==area and d<distance then
            bestX,bestY,area,distance=x,y,covered,d
          end
        end
      end
    end
  end
  at.x,at.y=bestX,bestY
end
base.Solve=function(W,H,s,frames)
  local result=solve(W,H,s,frames)
  local pending,placed={},{}
  for screen,frame in pairs(frames) do
    local plan=context.renderer.Resolve(screen,context.instance)
    local source=plan and plan.rect
    if source then
      local x,y=(tonumber(source.x) or 0)*s,(tonumber(source.y) or 0)*s
      local offset=tonumber(screen:match("^Chat(%d+)$") or screen:match("^ItemDisplayWindow#(%d+)$"))
      if offset and offset>1 then x=x+(offset-1)*20*s;y=y+(offset-1)*20*s end
      local at={x=math.max(0,math.min(x,math.max(0,W-frame.w))),
        y=math.max(0,math.min(y,math.max(0,H-frame.h))),w=frame.w,h=frame.h}
      result[screen]=at
      local order=priority(screen)
      if order then
        local saved=ui.GetSetting("hud.pos."..screen)
        local sx,sy=(saved or ""):match("^(-?[%d.]+),(-?[%d.]+)$")
        if sx and sy then
          placed[#placed+1]={x=math.max(0,math.min(tonumber(sx),math.max(0,W-frame.w))),
            y=math.max(0,math.min(tonumber(sy),math.max(0,H-frame.h))),w=frame.w,h=frame.h}
        else pending[#pending+1]={screen=screen,rect=at,order=order} end
      end
    end
  end
  -- Source coordinates are a preference, not permission to cover another HUD
  -- frame. Dialogs and transient overlays keep their own layering. Saved moves
  -- remain authoritative; only unsaved defaults are packed around them.
  for screen,frame in pairs(frames) do
    if screen=="Minimap" or screen=="Menu" then
      local at=result[screen]
      if at then placed[#placed+1]={x=at.x,y=at.y,w=frame.w,h=frame.h} end
    end
  end
  table.sort(pending,function(a,b)
    if a.order~=b.order then return a.order<b.order end
    return a.screen<b.screen
  end)
  local gap=6*s
  for _,entry in ipairs(pending) do
    local at=entry.rect
    place(W,H,gap,at,placed)
    placed[#placed+1]=at
  end
  return result
end
return base
