-- ── Look: geometry, borders, glass, shadows ─────────────────────────────────
-- Every value comes from a token (LM.*). DESIGN.md §5–§6.
local tab = LM.tab or { on = LM.color.surface_hover, off = LM.color.surface }    -- tokens built before tabs had theirs
hl.config({
    general = {
        layout = "dwindle",
        gaps_in = LM.gaps_in,
        gaps_out = LM.gaps_out,
        gaps_workspaces = 48,
        border_size = LM.border_size,
        col = {
            active_border = LM.accent_border,
            inactive_border = LM.border,
        },
        resize_on_border = true,
        extend_border_grab_area = 12,
        no_focus_fallback = true,
        allow_tearing = true,              -- only affects windows with the `immediate` rule
        snap = {
            enabled = true,
            window_gap = LM.gaps_in,
            monitor_gap = LM.gaps_out,
            respect_gaps = true,
        },
    },
    decoration = {
        rounding = LM.radius_window,
        rounding_power = LM.squircle,
        -- Opacity per app lives in rules.lua (glass apps, opaque video/games)
        active_opacity = 1.0,
        inactive_opacity = 1.0,
        fullscreen_opacity = 1.0,
        dim_special = 0.35,
        dim_around = 0.4,
        blur = {
            enabled = true,
            size = LM.blur.size,
            passes = LM.blur.passes,
            noise = LM.blur.noise,
            contrast = LM.blur.contrast,
            brightness = LM.blur.brightness,
            vibrancy = LM.blur.vibrancy,
            vibrancy_darkness = 0.0,
            new_optimizations = true,
            xray = false,                  -- glass shows what's really behind it
            special = true,                -- scratchpads float over a frosted desktop
            popups = true,                 -- context menus are frosted too
            popups_ignorealpha = 0.2,
        },
        -- Soft shadow, floating windows only (tiled get none — rules.lua)
        shadow = {
            enabled = true,
            range = LM.shadow_range,
            render_power = LM.shadow_power,
            color = LM.shadow,
            color_inactive = "rgba(00000033)",
            offset = "0 4",
        },
    },
    -- Tabs (Super+G, hypr/tabs.lua): a row of pills over the window
    group = {
        col = {
            border_active = LM.accent_border, border_inactive = LM.border,
            border_locked_active = LM.accent_border, border_locked_inactive = LM.border,
        },
        groupbar = {
            height = 26,
            font_family = LM.font or "",
            font_size = 11,
            font_weight_active = "semibold",
            render_titles = true,
            text_color = LM.color.text,
            text_color_inactive = LM.color.text_secondary,
            text_padding = 12,
            gradients = true,
            gradient_rounding = 9,
            gradient_rounding_power = LM.squircle,
            gradient_round_only_edges = false,
            indicator_height = 0,
            gaps_in = 4,
            gaps_out = 4,
            keep_upper_gap = false,
            blur = true,
            col = { active = tab.on, inactive = tab.off, locked_active = tab.on, locked_inactive = tab.off },
        },
    },
    dwindle = {
        preserve_split = true,
        smart_split = false,
        force_split = 2,                   -- new window goes right / below
    },
    master = { new_status = "slave" },
    misc = {
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        background_color = LM.color.bg,
        force_default_wallpaper = 0,
        vrr = 2,                           -- adaptive sync in fullscreen only
        mouse_move_enables_dpms = true,
        key_press_enables_dpms = true,
        animate_manual_resizes = false,
        animate_mouse_windowdragging = false,
        focus_on_activate = true,
        on_focus_under_fullscreen = 2,
        allow_session_lock_restore = true,
        initial_workspace_tracking = 0,
        -- Settings → Windows: an app started from a terminal takes its place until it closes
        enable_swallow = LM.swallow or false,
        swallow_regex = "^(kitty|foot|Alacritty|org.wezfurlong.wezterm|com.mitchellh.ghostty)$",
    },
    cursor = {
        -- Settings → Appearance → Pointer: hide it after a few idle seconds / while typing
        inactive_timeout = LM.pointer_hide or 5,
        hide_on_key_press = LM.pointer_hide_typing ~= false,
    },
    ecosystem = {
        no_update_news = true,
        no_donation_nag = true,
    },
})

-- Hyprland 0.57 and later. What the glass is made of: Settings → Appearance →
-- Blur style. Acrylic is hazier than its default, so text on it stays readable. Wobble: gentle, only while a window moves; never in a game
local major, minor = tostring(hl.version and hl.version() or ""):match("^(%d+)%.(%d+)")
if major and (tonumber(major) > 0 or tonumber(minor) >= 57) then
    hl.config({
        decoration = {
            blur = { variant = LM.blur_style or "frost", acrylic = { clarity = 0.5, tint = "rgba(00000000)" } },
            wobble = { enabled = LM.wobble or false, intensity = 0.12, stiffness = 240, damping = 16 },
            motion_blur = { enabled = LM.motion_blur or false, samples = 7 },
        },
    })
    if LM.wobble then hl.window_rule({ match = { class = "^(steam_app_.*|gamescope)$" }, no_wobble = true }) end
end
