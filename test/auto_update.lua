-- utils/update: version parsing, chunk validation, checksum and the install/rollback paths with a
-- fault-injectable filesystem, plus static checks that spelldrawer.lua uses it.

return function(t)
  local update = require("utils.update")

  local GOOD = "\27Lua\102\0\25\147\13\10\26\10" .. ("chunk-bytes"):rep(20)
  local OLD = "old-script-bytes"
  local NEW = GOOD

  -- A tiny in-memory filesystem matching the io.open/os.rename/os.remove calls update.install makes.
  local function fake_fs(initial, opts)
    opts = opts or {}
    local files = {}
    for k, v in pairs(initial or {}) do files[k] = v end
    local log = {}
    local env = {}

    env.open = function(path, mode)
      log[#log + 1] = "open " .. path .. " " .. mode
      if opts.fail_open and opts.fail_open(path, mode) then
        return nil, "open denied"
      end

      if mode == "rb" then
        local data = files[path]
        if data == nil then
          return nil, "not found"
        end

        return {
          read = function() return data end,
          close = function() return true end,
        }
      elseif mode == "wb" then
        local buf, closed = {}, false
        local handle = {
          write = function(self, data)
            if opts.fail_write and opts.fail_write(path, data) then
              return nil, "disk full"
            end
            buf[#buf + 1] = data
            return self
          end,
          close = function()
            if closed then return nil, "double close" end
            closed = true
            if opts.fail_close and opts.fail_close(path) then
              return nil, "close failed"
            end
            local data = table.concat(buf)
            if opts.transform_write then
              data = opts.transform_write(path, data)
            end
            files[path] = data
            return true
          end,
        }
        return handle
      end

      return nil, "unsupported mode"
    end

    env.rename = function(from, to)
      log[#log + 1] = "rename " .. from .. " -> " .. to
      if opts.rename then
        local ok, err = opts.rename(from, to, files)
        if not ok then return nil, err or "rename failed" end
        return true
      end
      if opts.windows and files[to] ~= nil then
        return nil, "already exists"
      end
      if files[from] == nil then
        return nil, "no such file"
      end
      files[to], files[from] = files[from], nil
      return true
    end

    env.remove = function(path)
      log[#log + 1] = "remove " .. path
      if opts.fail_remove and opts.fail_remove(path) then
        return nil, "remove denied"
      end
      if files[path] == nil then
        return nil, "not found"
      end
      files[path] = nil
      return true
    end

    return env, files, log
  end

  t.test("fnv1a64 checksum matches known vectors", function()
    t.eq(update.checksum(""), "cbf29ce484222325")
    t.eq(update.checksum("hello"), "a430d84680aabd0b")
    t.eq(#update.checksum(GOOD), 16)
  end)

  t.test("parse reads version, size and optional checksum", function()
    local ver, size, sum = update.parse("1.6.6 12345\n")
    t.eq(ver, "1.6.6"); t.eq(size, 12345); t.eq(sum, nil)
    ver, size, sum = update.parse(" 1.6.6 12345 abcdef0123456789 \n")
    t.eq(ver, "1.6.6"); t.eq(size, 12345); t.eq(sum, "abcdef0123456789")
    t.eq(update.parse("garbage"), nil)
    t.eq(update.parse("1.6 123"), nil)
    t.eq(update.parse(nil), nil)
  end)

  t.test("validate checks size, header and optional checksum", function()
    local ok, why = update.validate(GOOD, #GOOD, nil)
    t.eq(ok, true)
    t.ok(why == nil)
    ok, why = update.validate(GOOD, #GOOD + 1)
    t.eq(ok, nil); t.contains(why, "expected")
    ok, why = update.validate("not a lua chunk", nil)
    t.eq(ok, nil); t.contains(why, "Lua chunk")
    ok, why = update.validate("\27Lua\84\0\25\147\13\10\26\10xxxx", nil)
    t.eq(ok, nil); t.contains(why, "version")
    ok, why = update.validate("\27Lua\102\1\25\147\13\10\26\10xxxx", nil)
    t.eq(ok, nil); t.contains(why, "format")
    ok, why = update.validate("\27Lua\102\0bad-header", nil)
    t.eq(ok, nil); t.contains(why, "header")
    ok, why = update.validate(GOOD, #GOOD, "0000000000000000")
    t.eq(ok, nil); t.contains(why, "checksum")
    ok = update.validate(GOOD, #GOOD, update.checksum(GOOD))
    t.eq(ok, true)
  end)

  t.test("install spawns a sibling temp, backs up and swaps", function()
    local env, files, log = fake_fs({ ["evade.lua"] = OLD })
    local ok, backup = update.install("", "1.6.6", #NEW, update.checksum(NEW), NEW, env)
    t.eq(ok, true, backup)
    t.eq(backup, "evade.lua.bak")
    t.eq(files["evade.lua"], NEW)
    t.eq(files["evade.lua.bak"], OLD)
    t.eq(files["evade.lua.tmp"], nil)
    t.ok(table.concat(log, "\n"):find("rename evade.lua.tmp -> evade.lua", 1, true), "must rename temp into place")
  end)

  t.test("install falls back to remove-and-rename on Windows", function()
    local env, files = fake_fs({ ["evade.lua"] = OLD }, { windows = true })
    local ok, err = update.install("", "1.6.6", #NEW, nil, NEW, env)
    t.eq(ok, true, err)
    t.eq(files["evade.lua"], NEW)
    t.eq(files["evade.lua.bak"], OLD)
    t.eq(files["evade.lua.tmp"], nil)
  end)

  t.test("install refuses a bad download before touching the target", function()
    local env, files, log = fake_fs({ ["evade.lua"] = OLD })
    local ok, why = update.install("", "1.6.6", #NEW + 1, nil, NEW, env)
    t.eq(ok, nil); t.contains(why, "expected")
    t.eq(files["evade.lua"], OLD)
    t.eq(files["evade.lua.bak"], nil)
    t.eq(#log, 0, "no file operation should run for a bad chunk")
  end)

  t.test("install stops on a failed backup", function()
    local env, files = fake_fs({ ["evade.lua"] = OLD }, {
      fail_write = function(path) return path == "evade.lua.bak" end,
    })
    local ok, why = update.install("", "1.6.6", #NEW, nil, NEW, env)
    t.eq(ok, nil); t.contains(why, "backup failed")
    t.eq(files["evade.lua"], OLD)
    t.eq(files["evade.lua.tmp"], nil)
  end)

  t.test("install leaves the target alone when the temp write or close fails", function()
    local env, files = fake_fs({ ["evade.lua"] = OLD }, {
      fail_write = function(path) return path == "evade.lua.tmp" end,
    })
    local ok, why = update.install("", "1.6.6", #NEW, nil, NEW, env)
    t.eq(ok, nil); t.contains(why, "temp write failed")
    t.eq(files["evade.lua"], OLD)
    t.eq(files["evade.lua.tmp"], nil)

    local env2, files2 = fake_fs({ ["evade.lua"] = OLD }, {
      fail_close = function(path) return path == "evade.lua.tmp" end,
    })
    ok, why = update.install("", "1.6.6", #NEW, nil, NEW, env2)
    t.eq(ok, nil); t.contains(why, "temp write failed")
    t.eq(files2["evade.lua"], OLD)
    t.eq(files2["evade.lua.tmp"], nil)
  end)

  t.test("install rejects a temp file that does not read back equal", function()
    local env, files = fake_fs({ ["evade.lua"] = OLD }, {
      transform_write = function(path, data)
        if path == "evade.lua.tmp" then return data .. "x" end
        return data
      end,
    })
    local ok, why = update.install("", "1.6.6", #NEW, nil, NEW, env)
    t.eq(ok, nil); t.contains(why, "temp file did not verify")
    t.eq(files["evade.lua"], OLD)
    t.eq(files["evade.lua.tmp"], nil)
  end)

  t.test("install restores the previous file when the swap fails", function()
    local env, files = fake_fs({ ["evade.lua"] = OLD }, {
      rename = function() return false, "rename denied" end,
    })
    local ok, why = update.install("", "1.6.6", #NEW, nil, NEW, env)
    t.eq(ok, nil); t.contains(why, "replace failed")
    t.eq(files["evade.lua"], OLD, "rollback writes the previous file back")
    t.eq(files["evade.lua.bak"], OLD)
    t.eq(files["evade.lua.tmp"], nil)
  end)

  t.test("install reports the backup path when rollback also fails", function()
    local env, files = fake_fs({ ["evade.lua"] = OLD }, {
      rename = function() return false, "rename denied" end,
      fail_write = function(path) return path == "evade.lua" end,
    })
    local ok, why = update.install("", "1.6.6", #NEW, nil, NEW, env)
    t.eq(ok, nil); t.contains(why, "evade.lua.bak")
    t.ok(files["evade.lua"] == nil or files["evade.lua"] == "",
      "target should not hold the new build when rollback fails")
    t.eq(files["evade.lua.bak"], OLD)
    t.eq(files["evade.lua.tmp"], nil)
  end)

  t.test("install restores the previous file when the swapped file fails verification", function()
    local env, files = fake_fs({ ["evade.lua"] = OLD }, {
      rename = function(from, to, f)
        if f[from] == nil then return false, "no such file" end
        f[to] = "corrupted-after-swap"
        f[from] = nil
        return true
      end,
    })
    local ok, why = update.install("", "1.6.6", #NEW, nil, NEW, env)
    t.eq(ok, nil); t.contains(why, "previous version restored")
    t.eq(files["evade.lua"], OLD)
    t.eq(files["evade.lua.bak"], OLD)
    t.eq(files["evade.lua.tmp"], nil)
  end)

  t.test("spelldrawer.lua uses the hardened update module", function()
    local src = t.read_file(t.root .. "/spelldrawer.lua")
    t.contains(src, 'local SHIPPED = false')
    t.contains(src, 'require("utils.update")')
    t.contains(src, "update.parse(body or \"\")")
    t.contains(src, "update.install(dir, ver, size, sum, code)")
    t.contains(src, '"utils.update"')
    t.contains(src, '"simulator.record"')
    t.ok(not src:find('io.open(dir .. "evade.lua"', 1, true), "old in-place write should be gone")
    t.ok(not src:find("written over", 1, true), "old log wording should be gone")
  end)
end
