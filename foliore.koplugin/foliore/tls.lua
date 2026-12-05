-- LuaSec checks the chain. LibreSSL checks the DNS name or IP before HTTP
-- can write its request headers. Both libraries and the CA bundle ship with KOReader.
local ffi = require("ffi")
local https = require("ssl.https")
local socket = require("socket")
local crypto = ffi.loadlib("crypto", "57")

ffi.cdef[[
    typedef struct bio_st BIO;
    typedef struct x509_st X509;
    BIO *BIO_new_mem_buf(const void *buf, int len);
    int BIO_free(BIO *bio);
    X509 *PEM_read_bio_X509(BIO *bio, X509 **out, int (*callback)(char *, int, int, void *), void *data);
    void X509_free(X509 *cert);
    int X509_check_host(X509 *cert, const char *name, size_t size, unsigned int flags, char **peer);
    int X509_check_ip_asc(X509 *cert, const char *ip, unsigned int flags);
]]

local Tls = {}

function Tls.matches(pem, host)
    local bio = crypto.BIO_new_mem_buf(pem, #pem)
    if bio == nil then return false end
    local cert = crypto.PEM_read_bio_X509(bio, nil, nil, nil)
    crypto.BIO_free(bio)
    if cert == nil then return false end
    local ok
    if host:find(":", 1, true) or host:match("^[%d.]+$") then
        ok = crypto.X509_check_ip_asc(cert, host, 0)
    else
        -- X509_CHECK_FLAG_NO_PARTIAL_WILDCARDS
        ok = crypto.X509_check_host(cert, host, #host, 4, nil)
    end
    crypto.X509_free(cert)
    return ok == 1
end

function Tls.socket()
    local connection = https.tcp{
        cafile = "data/ca-bundle.crt", verify = "peer", protocol = "any",
        options = { "all", "no_sslv2", "no_sslv3", "no_tlsv1", "no_tlsv1_1" },
    }()
    local connect = connection.connect
    function connection:connect(host, port)
        connect(self, host, port)
        local cert = self.sock:getpeercertificate()
        if not cert or not Tls.matches(cert:pem(), host) then
            self.sock:close()
            return socket.try(nil, "certificate hostname mismatch")
        end
        return 1
    end
    return connection
end

return Tls
