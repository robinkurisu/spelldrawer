---@meta
-- Generated file. Do not edit.

net_channel = {}

---Returns the current outgoing latency of the network channel, in seconds.
---Returns 0 when there is no active network channel, for example while not connected to a server.
---@return number # Latency in seconds, 0 when unavailable.
function net_channel.latency() end

---Sends a network message to the server.
---The message is identified by its protobuf network message type name (for example "CCitadelClientMsg_ChatMsg") plus its fields as a JSON object. Returns false when the type name does not match a message the client can send, when the JSON does not match that message's fields, or when there is no active connection to a server.
---Note: A true result does not guarantee the server receives the message. The send can complete after this call returns; if the connection drops before then, the message is dropped without further notice.
---@param name string Protobuf network message type name.
---@param json string JSON-encoded object with the message's fields.
---@return boolean # True once the message has been parsed and accepted for sending.
function net_channel.send_net_message(name, json) end
