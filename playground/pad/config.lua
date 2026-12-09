-- playground/pad/config.lua
-- The touch pad's sizes, placement and colours: football-game's match/input/config.lua,
-- so the pad here is the game's own. Plain data. Touch
-- sizes are fractions of the SHORTER window edge, so they are a thumb's size on a phone
-- in either orientation, with min / max caps in points (multiplied by the display scale).
-- Colours are { r, g, b, a } in 0..1.

return {

	-- an analogue stick must pass this far beyond a sector edge before the direction changes
	hysteresis_deg = 6.0,

	touch = {
		-- Look and placement are the owner's own overlay from another game
		-- (28 Nov 2026: "match the style and layout of this screen shot
		-- exactly ... use the words rather than shapes"; the controls in it
		-- are his own work), measured on a 1206 x 2622 portrait phone
		-- (402 x 874 pt at 3x).
		-- sizes, as fractions of the shorter window edge (then clamped, in points x display scale)
		kick_frac = 0.129353, -- kick button (FIRE) radius, to the outside of its ring (was 0.165, 52 to 112 pt)
		kick_min_pt = 41,
		kick_max_pt = 88,
		through_frac = 0.084577, -- Triangle button (THRU) radius (was 0.075, 24 to 52 pt)
		through_min_pt = 27,
		through_max_pt = 59,
		stick_frac = 0.11, -- stick: thumb distance from the base that gives full deflection
		stick_min_pt = 34,
		stick_max_pt = 72,
		ring_k = 1.2664, -- the stick's drawn ring (outside), x the stick radius above (0.1393 of the short edge)
		knob_k = 0.5427, -- its knob's radius, x the stick radius (0.0597 of the short edge)
		line_frac = 0.00746, -- every ring's line, x the short edge (x the kick button's clamp), never under line_min_px
		line_min_px = 1.5,
		follow_k = 1.35, -- dragged further than stick radius x this, the base follows the thumb
		deadzone = 0.14, -- stick deflection (0..1) that starts a move (the sim's player.stick_deadzone applies on top)
		deadzone_release = 0.09, -- ... and the deflection at or below which it stops again (radial hysteresis)
		hit_k = 1.4, -- a button's touch area: drawn radius x this
		slide_off_k = 1.9, -- a finger on a button that moves beyond radius x this releases it
		edge_frac = 0.035, -- gap kept from the screen edges (and from safe-area insets)

		-- placement: each centre from its corner of the screen, x the short
		-- edge (x that control's clamp, so a capped desktop window keeps the
		-- same arrangement), in both orientations; never nearer a safe-area
		-- inset than the edge gap.
		kick_x_frac = 0.199005, -- FIRE: from the right edge
		kick_y_frac = 0.273632, -- ... and from the bottom
		through_x_frac = 0.422886, -- THRU: from the right edge
		through_y_frac = 0.447761, -- ... and from the bottom
		stick_x_frac = 0.238806, -- where the stick rests: from the left edge
		stick_y_frac = 0.323383, -- ... and from the bottom
		-- stick zones as fractions of the window (from the bottom-left corner)
		portrait_zone_w = 0.55,
		portrait_zone_h = 0.55,
		landscape_zone_w = 0.45,
		landscape_zone_h = 0.88,
	},

	-- White, tinting white pictures (pad/touch_art.lua).
	colours = {
		ring = { 1, 1, 1, 0.245 }, -- every control's ring
		knob = { 1, 1, 1, 0.245 }, -- the stick's knob
		word = { 1, 1, 1, 0.335 }, -- FIRE, THRU
		button_fill_pressed = { 1, 1, 1, 0.16 }, -- inside a button's ring while it is held
	},

	draw = {
		kick_word = "FIRE", -- the kick button's word
		through_word = "THRU",
		kick_cap_k = 0.2455, -- cap height of its word, x the button radius
		through_cap_k = 0.294,
		pressed_scale = 0.93, -- a pressed button is drawn this much smaller
	},
}
