-- Chase camera, death cam, hangar orbit, screen shake and world->GUI projection.
local math3d = require("modules.math3d")
local screen = require("gui.view")

local M = {}

local UP = vmath.vector3(0, 1, 0)

local cam_pos = vmath.vector3(0, 8, 22)
local cam_look = vmath.vector3(0, 0, -20)
local cam_forward = vmath.vector3(0, 0, -1)
local view_mtx = vmath.matrix4()
local proj_mtx = vmath.matrix4()
local vp_mtx = vmath.matrix4()
local current_fov = 65.0
local shake_trauma = 0.0
local hangar_angle = 0.85
local hangar_offset = vmath.vector3(0, 0, 0)
local hangar_offset_target = vmath.vector3(0, 0, 0)
local hangar_dist = 12.0
local hangar_dist_target = 12.0

-- Preallocated scratch structures to eliminate frame GC allocations
local shake_vec = vmath.vector3(0, 0, 0)
local aim_h_vec = vmath.vector3(0, 0, 0)
local desired_pos = vmath.vector3(0, 0, 0)
local desired_look = vmath.vector3(0, 0, 0)
local cam_up = vmath.vector3(0, 1, 0)
local cam_right = vmath.vector3(1, 0, 0)
local cam_roll = 0.0
local msg_cam = { view = nil, projection = nil }

function M.get_pos()
    return cam_pos
end

function M.get_forward()
    return cam_forward
end

function M.add_shake(amount)
    shake_trauma = math.min(1.0, shake_trauma + amount)
end

local function push_matrices(eye, look, fov, up_vec)
    local win_w, win_h = window.get_size()
    screen.update(win_w, win_h)
    local aspect = math.max(0.2, win_w / math.max(1, win_h))
    view_mtx = vmath.matrix4_look_at(eye, look, up_vec or UP)
    proj_mtx = vmath.matrix4_perspective(math.rad(fov), aspect, 0.5, 1800)
    vp_mtx = proj_mtx * view_mtx
    msg_cam.view = view_mtx
    msg_cam.projection = proj_mtx
    msg.post("@render:", "set_space_camera", msg_cam)
end

function M.reset(pos, forward)
    local p = pos or vmath.vector3(0, 0, 0)
    local f = forward or vmath.vector3(0, 0, -1)
    cam_pos = p - f * 17.5 + UP * 4.2
    cam_look = p + f * 35.0
    cam_forward = math3d.normalize_or_default(cam_look - cam_pos, f)
    current_fov = 65.0
    shake_trauma = 0.0
    cam_roll = 0.0
end

local function apply_shake(base, dt)
    shake_vec.x = base.x
    shake_vec.y = base.y
    shake_vec.z = base.z
    if shake_trauma > 0.001 then
        local mag = shake_trauma * shake_trauma * 1.2
        shake_vec.x = shake_vec.x + (math.random() * 2 - 1) * mag
        shake_vec.y = shake_vec.y + (math.random() * 2 - 1) * mag
        shake_trauma = math.max(0.0, shake_trauma - dt * 2.4)
    end
    return shake_vec
end

-- Mouse-aim chase cam: sits behind the ship along a tight blend of nose & aim,
-- with subtle roll and lateral lag so turns, strafes and dashes feel kinetic.
function M.update_battle(ship, aim_dir, dt)
    if not ship then return end
    local aim = aim_dir or ship.forward
    local spd_ratio = (ship.cur_speed or ship.speed) / math.max(1, ship.speed)
    local target_fov = 64.0 + math3d.clamp((spd_ratio - 1.0) * 14.0, -4.0, 15.0)
    if (ship.dash_timer or 0) > 0 then target_fov = target_fov + 5.5 end
    if (ship.slipstream_timer or 0) > 0 then target_fov = target_fov + 7.5 end
    if (ship.warp_flash or 0) > 0 then target_fov = 83.0 end
    current_fov = math3d.lerp(current_fov, target_fov, math.min(1.0, dt * 7.5))

    local fwd = ship.forward
    aim_h_vec.x = fwd.x * 0.25 + aim.x * 0.75
    aim_h_vec.y = (fwd.y * 0.25 + aim.y * 0.75) * 0.62
    aim_h_vec.z = fwd.z * 0.25 + aim.z * 0.75
    local aim_h = math3d.normalize_or_default(aim_h_vec, fwd)
    local back = 16.8 + math3d.clamp((spd_ratio - 1.0) * 3.0, -1.5, 3.8)
    local strafe_lag = -(ship.strafe_vel or 0) * 0.065
    local rx, rz = -aim_h.z, aim_h.x
    local rl = math.sqrt(rx * rx + rz * rz)
    if rl > 1e-4 then rx, rz = rx / rl, rz / rl else rx, rz = 1, 0 end

    desired_pos.x = ship.pos.x - aim_h.x * back + rx * strafe_lag + UP.x * 4.4
    desired_pos.y = ship.pos.y - aim_h.y * back + UP.y * 4.4
    desired_pos.z = ship.pos.z - aim_h.z * back + rz * strafe_lag + UP.z * 4.4

    desired_look.x = ship.pos.x + aim.x * 60.0 + UP.x * 2.0
    desired_look.y = ship.pos.y + aim.y * 60.0 + UP.y * 2.0
    desired_look.z = ship.pos.z + aim.z * 60.0 + UP.z * 2.0

    local follow_t = math.min(1.0, dt * 13.0)
    cam_pos.x = math3d.lerp(cam_pos.x, desired_pos.x, follow_t)
    cam_pos.y = math3d.lerp(cam_pos.y, desired_pos.y, follow_t)
    cam_pos.z = math3d.lerp(cam_pos.z, desired_pos.z, follow_t)
    local look_t = math.min(1.0, dt * 24.0)
    cam_look.x = math3d.lerp(cam_look.x, desired_look.x, look_t)
    cam_look.y = math3d.lerp(cam_look.y, desired_look.y, look_t)
    cam_look.z = math3d.lerp(cam_look.z, desired_look.z, look_t)
    cam_forward = math3d.normalize_or_default(cam_look - cam_pos, fwd)

    -- Subtle camera horizon roll (13% of ship roll) for visceral banking feel.
    local target_cam_roll = math3d.clamp((ship.roll or 0) * 0.13, -0.14, 0.14)
    cam_roll = math3d.lerp(cam_roll, target_cam_roll, math.min(1.0, dt * 8.0))
    local crx, crz = -cam_forward.z, cam_forward.x
    local crl = math.sqrt(crx * crx + crz * crz)
    if crl > 1e-4 then
        cam_right.x, cam_right.y, cam_right.z = crx / crl, 0, crz / crl
    else
        cam_right.x, cam_right.y, cam_right.z = 1, 0, 0
    end
    local cs, sn = math.cos(cam_roll), math.sin(cam_roll)
    cam_up.x = UP.x * cs + cam_right.x * sn
    cam_up.y = UP.y * cs + cam_right.y * sn
    cam_up.z = UP.z * cs + cam_right.z * sn

    push_matrices(apply_shake(cam_pos, dt), cam_look, current_fov, cam_up)
