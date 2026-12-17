-- simulator/score: per-spell counting, streak/best accounting, breakdown buckets, summary lines
-- and most_hit ordering.

return function(t)
  local U = require("utils.all")
  local S = U.state
  local score = require("simulator.score")

  local function capture(fn)
    local logs = {}
    local old_log = U.log
    U.log = function(f, ...)
      logs[#logs + 1] = U.fmt(f, ...)
    end
    local ok, err = pcall(fn, logs)
    U.log = old_log
    if not ok then
      error(err, 0)
    end
    return logs
  end

  t.test("reset empties the counts and current returns the live table", function()
    S.now = 100
    score.reset()
    local c = score.current()
    t.eq(c.n, 0)
    t.eq(c.hit, 0)
    t.eq(c.blocked, 0)
    t.eq(c.streak, 0)
    t.eq(c.best, 0)
    t.eq(c.since, 100)
    t.eq(next(c.names), nil)
    t.eq(score.current(), c)
  end)

  t.test("record counts spells by result, name, mode, side, warning, gave and weights", function()
    S.now = 1000
    score.reset()
    score.record({
      name = "Hook", result = "hit", sector = 1, mode = "none", warn = 0.2,
      gave = true, weighted = false, depth = 10, react = 0.1,
      why = "no escape, Warp Stone not ready (in_cd true, 0.2), bound by walls",
    })
    score.record({
      name = "Hook", result = "dodged", sector = 0, mode = "walk", warn = 0.5,
      gave = false, weighted = false, gap = 100, react = 0.3,
    })
    score.record({
      name = "Fireball", result = "blocked", sector = 2, mode = "counterspell", warn = 1.2,
      gave = false, weighted = true, apart = 50, pull = "cover", late = 0.1,
      gap = 30, react = 0.2,
    })
    score.record({
      name = "Hook", result = "hit", sector = 1, mode = "walk", warn = 0.6,
      gave = true, depth = 50, why = "no escape",
    })

    local c = score.current()
    t.eq(c.n, 4)
    t.eq(c.hit, 2)
    t.eq(c.blocked, 1)
    t.eq(c.streak, 0, "the last hit resets the streak")
    t.eq(c.best, 2, "a dodge and a block made the best streak")

    t.eq(c.names.Hook.n, 3)
    t.eq(c.names.Hook.hit, 2)
    t.eq(c.names.Fireball.n, 1)
    t.eq(c.names.Fireball.hit, 0)

    t.eq(c.modes.walk.n, 2)
    t.eq(c.modes.walk.hit, 1)
    t.eq(c.modes.none.n, 1)
    t.eq(c.modes.none.hit, 1)
    t.eq(c.modes.counterspell.n, 1)

    t.eq(c.sides[1].n, 2)
    t.eq(c.sides[1].hit, 2)
    t.eq(c.sides[0].hit, 0)
    t.eq(c.sides[2].n, 1)

    t.eq(c.warns[1].n, 1)
    t.eq(c.warns[2].n, 1)
    t.eq(c.warns[3].n, 1)
    t.eq(c.warns[4].n, 1)
    t.eq(c.warns[4].hit, 0)

    t.eq(c.gave[1].n, 2)
    t.eq(c.gave[2].hit, 2)

    t.eq(c.ways[1].n, 2)
    t.eq(c.ways[1].hit, 1)
    t.eq(c.ways[2].n, 1)
    t.eq(c.ways[2].hit, 0)
    t.eq(c.pulls.cover.n, 1)
    t.eq(c.pulls.cover.hit, 0)
    t.near(c.apart_sum, 50)
    t.near(c.apart_n, 1)
    t.near(c.late_sum, 0.1)
    t.near(c.late_max, 0.1)

    t.eq(c.clipped, 1)
    t.eq(c.square, 1)
    t.near(c.gap_sum, 130)
    t.eq(c.gap_n, 2)
    t.near(c.close, 30)
    t.near(c.react_sum, 0.6)
    t.eq(c.react_n, 3)

    t.eq(c.whys["no escape"].n, 2)
    t.eq(c.whys["no escape"].hit, 2)
    t.eq(c.whys["Warp Stone not ready (in_cd true, N)"].n, 1,
      "numbers in a reason read as N and commas inside brackets do not split it")
    t.eq(c.whys["bound by walls"].n, 1)
  end)

  t.test("most_hit drops buckets with no hits and orders by hit, count, then name", function()
    local list = score.most_hit({
      a = { key = "a", n = 5, hit = 2 },
      b = { key = "b", n = 5, hit = 2 },
      c = { key = "c", n = 3, hit = 2 },
      d = { key = "d", n = 10, hit = 4 },
      e = { key = "e", n = 9, hit = 0 },
    })
    t.eq(#list, 4)
    t.eq(list[1].key, "d")
    t.eq(list[2].key, "a")
    t.eq(list[3].key, "b")
    t.eq(list[4].key, "c")
  end)

  t.test("exposed answer, warning and weight names stay intact", function()
    t.eq(score.MODE_NAME.walk, "walk")
    t.eq(score.MODE_NAME.spell, "escape spell")
    t.eq(score.MODE_NAME.counterspell, "Counterspell")
    t.eq(score.MODE_NAME["no plan"], "no plan")
    t.eq(score.WARN_NAME[1], "under 0.3 s")
    t.eq(score.WARN_NAME[4], "over 1 s")
    t.eq(score.WEIGHTS[1], "retreat")
    t.eq(score.WEIGHTS[4], "momentum")
  end)

  t.test("side_name names the eight sides and on-you sector", function()
    t.eq(score.side_name(0), "On You")
    t.eq(score.side_name(1), "Front")
    t.eq(score.side_name(4), "Behind Right")
    t.eq(score.side_name(8), "Front Left")
    t.eq(score.side_name(9), "On You", "unknown sectors fall back to On You")
  end)

  t.test("summary logs nothing before any spell and the full breakdown after", function()
    S.now = 2000
    score.reset()
    local empty = capture(function(logs)
      score.summary()
      t.eq(#logs, 0)
    end)
    t.eq(#empty, 0)

    S.now = 2000
    score.reset()
    score.record({
      name = "Hook", result = "hit", sector = 1, mode = "none", warn = 0.2,
      gave = true, weighted = false, depth = 10, react = 0.1,
      why = "no escape, Warp Stone not ready (in_cd true, 0.2), bound by walls",
    })
    score.record({
      name = "Hook", result = "dodged", sector = 0, mode = "walk", warn = 0.5,
      gave = false, weighted = false, gap = 100, react = 0.3,
    })
    score.record({
      name = "Fireball", result = "blocked", sector = 2, mode = "counterspell", warn = 1.2,
      gave = false, weighted = true, apart = 50, pull = "cover", late = 0.1,
      gap = 30, react = 0.2,
    })
    score.record({
      name = "Hook", result = "hit", sector = 1, mode = "walk", warn = 0.6,
      gave = true, depth = 50, why = "no escape",
    })
    S.now = 2010
    local logs = capture(function()
      score.summary()
    end)
    local all = table.concat(logs, "\n")
    t.contains(all, "sim summary: 4 spells in 10 s: 1 dodged (50%), 1 blocked, 2 hit (1 clipped, 1 square); best streak 2")
    t.contains(all, "closest call 0.76 m, average clearance 1.65 m, average first plan 0.20 s")
    t.contains(all, "sim summary, by warning time")
    t.contains(all, "under 0.3 s 0/1 (0%)")
    t.contains(all, "0.3 to 0.6 s 1/1 (100%)")
    t.contains(all, "0.6 to 1 s 0/1 (0%)")
    t.contains(all, "over 1 s 1/1 (100%)")
    t.contains(all, "sim summary, by given up")
    t.contains(all, "kept 2/2 (100%)")
    t.contains(all, "given up 0/2 (0%)")
    t.contains(all, "sim summary, by answer")
    t.contains(all, "walk 1/2 (50%)")
    t.contains(all, "Counterspell 1/1 (100%)")
    t.contains(all, "sim summary, by side")
    t.contains(all, "Front 0/2 (0%)")
    t.contains(all, "Front Right 1/1 (100%)")
    t.contains(all, "On You 1/1 (100%)")
    t.contains(all, "sim summary, by evade weights")
    t.contains(all, "the shortest way out 1/2 (50%)")
    t.contains(all, "moved by the weights 1/1 (100%)")
    t.contains(all, "those moved, 1.3 m off the shortest and out 0.10 s later on average (0.10 s at most)")
    t.contains(all, "cover 1/1 (100%)")
    t.contains(all, "sim summary, hit most (dodged/spells): Hook 1/3 (33%)")
    t.ok(not all:find("Fireball", 1, true), "spells that never hit are left out of hit most")
    t.contains(all, "sim summary, why no way out (hits)")
    t.contains(all, "Warp Stone not ready (in_cd true, N) x1")
    t.contains(all, "no escape x2")
  end)

  t.test("summary caps hit-most spells at fifteen", function()
    S.now = 3000
    score.reset()
    for i = 1, 17 do
      score.record({
        name = ("Spell%02d"):format(i), result = "hit", sector = 0, mode = "none",
        warn = 0.5, gave = false,
      })
    end
    local logs = capture(function()
      score.summary()
    end)
    local line
    for _, l in ipairs(logs) do
      if l:find("sim summary, hit most", 1, true) then
        line = l
      end
    end
    t.ok(line, "hit-most line should be logged")
    local count = 0
    for _ in line:gmatch(";") do count = count + 1 end
    t.eq(count + 1, 15, "the summary lists at most fifteen spells")
    t.contains(line, "Spell01")
    t.ok(not line:find("Spell17", 1, true), "the last spells are cut off")
    score.reset()
  end)
end
