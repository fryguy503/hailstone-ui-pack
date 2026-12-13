-- One mutable presentation context per Lua environment. Plugin globals are
-- inherited through views, so rawget prevents borrowing the pack's caches.
local owned = rawget(_G, "hailstone_skin_context")
if owned then return owned end
-- A plugin's globals sit over the selected pack. Its own HUD callbacks
-- can supply extension rows and buttons for otherwise familiar windows.
local privateOwner = _G.hailstone_skin_context ~= nil
local API = hs.UI
assert(API and API.Supports("interfaces", "LoadBase"),
  "This UI needs a client with the modular interface base-import service")
local renderer = dofile("lib/pack_renderer.lua")
local profile = dofile("lib/pack_profile.lua")
local context = {renderer = renderer, profile = profile, instance = renderer.New(profile), paths = {},
  privateOwner = privateOwner}
-- Each inherited HUD imports private style and layout libraries. A HUD that
-- never opens needs neither. Resolve on first use and retain that caller's
-- original library, including its own Push/Pop stack and layout settings.
function context.deferredHudLibrary(path)
  local proxy={}
  local function resolve()
    local previous=context.importingHud
    context.importingHud=false
    local ok,library=pcall(dofile,path)
    context.importingHud=previous
    if not ok then error(library,0) end
    setmetatable(proxy,{__index=library,__newindex=library,__pairs=function()return pairs(library)end})
    return library
  end
  return setmetatable(proxy,{
    __index=function(_,key)return resolve()[key]end,
    __newindex=function(_,key,value)resolve()[key]=value end,
    __pairs=function()return pairs(resolve())end,
  })
end
rawset(_G, "hailstone_skin_context", context)
return context
