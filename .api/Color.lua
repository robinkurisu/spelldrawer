---@meta
-- Generated file. Do not edit.

---An RGBA color with channels in the 0 to 255 range.
---@class Color
---@field r number Red channel, 0 to 255.
---@field g number Green channel, 0 to 255.
---@field b number Blue channel, 0 to 255.
---@field a number Alpha channel, 0 to 255.
---@operator eq(Color):boolean
---@overload fun(r?: number, g?: number, b?: number, a?: number): Color
---@overload fun(gray: number): Color
---@overload fun(gray: number, alpha: number): Color
Color = {}

---Overwrites the color's ranges using the fraction values. Returns itself.
---@param r number New R color range as a percentage in the range [0.0, 1.0]
---@param g number New G color range as a percentage in the range [0.0, 1.0]
---@param b number New B color range as a percentage in the range [0.0, 1.0]
---@param a number New A color range as a percentage in the range [0.0, 1.0]
---@return Color
function Color:AsFraction(r, g, b, a) end

---Overwrites the color's ranges converting the int value to RGBA values. Returns itself.
---@param value number int color value
---@return Color
function Color:AsInt(value) end

---Overwrites the color's ranges converting the HSV to RGBA values. Returns itself.
---@param h number Hue color range [0.0, 1.0]
---@param s number Saturation color range [0.0, 1.0]
---@param v number Value color range [0.0, 1.0]
---@param a number Alpha color range [0.0, 1.0]
---@return Color
function Color:AsHsv(h, s, v, a) end

---Overwrites the color's ranges converting the HSL to RGBA values. Returns itself.
---@param h number Hue color range [0.0, 1.0]
---@param s number Saturation color range [0.0, 1.0]
---@param l number Lightness color range [0.0, 1.0]
---@param a number Alpha color range [0.0, 1.0]
---@return Color
function Color:AsHsl(h, s, l, a) end

---Returns the r, g, b, and a ranges of the color as a percentage in the range of [0.0, 1.0].
---@return number # r
---@return number # g
---@return number # b
---@return number # a
function Color:ToFraction() end

---Returns the int value representing the color.
---@return number
function Color:ToInt() end

---Returns the HSV representation of the color.
---@return number # hue
---@return number # saturation
---@return number # value
function Color:ToHsv() end

---Returns the ToHsl representation of the color.
---@return number # hue
---@return number # saturation
---@return number # lightness
function Color:ToHsl() end

---Returns the hex string representing the color.
---@return string
function Color:ToHex() end

---Returns the linearly interpolated color between two colors by the specified weight.
---@param other Color The color to interpolate to
---@param weight number A value between 0 and 1 that indicates the weight of **other**
---@return Color
function Color:Lerp(other, weight) end

---Returns the grayscaled color.
---@param weight number A value between 0 and 1 that indicates the weight of **grayscale**
---@return Color
function Color:Grayscale(weight) end

---Returns the alpha modulated color.
---@param alpha number Alpha color range [0.0, 1.0]
---@return Color
function Color:AlphaModulate(alpha) end

---Creates and returns a copy of the color object.
---@return Color
function Color:Clone() end

---Returns the r, g, b, and a values of the color. Note that these fields can be accessed by indexing r, g, b, and a.
---@return number # r
---@return number # g
---@return number # b
---@return number # a
function Color:Unpack() end

---Sets the r, g, b and a channels in place. Returns self for chaining.
---@param r number Red channel, 0 to 255.
---@param g number Green channel, 0 to 255.
---@param b number Blue channel, 0 to 255.
---@param a? number Alpha channel, 0 to 255. Default: 255.
---@return Color # self
function Color:Set(r, g, b, a) end

---Linearly interpolates this color towards other in place, at the given weight. Returns self for chaining.
---@param other Color The color to interpolate towards.
---@param t number A value between 0 and 1 that indicates the weight of other.
---@return Color # self
function Color:LerpInPlace(other, t) end

---Returns true when every channel is within tolerance of zero.
---@param tolerance? number Maximum absolute value each channel may have. Default: 0.01.
---@return boolean
function Color:IsZero(tolerance) end
