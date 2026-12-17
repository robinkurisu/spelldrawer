-- detect/predict pure geometry: vector helpers, line and arc prediction, dive/gravity helpers.

return function(t)
  local U = require("utils.all")
  local CFG = U.CFG

  -- predict captures U.trace_line when it loads; this stub lets each test choose the trace result
  local trace_result = { fraction = 1 }
  U.trace_line = function()
    return trace_result
  end

  local P = require("detect.predict")
  local function v(x, y, z)
    return { x = x or 0, y = y or 0, z = z or 0 }
  end

  t.test("len, dist and dist2 are 3-D; flat ignores height", function()
    t.near(P.len(v(3, 4, 12)), 13)
    t.near(P.dist(v(0, 0, 0), v(3, 4, 0)), 5)
    t.near(P.dist(v(0, 0, 0), v(3, 4, 12)), 13)
    t.near(P.dist(v(0, 0, 0), v(3, 4, 12), true), 5)
    t.near(P.dist2(v(1, 2, 3), v(4, 2, 7)), 25)
  end)

  t.test("lerp, raise and along move points as asked", function()
    local p = P.lerp(v(0, 0, 0), v(10, 20, 30), 0.5, 4)
    t.near(p.x, 5); t.near(p.y, 10); t.near(p.z, 19)
    local r = P.raise(v(1, 2, 3), 7)
    t.near(r.x, 1); t.near(r.y, 2); t.near(r.z, 10)
    local a = P.along(v(1, 2, 3), v(1, 0, 0), 5)
    t.near(a.x, 6); t.near(a.y, 2); t.near(a.z, 3)
  end)

  t.test("line_path has 25 points from a to b", function()
    local path = P.line_path(v(0, 0, 0), v(100, 0, 0))
    t.eq(#path, 25)
    t.near(path[1].x, 0)
    t.near(path[#path].x, 100)
    t.near(path[13].x, 50)
  end)

  t.test("gravity_of uses the fallback and gravity_scale", function()
    t.near(P.gravity_of({}), -CFG.GRAVITY_FALLBACK)
    t.near(P.gravity_of({ gravity_scale = 0.5 }), -CFG.GRAVITY_FALLBACK * 0.5)
  end)

  t.test("diving needs both dive speed and a downward heading", function()
    local ok, speed = P.diving(v(0, 0, -100), { dive_min_speed = 100 })
    t.ok(ok, "a fast dive should count")
    t.near(speed, 100)
    local up = P.diving(v(0, 0, 100), { dive_min_speed = 100 })
    t.ok(not up, "an upward move is not a dive")
    local slow = P.diving(v(0, 0, -50), { dive_min_speed = 100 })
    t.ok(not slow, "too slow to be a dive")
  end)

  t.test("predict_line stops clear or at a wall", function()
    trace_result = { fraction = 1 }
    local e, path = P.predict_line(v(0, 0, 0), v(1000, 0, 0), nil, v(0, 0, 0), 100)
    t.ok(e and path, "line should end within its range")
    t.near(e.x, 100); t.eq(#path, 25)

    trace_result = { fraction = 0.5, normal = v(1, 0, 0) }
    local hit = P.predict_line(v(0, 0, 0), v(1000, 0, 0), nil, v(0, 0, 0), 100)
    t.ok(hit, "a wall should stop the lane")
    t.near(hit.x, 50)

    local through = P.predict_line(v(0, 0, 0), v(1000, 0, 0), nil, v(0, 0, 0), 100, nil, true)
    t.ok(through)
    t.near(through.x, 100)

    local body = P.predict_line(v(0, 0, 0), v(1000, 0, 0), nil, v(0, 0, 0), 100, nil, false, 10)
    t.ok(body and body.x < 50, "a body radius stops short of the wall")

    t.eq(P.predict_line(v(0, 0, 0), v(50, 0, 0), nil, v(0, 0, 0), 100), nil, "too slow")
    t.eq(P.predict_line(v(0, 0, 0), v(1000, 0, 0), nil, v(100, 0, 0), 100), nil, "range already spent")
  end)

  t.test("predict_arc ends where its path meets a wall", function()
    trace_result = { fraction = 1 }
    local none = P.predict_arc(v(0, 0, 0), v(100, 0, 0), {})
    t.eq(none, nil, "no wall or floor within the arc's range")

    trace_result = { fraction = 0.5 }
    local hit, path = P.predict_arc(v(0, 0, 0), v(100, 0, 0), {})
    t.ok(hit and path, "a hit should end the arc")
    t.ok(#path >= 2, "arc path keeps its points")
    local last = path[#path]
    t.near(last.x, hit.x); t.near(last.y, hit.y); t.near(last.z, hit.z)

    trace_result = { fraction = 1 }
    local no_dive = P.predict_arc(v(0, 0, 0), v(0, 0, 50), { dive_min_speed = 100 })
    t.eq(no_dive, nil, "a dive spell ignores a non-diving velocity")
  end)

  t.test("bounce_on cuts the path at the fuse time", function()
    trace_result = { fraction = 1 }
    local path = P.line_path(v(0, 0, 0), v(0, 0, 0))
    for i = 2, #path do path[i].z = 0 end
    local at, cut = P.bounce_on(path, v(0, 0, 0), 0.02, { bounce = 0.5 }, nil)
    t.ok(at and cut and #cut >= 2, "fuse should return a cut path")
    t.near(at.z, 0)
  end)
end
