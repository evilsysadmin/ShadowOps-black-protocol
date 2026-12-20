# Vertical slice — Unexpected Guest

An original fictional hotel infiltration mission. Third-person shoulder camera, one agent, movement and exploration first. Later: fictional objective, extraction, perception, stealth, combat, dialogue, reputation and progression. Safehouse and campaign follow the playable slice.

Visual direction: grounded contemporary espionage, dark teal and warm amber, hotel stone and wood, clear silhouettes, restrained HUD. Placeholder geometry is not final art. Independent project from Tactical; revisit overlap after the slice.

## Direction: the freelancer with no name

The agent is an independent mercenary who takes commissions. At the start the work is shabby, because he has no reputation: the pay is bad and the issued kit is junk (a taped-grip export pistol, no armour). Looting is therefore not a side feature but the economy of the game. Whatever comes off the people he works against is how he improves and pays his way: keep it, wear it, or sell it to a fence. Better commissions, better pay and better kit come from reputation earned on the jobs.

What this implies for the systems:
- Loot is permanent and worth something: weapons by condition, gear by what it really does (unknown until worn), supplies by the lot. Selling is in the safehouse locker; sale proceeds add to the credits earned from commissions.
- The armory is the expensive, slow route; the bodies are the cheap, risky one. Searching is never interrupted by the game, so greed is a player choice made under pressure (G or Esc closes the list).
- Early commissions pay little and each job pays more than the last (`OperationCatalog.PAY_SCALE`: 0.5x for the first job up to 1.2x for Pier Nine), so a clean first job is 90 credits, not 180. Saves made at the old flat rate still load, and credits never go below zero. Still to do: small, shabby early jobs and a poorer starting kit, with risk scaling alongside pay.
- The firms skimp on maintenance too: a guard's pistol is never better than three quarters (a patrol guard's usually worn out, at best serviceable), so nothing taken off a body is pristine.
- Guards are issued few rounds (the firm skimps; weapons are there to intimidate) and good ammunition is rare: it is worth finding, carrying and selling. Who carries what is a stable pseudo-random roll per guard, so a replayed job is identical.
- The pack is a grid, as in a hard-life inventory: space, not just weight, decides what is worth carrying, so looting is a choice between a vest, a second gun and a pocketful of rounds. The pack layout is remembered between jobs.
- Ammunition is a ledger, not a number: the agent counts every round (gun, spare, shelved by grade, fired, jammed). Surplus is cheap and jams; service, subsonic and match grades are worth carrying and selling by the lot (`Fence.LOT_PRICE`). The field inventory (I) swaps weapon, gear and grade mid-mission, at the cost of time.
- Called shots (hit zones) make fights short and costly, so loot has to be weighed against being hurt.
