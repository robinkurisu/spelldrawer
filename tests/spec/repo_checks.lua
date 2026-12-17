-- Repository workflow checks: local build tools stay untracked, and CI/release run without them.

return function(t)
  t.test(".gitignore keeps local tools out of the repository", function()
    local ignore = t.read_file(t.root .. "/.gitignore")
    local ignored = false
    for line in ignore:gmatch("[^\r\n]+") do
      if line:match("^%s*/tools%s*$") then
        ignored = true
      end
    end
    t.ok(ignored, "/tools should be ignored so build scripts stay local")
  end)

  t.test("CI workflow checks syntax and runs tests without local tools", function()
    local ci = t.read_file(t.root .. "/.github/workflows/ci.yml")
    t.contains(ci, "luac -p")
    t.contains(ci, "lua tests/run.lua")
    t.contains(ci, "pull_request")
    t.ok(not ci:find("tools/", 1, true), "CI must not depend on untracked tools/")
    local release = t.read_file(t.root .. "/.github/workflows/release.yml")
    t.ok(not release:find("check_release.py", 1, true),
      "release workflow must not depend on untracked tools/")
  end)

  t.test("simulator card keeps the internal seed, ability sizes and scenarios out of the menu", function()
    local src = t.read_file(t.root .. "/menu/controls.lua")
    for _, key in ipairs({ "sp_sim_seed", "sp_sim_real", "sp_sim_scenarios" }) do
      t.ok(not src:find(key, 1, true), key .. " must stay an internal default, not a menu setting")
    end
  end)

  t.test("update module validates the Umbrella Lua 5.4 header", function()
    local src = t.read_file(t.root .. "/utils/update.lua")
    t.contains(src, "0x66")
    t.contains(src, "\\25\\147\\13\\10\\26\\10")
    t.contains(src, "checksum")
  end)
end
