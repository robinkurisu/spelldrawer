---@meta
-- Generated file. Do not edit.

---Options accepted by Notification. Every field is optional; an omitted field uses its default or is left unset.
---@class notification_options
---@field id? string Identifier for this notification instance.
---@field duration? number Seconds the notification stays visible. Default: 5.0.
---@field timer? number Countdown duration to display on the notification.
---@field precise_timer? number Alternate, higher-precision countdown duration. Ignored when timer is set.
---@field rounding? number|boolean Corner rounding for the primary and secondary images: a number is a corner radius in pixels, true asks for a fully circular image. Ignored for glyph icons.
---@field hero? string Hero name used as the primary image. Takes precedence over primary_image.
---@field primary_text? string Main text line. Ignored as a caption on its own image when hero is set, but still shown alongside it.
---@field primary_image? string|number Path to an image, or a glyph number. Ignored when hero is set.
---@field primary_image_color? Color Tint applied to the primary image or glyph. Defaults to white.
---@field hero_icon? string Hero name used for the small badge icon. Takes precedence over secondary_image.
---@field secondary_image? string|number Path to an image, or a glyph number, for the badge icon. Ignored when hero_icon is set.
---@field secondary_image_color? Color Tint applied to the secondary image or glyph. Defaults to white.
---@field secondary_text? string Secondary text line.
---@field active? boolean Whether the notification renders in its active state rather than its inactive state.
---@field position? Vector World position the notification anchors to.
---@field sound? string Name of a sound to play once, if the notification was added successfully.

---Creates and displays a side notification.
---@param options notification_options Appearance and content of the notification.
function Notification(options) end
