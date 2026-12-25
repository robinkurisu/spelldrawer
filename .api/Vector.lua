---@meta
-- Generated file. Do not edit.

---A three-component vector with x, y and z coordinates. Components are read and written directly as fields (v.x, v.y, v.z) and the type carries the vector maths methods below.
---@class Vector
---@field x number X component.
---@field y number Y component.
---@field z number Z component.
---@operator add(Vector):Vector
---@operator sub(Vector):Vector
---@operator mul(Vector):Vector
---@operator div(Vector):Vector
---@operator eq(Vector):boolean
---@overload fun(x?: number, y?: number, z?: number): Vector
Vector = {}

---Returns the distance from this vector to another.
---@param other Vector Vector to measure to.
---@return number # Distance in world units.
function Vector:Distance(other) end

---Returns the distance from this vector to another, ignoring the Z axis.
---@param other Vector Vector to measure to.
---@return number # Distance in the XY plane, in world units.
function Vector:Distance2D(other) end

---Returns true when any component is not a number (NaN).
---@return boolean # True when the vector holds a NaN component.
function Vector:IsInvalid() end

---Returns a copy of this vector scaled to length 1, keeping its direction.
---This vector is left unchanged. Use Vector:Normalize to normalize in place.
---@return Vector # Unit-length copy.
function Vector:Normalized() end

---Scales this vector to length 1 in place, keeping its direction.
---Use Vector:Normalized to get a normalized copy instead.
function Vector:Normalize() end

---Returns the dot product of this vector and another.
---For unit vectors the result is 1 when they point the same way, -1 when opposite, and 0 when perpendicular.
---@param vector Vector Other vector.
---@return number # Dot product.
function Vector:Dot(vector) end

---Returns the dot product of this vector and another, ignoring the Z axis.
---@param vector Vector Other vector.
---@return number # 2D dot product.
function Vector:Dot2D(vector) end

---Returns a copy of this vector with every component multiplied by scale.
---@param scale number Factor applied to each component.
---@return Vector # Scaled copy.
function Vector:Scaled(scale) end

---Multiplies every component of this vector by scale in place.
---@param scale number Factor applied to each component.
function Vector:Scale(scale) end

---Returns the length of this vector.
---Prefer Vector:LengthSqr when only comparing lengths.
---@return number # Length in world units.
function Vector:Length() end

---Returns the squared length of this vector.
---Cheaper than Length; prefer it when only comparing lengths.
---@return number # Squared length in world units.
function Vector:LengthSqr() end

---Returns the length of this vector, ignoring the Z axis.
---@return number # Length in the XY plane, in world units.
function Vector:Length2D() end

---Returns the squared length of this vector, ignoring the Z axis.
---Cheaper than Length2D; prefer it when only comparing lengths.
---@return number # Squared length in the XY plane.
function Vector:Length2DSqr() end

---Returns a copy of this vector rotated counterclockwise in the XY plane, leaving Z unchanged.
---@param angle number|Angle Rotation as radians (number), or an Angle whose yaw (in degrees) is used.
---@return Vector # Rotated copy.
function Vector:Rotated(angle) end

---Rotates this vector in place by the given angle in the XY plane, leaving Z unchanged.
---@param angle Angle Rotation to apply.
function Vector:Rotate(angle) end

---Returns a vector linearly interpolated from this vector towards b by t.
---At t = 0 the result equals this vector, at t = 1 it equals b, and at t = 0.5 it is the midpoint.
---@param b Vector Target vector, returned when t is 1.
---@param t number Interpolation factor, normally between 0 and 1.
---@return Vector # Interpolated vector.
function Vector:Lerp(b, t) end

---Returns the cross product of this vector and another.
---The result is perpendicular to both input vectors.
---@param vector Vector Other vector.
---@return Vector # Cross product.
function Vector:Cross(vector) end

---Returns this position moved forward by a distance in the direction of an angle.
---@param angle Angle Direction to move along.
---@param distance number Distance to move, in world units.
---@return Vector # Moved position.
function Vector:MoveForward(angle, distance) end

---Returns the Euler angles pointing in this vector's direction.
---@return Angle # Angle facing along the vector.
function Vector:ToAngle() end

---Projects this world position to screen coordinates.
---@return Vec2 # Screen position in pixels.
---@return boolean # True when the position is on screen.
function Vector:ToScreen() end

---Returns true when this world position projects onto the screen.
---Use Vector:ToScreen to also get the screen position.
---@return boolean # True when the position is on screen.
function Vector:IsVisible() end

---Returns the x, y and z components as three numbers.
---@return number # x X component.
---@return number # y Y component.
---@return number # z Z component.
function Vector:Get() end

