# ShadowOps: Black Protocol

An independent third-person espionage action RPG in the ShadowOps universe. Original characters, missions and assets. One agent, competing factions, infiltration, real-time action and lasting consequences.

## Local development (Linux)

Godot 4 only. Use a native package if available or download the Linux executable from https://godotengine.org/download/linux/ and put it on PATH. No npm, backend or export templates needed to play or test locally; `tools/web_smoke/` is a CI-only Chromium check of the Web export.

From the repository root:

```sh
godot --path .
# Editor (F5 to play):
godot -e --path .
```

Controls: WASD/arrows, Shift sprint, Ctrl hold to crouch, C toggle low cover, Q switch shoulder, E interact, RMB aim, LMB fire while aiming, R reload (or return to the safehouse after mission ends), mouse look, Esc pauses or resumes during exploration and operations.

## Local startup gate

`bash scripts/static-check.sh` runs a narrow syntax sanity check without Godot. The smoke runner invokes it before importing the project. It is not a GDScript parser.

Run `bash scripts/smoke.sh` before playtesting. Set `GODOT_BIN=/path/to/Godot` if the engine is not on PATH. The gate imports the project and runs a short headless startup of the safehouse, briefing, dossier, hotel and archive, failing even on logged script errors with a zero engine exit code. It also runs a campaign/equipment regression scene, with temporary Linux XDG directories so your real campaign is not touched. The test verifies canonical decisions, skill-point limits, persistence, kit isolation, and actual initial agent/combat stats in the hotel and safehouse, plus entering, toggling and leaving physical cover. A transition regression then drives real scene changes (into a level, a retry after failing, back to the safehouse). It does not replace interactive playtesting.

## Local smoke checklist

- Game starts in the walkable safehouse. Approach the operations desk and press E to open the briefing; review objectives, deploy or return to the safehouse without starting the mission (mission on the left, agent and loadout on the right, both scroll; Deploy and Return stay pinned at the bottom); no combat in the safehouse. R after mission completion/failure returns to the safehouse. Verify that campaign state is retained and a new deployment resets mission resources.

- Initial hotel scene loads and renders (confirmed by user screenshot on initial bootstrap).
- Check forward, backward and diagonal movement, sprint and stopping.
- Check turning and limb animation; legs should stop swinging against a wall.
- Q switches camera shoulders; wall collisions and mouse capture/release behave correctly.
- No runtime errors in the debugger.

- Check training target hit feedback and that solid obstacles block shots.
- Guard patrols; suspicion rises with visible player and falls when line of sight breaks. Full detection starts an alert instead of instantly ending the mission. Guard damages the agent at intervals while visible, searches in place after losing sight and eventually resumes patrol. At zero health, the mission fails; R returns to the safehouse. Guard can be defeated using the test combat system.

- Hold Ctrl to crouch: lower collision capsule, camera and movement speed; release to stand when space permits. Crouching reduces guard visual detection, not invisibility. Check crouched aiming and interaction.

- Check ammo consumption on hits and misses, reload from finite reserve, no shots during reload, and no reload after mission end.

- Check health HUD, alert reaction window, no damage behind solid obstacles, search timeout and replay restoring full health.

- Check temporary impact marker, hit-confirmation reticle and red damage flash. These are provisional visual effects and must not intercept input.

- After extraction, choose 1 (share intel with handler) or 2 (retain for leverage). Check distinct trust/leverage outcomes and that the decision is applied once. The first successful debrief records the canonical choice in `user://campaign.cfg` (Godot local app data). Replays never change the first choice or accumulate reputation. Restart Godot to verify persistence. Invalid or unsupported saves are left untouched; failed saves are shown in the debrief.

- The first recorded mission grants one persistent specialization point. At the debrief choose 3 (Resilience: +20 maximum health), 4 (Infiltration: faster crouched movement), or 5 (Mobility: faster sprint). Effects apply on next deployment. The choice is permanent for this prototype save, and replays do not grant additional points. Existing campaign records without a specialization receive the same unspent point. Check save/restart, double selection prevention, and actual effects.

