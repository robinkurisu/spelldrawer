---@meta
-- Generated file. Do not edit.

---A two-component vector with x and y fields.
---@class Vec2
---@field x number Horizontal component.
---@field y number Vertical component.
---@operator add(Vec2|Vector|number):Vec2
---@operator sub(Vec2|Vector|number):Vec2
---@operator mul(Vec2|Vector|number):Vec2
---@operator div(Vec2|Vector|number):Vec2
---@operator eq(Vec2):boolean
---@overload fun(x: number, y: number): Vec2
---@overload fun():Vec2
Vec2 = {}

---Returns the length (magnitude) of the vector.
---@return number # Euclidean length of the vector.
function Vec2:Length() end

---Returns the x and y components.
---@return number # The x component.
---@return number # The y component.
function Vec2:Get() end

---Returns the x component. Equivalent to reading Vec2.x.
---@deprecated Read Vec2.x directly.
---@return number # The x component.
function Vec2:GetX() end

---Returns the y component. Equivalent to reading Vec2.y.
---@deprecated Read Vec2.y directly.
---@return number # The y component.
function Vec2:GetY() end

---Sets the x component. Equivalent to assigning Vec2.x.
---@deprecated Assign Vec2.x directly.
---@param value number New x component.
function Vec2:SetX(value) end

---Sets the y component. Equivalent to assigning Vec2.y.
---@deprecated Assign Vec2.y directly.
---@param value number New y component.
function Vec2:SetY(value) end

---Adds other to this vector in place and returns self for chaining.
---@param other Vec2|number Vector added component-wise, or a number added to both components.
---@return Vec2 # This vector.
function Vec2:AddInPlace(other) end

---Subtracts other from this vector in place and returns self for chaining.
---@param other Vec2|number Vector subtracted component-wise, or a number subtracted from both components.
---@return Vec2 # This vector.
function Vec2:SubInPlace(other) end

---Multiplies this vector by other in place and returns self for chaining.
---@param other Vec2|number Vector multiplied component-wise, or a number scaling both components.
---@return Vec2 # This vector.
function Vec2:MulInPlace(other) end

---Divides this vector by other in place and returns self for chaining.
---Note: Errors on division by zero.
---@param other Vec2|number Vector dividing component-wise, or a number dividing both components.
---@return Vec2 # This vector.
function Vec2:DivInPlace(other) end

---Sets the x and y components and returns self for chaining.
---@param x number New x component.
---@param y number New y component.
---@return Vec2 # This vector.
function Vec2:Set(x, y) end

---Copies the components from another vector and returns self for chaining.
---@param other Vec2 Vector to copy components from.
---@return Vec2 # This vector.
function Vec2:CopyFrom(other) end

---Returns a new vector with the same components.
---@return Vec2 # A new vector equal to this one.
---@nodiscard
function Vec2:Clone() end

---Returns true when both components are within tolerance of zero.
---@param tolerance? number Maximum absolute value each component may have. Default: 0.01.
---@return boolean # True when both components are near zero.
function Vec2:IsZero(tolerance) end