---Returns the x component. Equivalent to reading v.x.
---@deprecated Read the x field directly (v.x).
---@return number # X component.
function Vector:GetX() end

---Returns the y component. Equivalent to reading v.y.
---@deprecated Read the y field directly (v.y).
---@return number # Y component.
function Vector:GetY() end

---Returns the z component. Equivalent to reading v.z.
---@deprecated Read the z field directly (v.z).
---@return number # Z component.
function Vector:GetZ() end

---Sets the x component. Equivalent to writing v.x = value.
---@deprecated Assign the x field directly (v.x = value).
---@param value number New x component.
function Vector:SetX(value) end

---Sets the y component. Equivalent to writing v.y = value.
---@deprecated Assign the y field directly (v.y = value).
---@param value number New y component.
function Vector:SetY(value) end

---Sets the z component. Equivalent to writing v.z = value.
---@deprecated Assign the z field directly (v.z = value).
---@param value number New z component.
function Vector:SetZ(value) end

---Adds another vector or a scalar to this vector in place and returns self for chaining.
---@param other Vector|number Vector added component-wise, or a number added to every component.
---@return Vector # This vector.
function Vector:AddInPlace(other) end

---Subtracts another vector or a scalar from this vector in place and returns self for chaining.
---@param other Vector|number Vector subtracted component-wise, or a number subtracted from every component.
---@return Vector # This vector.
function Vector:SubInPlace(other) end

---Multiplies this vector by another vector or a scalar in place and returns self for chaining.
---@param other Vector|number Vector multiplied component-wise, or a number scaling every component.
---@return Vector # This vector.
function Vector:MulInPlace(other) end

---Divides this vector by another vector or a scalar in place and returns self for chaining.
---Dividing by zero raises an error.
---@param other Vector|number Vector dividing component-wise, or a number dividing every component.
---@return Vector # This vector.
function Vector:DivInPlace(other) end

---Sets the x, y and z components and returns self for chaining.
---@param x number New x component.
---@param y number New y component.
---@param z number New z component.
---@return Vector # This vector.
function Vector:Set(x, y, z) end

---Interpolates this vector towards another by t in place and returns self for chaining.
---@param b Vector Target vector, reached when t is 1.
---@param t number Interpolation factor, normally between 0 and 1.
---@return Vector # This vector.
function Vector:LerpInPlace(b, t) end

---Copies the components from another vector into this one and returns self for chaining.
---@param other Vector Vector to copy from.
---@return Vector # This vector.
function Vector:CopyFrom(other) end

---Returns a new vector with the same components as this one.
---@return Vector # New vector.
function Vector:Clone() end

---Returns a unit direction vector from this point towards other, optionally scaled.
---Equivalent to (other - self):Normalized():Scaled(dist).
---@param other Vector Point to aim towards.
---@param dist? number Length to scale the direction by. Default: 1.0.
---@return Vector # Direction vector.
function Vector:DirectionTo(other, dist) end

---Returns the angle at this point between the lines to two other points, ignoring Z.
---@param middle Vector Vertex point of the measured angle.
---@param point3 Vector Second endpoint.
---@return number # Angle in radians, 0 when either line has zero length.
function Vector:AngleBetween2D(middle, point3) end

---Returns the squared 2D distance to another vector, ignoring Z.
---Prefer it over Distance2D for comparisons: a:DistanceSqr2D(b) < range * range.
---@param other Vector Vector to measure to.
---@return number # Squared distance in the XY plane.
function Vector:DistanceSqr2D(other) end

---Returns true when another position is within range of this one, ignoring Z.
---@param other Vector Position to test.
---@param range number Maximum distance in the XY plane, in world units.
---@return boolean # True when within range.
function Vector:IsInRange2D(other, range) end

---Returns this position moved towards target by distance, ignoring Z.
---Equivalent to self + (target - self):Normalized() * distance.
---@param target Vector Point to move towards.
---@param distance number Distance to move in the XY plane, in world units.
---@return Vector # Extended position.
function Vector:Extend2D(target, distance) end

---Returns a vector perpendicular to this one in the XY plane (-y, x, z).
---@return Vector # Perpendicular vector.
function Vector:Perpendicular2D() end

---Negates every component in place and returns self for chaining.
---@return Vector # This vector.
function Vector:Negate() end

---Returns true when every component is within tolerance of zero.
---@param tolerance? number Maximum absolute value treated as zero. Default: 0.01.
---@return boolean # True when all components are near zero.
function Vector:IsZero(tolerance) end

---Returns self + direction * scalar.
---Useful for extrapolation: start:Extrapolate(velocity, dt * speed).
---@param direction Vector Direction to travel.
---@param scalar number Amount of direction to add.
---@return Vector # Extrapolated position.
function Vector:Extrapolate(direction, scalar) end