- Briefing allows Standard (24 reserve), Protection (+25 maximum health, 16 reserve), or Supplies (40 reserve). Kits are selected per deployment, never alter the campaign save, and combine with existing specialization. Verify that the safehouse has no kit bonus and that deployment HUD matches the chosen kit.

- Check articulated walk, sprint, crouch and aiming poses on the agent. Guard uses the same visual rig with distinct uniform, patrol animation and alert pose; test its defeat pose. These are procedural placeholders, not skinned character assets.

- Face one of the low brass-topped barriers on the left side of the hotel and press C within reach. Cover constrains movement along the surface, crouches unless aiming, and releases when the barrier ends or C is pressed again. Actual world collision still decides visibility and hit results; no artificial invulnerability. Check both ends and aim/exit transitions.

- Mission debrief and failure show actual elapsed simulation time, health lost, fired shots, target-hit accuracy (including training targets), and guard alert/defeat. The first canonical successful completion saves measured performance with the campaign decision or completion flag. Replays and failures do not overwrite it; older saves may have no report. No performance-based rewards yet.

- Aim transitions blend smoothly with forward-facing arms; mouse sensitivity reduces while RMB is held. Check shoulder switching next to walls, including crouch and aim. Lateral pivot clearance is checked independently of the rear spring arm.

- Unspent specialization points can also be allocated from the next briefing, without replaying a completed mission. Confirming the permanent choice saves it immediately, even if deployment is subsequently cancelled. Failed saves retain the point. Check both briefing and debrief paths.

## Operation catalog

The first operation is now described through a shared catalog. Silent Archive unlocks after the canonical hotel debrief. Select it at the briefing terminal; recover the ledger and return to extraction. Sharing the hotel file opens a closer starting position; retaining it starts at the far entrance. Archive completion persists independently of the first decision and specialization. Both operations remain replayable. The archive environment is procedural and provisional. It has its own patrol route and access/records signage. Isolated regressions instantiate both narrative branches and check spawn, extraction and ledger reachability.

- Original synthesized audio cues accompany fired shots, confirmed hits, reload start, damage, objectives and failure. Cues are built once per field deployment, with bounded players and no external audio assets. Check audible feedback and volume during a real playtest; the safehouse remains silent for now.

- The briefing's right column ends in a SITE PLAN: a floor plan of the selected operation read from its map and tile files (walls, furniture, the way in; never guards or the objective), so it follows the level data. Audio and graphics settings fold behind a toggle to give it room.
- Effects volume can be set from the briefing (behind the "Audio and graphics settings" toggle) and saved explicitly (0% mutes new cues). Preferences use `user://settings.cfg`, separate from campaign progress. Failed writes are reported and leave the previous setting active.

- Esc opens a real pause overlay in the safehouse and field missions, suspending physics, guards, combat and mission timers. Resume restores mouse capture. Audio settings are accessible while paused. Terminal debrief/failure states are excluded. Local regressions check pause ownership, resume, terminal exclusion and independent settings persistence.

- A separate FIELD RECORDS terminal in the safehouse opens the agent dossier with canonical mission reports, reputation and specialization. Locked, pending and legacy completions are distinct; no missing metrics are invented. Esc or the return button closes the dossier.

- The dossier contains deterministic handler messages based on the canonical intel decision and actual recorded operation metrics. Missing historical data receives a neutral message. No new reputation changes or invented incidents.

- Short text radio transmissions appear on deployment and objective recovery, reflecting the operation and original hotel decision. Independent archive routes use agent status messages rather than claiming handler support. Messages expire after five simulation seconds, pause with the mission and clear before debrief/failure. No recorded voices or new campaign state.

- The campaign supports a one-time handler agreement after the hotel operation: coordination (+1 trust) or autonomy (-1 trust, +1 leverage). It persists independently of the original route decision, with old saves defaulting to no agreement. Open Secure conversation from FIELD RECORDS to review the offer, explicitly confirm a permanent choice, or return without changing anything. Reopening an agreed conversation is read-only.

