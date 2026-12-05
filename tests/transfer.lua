-- Exercise the production request/download path with a local file and a fake HTTP response.
package.path = "foliore.koplugin/?.lua;" .. package.path
package.loaded.socket = {}
package.loaded.device = {}
package.loaded["foliore/tls"] = { socket = function() error("test must not open a socket") end }
package.loaded["foliore/settings"] = { get = function(key)
    return ({token="fixture", server="https://library.test/"})[key]
end }
package.loaded["foliore/json"] = { decode = function() return {} end }
package.loaded["foliore/network"] = { run = function(fn) return fn() end }
package.loaded.socketutil = { set_timeout = function() end }
package.loaded.ltn12 = {}
local space = 32 * 1024 * 1024
package.loaded.util = { diskUsage = function() return {available=space} end }
package.loaded["ffi/util"] = { fsyncOpenedFile = function() return true end, fsyncDirectory = function() return true end }
package.loaded["foliore/paths"] = {root = function() return "." end, confined = function() return true end}
local calls, answer = 0
local http = { request = function(request)
    calls = calls + 1
    assert(request.redirect == false and request.headers.Authorization == "Bearer fixture")
    return answer(request)
end }
package.loaded["socket.http"] = http
local Api = require("foliore/api")
assert(Api.normalize(" ftp://library.test ") == nil)
assert(Api.normalize("http://library.test")==nil)
assert(Api.normalize("HTTPS://Library.Test:443/books/index.php")=="https://library.test/books/")
assert(Api.normalize("https://[::1]:443/books")=="https://[::1]/books/")
assert(not Api.normalize("https://name@library.test/"))
local file = os.getenv("FOLIORE_TEST_FILE") or os.tmpname()
local function contents()
    local f=assert(io.open(file,"rb"))
    local text=f:read("*a");f:close()
    return text
end
local opts={route="books/cover",file=file}
local function respond(request)
    assert(request.sink("new"))
    assert(request.sink(nil))
    return 1,200,{["content-length"]="3"}
end
answer=respond
local f=assert(io.open(file,"wb"));assert(f:write("old"));assert(f:close())
local rename=os.rename
os.rename=function() return nil,"disk fault" end
local result=Api.request(opts)
os.rename=rename
assert(result.error=="disk" and contents()=="old" and not io.open(file..".part","rb"))
space=1
assert(Api.request(opts).error=="space" and contents()=="old")
space=32*1024*1024
opts.size=4
assert(Api.request(opts).error=="invalid_file" and contents()=="old")
opts.size=3
assert(not Api.request(opts).error and contents()=="new")
answer=function(request)
    assert(request.sink(nil))
    return 1,302,{location="https://other.test/books"}
end
calls=0
assert(Api.request(opts).error=="redirect" and calls==1 and contents()=="new")
answer=function(request)
    if request.url:find("/moved",1,true) then return respond(request) end
    assert(request.sink(nil));return 1,302,{location="/moved"}
end
calls=0
assert(Api.request(opts).status==200 and calls==2)
http.PROXY="configured"
assert(Api.request(opts).error=="proxy" and calls==2)
assert(os.remove(file))
print("Address validation, redirects, proxy, disk space, write errors and replacement passed.")
