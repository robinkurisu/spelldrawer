-- The shipped script's auto-update installer: reads version.txt, checks a downloaded build, writes
-- it beside the current file, backs the previous one up, and swaps it in only after it verifies.
-- The HTTP checks stay in spelldrawer.lua; everything here is plain Lua io/os so it can be fault
-- injected in tests (env.open, env.rename, env.remove).

local M = {}

local FNV_OFFSET = 0xcbf29ce484222325
local FNV_PRIME = 0x100000001b3
local LUAC_DATA = "\25\147\13\10\26\10" -- stock Lua 5.4 LUAC_DATA
local SHIPPED_VERSION = 0x66 -- build_bytecode.py forces this Umbrella chunk version

-- FNV-1a 64-bit as 16 hex digits, split in halves so signed integer formatting can't sign-extend it
local function checksum(data)
  local h = FNV_OFFSET
  for i = 1, #data do
    h = (h ~ data:byte(i)) * FNV_PRIME
  end

  return ("%08x%08x"):format((h >> 32) & 0xffffffff, h & 0xffffffff)
end

M.checksum = checksum

-- version.txt: "<version> <bytes>", optionally followed by a checksum (new builds write one;
-- older release pairs have two fields)
local function parse(text)
  if type(text) ~= "string" then
    return nil
  end

  local ver, size, sum = text:match("^%s*(%d+%.%d+%.%d+)%s+(%d+)%s*(%x*)%s*$")
  if not ver then
    return nil
  end

  if sum == "" then
    sum = nil
  end

  return ver, tonumber(size), sum
end

M.parse = parse

-- whether `code` is the Umbrella Lua 5.4 chunk `size` bytes long and matching `checksum` when given
local function validate(code, size, sum)
  if type(code) ~= "string" then
    return nil, "no data"
  end

  if size and #code ~= size then
    return nil, ("%d bytes, %s expected"):format(#code, tostring(size))
  end

  if #code < 12 then
    return nil, "too short to be a Lua chunk"
  end

  if code:sub(1, 4) ~= "\27Lua" then
    return nil, "not a Lua chunk"
  end

  if code:byte(5) ~= SHIPPED_VERSION then
    return nil, ("Lua chunk version 0x%02x, expected 0x%02x"):format(code:byte(5), SHIPPED_VERSION)
  end

  if code:byte(6) ~= 0 then
    return nil, "bad Lua chunk format byte"
  end

  if code:sub(7, 12) ~= LUAC_DATA then
    return nil, "bad Lua chunk header"
  end

  if sum and checksum(code) ~= sum:lower() then
    return nil, "checksum does not match version.txt"
  end

  return true
end

M.validate = validate

-- `path`'s bytes, or nil when it doesn't open/read
local function read_file(path, open)
  local f = open(path, "rb")
  if not f then
    return nil
  end

  local ok, data = pcall(f.read, f, "a")
  f:close()
  return ok and type(data) == "string" and data or nil
end

-- writes `data` to `path`, checking both write and close (neither throws on a full or locked disk)
local function write_file(path, data, open, remove)
  if remove then
    remove(path)
  end

  local f, err = open(path, "wb")
  if not f then
    return nil, err or "could not open for writing"
  end

  local wrote, werr = f:write(data)
  local closed, cerr = f:close()
  if not wrote or not closed then
    return nil, werr or cerr or "write failed"
  end

  return true
end

-- Installs `code` as `dir .. "evade.lua"` after backing up the current file. Returns true and the
-- backup path on success, or nil and why. A failed swap restores the previous file when it can;
-- the backup is kept either way.
local function install(dir, ver, size, sum, code, env)
  env = env or {}
  local open = env.open or io.open
  local rename = env.rename or os.rename
  local remove = env.remove or os.remove

  local ok, why = validate(code, size, sum)
  if not ok then
    return nil, why
  end

  local target = dir .. "evade.lua"
  local backup = target .. ".bak"
  local temp = target .. ".tmp"
  local prev = read_file(target, open)
  if prev then
    local bok, bwhy = write_file(backup, prev, open, remove)
    if not bok then
      return nil, "backup failed: " .. tostring(bwhy)
    end

    if read_file(backup, open) ~= prev then
      return nil, "backup did not verify"
    end
  end

  local tok, twhy = write_file(temp, code, open, remove)
  if not tok then
    if remove then
      remove(temp)
    end

    return nil, "temp write failed: " .. tostring(twhy)
  end

  if read_file(temp, open) ~= code then
    if remove then
      remove(temp)
    end

    return nil, "temp file did not verify"
  end

  -- os.rename replaces the target atomically on POSIX; on Windows it refuses an existing target,
  -- so fall back to removing the target and renaming again
  local rok, rerr = rename(temp, target)
  if not rok then
    remove(target)
    rok, rerr = rename(temp, target)
  end

  if not rok then
    if remove then
      remove(temp)
    end

    local restored
    if prev and read_file(target, open) ~= prev then
      restored = write_file(target, prev, open, nil)
    end

    if prev and not restored then
      return nil, ("replace failed (%s); previous file is in %sevade.lua.bak")
        :format(tostring(rerr), dir)
    end

    return nil, "replace failed: " .. tostring(rerr)
  end

  local final = read_file(target, open)
  if final ~= code then
    local restored
    if prev then
      restored = write_file(target, prev, open, nil)
    end

    if prev and not restored then
      return nil, "new file did not verify; restore from " .. backup
    end

    return nil, restored and "new file did not verify; previous version restored"
      or "new file did not verify"
  end

  if remove then
    remove(temp)
  end

  return true, backup
end

M.install = install

return M
