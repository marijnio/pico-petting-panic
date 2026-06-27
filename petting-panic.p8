pico-8 cartridge // http://www.pico-8.com
version 43
__lua__
-- petting panic
-- a go/no-go impulse control game

-- game states
title_state = 0
play_state = 1
win_state = 2

-- variables
state = title_state
timer = 60
score = 0
highscore = 0
combo = 0
items = {}
spawn_timer = 0
spawn_rate = 30
bg_flash = 0
bg_flash_col = 0
shake = 0
hearts = 3
game_over_reason = "time"

-- particle lists
particles = {}
floats = {}
effects = {}

function _init()
    -- persistent highscore
    cartdata("petting_panic_v1")
    highscore = dget(0)

    -- setup custom sounds in RAM
    init_sfx()

    reset_game()
end

function reset_game()
    timer = 60
    score = 0
    combo = 0
    items = {}
    spawn_timer = 15
    spawn_rate = 30
    particles = {}
    floats = {}
    effects = {}
    hearts = 3
    game_over_reason = "time"
end

function _update()
    -- screen shake update
    if shake > 0 then
        shake = shake - 1
    end

    -- flash update
    if bg_flash > 0 then
        bg_flash = bg_flash - 1
    end

    -- particle updates
    for p in all(particles) do
        p.x = p.x + p.dx
        p.y = p.y + p.dy
        p.dy = p.dy + 0.08 -- gentle gravity
        p.age = p.age + 1
        if p.age >= p.max_age then
            del(particles, p)
        end
    end

    -- floating text updates
    for f in all(floats) do
        f.y = f.y - 0.4
        f.age = f.age + 1
        if f.age > 25 then
            del(floats, f)
        end
    end

    -- visual effect updates
    for e in all(effects) do
        e.age = e.age + 1
        if e.age >= e.max_age then
            del(effects, e)
        end
    end

    -- state machine
    if state == title_state then
        update_title()
    elseif state == play_state then
        update_play()
    elseif state == win_state then
        update_win()
    end
end

function update_title()
    if btnp(5) then
        -- press ❎ (x) to start
        reset_game()
        sfx(0)
        state = play_state
    end
end