end

-- Death cam: drift back from the wreck and look at the killer (or the wreck).
function M.update_death(wreck_pos, focus_pos, dt)
    local focus = focus_pos or wreck_pos
    local dir = math3d.normalize_or_default(focus - wreck_pos, cam_forward)
    local desired_pos = wreck_pos - dir * 26.0 + UP * 9.0
    local t = math.min(1.0, dt * 2.5)
    cam_pos.x = math3d.lerp(cam_pos.x, desired_pos.x, t)
    cam_pos.y = math3d.lerp(cam_pos.y, desired_pos.y, t)
    cam_pos.z = math3d.lerp(cam_pos.z, desired_pos.z, t)
    cam_look.x = math3d.lerp(cam_look.x, focus.x, t)
    cam_look.y = math3d.lerp(cam_look.y, focus.y, t)
    cam_look.z = math3d.lerp(cam_look.z, focus.z, t)
    cam_forward = math3d.normalize_or_default(cam_look - cam_pos, cam_forward)
    current_fov = math3d.lerp(current_fov, 60.0, t)
    push_matrices(apply_shake(cam_pos, dt), cam_look, current_fov)
end

-- Hangar orbit. `offset` shifts the framing so side panels do not cover the ship.
function M.set_hangar_framing(offset_x, dist)
    hangar_offset_target.x = offset_x or 0
    hangar_dist_target = dist or 12.0
end

function M.get_hangar_angle()
    return hangar_angle
end

function M.update_hangar(target_pos, dt)
    hangar_angle = hangar_angle + dt * 0.38
    local t = math.min(1.0, dt * 4.0)
    hangar_offset.x = math3d.lerp(hangar_offset.x, hangar_offset_target.x, t)
    hangar_dist = math3d.lerp(hangar_dist, hangar_dist_target, t)
    local cx = target_pos.x + math.sin(hangar_angle) * hangar_dist
    -- Three-quarter hero view: high enough to read the hull top, low enough to
    -- keep the ringed planet in the panoramic window.
    local cy = target_pos.y + 3.6
    local cz = target_pos.z + math.cos(hangar_angle) * hangar_dist
    local eye = vmath.vector3(cx, cy, cz)
    local look = target_pos + vmath.vector3(0, -0.3, 0)
    -- Shift both eye and target along the camera's right vector for off-centre framing.
    local fwd = math3d.normalize_or_default(look - eye)
    local right = math3d.normalize_or_default(vmath.cross(fwd, UP), vmath.vector3(1, 0, 0))
    eye = eye - right * hangar_offset.x
    look = look - right * hangar_offset.x
    cam_pos = eye
    cam_forward = fwd
    push_matrices(eye, look, 52)
end

--- Point the reticle (screen centre) is looking at, `dist` metres from the camera.
function M.get_aim_point(dist)
    local d = math3d.normalize_or_default(cam_look - cam_pos, cam_forward)
    return cam_pos + d * dist
end

--- Project a world point to GUI units (see gui/view.lua): the screen centre is 960, 540.
function M.world_to_screen(wx, wy, wz)
    local clip = vp_mtx * vmath.vector4(wx, wy, wz, 1.0)
    local in_front = clip.w > 0.05
    local inv_w = 1.0 / math.max(0.05, math.abs(clip.w))
    local ndc_x = clip.x * inv_w
    local ndc_y = clip.y * inv_w
    if not in_front then
        ndc_x = -ndc_x
        ndc_y = -ndc_y
    end
    local sx = 960 + ndc_x * 0.5 * screen.w
    local sy = 540 + ndc_y * 0.5 * screen.h
    return sx, sy, in_front, ndc_x, ndc_y
end

return M
