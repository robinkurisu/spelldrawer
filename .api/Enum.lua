---@meta
-- Generated file. Do not edit.

Enum = {}

---How a particle effect attaches to an entity.
---@enum Enum.ParticleAttachment
Enum.ParticleAttachment = {
    PATTACH_INVALID = 4294967295,
    PATTACH_ABSORIGIN = 0,
    PATTACH_ABSORIGIN_FOLLOW = 1,
    PATTACH_CUSTOMORIGIN = 2,
    PATTACH_CUSTOMORIGIN_FOLLOW = 3,
    PATTACH_POINT = 4,
    PATTACH_POINT_FOLLOW = 5,
    PATTACH_EYES_FOLLOW = 6,
    PATTACH_OVERHEAD_FOLLOW = 7,
    PATTACH_WORLDORIGIN = 8,
    PATTACH_ROOTBONE_FOLLOW = 9,
    PATTACH_RENDERORIGIN_FOLLOW = 10,
    PATTACH_MAIN_VIEW = 11,
    PATTACH_WATERWAKE = 12,
    PATTACH_CENTER_FOLLOW = 13,
    PATTACH_CUSTOM_GAME_STATE_1 = 14,
    PATTACH_HEALTHBAR = 15,
    MAX_PATTACH_TYPES = 16,
}

---Keyboard and mouse button codes.
---@enum Enum.ButtonCode
Enum.ButtonCode = {
    BUTTON_CODE_INVALID = -1,
    BUTTON_CODE_NONE = 0,
    KEY_FIRST = 0,
    KEY_NONE = 0,
    KEY_0 = 1,
    KEY_1 = 2,
    KEY_2 = 3,
    KEY_3 = 4,
    KEY_4 = 5,
    KEY_5 = 6,
    KEY_6 = 7,
    KEY_7 = 8,
    KEY_8 = 9,
    KEY_9 = 10,
    KEY_A = 11,
    KEY_B = 12,
    KEY_C = 13,
    KEY_D = 14,
    KEY_E = 15,
    KEY_F = 16,
    KEY_G = 17,
    KEY_H = 18,
    KEY_I = 19,
    KEY_J = 20,
    KEY_K = 21,
    KEY_L = 22,
    KEY_M = 23,
    KEY_N = 24,
    KEY_O = 25,
    KEY_P = 26,
    KEY_Q = 27,
    KEY_R = 28,
    KEY_S = 29,
    KEY_T = 30,
    KEY_U = 31,
    KEY_V = 32,
    KEY_W = 33,
    KEY_X = 34,
    KEY_Y = 35,
    KEY_Z = 36,
    KEY_PAD_0 = 37,
    KEY_PAD_1 = 38,
    KEY_PAD_2 = 39,
    KEY_PAD_3 = 40,
    KEY_PAD_4 = 41,
    KEY_PAD_5 = 42,
    KEY_PAD_6 = 43,
    KEY_PAD_7 = 44,
    KEY_PAD_8 = 45,
    KEY_PAD_9 = 46,
    KEY_PAD_DIVIDE = 47,
    KEY_PAD_MULTIPLY = 48,
    KEY_PAD_MINUS = 49,
    KEY_PAD_PLUS = 50,
    KEY_PAD_ENTER = 51,
    KEY_PAD_DECIMAL = 52,
    KEY_LBRACKET = 54,
    KEY_RBRACKET = 55,
    KEY_SEMICOLON = 56,
    KEY_APOSTROPHE = 57,
    KEY_BACKQUOTE = 58,
    KEY_COMMA = 59,
    KEY_PERIOD = 60,
    KEY_SLASH = 61,
    KEY_BACKSLASH = 62,
    KEY_MINUS = 63,
    KEY_EQUAL = 64,
    KEY_ENTER = 65,
    KEY_SPACE = 66,
    KEY_BACKSPACE = 67,
    KEY_TAB = 68,
    KEY_CAPSLOCK = 69,
    KEY_NUMLOCK = 70,
    KEY_ESCAPE = 71,
    KEY_SCROLLLOCK = 72,
    KEY_INSERT = 73,
    KEY_DELETE = 74,
    KEY_HOME = 75,
    KEY_END = 76,
    KEY_PAGEUP = 77,
    KEY_PAGEDOWN = 78,
    KEY_BREAK = 79,
    KEY_LSHIFT = 80,
    KEY_RSHIFT = 81,
    KEY_LALT = 82,
    KEY_RALT = 83,
    KEY_LCONTROL = 84,
    KEY_RCONTROL = 85,
    KEY_LWIN = 86,
    KEY_RWIN = 87,
    KEY_APP = 88,
    KEY_UP = 89,
    KEY_LEFT = 90,
    KEY_DOWN = 91,
    KEY_RIGHT = 92,
    KEY_F1 = 93,
    KEY_F2 = 94,
    KEY_F3 = 95,
    KEY_F4 = 96,
    KEY_F5 = 97,
    KEY_F6 = 98,
    KEY_F7 = 99,
    KEY_F8 = 100,
    KEY_F9 = 101,
    KEY_F10 = 102,
    KEY_F11 = 103,
    KEY_F12 = 104,
    KEY_CAPSLOCKTOGGLE = 105,
    KEY_NUMLOCKTOGGLE = 106,
    KEY_SCROLLLOCKTOGGLE = 107,
    KEY_MOUSE1 = 314,
    KEY_MOUSE2 = 315,
    KEY_MOUSE3 = 316,
    KEY_MOUSE4 = 317,
    KEY_MOUSE5 = 318,
    KEY_MWHEELUP = 319,
    KEY_MWHEELDOWN = 320,
}

