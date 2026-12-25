---@meta
-- Generated file. Do not edit.

Render = {}

---Draws a filled rectangle.
---@param start Vector|Vec2 The starting point of the rectangle.
---@param end_ Vector|Vec2 The ending point of the rectangle.
---@param color Color The color of the rectangle.
---@param rounding? number The rounding radius of the rectangle corners. Default: 0.0.
---@param flags? Enum.DrawFlags Custom flags for drawing. Default: Enum.DrawFlags.None.
---@return nil
function Render.FilledRect(start, end_, color, rounding, flags) end

---Draws an unfilled rectangle.
---@param start Vector|Vec2 The starting point of the rectangle.
---@param end_ Vector|Vec2 The ending point of the rectangle.
---@param color Color The color of the rectangle's border.
---@param rounding? number The rounding radius of the rectangle corners. Default: 0.0.
---@param flags? Enum.DrawFlags Custom flags for drawing. Default: Enum.DrawFlags.None.
---@param thickness? number The thickness of the rectangle's border. Default: 1.0.
---@return nil
function Render.Rect(start, end_, color, rounding, flags, thickness) end

---Draws a rectangle filled up to a percentage, with rounded corners.
---@param start Vector|Vec2 The starting point of the rectangle.
---@param end_ Vector|Vec2 The ending point of the rectangle.
---@param color Color The color of the filled portion.
---@param percent number The fraction of the rectangle to fill, 0.0 to 1.0.
---@param rounding number The rounding radius of the rectangle corners.
---@param thickness? number The thickness of the rectangle's border. Default: 1.0.
---@return nil
function Render.RoundedProgressRect(start, end_, color, percent, rounding, thickness) end

---Draws a line between two points.
---@param start Vector|Vec2 The starting point of the line.
---@param end_ Vector|Vec2 The ending point of the line.
---@param color Color The color of the line.
---@param thickness? number The thickness of the line. Default: 1.0.
---@return nil
function Render.Line(start, end_, color, thickness) end

---Draws a series of connected lines (polyline).
---@param points (Vector|Vec2)[] A table of points (Vector or Vec2) to connect with lines.
---@param color Color The color of the polyline.
---@param thickness? number The thickness of the polyline. Default: 1.0.
---@return nil
function Render.PolyLine(points, color, thickness) end

---Draws a circle.
---@param pos Vector|Vec2 The center position of the circle.
---@param radius number The radius of the circle.
---@param color Color The color of the circle.
---@param thickness? number The thickness of the circle's outline. Default: 1.0.
---@param startDeg? number The starting degree for drawing the circle. 0 is right side, 90 is bottom, 180 is left, 270 is top. Default: 0.0.
---@param percentage? number The percentage of the circle to draw, in the range [0.0-1.0]. Default: 1.0.
---@param rounded? boolean Whether the circle is rounded. Default: false.
---@param segments? integer The number of segments used for drawing the circle. Default: 32.
---@return nil
function Render.Circle(pos, radius, color, thickness, startDeg, percentage, rounded, segments) end

---Draws a filled circle.
---@param pos Vector|Vec2 The center position of the circle.
---@param radius number The radius of the circle.
---@param color Color The color of the circle.
---@param startDeg? number The starting degree for drawing the circle. 0 is right side, 90 is bottom, 180 is left, 270 is top. Default: 0.0.
---@param percentage? number The percentage of the circle to draw, in the range [0.0-1.0]. Default: 1.0.
---@param segments? integer The number of segments used for drawing the circle. Default: 32.
---@return nil
function Render.FilledCircle(pos, radius, color, startDeg, percentage, segments) end

---Draws a circle with a gradient.
---@param pos Vector|Vec2 The center position of the circle.
---@param radius number The radius of the circle.
---@param colorOuter Color The outer color of the gradient.
---@param colorInner Color The inner color of the gradient.
---@param startDeg? number The starting degree for drawing the circle. 0 is right side, 90 is bottom, 180 is left, 270 is top. Default: 0.0.
---@param percentage? number The percentage of the circle to draw, in the range [0.0-1.0]. Default: 1.0.
---@return nil
function Render.CircleGradient(pos, radius, colorOuter, colorInner, startDeg, percentage) end

