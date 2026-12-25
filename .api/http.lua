---@meta
-- Generated file. Do not edit.

---A fluent builder for an outgoing HTTP request. Every configuration method returns the builder itself so calls can be chained; call send or send_and_forget to dispatch the request. Obtain one with http.request.
---@class HttpRequestBuilder
HttpRequestBuilder = {}

---Sets the request method to GET. This is the default even without calling this method.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:get() end

---Sets the request method to POST.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:post() end

---Sets a single request header, overwriting any previous value for the same name.
---@param key string Header name.
---@param value string Header value.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:header(key, value) end

---Sets multiple request headers at once.
---@param headers table<string, string> Header names mapped to values. Entries with a non-string key or value are ignored.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:headers(headers) end

---Sets the Authorization header to "Bearer <token>".
---@param token string Bearer token value.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:bearer(token) end

---Sets the User-Agent header.
---@param user_agent string Value sent as the User-Agent header.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:user_agent(user_agent) end

---Sends the given credentials using HTTP Basic authentication.
---@param username string
---@param password string
---@return HttpRequestBuilder # self
function HttpRequestBuilder:basic_auth(username, password) end

---Sets the Accept header to "application/json".
---@return HttpRequestBuilder # self
function HttpRequestBuilder:accept_json() end

---Serializes a table as the JSON request body and sets the Content-Type header to "application/json".
---A table with sequential integer keys starting at 1 serializes to a JSON array; any other table serializes to a JSON object. Booleans, numbers, strings and nested tables serialize recursively; any other value type serializes as null.
---@param data table Table to serialize as the request body.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:json(data) end

---Sets the request body to a form-encoded field set.
---@param data table<string, string> Field names mapped to values. Entries with a non-string key or value are ignored.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:form(data) end

---Sets the raw request body. Does not set a Content-Type header; use header or json for that.
---@param data string Raw request body.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:body(data) end

---Sets the query string parameters appended to the request URL.
---@param params table<string, string|number> Key/value pairs to append. Entries with a non-string key are ignored. Number values are converted to integers, discarding any fractional part.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:query(params) end

---Sets the maximum time allowed for the whole request.
---@param seconds integer Timeout in seconds. Default 10.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:timeout(seconds) end

---Sets an arbitrary value passed unchanged to the response handler when the request completes. Useful for correlating a response with the request that produced it without capturing extra state in a closure.
---@param value any Value passed as the handler's param argument.
---@return HttpRequestBuilder # self
function HttpRequestBuilder:param(value) end

---Sends the request and delivers the result to the handler.
---Returns immediately. The handler runs on a later frame, once a response is available. status is the HTTP status code, 0 when the request could not complete (for example a DNS failure, connection timeout, or TLS error). body is the raw response body. ok is true only for a 2xx status. param is whatever value was set with HttpRequestBuilder:param before sending, nil otherwise.
---Note: If the script that issued the request is reloaded or unloaded before the response arrives, the handler is not called.
---@param handler fun(status: integer, body: string, ok: boolean, param: any) Called once when the response arrives.
---@async
function HttpRequestBuilder:send(handler) end

---Sends the request without registering a response handler.
---Returns immediately. The response, once it arrives, is discarded.
---@async
function HttpRequestBuilder:send_and_forget() end

---Sets the maximum time allowed to establish the connection.
---@param seconds integer Timeout in seconds. Defaults to the value set with HttpRequestBuilder:timeout when not set explicitly.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:connect_timeout(seconds) end

---Pins the server's TLS public key. The request fails when the server presents a certificate whose public key does not match.
---@param pin string Public key pin in "sha256//<base64-hash>" format.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:tls_pin(pin) end

---Enables or disables certificate revocation checking for this request.
---Note: Disabling revocation checking weakens certificate validation; only use it when the target server's certificate chain requires it.
---@param disable boolean True disables revocation checking.
---@return HttpRequestBuilder # self
---@nodiscard
function HttpRequestBuilder:no_revoke(disable) end

http = {}

---Creates a request builder for the given URL, configured as a GET request.
---@param url string Request URL.
---@return HttpRequestBuilder
---@nodiscard
function http.request(url) end