function update_play()
    -- timer countdown
    timer = max(0, timer - 1 / 30)
    if timer <= 0 then
        -- end game (time up victory)
        game_over_reason = "time"
        if score > highscore then
            highscore = score
            dset(0, highscore)
        end
        state = win_state
        return
    end

    -- spawn logic: only when box is empty (no active items or visual effects)
    if #items == 0 and #effects == 0 then
        spawn_timer = spawn_timer - 1
        if spawn_timer <= 0 then
            spawn_object()
            spawn_timer = 25 -- delay before the next animal pops up
        end
    else
        -- keep spawn_timer reset to wait for box to clear
        if spawn_timer <= 0 then
            spawn_timer = 25
        end
    end

    -- update items and handle off-screen misses/dodges
    for o in all(items) do
        -- Pop in and out movement speeds (no difficulty scaling)
        if o.y < 88 then
            -- rise quickly
            o.y = o.y + 16
        elseif o.y <= 112 then
            -- stay for a moment (slow movement through target zone)
            o.y = o.y + 0.4
        else
            -- duck down quickly
            o.y = o.y + 3.0
        end

        -- check if object falls off screen
        if o.y > 118 then
            del(items, o)
            if o.type == "go" then
                -- missed a cute animal (omission error)
                sfx(5) -- cartoon buzz/boing
                combo = 0
                bg_flash = 6
                bg_flash_col = 8 -- flash red/dark red
                shake = 3
                add_float(64, 35, "MISS!", 8)
                -- spawn simple gray particles shooting upward
                spawn_sparks(64, 78, 5, 5)

                -- deduct heart
                hearts = hearts - 1
                if hearts <= 0 then
                    game_over_reason = "hearts"
                    if score > highscore then
                        highscore = score
                        dset(0, highscore)
                    end
                    state = win_state
                    return
                end
            elseif o.type == "nogo" then
                -- successfully dodged the alligator (correct rejection)
                sfx(1) -- pop slide
                score = score + 5
                combo = combo + 1
                bg_flash = 5
                bg_flash_col = 12 -- flash blue
                add_float(64, 35, "SAFE! +5", 12)
                -- spawn happy blue sparks shooting upward
                spawn_sparks(64, 78, 12, 6)
            end
        end
    end

    -- input check (❎ press)
    if btnp(5) then
        -- find lowest item in target zone
        local target = nil
        local max_y = -99
        for o in all(items) do
            if o.y >= 88 and o.y <= 112 then
                if o.y > max_y then
                    max_y = o.y
                    target = o
                end
            end
        end

        if target then
            del(items, target)
            if target.type == "go" then
                -- correct catch!
                local sound = 0
                if target.subtype == "kitten" then
                    sound = 3
                elseif target.subtype == "bunny" then
                    sound = 4
                end
                sfx(sound)

                local pts = 10 + combo
                score = score + pts
                combo = combo + 1
                bg_flash = 5
                bg_flash_col = 11 -- flash green
                shake = 4
                add_float(64, 35, "PET! +" .. pts, 11)
                spawn_hearts(64, 66, 10) -- spawn happy hearts

                -- add pet effect overlay
                add(effects, { type = "pet", subtype = target.subtype, x = 64, y = 66, age = 0, max_age = 18 })
            elseif target.type == "nogo" then
                -- hit the alligator! (commission error)
                sfx(2) -- snap!
                combo = 0
                bg_flash = 8
                bg_flash_col = 8 -- flash red
                shake = 8
                add_float(64, 35, "SNAP!", 8)

                -- add snap effect overlay
                add(effects, { type = "snap", x = 64, y = 66, age = 0, max_age = 25 })

                -- deduct heart
                hearts = hearts - 1
                if hearts <= 0 then
                    game_over_reason = "hearts"
                    if score > highscore then
                        highscore = score
                        dset(0, highscore)
                    end
                    state = win_state
                    return
                end
            end
        else
            -- no item in target zone. Check for premature press on active items
            local closest_early = nil
            local max_early_y = -99
            for o in all(items) do
                if o.y < 88 then
                    if o.y > max_early_y then
                        max_early_y = o.y
                        closest_early = o
                    end
                end
            end

            if closest_early then
                -- pressed too early!
                sfx(5) -- cartoon buzz/boing
                combo = 0
                bg_flash = 5
                bg_flash_col = 8 -- flash red
                shake = 4
                add_float(64, 35, "TOO EARLY!", 8)

                -- if early press was on alligator, remove it so they don't hit it again
                if closest_early.subtype == "alligator" then
                    del(items, closest_early)
                end

                -- deduct heart
                hearts = hearts - 1
                if hearts <= 0 then
                    game_over_reason = "hearts"
                    if score > highscore then
                        highscore = score
                        dset(0, highscore)
                    end
                    state = win_state
                    return
                end
            else
                -- absolutely nothing on screen or only past-basket items
                sfx(5) -- cartoon buzz/boing
                bg_flash = 4
                bg_flash_col = 8 -- flash red
                add_float(64, 35, "WAIT!", 8)

                -- deduct heart
                hearts = hearts - 1
                if hearts <= 0 then
                    game_over_reason = "hearts"
                    if score > highscore then
                        highscore = score
                        dset(0, highscore)
                    end
                    state = win_state
                    return
                end
            end
        end
    end
end

function update_win()
    if btnp(4) then
        -- press 🅾️ (z) to play again
        reset_game()
        sfx(0)
        state = play_state
    end
end

function spawn_object()
    local o = {}
    o.x = 64
    o.y = -8

    -- 80% go, 20% nogo
    if rnd(100) < 80 then
        o.type = "go"
        local r = flr(rnd(3))
        if r == 0 then
            o.subtype = "puppy"
        elseif r == 1 then
            o.subtype = "kitten"
        else
            o.subtype = "bunny"
        end
    else
        o.type = "nogo"
        o.subtype = "alligator"
    end
    add(items, o)
end

function get_draw_y(oy)
    if oy < 88 then
        -- rising: interpolate draw_y from 96 (hidden) to 66 (popped up)
        local t = (oy + 8) / 96 -- -8 to 88
        return 96 - t * 30
    elseif oy <= 112 then
        -- popped up (staying)
        return 66
    else
        -- ducking: interpolate draw_y from 66 to 96
        local t = (oy - 112) / 6 -- 112 to 118
        return 66 + t * 30
    end
