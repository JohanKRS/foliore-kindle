-- Whole numbers in request bodies, as the 32-bit Kindle's rapidjson writes them.
package.path = "foliore.koplugin/?.lua;" .. package.path
local written
package.loaded.rapidjson = { null = {}, encode = function() return written end }
local Json = require("foliore/json")

local function check(name, from, to)
    written = from
    local got = Json.encodeWhole({})
    assert(got == to, name .. ": " .. tostring(got))
    print("ok   " .. name)
end

check("a time in ms as a double", '{"id":"b","at":1796594605000.0}', '{"id":"b","at":1796594605000}')
check("in exponent form", '{"at":1.796594605e+12,"seconds":30}', '{"at":1796594605000,"seconds":30}')
check("fractions stay", '{"fraction":0.5,"x":-2.25}', '{"fraction":0.5,"x":-2.25}')
check("strings stay", '{"title":"Vol. 2.0, 1.5e3 \\"x 3.0\\"","at":12.0}', '{"title":"Vol. 2.0, 1.5e3 \\"x 3.0\\"","at":12}')
check("nested and arrays", '{"a":[1.0,2.5,{"b":-3.0}],"t":true,"n":null}', '{"a":[1,2.5,{"b":-3}],"t":true,"n":null}')
check("nothing to do", '{"id":"x","seconds":12}', '{"id":"x","seconds":12}')
check("escaped backslash before the quote", '{"p":"a\\\\","at":5.0}', '{"p":"a\\\\","at":5}')
print("all passed")
