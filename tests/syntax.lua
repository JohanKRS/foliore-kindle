-- luajit tests/syntax.lua <file.lua>...: each file loads (its syntax), without running it.
local failed = 0
for _, file in ipairs(arg) do
    local ok, err = loadfile(file)
    if not ok then
        failed = failed + 1
        print("FAIL " .. err)
    end
end
print(#arg - failed .. " of " .. #arg .. " files load")
os.exit(failed == 0 and 0 or 1)