end

function spawn_hearts(cx, cy, num)
    for i = 1, num do
        local p = {}
        p.x = cx
        p.y = cy
        p.dx = rnd(3) - 1.5
        p.dy = rnd(3) - 2.5
        p.c = 8 -- default red
        local r = rnd(3)
        if r < 1 then
            p.c = 8
        elseif r < 2 then
            p.c = 14
        else
            p.c = 9
        end
        p.age = 0
        p.max_age = 15 + rnd(12)
        p.sz = 1.5 + rnd(1.5)
        p.is_heart = true
        add(particles, p)
    end
end

function spawn_sparks(cx, cy, col, num)
    for i = 1, num do
        local p = {}
        p.x = cx
        p.y = cy
        p.dx = rnd(3) - 1.5
        p.dy = -1.5 - rnd(2)
        p.c = col
        if col == 10 and rnd(1) < 0.3 then p.c = 9 end -- some orange mixed with yellow
        if col == 10 and rnd(1) < 0.2 then p.c = 7 end -- some white mixed with yellow
        p.age = 0
        p.max_age = 15 + rnd(12)
        p.sz = 1.5 + rnd(1.5)
        add(particles, p)
    end
end

function add_float(cx, cy, txt, col)
    add(floats, { x = cx, y = cy, text = txt, col = col, age = 0 })
end

function _draw()
    camera(0, 0)

    -- abstract background
    cls(5)

    -- draw flat retro solid platform
    rectfill(0, 97, 127, 127, 6)
    -- line(0, 96, 127, 96, 4)

    -- draw states
    if state == title_state then
        draw_title()
    elseif state == play_state then
        draw_play()
    elseif state == win_state then
        draw_win()
    end
end

