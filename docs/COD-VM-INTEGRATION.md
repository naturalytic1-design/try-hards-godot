# CoD Viewmodel — Integration (Try Hards, cod-vm variant)

How touch look/movement and weapon firing wire into
`scripts/viewmodel_controller.gd`. All snippets are the actual shipped
code paths in this variant.

## 1. Touch look → look_delta

TouchUI (`scripts/touch_ui.gd`): right-thumb drag accumulates radians
into `_pending_look`, which rides the next `InputFrame`; the sim applies
it to the view rig (yaw) and camera (pitch) on its tick.

```gdscript
# touch_ui.gd — aim drag
elif drag.index == _aim_touch:
    _apply_aim_delta(drag.position - _aim_last)
    _aim_last = drag.position

func _apply_look_delta(delta: Vector2, base_gain: float) -> void:
    var gain = base_gain * FeelSensitivity.multiplier(...) * look_sensitivity
    var look_rad: Vector2 = delta * gain
    look_rad = _apply_aim_assist(look_rad, is_ads)
    _pending_look += look_rad   # rides next InputFrame
```

The variant owner (`scripts/cod_vm_variant.gd`) reads the resulting
view-rig rotation each frame — touch, mouse and gyro all land there —
converts radians to a pixel-equivalent `look_delta`, passes it to the
controller, then resets it (externally driven, no input polling inside
the controller):

```gdscript
func _process(delta: float) -> void:
    var yaw: float = _movement.view_rig.rotation.y
    var pitch: float = _camera.rotation.x
    var look_delta := Vector2(
        -angle_difference(_prev_yaw, yaw),
        -angle_difference(_prev_pitch, pitch)) * 800.0
    _prev_yaw = yaw
    _prev_pitch = pitch
    _pivot.set_stance(_map_stance())
    _pivot.update_viewmodel(delta, look_delta,
        _movement.move_input, _ads, _movement.is_on_floor())
    look_delta = Vector2.ZERO   # reset after pass
```

## 2. Movement → move_input + stance

Left stick: `TouchUI.stick_vector()` (centre = exact thumb point,
deadzone 0.18 rescaled) feeds `InputFrame.move`;
`PlayerMovement.move_input` exposes the latest frame's vector.
Garbaj 13-state maps to `StanceState` on transitions:

```gdscript
func _map_stance() -> ViewmodelController.StanceState:
    match _movement.state:
        PlayerMovement.State.SPRINT:     return StanceState.SPRINT
        PlayerMovement.State.TAC_SPRINT: return StanceState.TAC_SPRINT
        PlayerMovement.State.SLIDE:      return StanceState.SLIDE
        PlayerMovement.State.CROUCH_IDLE, PlayerMovement.State.CROUCH_WALK:
            return StanceState.CROUCH
        PlayerMovement.State.PRONE:      return StanceState.PRONE
        _:                               return StanceState.IDLE_WALK
```

Stance poses (blend 10/s, ADS overrides): sprint pos(0.06,-0.17,-0.20)
rot(-12,28,-15); tac pos(0.02,-0.09,-0.18) rot(38,22,24); slide
pos(0.09,-0.16,-0.21) rot(6,14,-22); crouch/prone = hip +
pos(-0.015,0.01,0.01) rot(0,2,-4).

## 3. Firing → recoil impulse

Weapon SM (`scripts/player_combat.gd`): `_fire_one_shot()` emits
`fired` after the shot resolves. The variant connects once in setup:

```gdscript
_combat.fired.connect(_on_fired)

func _on_fired() -> void:
    _play("SHOOT")
    _pivot.add_recoil_impulse(
        Vector3(randf_range(-0.004, 0.004), 0.003, 0.025),
        Vector3(2.2, randf_range(-1.1, 1.1), randf_range(-1.5, 1.5)))
```

ADS: combat `toggle_ads()` → `viewmodel.set_ads(is_ads)` →
controller `set_aiming()`; crosshair hides in ADS (iron sight aims).
Reload: combat → `play_reload(secs)` / `play_reload_full(secs)`,
clip speed rescaled to GunData time.
