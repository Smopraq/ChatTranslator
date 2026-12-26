-- ChatTranslator: Compat.lua
-- Loaded first by both .toc files, so the same addon folder runs on
--   the 1.12.1 client (Lua 5.0, ChatTranslator.toc) and
--   the 1.14 Classic client (Lua 5.1, ChatTranslator_Classic.toc).
-- Must stay valid Lua 5.0: no '#', no '...' expressions, no select().

ChatTranslator = ChatTranslator or {}
local CT = ChatTranslator

-- string.gmatch exists only in Lua 5.1, so it tells the two clients apart
-- without any game API call.
CT.LUA51 = (string.gmatch ~= nil)

-- ChatTranslator's own version: the same number as "## Version" in both
-- .toc files (tests/version_check.sh checks that). Shown on login, in
-- /ct status, in the panel header and in the minimap button tooltip.
CT.VERSION = "0.8.49"

-- The other files are written with Lua 5.0 names. On the 1.14 client some
-- of these still exist but only raise an error when called:
--   string.gfind -> "'string.gfind' was renamed to 'string.gmatch'"
-- (seen in game, 19 Dec 2026). So every one is tried with pcall, and the
-- working function is kept in CT; nothing global is changed unless the
-- global itself is broken (table.getn, used by the data files).
if string.gmatch then
    CT.gfind = string.gmatch                 -- Lua 5.1: the real one
else
    CT.gfind = string.gfind                  -- Lua 5.0 (1.12)
end

local getnOK = false
if table.getn then
    local ok, n = pcall(table.getn, { 1, 2, 3 })
    getnOK = ok and n == 3
end
if getnOK then
    CT.getn = table.getn
elseif loadstring then
    -- '#' is not Lua 5.0 syntax, so it is compiled only on a Lua 5.1 client
    CT.getn = loadstring("return function(t) return #t end")()
    table.getn = CT.getn                     -- the data files call table.getn
end

-- Global frames by name (getglobal is the 1.12 way, _G works on both).
function CT.GetGlobal(name)
    if _G then return _G[name] end
    return getglobal(name)
end

-- "Name-Realm" (newer clients) -> "Name"
function CT.ShortName(name)
    if not name then return name end
    local s = string.gsub(name, "%-.*$", "")
    return s
end