function draw_title()
    -- title shadow
    local title_txt = "petting panic!"
    local tx = 64 - (#title_txt * 2)
    print(title_txt, tx + 1, 26, 0)
    print(title_txt, tx, 25, 14)
    -- peach/pink

    print("frantic petting practice!", 16, 36, 6)

    -- center prompt
    if time() % 1 < 0.5 then
        print("press ❎ to play", 28, 52, 10)
    else
        print("press ❎ to play", 28, 52, 7)
    end

    -- tutorial box
    rectfill(12, 66, 115, 120, 0)
    rect(11, 65, 116, 121, 5)

    print("rules:", 16, 70, 7)

    -- puppy rule
    draw_puppy(22, 86)
    print("critter = pet!", 34, 83, 11)
    print("press ❎ to pet", 34, 89, 6)

    -- alligator rule
    draw_alligator(22, 107)
    print("alligator = freeze!", 34, 105, 8)
    print("do not press!", 34, 111, 6)

    -- highscore
    print("best score: " .. highscore, 38, 13, 12)
end

function draw_play()
    -- restrict drawing of gameplay elements to above the floor (y=16 to 95)
    clip(0, 16, 128, 80)

    -- draw target zone (glowing petting ring behind the box/animal) if active
    local active = false
    for o in all(items) do
        if o.y >= 88 and o.y <= 112 then
            active = true
            break
        end
    end
    if active then
        local ring_col = (time() % 0.2 < 0.1) and 7 or 10 -- blinking yellow/white
        circ(64, 66, 14, ring_col)
    end

    -- draw all popped up active animals
    for o in all(items) do
        local draw_y = get_draw_y(o.y)
        if o.subtype == "puppy" then
            draw_puppy(o.x, draw_y)
        elseif o.subtype == "kitten" then
            draw_kitten(o.x, draw_y)
        elseif o.subtype == "bunny" then
            draw_bunny(o.x, draw_y)
        elseif o.subtype == "alligator" then
            draw_alligator(o.x, draw_y)
        end
    end

    -- draw active petting/snapping animal bodies (which are stationary at 66)
    for e in all(effects) do
        if e.type == "pet" then
            if e.subtype == "puppy" then
                draw_puppy(e.x, e.y)
            elseif e.subtype == "kitten" then
                draw_kitten(e.x, e.y)
            elseif e.subtype == "bunny" then
                draw_bunny(e.x, e.y)
            end
        elseif e.type == "snap" then
            draw_alligator(e.x, e.y, e.age)
        end
    end

    -- reset clip to draw the box, hands, and other UI overlays
    clip()

    -- draw cardboard box body (on top of animals to hide them when inside box)
    draw_box(64, 96)

    -- draw active petting/snapping hand overlays (on top of box body)
    for e in all(effects) do
        if e.type == "pet" then
            draw_hand_petting(e.x, e.y, e.age)
        elseif e.type == "snap" then
            draw_hand_recoil(e.x, e.y, e.age)
        end
    end

    -- draw particles (hearts or stars)
    for p in all(particles) do
        if p.is_heart then
            draw_heart(p.x - 2, p.y - 2, p.c)
        else
            if p.sz > 2 then
                circfill(p.x, p.y, p.sz - 1, p.c)
            else
                pset(p.x, p.y, p.c)
            end
        end
    end

    -- draw floating text
    for f in all(floats) do
        local fx = f.x - (#f.text * 2)
        print(f.text, fx + 1, f.y + 1, 0) -- black shadow
        print(f.text, fx, f.y, f.col)
    end

    -- top status bar background and divider line
    rectfill(0, 0, 127, 15, 0)
    line(0, 15, 127, 15, 5)

    -- score
    print("score: " .. score, 6, 5, 7)

    -- hearts indicator (top middle-left)
    for i = 1, 3 do
        local h_col = 5 -- grey for lost heart
        if i <= hearts then
            h_col = 8 -- red for active heart
        end
        draw_heart(52 + (i - 1) * 7, 5, h_col)
    end

    -- combo (top middle-right)
    if combo > 1 then
        local c_col = 10 -- yellow
        local y_off = 0
        if combo >= 10 then
            c_col = (time() % 0.2 < 0.1) and 9 or 8 -- flash orange/red
            y_off = flr(sin(time() * 5) * 1.5) -- bounce!
        elseif combo >= 5 then
            c_col = 9 -- orange
            y_off = flr(sin(time() * 3) * 1.0) -- bounce!
        end
        print("x" .. combo, 80, 5 + y_off, c_col)
    end

    -- timer (top right - seconds)
    local t_col = 7
    if timer < 10 then
        if time() % 0.4 < 0.2 then
            t_col = 8 -- flash red
        else
            t_col = 7
        end
    end
    print(flr(timer) .. "s", 110, 5, t_col)
end

function draw_win()
    if game_over_reason == "time" then
        -- shadow first
        print("you did it!", 45, 21, 1)
        print("you did it!", 44, 20, 11) -- green success
        print("great petting practice!", 18, 32, 1) -- dark blue for high contrast
    else
        -- shadow first
        print("great try!", 45, 21, 1)
        print("great try!", 44, 20, 14) -- pink/peach failure
        print("keep practicing petting!", 18, 32, 1) -- dark blue for high contrast
    end

    -- score panel
    rectfill(14, 46, 113, 86, 1)
    -- dark blue panel box
    rect(13, 45, 114, 87, 7)
    -- white border outline

    -- center final score
    local f_txt = "final score: " .. score
    local f_x = 64 - (#f_txt * 2)
    print(f_txt, f_x, 53, 7)
    -- white text

    -- center best score
    local b_txt = "best score: " .. highscore
    local b_x = 64 - (#b_txt * 2)
    print(b_txt, b_x, 69, 15)
    -- peach highlight

    -- play again prompt (centered and dark blue for maximum contrast)
    local prompt_col = 1
    if time() % 1 < 0.5 then
        prompt_col = 2 -- blink dark blue / purple
    end
    local p_txt = "press 🅾️ to play again"
    local p_x = 64 - (#p_txt * 2)
    print(p_txt, p_x, 98, prompt_col)
end

-- graphics helper functions

function draw_puppy(cx, cy)
    -- Head
    circfill(cx, cy, 7, 15)
    -- light peach/cream head
    -- Floppy ears
    rectfill(cx - 8, cy - 4, cx - 5, cy + 2, 4)
    -- brown left ear
    rectfill(cx + 5, cy - 4, cx + 8, cy + 2, 4)
    -- brown right ear
    -- Snout
    circfill(cx, cy + 2, 3, 7)
    -- white snout
    pset(cx, cy + 1, 0)
    -- black nose
    -- Eyes
    pset(cx - 3, cy - 1, 0)
    pset(cx + 3, cy - 1, 0)
    -- Rosy cheeks
    pset(cx - 4, cy + 2, 8)
    pset(cx + 4, cy + 2, 8)
end

function draw_kitten(cx, cy)
    circfill(cx, cy, 7, 9)
    -- orange head
    -- Pointy ears
    line(cx - 7, cy - 3, cx - 7, cy - 8, 9)
    line(cx - 6, cy - 3, cx - 6, cy - 7, 9)
    line(cx - 5, cy - 3, cx - 5, cy - 6, 15)
    -- pink inner ear

    line(cx + 7, cy - 3, cx + 7, cy - 8, 9)
    line(cx + 6, cy - 3, cx + 6, cy - 7, 9)
    line(cx + 5, cy - 3, cx + 5, cy - 6, 15)
    -- pink inner ear

    -- Eyes
    pset(cx - 3, cy - 1, 0)
    pset(cx + 3, cy - 1, 0)
    -- Snout
    circfill(cx, cy + 2, 2, 7)
    pset(cx, cy + 1, 8)
    -- pink nose
    -- Whiskers
    line(cx - 9, cy + 2, cx - 4, cy + 1, 7)
    line(cx + 4, cy + 1, cx + 9, cy + 2, 7)
end

function draw_bunny(cx, cy)
    -- Ears
    rectfill(cx - 4, cy - 8, cx - 2, cy + 1, 7)
    -- white left ear
    line(cx - 3, cy - 7, cx - 3, cy, 14)
    -- pink inner left

    rectfill(cx + 2, cy - 8, cx + 4, cy + 1, 7)
    -- white right ear
    line(cx + 3, cy - 7, cx + 3, cy, 14)
    -- pink inner right

    -- Head
    circfill(cx, cy + 2, 6, 7)

    -- Eyes
    pset(cx - 2, cy + 1, 0)
    pset(cx + 2, cy + 1, 0)

    -- Nose
    pset(cx, cy + 3, 14)

    -- Cheeks
    pset(cx - 4, cy + 3, 14)
    pset(cx + 4, cy + 3, 14)
end

function draw_alligator(cx, cy, snap_frame)
    -- snap_frame can be nil/false, or a frame counter for animation
    circfill(cx, cy - 1, 6, 3)
    -- green top head

    -- Eyes
    circfill(cx - 3, cy - 5, 2, 10)
    -- yellow eye left
    circfill(cx + 3, cy - 5, 2, 10)
    -- yellow eye right
    pset(cx - 3, cy - 5, 0)
    -- pupil
    pset(cx + 3, cy - 5, 0)

    -- Nostrils
    pset(cx - 2, cy + 2, 2)
    -- dark green nose dots
    pset(cx + 2, cy + 2, 2)

    -- Jaw snapping logic
    if snap_frame and snap_frame % 4 < 2 then
        -- Snapped jaw (closed tight, showing sharp zigzag teeth line)
        rectfill(cx - 9, cy, cx + 9, cy + 4, 3)
        line(cx - 7, cy + 2, cx + 7, cy + 2, 7) -- white teeth line
        -- Red angry eyes
        circfill(cx - 3, cy - 5, 2, 8)
        circfill(cx + 3, cy - 5, 2, 8)
        pset(cx - 3, cy - 5, 7)
        pset(cx + 3, cy - 5, 7)
    else
        -- Normal grumpy state (jaw slightly open, showing teeth gaps)
        rectfill(cx - 9, cy, cx + 9, cy + 5, 3)
        rectfill(cx - 7, cy + 3, cx + 7, cy + 4, 0) -- black mouth slit
        -- Teeth sticking down/up
        pset(cx - 5, cy + 3, 7)
        pset(cx - 1, cy + 3, 7)
        pset(cx + 3, cy + 3, 7)
        pset(cx - 3, cy + 4, 7)
        pset(cx + 1, cy + 4, 7)
        pset(cx + 5, cy + 4, 7)
    end
end

function draw_box(cx, cy)
    -- Cardboard box centered at cx, cy (cy is bottom of box, e.g. 96)
    local x1 = cx - 20
    local x2 = cx + 20
    local y1 = cy - 18
    local y2 = cy

    -- Main box body (brown 4)
    rectfill(x1, y1, x2, y2, 4)

    -- Shadow/Highlight on edges
    rectfill(x1, y1, x1 + 1, y2, 2)
    -- dark shadow on left
    rectfill(x1, y2 - 1, x2, y2, 2)
    -- dark shadow on bottom
    rectfill(x2 - 1, y1, x2, y2, 15)
    -- peach highlight on right

    -- Flaps (open to the side, thick solid shapes)
    -- Left flap: thick polygon going left-up
    for i = 0, 5 do
        line(x1, y1 + i, x1 - 10, y1 - 8 + i, 2) -- shadow base
    end
    for i = 0, 4 do
        line(x1, y1 + i, x1 - 10, y1 - 8 + i, 4) -- brown flap body
    end

    -- Right flap: thick polygon going right-up
    for i = 0, 5 do
        line(x2, y1 + i, x2 + 10, y1 - 8 + i, 4) -- brown base
    end
    for i = 0, 4 do
        line(x2, y1 + i, x2 + 10, y1 - 8 + i, 15) -- light peach highlight
    end

    -- Front creasing details
    line(x1, y1 + 1, x2, y1 + 1, 15)
    -- peach highlight crease at top rim
    line(x1, y1 + 2, x2, y1 + 2, 2)
    -- dark shadow under top rim
end

function draw_hand_petting(cx, cy, age)
    -- Master Hand style floating glove patting from the side
    local dx = -10 + flr(sin(age * 0.15) * 6)
    local dy = -9 + flr(abs(sin(age * 0.3)) * 3)
    local hx = cx + 14 + dx
    -- centered closer to head
    local hy = cy + dy

    -- Outline
    circfill(hx + 6, hy, 5, 0)
    -- wrist cuff outline
    circfill(hx, hy, 7, 0)
    -- palm outline
    circfill(hx - 4, hy - 2, 3.5, 0)
    -- upper finger
    circfill(hx - 6, hy + 1, 3.5, 0)
    -- middle finger
    circfill(hx - 4, hy + 4, 3.5, 0)
    -- lower finger
    circfill(hx - 2, hy - 5, 3.5, 0)
    -- thumb

    -- White filled body
    circfill(hx + 6, hy, 4, 7)
    -- wrist cuff
    circfill(hx, hy, 6, 7)
    -- palm
    circfill(hx - 4, hy - 2, 2.5, 7)
    circfill(hx - 6, hy + 1, 2.5, 7)
    circfill(hx - 4, hy + 4, 2.5, 7)
    circfill(hx - 2, hy - 5, 2.5, 7)

    -- Dark grey opening for the hollow cuff (severed look)
    circfill(hx + 8, hy, 2, 5)

    -- Cute black lines detail on glove back
    pset(hx, hy - 2, 0)
    pset(hx - 2, hy - 1, 0)
    pset(hx + 2, hy - 1, 0)

    -- Motion sparks above the hand when patting
    if age % 6 < 3 then
        line(hx - 10, hy - 4, hx - 8, hy - 8, 7)
        line(hx + 10, hy - 4, hx + 8, hy - 8, 7)
    end
end

function draw_hand_recoil(cx, cy, age)
    -- Master Hand style floating glove recoiling
    local dx = age * 3.5
    local dy = -age * 1.5
    local hx = cx + 14 + dx
    local hy = cy - 10 + dy

    -- Outline
    circfill(hx + 6, hy, 5, 0)
    -- wrist cuff
    circfill(hx, hy, 7, 0)
    -- palm
    circfill(hx - 6, hy - 5, 3.5, 0)
    -- splayed fingers
    circfill(hx - 8, hy - 1, 3.5, 0)
    circfill(hx - 6, hy + 3, 3.5, 0)
    circfill(hx - 2, hy - 6, 3.5, 0)

    -- Fills
    circfill(hx + 6, hy, 4, 7)
    circfill(hx, hy, 6, 7)
    circfill(hx - 6, hy - 5, 2.5, 7)
    circfill(hx - 8, hy - 1, 2.5, 7)
    circfill(hx - 6, hy + 3, 2.5, 7)
    circfill(hx - 2, hy - 6, 2.5, 7)

    -- Dark grey opening for the hollow cuff
    circfill(hx + 8, hy, 2, 5)

    -- Shockwave rings centered on snapping point (64, 66)
    if age < 12 then
        circ(cx, cy - 6, 6 + age, 8)
    end
end

function draw_star_graphic(cx, cy, col)
    -- simple nice sparkling star shapes
    line(cx - 5, cy, cx + 5, cy, col)
    line(cx, cy - 5, cx, cy + 5, col)
    line(cx - 3, cy - 3, cx + 3, cy + 3, col)
    line(cx - 3, cy + 3, cx + 3, cy - 3, col)
    circfill(cx, cy, 2, col)
    pset(cx, cy, 7)
    -- white center
end

function draw_heart(x, y, col)
    pset(x + 1, y, col)
    pset(x + 3, y, col)
    line(x, y + 1, x + 4, y + 1, col)
    line(x, y + 2, x + 4, y + 2, col)
    line(x + 1, y + 3, x + 3, y + 3, col)
    pset(x + 2, y + 4, col)
end

function init_sfx()
    -- clear sfx slot 0 to 5
    for s = 0, 5 do
        local base = 0x3200 + s * 68
        for i = 0, 67 do
            poke(base + i, 0)
        end
    end

    -- sfx 0: puppy bark (short noise / triangle woof)
    poke(0x3200 + 0 * 68 + 64, 0)
    poke(0x3200 + 0 * 68 + 65, 4)
    -- speed 4
    set_note(0, 0, 32, 4, 6, 5)
    -- noise, fade
    set_note(0, 1, 28, 4, 4, 5)
    set_note(0, 3, 34, 4, 6, 5)
    -- second woof
    set_note(0, 4, 30, 4, 4, 5)

    -- sfx 1: alligator dodge success (pop slide)
    poke(0x3200 + 1 * 68 + 64, 0)
    poke(0x3200 + 1 * 68 + 65, 6)
    -- speed 6
    set_note(1, 0, 24, 0, 4, 3)
    -- sine drop
    set_note(1, 1, 20, 0, 2, 3)

    -- sfx 2: alligator jaw snap (quick loud clack)
    poke(0x3200 + 2 * 68 + 64, 0)
    poke(0x3200 + 2 * 68 + 65, 3)
    -- speed 3
    set_note(2, 0, 12, 4, 7, 0)
    -- noise
    set_note(2, 1, 8, 4, 6, 0)
    set_note(2, 2, 4, 4, 3, 5)

    -- sfx 3: kitten meow (high triangle slide)
    poke(0x3200 + 3 * 68 + 64, 0)
    poke(0x3200 + 3 * 68 + 65, 6)
    -- speed 6
    set_note(3, 0, 42, 1, 4, 1)
    -- slide up
    set_note(3, 1, 44, 1, 5, 1)
    set_note(3, 2, 45, 1, 5, 0)
    set_note(3, 3, 43, 1, 4, 5)
    -- slide down fade out

    -- sfx 4: bunny squeak (high sine)
    poke(0x3200 + 4 * 68 + 64, 0)
    poke(0x3200 + 4 * 68 + 65, 3)
    -- speed 3
    set_note(4, 0, 52, 0, 4, 0)
    set_note(4, 1, 54, 0, 5, 0)
    set_note(4, 2, 53, 0, 3, 5)

    -- sfx 5: empty/early press boing (sawtooth buzz drop)
    poke(0x3200 + 5 * 68 + 64, 0)
    poke(0x3200 + 5 * 68 + 65, 8)
    -- speed 8
    set_note(5, 0, 20, 2, 6, 3)
    set_note(5, 1, 16, 2, 5, 3)
    set_note(5, 2, 12, 2, 4, 5)
end

function set_note(s, n, pitch, wf, vol, fx)
    local base = 0x3200 + s * 68 + n * 2
    local wf_low = wf % 4
    local wf_high = flr(wf / 4)
    local L = pitch + wf_low * 64
    local H = wf_high + vol * 2 + fx * 16
    poke(base, L)
    poke(base + 1, H)
end

__gfx__
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00700700000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00077000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00077000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
00700700000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000