- Operational credits derive from the first successful completion of each operation: 100 base, +40 for no full alert, +20 for no damage, +20 for no shots and guard not down. Older completed saves without metrics receive only the base. Replays cannot increase earnings. FIELD RECORDS displays credits. Silent Archive briefing offers a permanent reconnaissance purchase for 60 credits (40 with the coordination agreement, or 50 through Rook with independent leverage). The cheapest eligible supplier is offered automatically; a previous purchase retains its original price and source. The purchased information reflects the actual level layout; ownership and paid cost are persisted atomically. Duplicate purchases are rejected. The original entry route is unchanged.

- Persistent armory inventory supports light armor (80 credits) and utility rig (70 credits). Ownership is unique, purchases debit the same canonical balance as reconnaissance, and incompatible or overspent saves are blocked. The ARMORY terminal is on the left of the safehouse operations desk. Purchases require confirmation and are selectable in a single equipment slot in the briefing and apply to field deployments only: armor adds 15 maximum health and utility rig adds 8 reserve rounds, stacking with kits and specialization. The briefing shows owned equipment and allows selecting one item or none. Selection is session-local; purchases remain permanent. Local smoke includes the armory scene and field stat regressions.

- Rook, an independent supplier, offers a permanent movement kit for 65 credits through the armory. Access requires at least one independent leverage point (retaining the hotel file or choosing autonomy). The kit adds 0.25 to field crouch speed, stacking with specialization. It does not change guard visibility rules. Ownership and expenses use the existing inventory save and balance.

- Rook has independent standing derived from actual purchases from him (+1 each for his movement kit and his reconnaissance). General leverage unlocks access but does not count as reputation. The armory and dossier show the relationship; messages react to recorded dealings. Existing saves derive the same standing without a schema change.

- Rook offers an optional one-time Silent Archive contract via the armory before the first completion. Accept explicitly, then complete the operation without full alert to earn 35 additional credits and one Rook reputation point. The canonical report settles the result; failures before successful extraction can be retried, but replays after completion cannot change it. Legacy completions cannot retroactively accept it. The briefing shows an accepted contract.

- The handler offers an exclusive alternative to Rook before the first Silent Archive completion: no damage for 30 credits and +1 trust. Accepting either contract blocks the other permanently. A successful Rook contract also costs one handler trust point, disclosed at acceptance. Both settle from canonical reports; old saves retain existing acceptance and Rook contracts without recorded penalty terms retain their original no-penalty terms. No retroactive reward. The debrief and dossier show canonical contract settlement; replay debriefs label it archived. Regression covers both successful sponsors, legacy terms and invalid dual acceptance.

- Night Relay unlocks after Silent Archive. The station is now a walled radio site of about 170 x 125 m (gate booth, vehicle depot, fuel depot, barracks, cable hut, dish and mast fields, generator hall, transformer yard and an operations bunker around the original server hall), with 25+ guards, 5 extra pole cameras and 7 optional jobs. A fulfilled official contract grants west entry; fulfilled Rook contract grants east entry; otherwise the south entry is used. Recover the relay drive and extract at the original entry. The third operation has distinct procedural geometry, a patrol and cover, canonical field report and one-time performance rewards. Local smoke includes the scene; regressions cover all route outcomes, independent entry reachability, persistence and replay protection.
- The Counting Room (the Gilded Lily casino resort) unlocks after Night Relay: a mafia house skimming its own take, now a compound of about 120 x 90 m. Enter by the staff gate on the street or stroll in past the doormen at the main gate: a forecourt with a fountain and limousines, the casino house itself (floor, VIP lounge, kitchen, back hall, cashier cage, office and the counting room), a ballroom with a stage through the kitchen pass, a pool terrace and bar through the VIP lounge, and a service yard with a generator shed and a back door into the office. Fourteen guards (two heavies: the counting room and the loading bay, with keys), twenty-one civilians, six CCTV cameras, eight optional jobs, and eight cupboards. Doors and keys, a flickering neon marquee and animated slot reels as before. The map is data (`data/maps/casino.json` and `data/tiles/casino.json`), generated by `tools/build_casino_map.py`, which audits every outdoor post and patrol against the layout. Rain falls round the agent and stops under a roof (`scripts/roaming_rain.gd`, fed by `interiors` in the map).
- Last Orders is a side contract on the same house, open once the first job is done: Nico Ferrant keeps a round (ballroom bar, VIP lounge, a smoke by the pool, a call in the back yard) with a bodyguard who waits where he is told. Take him down and walk out; frighten him and he runs for his car, and if he gets it going the job is lost. It pays once and nothing on the ladder waits on it (`scripts/contract_target.gd`, `scripts/last_orders.gd`).
- Pier Nine (a harbour at night, about 145 x 95 m) unlocks after the Counting Room: street gate and forecourt, the admin block with a lobby, records room and the harbour master's office (the manifest, behind a locked door), a maze of stacked containers, two cranes over the quay, a freighter and a trawler, two piers, a fuel depot, a cargo warehouse and a cold store. Sixteen guards (two heavies carrying keys), seven civilians, six CCTV cameras, twenty doors, five optional jobs. Data in `data/maps/docks.json` and `data/tiles/docks.json`, generated by `tools/build_docks_map.py`, which also checks every post and patrol against the layout. The dossier also shows each operation's BEST RUN.

