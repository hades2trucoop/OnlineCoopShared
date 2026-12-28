-- Tiny, dependency-free message codec.
-- A message is a flat table of string keys -> number | string | boolean.
-- Wire format: key=<type><value>;key=<type><value>;...
--   type 'n' = number, 's' = string, 'b' = boolean ('1'/'0')
-- Characters ; = % and control chars are percent-escaped in keys and strings.

local Codec = {}

local function esc(s)
	return (s:gsub("[%%;=%c]", function(c)
		return string.format("%%%02X", string.byte(c))
	end))
end

local function unesc(s)
	return (s:gsub("%%(%x%x)", function(h)
		return string.char(tonumber(h, 16))
	end))
end

function Codec.encode(msg)
	local parts = {}
	for k, v in pairs(msg) do
		local tv = type(v)
		local enc
		if tv == "number" then
			if v ~= v or v == math.huge or v == -math.huge then
				enc = "n0"
			elseif v == math.floor(v) and math.abs(v) < 2^53 then
				enc = string.format("n%d", v)
			else
				enc = string.format("n%.4f", v)
			end
		elseif tv == "string" then
			enc = "s" .. esc(v)
		elseif tv == "boolean" then
			enc = v and "b1" or "b0"
		end
		if enc then
			parts[#parts + 1] = esc(tostring(k)) .. "=" .. enc
		end
	end
	return table.concat(parts, ";")
end

function Codec.decode(data)
	if type(data) ~= "string" or #data == 0 then return nil end
	local msg = {}
	for pair in data:gmatch("[^;]+") do
		local k, t, v = pair:match("^([^=]*)=(%a)(.*)$")
		if not k then return nil end
		k = unesc(k)
		if t == "n" then
			msg[k] = tonumber(v) or 0
		elseif t == "s" then
			msg[k] = unesc(v)
		elseif t == "b" then
			msg[k] = (v == "1")
		else
			return nil
		end
	end
	return msg
end

MP_Codec = Codec
return Codec