---Draws a triangle outline.
---@param points (Vector|Vec2)[] A table of three points (Vector or Vec2) defining the vertices of the triangle.
---@param color Color The color of the triangle's outline.
---@param thickness? number The thickness of the triangle's outline. Default: 1.0.
---@return nil
function Render.Triangle(points, color, thickness) end

---Draws a filled triangle.
---@param points (Vector|Vec2)[] A table of three points (Vector or Vec2) defining the vertices of the triangle.
---@param color Color The color of the triangle.
---@return nil
function Render.FilledTriangle(points, color) end

---Draws a textured polygon.
---@param points Vertex[] A table of Vertex points defining the vertices of the polygon. Each Vertex contains a position (Vec2) and a texture coordinate (Vec2).
---@param textureHandle integer The handle to the texture to be applied to the polygon.
---@param color Color The color to apply over the texture. This can be used to tint the texture.
---@param grayscale? number The grayscale of the image. Default: 0.0.
---@return nil
function Render.TexturedPoly(points, textureHandle, color, grayscale) end

---Loads a font and returns its handle. Returns handle to the loaded font.
---@param fontName string The name of the font to load.
---@param fontFlag? Enum.FontCreate|integer Flags for font creation, such as antialiasing. Default: Enum.FontCreate.FONTFLAG_NONE.
---@param weight? integer The weight (thickness) of the font. Typically, 0 means default weight. Default: 400.
---@return integer
function Render.LoadFont(fontName, fontFlag, weight) end

---Loads a font from the game's own font files, no system installation required. The name is the font family name (e.g. "Retail Demo"), not the file name.
---@param fontName string The font family name shipped with the game.
---@param fontFlag? Enum.FontCreate|integer Flags for font creation, such as antialiasing. Default: Enum.FontCreate.FONTFLAG_NONE.
---@param weight? integer The weight (thickness) of the font. Default: 400.
---@return integer
function Render.LoadGameFont(fontName, fontFlag, weight) end

---Draws text at a specified position.
---@param font integer The handle to the font used for drawing the text.
---@param fontSize number The size of the font.
---@param text string The text to be drawn.
---@param pos Vector|Vec2 The position where the text will be drawn.
---@param color Color The color of the text.
---@return nil
function Render.Text(font, fontSize, text, pos, color) end

---Converts a 3D world position to a 2D screen position. Returns A Vec2 representing the 2D screen position and a boolean indicating visibility on the screen.
---@param pos Vector The 3D world position to be converted.
---@return Vec2 # screenPos
---@return boolean # isVisible
function Render.WorldToScreen(pos) end

---Retrieves the current screen size, returning it as a Vec2 where x is the width and y is the height of the screen.
---@return Vec2
function Render.ScreenSize() end

---Returns the UI scale for the current screen resolution.
---A value of 1 corresponds to a screen height of 1080 pixels.
---@return number # Scale relative to a 1080-pixel screen height.
---@nodiscard
function Render.UIScale() end

---Calculates the size of the given text using the specified font, returning the size as a Vec2 where x is the width and y is the height of the text.
---@param font integer The handle to the font used for measuring the text.
---@param fontSize number The size of the font.
---@param text string The text to measure.
---@return Vec2
function Render.TextSize(font, fontSize, text) end

---Loads an image and returns its handle.
---@param path string Path to the image.
---@param filter? Enum.ImageFilter|integer Filter applied to the loaded image. Default: Enum.ImageFilter.None.
---@return integer
function Render.LoadImage(path, filter) end

---Loads an SVG image and returns its handle.
---@param path string Path to the image.
---@param size Vector|Vec2 Size of image to scale.
---@return integer
function Render.LoadSvg(path, size) end