- Field equipment uses one optional deployment slot, independent of the standard/protection/supplies kit and specialization. Only the selected owned item grants its bonus. Existing purchases remain intact; the briefing defaults to the previous session selection, initially none. No additional cost for swapping.

- Procedural character rigs now include a stylized held prop, short visual shot pulse and reload pose driven by actual combat events. These are presentation-only: no change to hit resolution, damage or reload timing. The impact marker is owned by the combat node, and the synthesized audio envelope uses typed arithmetic. Local regression checks marker ownership and animation state transitions.

- Guard detection distinguishes curiosity from a search after full alert. Only the latter reacquires immediately. A surviving hit records full alert immediately rather than waiting for the next physics tick. The alert history remains canonical for rewards and contracts. Local regressions cover detection transitions.

- Holding F previews where a thrown lure will land (up to 12 m, not through walls); releasing throws it. The nearest patrolling or suspicious guard within 9 m walks over to look. Three per deployment, and a throw nobody can answer keeps the charge. It cannot clear recorded alerts or affect the safehouse.

- After confirmed visual contact, guards remember the last observed position and make a bounded search toward it before scanning in place. The search never reads the hidden agent's current location, ends after the existing four-second budget, and retains historical alert status. Direct movement remains collision-limited; no navmesh or obstacle pathfinding yet. Local regression covers stored position, arrival and timeout.

- Lure feedback distinguishes rejected (charge retained), heard and spent states. Temporary messages expire using simulation time, with a synthesized cue on success that respects effects volume.
- E drops an unaware guard from behind, silently. A body seen by another guard is reported after a short delay, which stopping that guard prevents; a civilian who sees one panics.
- Gunfire is heard within 14 m and running within 4.5 m: unoccupied guards walk over to look. Walking and crouching are quiet, and noise alone never records an alert.

- Field security is scoped to each mission's direct guard children, not a single hardcoded name. Reports aggregate any confirmed alert and any guard down while retaining the six-field save contract. Live debriefs show the number down out of the roster. No additional guards in this refactor.

