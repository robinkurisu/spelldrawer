---@meta
-- Generated file. Do not edit.

gc = {}

---Sends a protobuf message to the Game Coordinator.
---@param proto_name string Full protobuf message type name, for example "CMsgClientToGCGetProfileCard".
---@param msg_type_id integer Numeric message type id the Game Coordinator expects for this message, for example 9024.
---@param json string Message fields encoded as a JSON object.
---@return boolean # True when the message was encoded and sent, false when proto_name is unknown or json could not be encoded.
function gc.send_message(proto_name, msg_type_id, json) end

---Decodes a raw Game Coordinator message into JSON using an explicit message type name.
---Context: The on_send_gc_message and on_receive_gc_message callbacks.
---@param proto_name string Full protobuf message type name to decode the buffer as.
---@param msg_ptr userdata Opaque message buffer handle received from a gc message callback; pass it through unchanged.
---@param msg_size integer Buffer size received alongside msg_ptr from the same callback.
---@return string? # JSON object string on success, nil when the buffer could not be decoded as proto_name.
function gc.decode_message(proto_name, msg_ptr, msg_size) end

---Decodes a raw Game Coordinator message into JSON, resolving the message type from its numeric id automatically.
---Context: The on_send_gc_message and on_receive_gc_message callbacks.
---@param msg_id integer Numeric message type id received from a gc message callback.
---@param msg_ptr userdata Opaque message buffer handle received from the same callback; pass it through unchanged.
---@param msg_size integer Buffer size received alongside msg_ptr from the same callback.
---@return string? # JSON object string on success, nil when the message could not be decoded.
---@return string? # Resolved message type name, nil when msg_id is not recognized.
function gc.decode(msg_id, msg_ptr, msg_size) end

---Overwrites a single scalar field of a Game Coordinator message in place.
---The edit only succeeds when the re-encoded message is exactly the same size as the original buffer; a change that would grow or shrink the message is rejected and the buffer is left untouched.
---Context: The on_send_gc_message and on_receive_gc_message callbacks.
---@param msg_id integer Numeric message type id received from a gc message callback.
---@param msg_ptr userdata Opaque message buffer handle received from the same callback; pass it through unchanged.
---@param msg_size integer Buffer size received alongside msg_ptr from the same callback.
---@param field_path string Dot-separated path to the field to change.
---@param value any New scalar value, or the name of an enum value as a string.
---@return boolean # True when the field was written back into the buffer.
---@return string? # Reason for failure, nil when the write succeeded.
function gc.set_field(msg_id, msg_ptr, msg_size, field_path, value) end

---Associates a numeric message type id with a message type name so that gc.decode can resolve it.
---Use this for message types that gc.decode does not already resolve on its own.
---@param msg_id integer Numeric message type id to associate.
---@param proto_name string Full protobuf message type name to map msg_id to.
---@return boolean # True when proto_name names a known message type and the mapping was stored, false otherwise.
function gc.register_message(msg_id, proto_name) end

---Returns the message type name currently associated with a numeric message type id.
---@param msg_id integer Numeric message type id to look up.
---@return string? # The associated message type name, nil when msg_id has no mapping.
function gc.get_message_name(msg_id) end

---Returns the local player's Steam ID.
---@return string # The 64-bit Steam ID as a decimal string, or an empty string when it is unavailable.
function gc.get_steam_id() end
