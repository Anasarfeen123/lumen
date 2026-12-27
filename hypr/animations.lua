-- ── Animations ───────────────────────────────────────────────────────────────
-- Durations (LM.t.*, Hyprland speed: 1 = 100 ms) and curves (lm_*) come from
-- theme/tokens.toml [motion]. DESIGN.md §7: exits faster than entries;
-- motion must explain something.
for name, points in pairs(LM.curves) do
    hl.curve("lm_" .. name, { type = "bezier", points = points })
end

-- Springs (Hyprland 0.55+): a window that is moved again mid-way carries its speed
-- on instead of starting over. `bounce` 1 = none, lower = livelier. They follow the
-- animation speed setting; an older Hyprland, or reduced motion, keeps the curves.
local springs = {}
local function spring(name, stiffness, bounce)
    local k = stiffness * (2.8 / math.max(LM.t.window, 0.5)) ^ 2
    local damping = 2 * bounce * math.sqrt(k)      -- "dampening" up to Hyprland 0.56
    springs[name] = LM.t.window > 0.5 and pcall(hl.curve, "lm_s_" .. name,
        { type = "spring", mass = 1, stiffness = k, damping = damping, dampening = damping })
end
spring("open", 380, 0.76)      -- windows opening: a small, soft overshoot
spring("move", 480, 0.88)      -- tiling, resizing, moving
spring("glide", 620, 0.95)     -- workspaces: no bounce, there in about a quarter of a second

local function anim(leaf, speed, curve, style, sp)
    local a = { leaf = leaf, enabled = true, speed = speed }
    if sp and springs[sp] then a.spring = "lm_s_" .. sp else a.bezier = "lm_" .. curve end
    if style then a.style = style end
    hl.animation(a)
end

hl.config({ animations = { enabled = true } })

anim("global", LM.t.normal, "standard")

-- Windows: grow in from 86 % on a soft spring while fading; leave faster
anim("windowsIn", LM.t.large, "spring", "popin 82%", "open")
anim("windowsOut", LM.t.window_exit, "accelerate", "popin 92%")
anim("windowsMove", LM.t.window, "emphasized", "slide", "move")

-- Fades
anim("fadeIn", LM.t.window, "standard")
anim("fadeOut", LM.t.normal_exit, "accelerate")
anim("fadeSwitch", LM.t.micro, "standard")
anim("fadeShadow", LM.t.micro, "standard")
anim("fadeDim", LM.t.normal, "standard")

-- Border: colour cross-fade on focus; no spinning gradients
anim("border", LM.t.micro, "standard")
hl.animation({ leaf = "borderangle", enabled = false })

-- Layers (Lumen's own surfaces animate themselves; these cover third-party ones)
anim("layersIn", LM.t.normal, "standard", "popin 96%")
anim("layersOut", LM.t.normal_exit, "accelerate", "fade")
anim("fadeLayersIn", LM.t.normal, "standard")
anim("fadeLayersOut", LM.t.normal_exit, "accelerate")

-- Workspaces: an 18 % slide with a fade; scratchpads drop vertically
anim("workspaces", LM.t.normal, "emphasized", "slidefade 18%", "glide")
anim("specialWorkspace", LM.t.window, "emphasized", "slidevert", "glide")

anim("zoomFactor", LM.t.normal, "standard")
