-- Modern exposes its Extended Target window as a library. Keep its
-- registration, visibility, frame management and menus while the pack
-- supplies the rows and their geometry.
local ok,xtarget=pcall(hs.UI.interfaces.LoadBase,"lib/xtarget.lua")
if not ok or type(xtarget)~="table" or type(xtarget.window)~="function" then
  return hs.UI.interfaces.LoadBase("extendedtarget.lua")
end
local status=dofile("lib/pack_status_presenters.lua")
ui.window("Extended Target",function()
  status.StockExtendedWindow(xtarget.window)
end)
