--!strict
local Json = {}

export type Field = { name: string, value: string }

local ESCAPES: { [string]: string } = { ['"'] = '\\"', ["\\"] = "\\\\" }

local function escape(letter: string): string
	return ESCAPES[letter] or string.format("\\u%04x", string.byte(letter))
end

function Json.text(text: string): string
	local escaped = string.gsub(text, '[%c"\\]', escape)
	return `"{escaped}"`
end

function Json.numbers(numbers: { number }): string
	local parts: { string } = {}
	for index, number in numbers do
		parts[index] = string.format("%d", number)
	end
	return `[{table.concat(parts, ",")}]`
end

function Json.object(fields: { Field }): string
	local parts: { string } = {}
	for index, field in fields do
		parts[index] = `{Json.text(field.name)}:{field.value}`
	end
	return `\{{table.concat(parts, ",")}\}`
end

return Json
