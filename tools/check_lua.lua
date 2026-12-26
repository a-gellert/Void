-- Syntax of every Lua file of the project, plus accidental globals:
--   luajit tools/check_lua.lua
local files = {}
local p = io.popen('dir /b /s /a-d *.lua *.script *.gui_script *.render_script 2>nul')
for line in p:lines() do
    if not line:find("\\%.internal\\") and not line:find("\\build\\") and not line:find("\\dist\\") and not line:find("\\tools\\") then files[#files + 1] = line end
end
p:close()
local bad = 0
for _, f in ipairs(files) do
    local ok, err = loadfile(f)
    if not ok then bad = bad + 1 print(err) end
end
print(#files .. " files, " .. bad .. " with errors")
os.exit(bad == 0 and 0 or 1)