- Called shots: every body has head, torso, arm and leg zones, read from where the round strikes. A headshot kills outright, for guards (heavies included) and for the agent. Limbs take half damage (never under 1) but leave a lasting wound: a shot leg slows the walker (a second one stops sprinting and slows to a crawl), a shot arm spoils aim and handling (a guard misses more, the agent fires and reloads slower). The HUD names the agent's wounds beside the stance line; a field dressing or first-aid kit binds them even at full health. Guards' shots strike the agent's head about 5% of the time (2% when sneaking) and never the legs from cover; tune the shares in `scripts/hit_zones.gd`.
- Pay climbs with reputation: the first commission pays half the old rate (a clean Unexpected Guest is 90 credits) and Pier Nine pays 1.2 times it; the briefing shows what a job pays. Tests count credits at a flat rate (`OperationCatalog.flat_pay`) and `check_pay_scale` covers the real rates.
- Loot is the economy: the agent is a freelancer with no name, so pay is poor and the issued kit is junk. In the safehouse locker, looted weapons, gear and supplies can be sold to a fence (`scripts/fence.gd`); a gun is priced on its condition, gear on what it really does once worn (unworn gear fetches half), supplies by the lot. Sales are saved with the inventory and add to the credits earned on jobs. See `docs/design.md`.
- Search and inventory screens are drawn as cards (keycap, drawn icon, stat chips, condition bar, comparison with the weapon in hand, carry-weight bar) by `scripts/item_card.gd` and `scripts/item_icon.gd`.
- I opens the field inventory, a hard-life pack (`scripts/pack.gd`, `scripts/pack_view.gd`): a grid of cells where every thing takes a rectangle (pistol 2x2, submachine gun 4x2, vest 3x3, boots 2x2, gloves 2x1, a box of 20 rounds, a lure or a dressing 1x1), plus slots for what is in hand, holstered and worn, which take no cells. Drag with the mouse to move things, R turns what you hold, drop a gun on IN HAND to draw it, armour on its slot, a box of rounds on IN HAND to load that grade, right-click to use; the number keys still work. What does not fit does not come along (search says "No room in the pack"), a swap with nowhere to stow the old piece is refused, and positions are saved between jobs. The pointer is free while it is open, so the agent stands still but the job goes on. Every round is counted: in the gun, spare, shelved by grade, fired and jammed, and kept per grade as a lifetime ledger in the safehouse locker, where lots can be sold or discarded. The issued ammo is surplus. Security firms skimp, so guards carry a few rounds each (some boxes are empty) and good ammunition is rare: now and then a patrol guard has service or subsonic rounds, a heavy is likelier to, and match grade almost never turns up. A better box arrives as a lot of its grade. Changing grade unloads the magazine to the shelf, so no round ever vanishes.
- Night Relay includes a second independent guard. Each new confirmed alert episode notifies other living guards in the same mission, raising readiness without granting the player's position or sharing visual memory. No recursive alert broadcast or per-frame refresh; a new incident can notify guards after an earlier search expires; guard state and aggregate report regressions added. Earlier operations retain their original guard counts. The second patrol and balance are provisional until local playtesting.

- Authored patrols now detect sustained movement stalls (1.2 seconds with less than 20% expected forward progress while movement is commanded; sideways sliding and backward motion do not count). They pause and advance to the next existing waypoint without teleporting. Ordinary pauses, brief collisions and search/alert behavior do not trigger recovery. This is a bounded fallback, not navmesh pathfinding; complex obstacles may still require route design. Regression covers transient and sustained stalls.

- The mission HUD displays whether a full alert has been recorded during the current deployment. It changes on a confirmed incident, persists through subsequent searches and hides at the terminal report. It does not expose guard locations or unobserved suspicion. Local regression verifies confirmed alert feedback and historical continuity.

- Procedural character models gain facial features, suit lapels and distinct security uniform details. The selected armor, utility rig or movement kit has a separate visual silhouette, applied only to field deployments. Geometry is presentation-only and does not change collision or combat attributes. Local regression checks armor and safehouse outfit separation; visual review remains pending.

- Shared procedural locomotion plants each foot: a stance and swing path per leg, solved with two-link IK, with cadence and ground contact following the real movement speed, so walking, jogging and sprinting read differently without feet sliding. Guards turn their bodies smoothly. Regression measures slide of the planted foot and knee range; authored skeletal animation is still not used.

- Night Relay art pass: panelized server faces, warm and cool status accents, floor seams and aisle markings, wall trim, control displays and a single shadow-enabled main lamp plus non-shadow accent. All added meshes are render-only. Existing collision layout, objective coordinates and patrol routes are unchanged. Visual quality and frame rate require local Godot validation.

