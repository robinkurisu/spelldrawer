---@meta
-- Generated file. Do not edit.

---@alias protobuf_buffer {size: integer, binary: userdata}

protobuf = {}

---Encodes a Lua table into a serialized protobuf message.
---Table keys are matched against the message type's own field names; a missing key leaves that field at its default value. The returned buffer must eventually be released with protobuf.free, or its memory leaks.
---@param name string Registered protobuf message type name.
---@param fields table Field values keyed by field name.
---@return protobuf_buffer # Serialized message.
---@nodiscard
function protobuf.encode(name, fields) end

---Encodes a JSON string into a serialized protobuf message.
---The returned buffer must eventually be released with protobuf.free, or its memory leaks.
---@param name string Registered protobuf message type name.
---@param json string JSON-encoded fields for the message.
---@return protobuf_buffer # Serialized message.
---@nodiscard
function protobuf.encodeFromJSON(name, json) end

---Decodes a serialized protobuf message from a native buffer into JSON.
---@param name string Registered protobuf message type name.
---@param ptr userdata Native buffer holding the serialized message.
---@param size integer Buffer size in bytes.
---@return string # JSON-encoded fields.
---@nodiscard
function protobuf.decodeToJSON(name, ptr, size) end

---Decodes a base64-encoded serialized protobuf message into JSON.
---@param name string Registered protobuf message type name.
---@param data string Base64-encoded serialized message.
---@return string # JSON-encoded fields.
---@nodiscard
function protobuf.decodeToJSONfromString(name, data) end

---Formats an already-constructed protobuf message object as JSON.
---@param message userdata? Message object handle.
---@return string # JSON-encoded fields, or the literal string "<invalid protobuf object>" when message is nil or not a message handle.
---@nodiscard
function protobuf.decodeToJSONfromObject(message) end

---Releases a native buffer returned by protobuf.encode or protobuf.encodeFromJSON.
---@param ptr userdata Buffer to release.
---@return boolean # Always true.
function protobuf.free(ptr) end
