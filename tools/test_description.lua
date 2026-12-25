-- Run by test_description.ps1: lua test_description.lua <game source> <folder with mods> <mod> ...
local function read(path)
	local f = assert(io.open(path, "rb"))
	local s = f:read("a"):gsub("\r\n", "\n")
	f:close()
	return s
end

-- the few engine functions that the game's code needs
empty_table = {}
function RGB() return 0 end
Min, Max = math.min, math.max
function string.starts_with(s, prefix) return s:sub(1, #prefix) == prefix end
function string.ends_with(s, suffix) return s:sub(-#suffix) == suffix end
utf8.IsValidString = function(s) return utf8.len(s) ~= nil end
XTextToken = { new = function(_, token) return token end }
XTextTokenCache = {}
function CacheTokens() end
tag_processors = {} -- the tags the game knows (filled below)

local src = arg[1]
local parser = read(src .. "/CommonLua/X/XTextParser.lua")
for tag in parser:gmatch("tag_processors%.([%w_]+)") do tag_processors[tag] = true end
for tag in parser:gmatch("tag_processors%[%s*[\"']([^\"']+)[\"']%s*%]") do tag_processors[tag] = true end
for _, tag in ipairs({ "style", "/style", "h", "/h", "newline" }) do assert(tag_processors[tag], "the game does not know <" .. tag .. ">") end
local tokenizer = read(src .. "/CommonLua/Core/locutils.lua"):match("\n(function XTextTokenize%(.-\nend)\n")
assert(load(assert(tokenizer, "XTextTokenize not found")))()
assert(load(read(src .. "/CommonLua/Modding/ModDescription.lua")))()

-- the game leaves out blank lines around blocks, [hr] and [i]; the rest must be the same
local function normalize(s)
	s = s:gsub("%[/?hr%]", ""):gsub("%[/?i%]", "")
	s = s:gsub("%s*(%[/?o?list%])%s*", "\n%1\n"):gsub("%s*%[%*%]%s*", "\n[*]")
	s = s:gsub("%s*(%[h%d%])", "\n%1"):gsub("(%[/h%d%])%s*", "%1\n")
	return (s:gsub("[ \t]+\n", "\n"):gsub("\n\n+", "\n"):gsub("^%s+", ""):gsub("%s+$", ""))
end

local failed
for i = 3, #arg do
	local dir = arg[2] .. "/" .. arg[i]
	local def
	function PlaceObj(_, props) def = {} for n = 1, #props, 2 do def[props[n]] = props[n + 1] end return def end
	function set(...) return { ... } end
	assert(load(read(dir .. "/metadata.lua")))()
	local want = normalize(read(dir .. "/tools/steam_description.bbcode"))
	local steam = ModDescriptionFromXText(def.description, "steam")
	local got = normalize(steam)
	local paradox = ModDescriptionFromXText(def.description, "paradox")
	if got ~= want then
		failed = true
		local g = got:gmatch("[^\n]*")
		for line in want:gmatch("[^\n]*") do
			local other = g()
			if line ~= other then print(arg[i] .. ":\n  want " .. line .. "\n  got  " .. tostring(other)) break end
		end
	elseif paradox:find("%[/?%a") or paradox:find("ModManager") then
		failed = true
		print(arg[i] .. ": markup left in the Paradox text")
	elseif #steam > 8000 then
		failed = true
		print(arg[i] .. ": " .. #steam .. " characters, Steam's limit is 8000")
	else
		print(string.format("%s: ok (%d characters)", arg[i], #steam))
	end
	if arg[i] == "Sample" then assert(def.short_description == "keep" and def.id == "Sample") end
end
os.exit(failed and 1 or 0)
