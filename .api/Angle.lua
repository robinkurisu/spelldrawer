---@meta
-- Generated file. Do not edit.

---A set of Euler angles measured in degrees, with pitch, yaw and roll components. Components are read and written directly as fields (angle.pitch, angle.yaw, angle.roll).
---@class Angle
---@field pitch number Rotation around the side axis, in degrees.
---@field yaw number Rotation around the vertical axis, in degrees.
---@field roll number Rotation around the forward axis, in degrees.
---@operator add(Angle):Angle
---@operator sub(Angle):Angle
---@operator eq(Angle):boolean
---@overload fun(pitch?: number, yaw?: number, roll?: number): Angle
Angle = {}

---Returns the unit forward vector pointing in this angle's direction.
---@return Vector # Unit forward vector.
function Angle:GetForward() end

---Returns the forward, right and up unit vectors for this angle.
---@return Vector # forward Unit forward vector.
---@return Vector # right Unit right vector.
---@return Vector # up Unit up vector.
function Angle:GetVectors() end

---Returns the yaw component, in degrees.
---@deprecated Read the yaw field directly (angle.yaw).
---@return number # Yaw in degrees.
function Angle:GetYaw() end

---Returns the roll component, in degrees.
---@deprecated Read the roll field directly (angle.roll).
---@return number # Roll in degrees.
function Angle:GetRoll() end

---Returns the pitch component, in degrees.
---@deprecated Read the pitch field directly (angle.pitch).
---@return number # Pitch in degrees.
function Angle:GetPitch() end

---Sets the yaw component, in degrees.
---@deprecated Assign the yaw field directly (angle.yaw = value).
---@param value number Yaw in degrees.
function Angle:SetYaw(value) end

---Sets the roll component, in degrees.
---@deprecated Assign the roll field directly (angle.roll = value).
---@param value number Roll in degrees.
function Angle:SetRoll(value) end

---Sets the pitch component, in degrees.
---@deprecated Assign the pitch field directly (angle.pitch = value).
---@param value number Pitch in degrees.
function Angle:SetPitch(value) end

---Clamps each component to its valid range, in place. Yaw is saturated, not wrapped; call Normalize when canonical angle wrapping is required.
function Angle:Clamp() end

---Normalizes each component into a canonical range and clamps it, in place.
function Angle:Normalize() end

---Returns the angular distance from this angle to another, in degrees.
---Note: Returns the maximum finite float when either angle is non-finite.
---@param other Angle Angle to measure to.
---@return number # Distance in degrees.
function Angle:Distance(other) end

---Sets the pitch, yaw and roll components and returns self for chaining.
---@param pitch number Pitch in degrees.
---@param yaw number Yaw in degrees.
---@param roll number Roll in degrees.
---@return Angle # This angle.
function Angle:Set(pitch, yaw, roll) end

---Copies the components from another angle into this one and returns self for chaining.
---@param other Angle Angle to copy from.
---@return Angle # This angle.
function Angle:CopyFrom(other) end

---Returns a new angle with the same components as this one.
---@return Angle # New angle.
function Angle:Clone() end

---Returns the pitch, yaw and roll components as three numbers.
---@return number # pitch Pitch in degrees.
---@return number # yaw Yaw in degrees.
---@return number # roll Roll in degrees.
function Angle:Get() end

---Returns true when every component is within tolerance of zero.
---@param tolerance? number Maximum absolute value treated as zero. Default: 0.01.
---@return boolean # True when all components are near zero.
function Angle:IsZero(tolerance) end

---Returns true when all components are finite numbers.
---@return boolean # True when pitch, yaw and roll are finite.
function Angle:IsValid() end
