# Reanimate system: specification

Status: draft for review. Not implemented. Nothing in this document comes from any third-party
script source. It describes what the feature must do for CHILLZ ADMIN, and it is meant to be
implemented from Roblox's public documentation only.

## Goal

Give the local player a "reanimated" body. The player's real character becomes a puppet that
can be posed and ragdolled, while a separate visible copy (the clone) is driven by the player
normally. The puppet follows the clone's motion and can be used for flight, stretching, poles,
mimicking another player, pairing with a friend, and playing back recorded clips.

## Scope

In scope:
1. Clone and puppet setup, and clean teardown.
2. Driving the clone with normal movement and camera.
3. Puppet control: ragdoll, fly, limb stretch, poles, body tricks.
4. Mimic: copy another player's pose onto the clone.
5. Recording and playback of keyframe clips, including saving and loading them.
6. Pair: a second player's clone follows this player's clone in a coordinated way.
7. A panel to control all of the above (the existing Reanimate window).

Out of scope for this spec: the panel's visual design, theming, and the Emotes tab.

## Requirements

### R1. Setup and teardown
- Reanimate creates a clone of the local character, named `Reanimation`, parented to
  `workspace`. The clone's Humanoid has `RequiresNeck = false`.
- The real character keeps its parts. Its non-root parts become massless and non-colliding so
  the puppet does not fight the world.
- Turning Reanimate off restores the real character, removes every constraint, weld and
  connection it created, and destroys the clone.
- Every connection, constraint and instance created is registered for cleanup, so
  `ModularAppDestroy()` leaves nothing running.
- Starting twice does nothing the second time.

### R2. Driving the clone
- The clone moves with the normal Humanoid input (`MoveDirection`, jump) and the camera
  follows the clone.
- The puppet follows the clone's root with a constraint, so the real body moves with the
  clone and does not drift.

### R3. Puppet control
- The puppet can be ragdolled (joints go limp) and restored without losing its position.
- Fly: the puppet holds a set height and moves with the camera direction. Speed is a setting.
  Height changes come from the up and down controls only.
- Stretch: each limb can be pulled toward a target point. The limb's constraint length and
  direction are set, not its position, so physics still applies.
- Poles: a limb can be attached to a fixed point, with a length limit.
- Body tricks: head or torso leads movement, using the same constraint approach as fly.

### R4. Mimic
- Copies the target player's current pose onto the clone each frame.
- The anchor for copying is the target's `PhysicsRepRootPart`, falling back to
  `HiddenRootPart`. It must not silently fall back to `HumanoidRootPart`, because that moves
  the anchor and causes drift. If the target has neither part, mimic refuses and reports
  which parts were found, with their full paths in workspace.
- The clone's root and the root joint use the same anchor frame, so they stay consistent.
- Mimic stops cleanly when the target leaves, the target's character changes, or Reanimate
  turns off. On stop, joint C0 values and velocities are restored.

### R5. Recording and playback
- Record: sample the clone's joint transforms at a fixed rate (for example 30 Hz) into a
  keyframe list with timestamps and a duration.
- Playback: drive the clone's joints from the list, with a play, pause and stop state.
- Save and load: keyframe lists are saved as JSON through the executor's file functions and
  loaded back into the same structure. A loaded clip must validate its fields (timestamps
  increasing, joint names known) before playback.
- Playback can be started from a URL that returns the same JSON. Failures report an error and
  do not play.

### R6. Pair
- Two players with the feature on sync their clones through a shared channel. The channel and
  its message format must be documented before implementation. No message format is assumed
  in this draft.

### R7. Panel
- The Reanimate window exposes R1 through R6 as controls. Each control shows its state and its
  error message when it fails.
- The window is the only UI for this feature. It does not add separate global toggles.

## Constraints

- No code from third-party scripts. The implementer works from Roblox's public documentation,
  and must not read or copy any other reanimate implementation while writing this one.
- Roblox APIs only, plus the executor functions already used by CHILLZ ADMIN (`readfile`,
  `writefile`, `isfile`, `game:HttpGet`).
- Every value that depends on a specific rig (joint names, limb lengths, offsets) lives in one
  config table, with the rig it was checked on. Values not checked on a real rig are marked
  as unverified.
- Each module returns a factory that receives the shared context, like the existing modules,
  and registers its cleanup with `ctx.onCleanup`.

## Acceptance tests (run on a test place, not a live game)

| # | Test | Pass condition |
|---|------|----------------|
| T1 | Enable and disable Reanimate 10 times | No leftover instances, connections or constraints; the character returns to normal. |
| T2 | Walk the clone with the camera turned | The real body follows the clone with no drift over 60 seconds. |
| T3 | Ragdoll and restore | The body returns to the same position it had before ragdolling. |
| T4 | Fly at several camera angles | Height changes only with the up and down controls. |
| T5 | Mimic a bot with `PhysicsRepRootPart`, one with `HiddenRootPart`, one with neither | The first two copy the pose; the third refuses and prints the part paths. |
| T6 | Record 10 seconds, play back | Playback matches the recording within the sampling tolerance. |
| T7 | Save, reload, play | The reloaded clip plays the same as the original. |
| T8 | Load a malformed clip | Playback does not start; an error explains which field is wrong. |
| T9 | `ModularAppDestroy()` during each feature | Everything stops and is removed. |

## Open questions (need your answer before the build starts)

1. **Games without a physics root.** Most games have no `PhysicsRepRootPart` or
   `HiddenRootPart`, so mimic only works in games that add one. Should mimic fall back to
   `HumanoidRootPart` for those games, accepting drift, or stay strict?
2. **Pair channel.** Which transport should pair use: a `RemoteEvent` the game already has, a
   custom remote in a game the user owns, or none (feature removed)?
3. **Recording format.** Is the existing JSON clip format from current CHILLZ ADMIN saves
   something that must be read, or can the new system start a new format?
4. **Where it lives.** One folder `modules/reanimate/` for the new system, with the old
   vendored `reanim_*` files deleted once it passes T1 through T9?

## Deliverables

- The implementation, in `modules/reanimate/`.
- The Reanimate window wired to it.
- Tests T1 through T9 documented with their results, filled in as they are run.
- A note in the README stating that the system was written from Roblox documentation.
