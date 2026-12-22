extends RefCounted
# What guards shout, by seniority. Rookies panic out loud, veterans are terse,
# sergeants give orders. Presentation only: lines never change behaviour.

const LINES := {
	"police": {
		"startle": ["POLICE! DROP THE WEAPON!", "ARMED POLICE! DOWN, NOW!", "HANDS! SHOW ME YOUR HANDS!"],
		"cover": ["Get behind something!", "Cover! He's armed!", "Find cover!"],
		"gunfire": ["Shots fired! Shots fired!", "He's shooting at us!", "Get down!"],
		"radio": ["ALARM! Officers under fire, send everyone!", "ALARM! Requesting armed backup, now!"],
		"hit": ["Officer hit!", "I'm hit!"],
		"mate_down": ["Officer down!", "Man down, man down!"],
		"answer": ["Unit responding.", "Moving in."],
		"peek": ["I see him!", "There he is!"],
		"hurt": ["I need a medic!", "Stay back!"],
	},
	"swat": {
		"startle": ["Contact! Weapons free!", "Tango, front!", "Visual on the shooter!"],
		"cover": ["Cover! Set!", "Behind it. Go.", "Holding cover."],
		"gunfire": ["Shots. Get a bearing.", "Incoming!", "Taking fire!"],
		"radio": ["ALARM! SWAT in contact, request everything!", "ALARM! Command, we need the big guns!"],
		"hit": ["Plate took it!", "I'm hit, still up!"],
		"mate_down": ["Operator down!", "We've lost one!"],
		"answer": ["Stacking up.", "Moving."],
		"peek": ["Eyes on!", "I have him!"],
		"hurt": ["Bleeding. Holding here.", "Cover me!"],
	},
	"soldier": {
		"startle": ["Enemy, front!", "Contact! Engage!", "Open fire!"],
		"cover": ["Get down! Covering!", "In position!", "Cover!"],
		"gunfire": ["Incoming fire!", "Find that shooter!", "Heads down!"],
		"radio": ["ALARM! Command, hostile is still active!", "ALARM! Requesting support, over!"],
		"hit": ["Armour held!", "Hit!"],
		"mate_down": ["Man down!", "Medic!"],
		"answer": ["Roger.", "Advancing."],
		"peek": ["Target sighted!", "There! Light him up!"],
		"hurt": ["Medic! Medic!", "I'm out of it!"],
	},
	"rookie": {
		"startle": ["Oh god, he's armed!", "That's a gun! That's a real gun!", "Hey! HEY!"],
		"cover": ["Get down! Get down!", "I'm not paid for this!", "Taking cover!"],
		"gunfire": ["What the hell was that?!", "Who's shooting?! Who's shooting?!", "Was that a gunshot?!"],
		"radio": ["ALARM! Dispatch! Shots fired! Send somebody!", "ALARM! Dispatch, I need help, right now!"],
		"hit": ["I'm hit! I'm hit!", "Ahh! He shot me!"],
		"mate_down": ["Man down! Man down!", "Oh no, oh no, oh no..."],
		"answer": ["Coming... I think.", "Copy. Don't leave me alone out here."],
		"peek": ["Is he gone?", "Please be gone."],
		"hurt": ["It hurts! Somebody help me!", "I'm bleeding, I'm bleeding!"],
	},
	"regular": {
		"startle": ["Armed intruder!", "Hey! Stop right there!", "Contact!"],
		"cover": ["Taking cover!", "Get behind something!", "Shots fired, get down!"],
		"gunfire": ["Was that a shot? Where from?", "What the hell is going on?!", "Who fired that?"],
		"radio": ["ALARM! Dispatch, shots fired. Need backup.", "ALARM! Control, we have an intruder. Send help."],
		"hit": ["I'm hit!", "He got me!"],
		"mate_down": ["Man down!", "Somebody check on him!"],
		"answer": ["Copy, on my way.", "Moving to you."],
		"peek": ["Where did he go?", "Anyone got eyes on him?"],
		"hurt": ["I'm hurt. Staying down. Need help!", "Hit. I'm not going out there."],
	},
	"veteran": {
		"startle": ["Contact. Armed.", "Intruder. Stay sharp."],
		"cover": ["Cover. Now.", "Down, behind the furniture.", "Stay low."],
		"gunfire": ["Shot. Close. Stay low.", "Everybody quiet. Listen."],
		"radio": ["ALARM! Control, shots fired. Send a team.", "ALARM! Control, armed intruder. Request backup."],
		"hit": ["Hit. Still up.", "I'm hit. Keep him pinned."],
		"mate_down": ["One down. Watch your flank.", "Man down. Eyes open."],
		"answer": ["Copy. Moving up.", "On my way. Watching the corners."],
		"peek": ["Checking the corner.", "Moving up. Cover me."],
		"hurt": ["Hit. Holding here. Send someone.", "Wounded. Staying put."],
	},
	"sergeant": {
		"startle": ["Contact! All on me!", "Armed intruder! Hold your positions!"],
		"cover": ["Everyone get behind something!", "Don't rush him! Cover!"],
		"gunfire": ["Nobody run in there! Hold!", "Report! Who has eyes?!"],
		"radio": ["ALARM! Control, shots fired! All units to me!", "ALARM! Control, I want a team here. Now."],
		"hit": ["I'm hit! Keep your heads down!", "Hit, but I'm fine. Hold the line!"],
		"mate_down": ["Man down! Close ranks!", "Tighten up! He's good!"],
		"answer": ["Copy. Converging.", "Coming up on your side."],
		"peek": ["Two on the left, one on the right. Go!", "Move up in pairs!"],
		"hurt": ["I'm hit! Someone take over!", "Hit! Pulling back, you take the lead!"],
	},
}

# The same guard says the same things: the pick turns with a seed and a count.
static func line(rank: String, situation: String, seed: int, turn := 0) -> String:
	var pool: Dictionary = LINES.get(rank, LINES["regular"])
	var options: Array = pool.get(situation, [])
	if options.is_empty():
		return ""
	return String(options[(absi(seed) + turn) % options.size()])