---Loads an SVG image from a string and returns its handle.
---@param svg string SVG text itself.
---@param size Vector|Vec2 Size of image to scale.
---@param cacheId string Texture is created only once for every unique cache ID.
---@return integer
function Render.LoadSvgString(svg, size, cacheId) end

---Draws an image at a specified position and size.
---@param imageHandle integer The handle to the image.
---@param pos Vector|Vec2 The position to draw the image.
---@param size Vector|Vec2 The size of the image.
---@param color Color The color to tint the image.
---@param rounding? number The rounding radius of the image corners. Default: 0.0.
---@param flags? Enum.DrawFlags Custom flags for drawing. Default: Enum.DrawFlags.None.
---@param uvMin? Vector|Vec2 The minimum UV coordinates for texture mapping. Default: {0.0, 0.0}.
---@param uvMax? Vector|Vec2 The maximum UV coordinates for texture mapping. Default: {1.0, 1.0}.
---@param grayscale? number The grayscale of the image. Default: 0.0.
---@return nil
function Render.Image(imageHandle, pos, size, color, rounding, flags, uvMin, uvMax, grayscale) end

---Draws an image centered at a specified position and size.
---@param imageHandle integer The handle to the image.
---@param pos Vector|Vec2 The center position to draw the image.
---@param size Vector|Vec2 The size of the image.
---@param color Color The color to tint the image.
---@param rounding? number The rounding radius of the image corners. Default: 0.0.
---@param flags? Enum.DrawFlags Custom flags for drawing. Default: Enum.DrawFlags.None.
---@param uvMin? Vector|Vec2 The minimum UV coordinates for texture mapping. Default: {0.0, 0.0}.
---@param uvMax? Vector|Vec2 The maximum UV coordinates for texture mapping. Default: {1.0, 1.0}.
---@param grayscale? number The grayscale of the image. Default: 0.0.
---@return nil
function Render.ImageCentered(imageHandle, pos, size, color, rounding, flags, uvMin, uvMax, grayscale) end

---Retrieves the size of an image. Returns the size of the image as a Vec2.
---@param imageHandle integer The handle to the image.
---@return Vec2
function Render.ImageSize(imageHandle) end

---Draws a outlined gradient rectangle.
---@param start Vector|Vec2 The starting point of the gradient rectangle.
---@param end_ Vector|Vec2 The ending point of the gradient rectangle.
---@param topLeft Color The color of the top-left corner.
---@param topRight Color The color of the top-right corner.
---@param bottomLeft Color The color of the bottom-left corner.
---@param bottomRight Color The color of the bottom-right corner.
---@param rounding? number The rounding radius of the rectangle corners. Default: 0.0.
---@param flags? Enum.DrawFlags Custom flags for drawing. Default: Enum.DrawFlags.None.
---@param thickness? number The thickness of the outline. Default: 1.0.
---@return nil
function Render.OutlineGradient(start, end_, topLeft, topRight, bottomLeft, bottomRight, rounding, flags, thickness) end

---Draws a filled gradient rectangle.
---@param start Vector|Vec2 The starting point of the gradient rectangle.
---@param end_ Vector|Vec2 The ending point of the gradient rectangle.
---@param topLeft Color The color of the top-left corner.
---@param topRight Color The color of the top-right corner.
---@param bottomLeft Color The color of the bottom-left corner.
---@param bottomRight Color The color of the bottom-right corner.
---@param rounding? number The rounding radius of the rectangle corners. Default: 0.0.
---@param flags? Enum.DrawFlags Custom flags for drawing. Default: Enum.DrawFlags.None.
---@return nil
function Render.Gradient(start, end_, topLeft, topRight, bottomLeft, bottomRight, rounding, flags) end