- Silent Archive art pass differentiates its filing shelves with paper/folder face panels, labels, trim, floor seams and a warmer records-desk accent against the cool ambient lighting. A single main lamp casts shadows. Added details are non-colliding; routes and mission geometry are unchanged. Local regression checks the accent light; visual quality and performance remain pending.
- The National Archive (Silent Archive) is a walled campus of about 170 x 140 m. The independent route starts on the street at the main gate, the shared route at the west service gate. The authored vault stays as it was, with four new doors: the lobby's main entrance, a service door in the west wing, a locked lab passage in the east wing and a locked records door in the north wall. Around it are a plaza with a reflecting pool, two car parks, a staff canteen, a transfer garage, a cold store and a preservation lab, plus a north yard. Twenty-three guards (they carry the keys to the gates and garage, the records door, the cold store and the lab), ten civilians, six CCTV cameras and ten optional jobs. `tools/extend_archive.py` builds it on top of `data/maps/archive.json` and audits every post and patrol.

- Safehouse gains warm brass/wood trim, padded seating, locker faces and an abstract operations display. Three decorative station indicators follow the existing nearest-interaction selection, with amber for the active station and teal otherwise. Added geometry has no collision and does not move the existing interaction points. Single shadow-enabled main lamp; visual/runtime validation pending.

- Safehouse, Silent Archive and Night Relay reuse scene-local box meshes by dimensions and immutable materials by tint and emission mode. Collision shapes remain independent, and the mutable station indicator materials are deliberately excluded. Station colors update only when the selected interaction changes. This reduces duplicate resource allocation, not necessarily draw calls; local performance measurements remain pending. Regression checks mesh/material identity and emission separation.

- Audio settings now persist independent effects and ambience volumes using one atomic settings-file write. Both pause and briefing expose separate sliders with explicit Save audio; old settings files default ambience to 35%. This prepares the ambient sound layer without altering existing effect playback. Regression covers independent saves, bounds and nonfinite rejection.

- All four 3D scenes now have original locally synthesized periodic ambience, spatially emitted from a scene-owned AudioStreamPlayer3D. Hotel, archive, relay and safehouse have distinct low-frequency tonal profiles. The loop has no external assets, follows the independently saved ambience volume, mutes at zero and is owned by the scene lifecycle. Regression checks loop bounds, zero volume and relay profile. This is a provisional room-tone layer, not a musical soundtrack; listening and performance checks remain pending.