---Style flags used when creating a font.
---@enum Enum.FontCreate
Enum.FontCreate = {
    FONTFLAG_NONE = 0,
    FONTFLAG_ITALIC = 1,
    FONTFLAG_UNDERLINE = 2,
    FONTFLAG_STRIKEOUT = 4,
    FONTFLAG_SYMBOL = 8,
    FONTFLAG_ANTIALIAS = 16,
    FONTFLAG_GAUSSIANBLUR = 32,
    FONTFLAG_ROTARY = 64,
    FONTFLAG_DROPSHADOW = 128,
    FONTFLAG_ADDITIVE = 256,
    FONTFLAG_OUTLINE = 512,
    FONTFLAG_CUSTOM = 1024,
    FONTFLAG_BITMAP = 2048,
}

---Font weight, from thinnest to heaviest.
---@enum Enum.FontWeight
Enum.FontWeight = {
    THIN = 100,
    ULTRALIGHT = 200,
    LIGHT = 300,
    NORMAL = 400,
    MEDIUM = 500,
    SEMIBOLD = 600,
    BOLD = 700,
    EXTRABOLD = 800,
    HEAVY = 900,
}

---Kind of key or scroll event.
---@enum Enum.KeyEvent
Enum.KeyEvent = {
    SCROLL_DOWN = 0,
    SCROLL_UP = 1,
    KEY_DOWN = 2,
    KEY_UP = 3,
}

---Kinds of menu widget.
---@enum Enum.WidgetType
Enum.WidgetType = {
    MenuFirstTab = 0,
    MenuSection = 1,
    MenuSecondTab = 2,
    MenuThirdTab = 3,
    MenuGroup = 4,
    MenuSwitch = 5,
    MenuBind = 6,
    MenuSliderFloat = 7,
    MenuSliderInt = 8,
    MenuColorPicker = 9,
    MenuButton = 11,
    MenuComboBox = 12,
    MenuMultiComboBox = 13,
    MenuGearAttachment = 14,
    MenuInputBox = 15,
    MenuMultiSelect = 16,
    MenuSearch = 17,
    MenuThemePicker = 18,
    MenuLabel = 19,
    MenuCustomBind = 22,
    MenuTypesCount = 25,
    MenuTypeInvalid = 26,
}

---Placement of a menu group.
---@enum Enum.GroupSide
Enum.GroupSide = {
    Default = -1,
    Left = 1,
    Right = 2,
    FullWidth = 3,
}

---Team an entity belongs to.
---@enum Enum.TeamNum
Enum.TeamNum = {
    TEAM_NONE = 0,
    TEAM_AMBER = 2,
    TEAM_SAPPHIRE = 3,
    TEAM_NEUTRAL = 4,
}

---Whether an entity is receiving updates.
---@enum Enum.DormancyType
Enum.DormancyType = {
    ENTITY_NOT_DORMANT = 0,
    ENTITY_DORMANT = 1,
    ENTITY_SUSPENDED = 2,
}

---Filter applied when drawing an image.
---@enum Enum.ImageFilter
Enum.ImageFilter = {
    None = 0,
    Grayscale = 2,
    Negative = 1,
    White = 3,
    Black = 4,
    LuminanceAlpha = 5,
}

---Flags controlling how a shape is drawn.
---@enum Enum.DrawFlags
Enum.DrawFlags = {
    None = 0,
    Closed = 1,
    RoundCornersTopLeft = 16,
    RoundCornersTopRight = 32,
    RoundCornersBottomLeft = 64,
    RoundCornersBottomRight = 128,
    RoundCornersNone = 256,
    RoundCornersTop = 48,
    RoundCornersBottom = 192,
    RoundCornersLeft = 80,
    RoundCornersRight = 160,
    RoundCornersAll = 240,
    RoundCornersDefault_ = 240,
    RoundCornersMask_ = 496,
    ShadowCutOutShapeBackground = 512,
}

---Result of ability:can_be_executed.
---READY, COOLDOWN, PASSIVE and BUSY are the states scripts branch on. UNSPECIFIED may also be returned.
---@enum Enum.AbilityExecuteState
Enum.AbilityExecuteState = {
    INVALID = -1,
    READY = 0,
    COOLDOWN = 2,
    PASSIVE = 3,
    UNSPECIFIED = 7,
    BUSY = 10,
}