---Draws a shadow effect within a specified rectangular area.
---@param start Vector|Vec2 The starting point of the shadow rectangle.
---@param end_ Vector|Vec2 The ending point of the shadow rectangle.
---@param color Color The color of the shadow.
---@param thickness number The thickness of the shadow.
---@param obj_rounding? number The rounding radius of the shadow rectangle corners. Default: 0.0.
---@param flags? Enum.DrawFlags Custom flags for drawing the shadow. Default: Enum.DrawFlags.ShadowCutOutShapeBackground.
---@param offset? Vector|Vec2 The offset of the shadow from the original rectangle. Default: {0.0, 0.0}.
---@return nil
function Render.Shadow(start, end_, color, thickness, obj_rounding, flags, offset) end

---Draws a circle shadow effect.
---@param center Vector|Vec2 The center point of the circle.
---@param radius number The radius of the circle.
---@param color Color The color of the shadow.
---@param thickness number The thickness of the shadow.
---@param num_segments? integer The number of segments for drawing the circle. Default: 12.
---@param flags? Enum.DrawFlags Custom flags for drawing the shadow. Default: Enum.DrawFlags.ShadowCutOutShapeBackground.
---@param offset? Vector|Vec2 The offset of the shadow from the circle. Default: {0.0, 0.0}.
---@return nil
function Render.ShadowCircle(center, radius, color, thickness, num_segments, flags, offset) end

---Draws a shadow convex polygon effect.
---@param points (Vector|Vec2)[] Table of points (Vector or Vec2) defining the convex polygon. Should be more than 2 points.
---@param color Color The color of the shadow.
---@param thickness number The thickness of the shadow.
---@param flags? Enum.DrawFlags Custom flags for drawing the shadow. Default: Enum.DrawFlags.ShadowCutOutShapeBackground.
---@param offset? Vec2 The offset of the shadow from the polygon. Default: {0.0, 0.0}.
---@return nil
function Render.ShadowConvexPoly(points, color, thickness, flags, offset) end

---Draws a shadow n-gon (polygon with n sides) effect.
---@param center Vector|Vec2 The center point of the n-gon.
---@param radius number The radius of the n-gon.
---@param color Color The color of the shadow.
---@param thickness number The thickness of the shadow.
---@param num_segments? integer The number of segments (sides) of the n-gon. Default: 6.
---@param flags? Enum.DrawFlags Custom flags for drawing the shadow. Default: Enum.DrawFlags.ShadowCutOutShapeBackground.
---@param offset? Vector|Vec2 The offset of the shadow from the n-gon. Default: {0.0, 0.0}.
---@return nil
function Render.ShadowNGon(center, radius, color, thickness, num_segments, flags, offset) end

---Applies a blur effect within a specified rectangular area.
---@param start Vector|Vec2 The starting point of the blur rectangle.
---@param end_ Vector|Vec2 The ending point of the blur rectangle.
---@param strength? number The strength of the blur effect. Default: 1.0.
---@param alpha? number The alpha value of the blur effect. Default: 1.0.
---@param rounding? number The rounding radius of the blur rectangle corners. Default: 0.0.
---@param flags? Enum.DrawFlags Custom flags for the blur effect. Default: Enum.DrawFlags.None.
---@return nil
function Render.Blur(start, end_, strength, alpha, rounding, flags) end

---Draws a stylized logo.
---@param center Vector|Vec2 The center position of the logo.
---@param radius number The radius of the logo.
---@param angle? number The rotation angle of the logo. Default: -45.0.
---@param primaryColor? Color Fill color for alternating segments. Defaults to the interface's current primary theme color when omitted.
---@param secondaryColor? Color Fill color for the other segments. Defaults to an off-white when omitted.
---@param drawShadow? boolean Draws the shadow behind the logo. Default: true.
---@return nil
function Render.Logo(center, radius, angle, primaryColor, secondaryColor, drawShadow) end

---Begins a new clipping region. Only the rendering within the specified rectangular area will be displayed.
---@param start Vector|Vec2 The starting point of the clipping rectangle.
---@param end_ Vector|Vec2 The ending point of the clipping rectangle.
---@param intersect? boolean If true, the new clipping area is intersected with the current clipping area. Default: false.
---@return nil
function Render.PushClip(start, end_, intersect) end