- Unexpected Guest is set in the Hotel Meridian estate, about 140 x 125 m: you start on the street outside the walk-in gate, past a gatehouse, a front garden with a fountain and the main drive, a car park with covered bays to the west, a spa garden with a pool house and tennis court to the east, and a service yard to the north with a loading dock, a laundry and a generator house. The hotel itself (forecourt, lobby, restaurant, kitchen, staff passage, manager's office and back passage) now has six outside doors: the front, kitchen and terrace on the forecourt, plus a loading door, a laundry door and a terrace door at the side. Twenty-two guards (the captain carries the key to the gates and sheds; the spa and laundry guards carry theirs), twelve civilians, five CCTV cameras and ten optional jobs. The hand-made hotel stays in `data/maps/hotel.json`; `tools/extend_hotel.py` (with `tools/compound_kit.py`) adds the estate around it, tags what it adds `ext` and rebuilds it on every run, and audits every post and patrol. Regression floods the whole estate from the street: every door, job, cupboard and patrol post can be walked to, and no single door gates the file. Guards route around walls and furniture on a grid sampled from the collision (`scripts/nav_grid.gd`): they walk to an alarm in another room, search longer if it is far (up to 20 s) and find their way back to their round. Balance, camera in doorways and performance need interactive playtesting.
- Unexpected Guest has four unarmed civilians: a receptionist, a guest, a diner and a cook. Holding aim on one in line of sight (0.8 s, within 6 m) or firing within 14 m makes them raise their hands; 1.2 s later they call security, which records a full alert and sends the guard to the witness position. They do not count as field security and cannot be harmed. Regression covers the grace window and the alarm; balance needs interactive playtesting.

- Night Relay has a sweeping CCTV camera covering the drive console. Its light cone turns amber while it sees the agent; 1.6 s of exposure (2.6 s crouched) records a full alert and sends guards to the sighting. One shot disables it. It is not counted as field security.

- After any operation ends, press I to read the intercepted post-incident review: a timeline of what the opposition actually noticed, with severity, root cause and action item. A run nobody noticed opens no incident. Presentation only: it never changes rewards or saves.

- Visual pass: chamfered boxes (`scripts/mesh_kit.gd`), lofted torso and limbs, world-space triplanar grain on static scenery generated from noise (`scripts/surface_kit.gd`), filmic tonemapping, glow, light fog and 4x MSAA. No binary assets. Performance on modest hardware and on web has not been measured.

- Guard net: the agent overhears patrols and dispatch as subtitles, with idle on-call banter and reactions to suspicion, noises, contact, witnesses, cameras and missed check-ins (`scripts/guard_net.gd`). It only observes; guard behaviour, rewards and saves are unchanged.
- Score: two original synthesized layers (`scripts/score.gd`) that stay silent while nobody suspects anything, bring up a low pulse with suspicion and break into drums and bass when somebody is on alert or the alarm rings. Volume is under AUDIO (“Music”).
- A torch lying on the floor can be shot out: it goes dark, guards no longer see by it, the glass is heard nearby and there is nothing left to pick up.
- So can the one in a living guard's hand, from the front or side: it bursts without wounding him, he flinches for a moment, shouts and gets into cover, and he has no torch for the rest of the job.
- A careful shot also takes the gun out of a guard's hand or the radio off his left shoulder. Without a gun a green guard at close range surrenders (and can be put out from any side) until nobody has him in sight; the others run to cover and call it in. Without a radio he calls nobody. The dropped weapon can be picked up, worse for the hit.
- Windows: each of the six sites has one into the room with the objective, on an outside wall (`scripts/windows.gd`, `"windows"` in the map file). From the yard, hold E to force the catch and then E to climb through; from the room it opens at once. Climbing is conspicuous, a body cannot go through, and guards never use them.
- Quiet contracts, open from the second job: **Open Line** (plant a wire in the archive reading room) and **Loose Wheel** (slacken a wheel on the Pier Nine foreman's car, noisily). Hold E on the spot while standing still; one full alert and the job is lost.
- The agent, guards and hotel civilians use original models built by `tools/build_characters.py` (Blender, or `pip install bpy`): `agent.glb` holds the shared body and suit, `wardrobe.glb` the guard and civilian pieces. Each mesh is authored in the space of the rig joint it hangs from, so the procedural animation is unchanged; eyes, brows, mouth, held prop and equipment remain rig nodes. They are read at runtime with `GLTFDocument` (import mode `keep`) to avoid a thumbnail error on clean headless imports. The agent alone also carries an additive edge highlight (`scripts/contour.gdshader`) so the dark suit stays readable from behind. The Handler and Rook portraits use the same system (glasses; beard and zip jacket).

## Development policy

Local-first POC. Small PRs and local playtests. No automated CI, deployments, ShadowOps ID or backend until playable POC approval. All geometry and character animation are provisional. Locomotion changes still require runtime validation.

- Field HUD: the key list fades after ten seconds (H brings it back; it also appears in the pause menu). An on-screen marker shows the objective or exit with its distance, pinned to the border when out of view. Guards show "?" while suspicious or searching and "!" when alerted, with an arc around the crosshair pointing at whoever currently sees the agent. Searching guards are not marked through walls. The security line appears only after a full alert.

## Web export

`.github/workflows/web-export.yml` exports the Web build with pinned Godot 4.7.2 single-thread templates and boots it in Chromium (`tools/web_smoke/boot.mjs`): the engine must start without errors and draw a non-blank frame, and the screenshot is kept as `black-protocol-web-boot`. This is a boot check, not a gameplay test.

Only a manual run on `main` (`gh workflow run web-export.yml --ref main`) uploads the playable candidate, `blackprotocol-staging-<sha>`, kept for 5 days. ShadowOps Infra can admit that exact artifact for private staging delivery; nothing here deploys it.
