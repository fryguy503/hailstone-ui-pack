-- Restore separate source status windows whose values the base UI aggregates.
local context = dofile("lib/pack_context.lua")
local API, R, instance = hs.UI, context.renderer, context.instance
local hud = dofile("lib/hud.lua")
local up = rawget(ui,"WindowUp")
local entries = {
  {screen="CastingWindow", title="Casting", closable=false,owner="PlayerWindow"},
  {screen="AggroMeterWnd", title="Aggro", closable=true,owner="TargetWindow"},
}
for _,entry in ipairs(entries) do
  entry.options = {closable=entry.closable,sourceOnly=true,size=function() return 260,72 end}
  entry.ownerId="###modern."..entry.owner
end
local function inherited(entry)
  -- A detached Cast and the source casting bar share an ImGui identity.
  -- Only an actual Begin earlier this frame (including replay) owns it.
  if up and entry.screen=="CastingWindow" and up("###modern.CastingWindow",0) then return true end
  return context.paths[entry.owner]=="modern" and (not up or up(entry.ownerId))
end
local function emptyBody() end
ui.window("Skin status windows", function()
  local presenter=rawget(_G,"hailstone_skin_presenters")
  if presenter and presenter.Frame then presenter.Frame() end
  if not API.session.InGame() then return end
  for _,entry in ipairs(entries) do
    if API.windows.Shown(entry.screen) and not inherited(entry) then
      local plan = R.Resolve(entry.screen,instance)
      if plan and R.CanDraw(plan,instance,entry.screen) then
        hud.Window(entry.screen,entry.title,entry.options,emptyBody)
      end
    end
  end
end)
