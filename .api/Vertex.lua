---@meta
-- Generated file. Do not edit.

---A 2D vertex: a screen position paired with a texture coordinate.
---Create one by calling Vertex(...). Vertices support component-wise addition and subtraction and convert to a readable string with tostring().
---@class Vertex
---@operator add(Vertex|number):Vertex
---@operator sub(Vertex|number):Vertex
---@overload fun(pos: Vec2, uv: Vec2): Vertex
---@overload fun(posx: number, posy: number, uvx: number, uvy: number): Vertex
Vertex = {}