---Ends the most recently begun clipping region, restoring the previous clipping region.
---@return nil
function Render.PopClip() end

---Begins a new rotation.
---@param angle number The rotation angle.
---@return nil
function Render.StartRotation(angle) end

---End the rotation.
---@return nil
function Render.StopRotation() end

---Set the global alpha value for rendering.
---Note: Do not forget to reset the global alpha value after your rendering.
---@param alpha number The alpha value to set [0..1]
---@return nil
function Render.SetGlobalAlpha(alpha) end

---Reset the global alpha value for rendering to 1.0.
---@return nil
function Render.ResetGlobalAlpha() end

---An opaque handle to a render target. Returned by Render.FindOrCreateRT and passed to the other render target functions; exposes no fields to read or write. Declared as an alias rather than a class because the runtime publishes no global of this name, only values of this kind.
---@alias render_target userdata

---Creates a new render target or retrieves an existing one by name. If width or height are not provided, the render target will be full screen size.
---@param name string The unique name of the render target.
---@param w? number The width of the render target. Optional.
---@param h? number The height of the render target. Optional.
---@return render_target # handle The handle to the created or found render target.
function Render.FindOrCreateRT(name, w, h) end

---Requests a refresh of a render target on the next Render.RenderRT call.
---Context: callback.on_draw.
---@param handle render_target The render target to refresh.
---@return nil
function Render.MarkDirtyRT(handle) end

---Draws a render target and refreshes its content when requested.
---The callback runs on first use and after Render.MarkDirtyRT. Its optional boolean return value is returned to the caller.
---Context: callback.on_draw.
---@param callback fun():boolean|nil Draws the content into the render target.
---@param handle render_target The render target to draw.
---@param pos Vector|Vec2 The screen position of the render target.
---@param color Color The color tint applied to the render target.
---@param scale? number The render target scale. Default: 1.0.
---@param uvSizeMin? Vector|Vec2 The minimum texture size offset.
---@param uvSizeMax? Vector|Vec2 The maximum texture size offset.
---@return boolean # True when the callback ran and returned true.
function Render.RenderRT(callback, handle, pos, color, scale, uvSizeMin, uvSizeMax) end

---Resizes a render target.
---A number without a height creates a square render target. A call without a size changes the render target to the screen size.
---@param handle render_target The render target to resize.
---@param size? number|Vec2 The new width, square size, or both dimensions.
---@param height? number The new height when size is a width.
---@return nil
---@overload fun(handle: render_target): nil
function Render.ResizeRT(handle, size, height) end

---Loads an image with a grayscale transparency mask and returns its handle.
---White mask pixels keep the image visible and black mask pixels make it transparent. The mask is scaled to the image size.
---@param imagePath string Path to the source image.
---@param maskPath string Path to the grayscale mask.
---@param invertMask? boolean Reverses visible and transparent mask areas. Default: false.
---@return integer # Image handle.
function Render.LoadMaskedImage(imagePath, maskPath, invertMask) end

---Multiplies the active render target by an image's alpha channel.
---Call this after drawing the content that should be masked. The call does nothing outside a render target refresh or when the image handle is invalid.
---Context: Inside the callback passed to Render.RenderRT.
---@param maskHandle integer Handle of the mask image.
---@param invert? boolean Uses the inverse alpha channel. Default: false.
---@return nil
function Render.ApplyMaskRT(maskHandle, invert) end

---Draws render target content without requesting a refresh callback.
---Call Render.RenderRT first in the same draw callback to refresh content when needed.
---Context: callback.on_draw.
---@param handle render_target Render target to draw.
---@param pos Vector|Vec2 Screen position before texture offsets.
---@param color Color Color tint and opacity.
---@param scale? number Display scale. Default: 1.0.
---@param uvSizeMin? Vector|Vec2 Sample origin offset in scaled display pixels.
---@param uvSizeMax? Vector|Vec2 Sample width and height in scaled display pixels.
---@return nil
function Render.ImageRT(handle, pos, color, scale, uvSizeMin, uvSizeMax) end
