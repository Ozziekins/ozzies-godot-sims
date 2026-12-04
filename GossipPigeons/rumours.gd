# The rumour mutation engine: how a sentence goes wrong when a pigeon retells it.
# Every mutation also scores "juice" (drama), and juicier versions win arguments.
class_name Rumours
extends RefCounted

const PRESETS := [
	"Linda bought a boat",
	"the baker is secretly three raccoons",
	"Gary fell in love with a statue",
	"the moon owes Dave money",
	"Brenda's hat can talk",
	"Kevin dropped a whole baguette",
	"Sharon saw a cat driving a bus",
	"the mayor is allergic to Tuesdays",
	"Steve lost his husband at the bakery",
	"Susan's dog stole a wedding cake",
	"Nigel has a ghost in his fridge",
	"Karen adopted a lizard",
	"the duck punched a neighbour",
	"Dave's plant hates cheese",
	"Linda broke the mayor's chair",
	"a goat ate Gary's car",
]

# Sound-alikes and "close enough" mishearings
const SWAPS := {
	"boat": ["goat", "coat", "moat", "yacht", "submarine", "canoe"],
	"goat": ["boat", "ghost", "goose", "coat"],
	"ghost": ["toast", "host", "goat", "coast"],
	"cat": ["hat", "bat", "rat", "lion", "raccoon"],
	"hat": ["cat", "crown", "bucket", "baguette"],
	"baker": ["butcher", "banker", "ghost", "mayor", "pigeon"],
	"bakery": ["library", "laundromat", "moon", "zoo", "court"],
	"bread": ["sword", "canoe", "bride", "pigeon"],
	"baguette": ["sword", "flute", "canoe", "baby"],
	"bus": ["bath", "blimp", "horse", "wheelbarrow"],
	"moon": ["mayor", "spoon", "sun", "baker"],
	"statue": ["seagull", "lamp post", "potato", "mime"],
	"money": ["honey", "crumbs", "bread", "a horse"],
	"moth": ["marmot", "mammoth", "month"],
	"honey": ["money", "Honda", "bunny"],
	"mayor": ["mare", "major", "pigeon", "mime"],
	"raccoons": ["pigeons", "goblins", "lawyers", "toddlers in a coat"],
	"pigeon": ["penguin", "pigeon detective", "seagull", "widow"],
	"cake": ["snake", "lake", "rake", "steak"],
	"dog": ["frog", "log", "fog", "hog"],
	"frog": ["dog", "fog", "prince"],
	"wedding": ["bedding", "heist", "funeral", "bake-off"],
	"fridge": ["bridge", "ridge", "wizard"],
	"car": ["jar", "star", "guitar", "bar"],
	"tuesdays": ["thursdays", "soup", "feelings", "Tuesday"],
	"cheese": ["bees", "keys", "trees", "knees"],
	"neighbour": ["landlord", "lizard", "ex", "neighbours"],
	"lizard": ["wizard", "blizzard", "gizzard"],
	"wizard": ["lizard", "wizard lawyer"],
	"duck": ["truck", "luck", "puck"],
	"husband": ["hubcap", "horse", "houseplant"],
	"plant": ["aunt", "ant", "pants"],
	"pants": ["ants", "aunts", "plants"],
	"chair": ["bear", "pear", "mayor"],
	"bear": ["chair", "pear", "bare"],
	"horse": ["hearse", "house", "divorce"],
	"house": ["mouse", "horse", "blouse"],
	"linda": ["Lindsay", "Lynda", "Belinda", "Glinda"],
	"gary": ["Barry", "Larry", "Gareth", "Garry"],
	"brenda": ["Glenda", "Brandon", "Brenda's twin"],
	"kevin": ["Kelvin", "Devin", "seven Kevins"],
	"dave": ["Davina", "the other Dave", "Dave's mum"],
	"sharon": ["Karen", "Sharon's ghost", "Shannon"],
	"karen": ["Sharon", "Caron", "a carrot"],
	"steve": ["Stevie", "Eve", "a sleeve"],
	"susan": ["Suzanne", "Sue", "Susan Two"],
	"nigel": ["Nigella", "a bagel"],
	"bagel": ["Nigel", "beagle"],
}

# Verbs escalate. Note how the chains loop back into each other.
const VERBS := {
	"bought": ["stole", "sold", "married", "ate", "adopted", "IS"],
	"stole": ["returned", "ate", "married", "borrowed", "rode", "drove"],
	"rode": ["drove", "stole", "married"],
	"drove": ["rode", "stole", "married"],
	"saw": ["kissed", "married", "fought", "became", "IS"],
	"married": ["divorced", "IS", "ate", "proposed to"],
	"has": ["IS", "stole", "ate", "lost"],
	"lost": ["found", "ate", "sold", "married"],
	"ate": ["married", "IS", "stole", "was eaten by"],
	"is": ["was", "IS", "is NOT", "used to be", "might be"],
	"loves": ["hates", "married", "fears", "IS"],
	"fell": ["jumped", "flew", "was pushed", "danced"],
	"dropped": ["threw", "ate", "married", "yeeted"],
	"owes": ["stole from", "married", "is owed by"],
	"can": ["CAN'T", "won't", "refuses to"],
	"kissed": ["married", "fought", "licked", "IS"],
	"sold": ["bought", "ate", "married"],
	"found": ["lost", "married", "became"],
	"broke": ["fixed", "ate", "married"],
	"fought": ["married", "beat", "lost to"],
	"adopted": ["was adopted by", "married", "IS"],
	"punched": ["hugged", "married", "proposed to"],
	"hugged": ["punched", "married"],
	"hates": ["loves", "IS", "married"],
	"became": ["IS", "married", "ate"],
	"driving": ["eating", "marrying", "stealing", "BEING"],
	"talk": ["sing", "lie", "do taxes", "TALK"],
}

const NUMBERS := {
	"a": ["two", "three", "seven", "a whole", "forty"],
	"an": ["two", "seven"],
	"one": ["two", "three"],
	"two": ["three", "twelve", "two hundred"],
	"three": ["seven", "eleven", "thirty"],
	"seven": ["forty", "seventy", "SEVEN"],
	"forty": ["four hundred", "a thousand"],
	"whole": ["entire", "ENTIRE"],
}

const INTENSIFIERS := ["secretly", "allegedly", "literally", "accidentally", "apparently",
	"tragically", "heroically", "definitely", "sort of"]
const TAILS := ["AGAIN", "on a Tuesday", "at the bakery", "in front of everyone",
	"and nobody knows why", "for the third time", "with a spoon", "while crying",
	"on purpose", "at 3am", "and it was beautiful", "for legal reasons", "(allegedly)"]
const STOP := ["the", "a", "an", "and", "of", "to", "in", "on", "at", "is", "was", "for",
	"with", "from", "it", "that", "her", "his", "their", "my", "your", "by", "has", "can"]
const ONSETS := ["b", "bl", "br", "c", "cr", "d", "fl", "g", "gr", "h", "l", "m", "n", "p",
	"pl", "r", "s", "sn", "sp", "st", "t", "tr", "w"]


# Made-up sound-alike words that contain any of these are thrown away, so the
# pigeons stay family-friendly (it errs on the side of caution).
const CHEEKY := ["pee", "poo", "wee", "piss", "fart", "bum", "butt", "boob", "nip", "tit",
	"ass", "arse", "sex", "nud", "porn", "dic", "dik", "cock", "cum", "fuc", "fuk", "shit",
	"sht", "crap", "twat", "slut", "hoe", "whor", "bitch", "damn", "hell", "rape", "nig",
	"fag", "spunk", "wank", "knob", "pube", "puss", "turd", "vag", "rect", "anal", "piss"]


## Every word from the hand-written lists, which are known to be fine.
static func _known_words() -> Dictionary:
	var known := {}
	var phrases: Array = PRESETS + TAILS + INTENSIFIERS
	for table in [SWAPS, VERBS, NUMBERS]:
		for k in table:
			phrases.append(k)
			phrases += table[k]
	for ph in phrases:
		for x in str(ph).split(" "):
			known[core(x)] = true
	return known


static func is_cheeky(word: String) -> bool:
	var w := core(word)
	if _known_words().has(w):
		return false
	for bad in CHEEKY:
		if w.contains(bad):
			return true
	return false


## Words from the added phrases (tails, intensifiers) are left alone by the
## sound-alike rule, so additions stay readable.
static func _phrase_words() -> Array:
	var out := []
	for t in TAILS + INTENSIFIERS + ["hundred", "thousand", "twelve", "eleven", "thirty", "seventy", "entire"]:
		for x in t.split(" "):
			out.append(core(x))
	return out


static func core(word: String) -> String:
	var w := word.to_lower()
	while w.length() > 0 and w[-1] in ".,!?'\")(":
		w = w.substr(0, w.length() - 1)
	if w.ends_with("'s"):
		w = w.substr(0, w.length() - 2)
	return w


static func trailing(word: String) -> String:
	var t := ""
	var w := word
	while w.length() > 0 and w[-1] in ".,!?":
		t = w[-1] + t
		w = w.substr(0, w.length() - 1)
	return t


static func is_caps(word: String) -> bool:
	return word.length() > 1 and word == word.to_upper() and word != word.to_lower()


static func keep_case(orig: String, repl: String) -> String:
	if is_caps(orig):
		return repl.to_upper()
	if orig.length() > 0 and orig[0] != orig[0].to_lower():
		return repl[0].to_upper() + repl.substr(1)
	return repl


## Replace one word, keeping its capitalisation, possessive and punctuation.
static func replace_word(orig: String, repl: String) -> String:
	var poss := "'s" if orig.to_lower().rstrip(".,!?").ends_with("'s") else ""
	return keep_case(orig, repl) + poss + trailing(orig)


## One retelling. Returns {"text": new sentence, "juice": drama added}.
static func mutate(text: String) -> Dictionary:
	var words := Array(text.strip_edges().split(" ", false))
	if words.is_empty():
		return {"text": text, "juice": 0.0}
	var ops := ["swap", "swap", "swap", "swap", "verb", "verb", "verb", "number", "number", "caps", "caps", "soundalike"]
	if words.size() < 10:
		ops += ["intensify", "tail"]
	if words.size() > 11:
		ops += ["forget", "forget", "forget", "forget"]
	for attempt in 8:
		var op: String = ops[randi() % ops.size()]
		var r := _apply(op, words)
		if not r.is_empty():
			return r
	return {"text": text, "juice": 0.0}


static func _indices(words: Array, table: Dictionary) -> Array:
	var out := []
	for i in words.size():
		if table.has(core(words[i])):
			out.append(i)
	return out


static func _apply(op: String, words: Array) -> Dictionary:
	var w := words.duplicate()
	var juice := 0.0
	match op:
		"swap", "verb", "number":
			var table: Dictionary = SWAPS if op == "swap" else (VERBS if op == "verb" else NUMBERS)
			var idx := _indices(w, table)
			if idx.is_empty():
				return {}
			var i: int = idx[randi() % idx.size()]
			var alts: Array = table[core(w[i])]
			w[i] = replace_word(w[i], alts[randi() % alts.size()])
			juice = 0.5 if op == "swap" else 1.0
		"intensify":
			var count := 0
			for x in w:
				if core(x) in INTENSIFIERS:
					count += 1
			if count >= 2:
				return {}
			var vi := _indices(w, VERBS)
			var i: int = vi[randi() % vi.size()] if not vi.is_empty() else 1 + randi() % maxi(1, w.size() - 1)
			var word: String = INTENSIFIERS[randi() % INTENSIFIERS.size()]
			for x in w:
				if core(x) == word:
					return {}
			w.insert(i, word)
			juice = 1.0
		"tail":
			if w.size() > 11:
				return {}
			var tail: String = TAILS[randi() % TAILS.size()]
			var joined := " ".join(PackedStringArray(w))
			if joined.contains(tail):
				return {}
			var last: String = w[-1]
			w[-1] = last.rstrip(".,!?")
			w.append(tail)
			juice = 1.0
		"caps":
			var caps := 0
			var cands := []
			for i in w.size():
				if is_caps(w[i]):
					caps += 1
				elif core(w[i]).length() > 2 and not core(w[i]) in STOP:
					cands.append(i)
			if caps >= 3 or cands.is_empty():
				return {}
			var i: int = cands[randi() % cands.size()]
			w[i] = w[i].to_upper()
			juice = 0.7
		"soundalike":
			var cands := []
			for i in w.size():
				var c := core(w[i])
				if c.length() >= 5 and not c in STOP and not SWAPS.has(c) and not VERBS.has(c) \
						and not NUMBERS.has(c) and not c in _phrase_words() \
						and not is_caps(w[i]) and c.is_valid_identifier():
					cands.append(i)
			if cands.is_empty():
				return {}
			var i: int = cands[randi() % cands.size()]
			var c := core(w[i])
			var v := 0
			while v < c.length() and not c[v] in "aeiouy":
				v += 1
			if v == 0 or v >= c.length():
				return {}
			var onset: String = ONSETS[randi() % ONSETS.size()]
			var made := onset + c.substr(v)
			if onset == c.substr(0, v) or is_cheeky(made):
				return {}
			w[i] = replace_word(w[i], made)
			juice = 0.3
		"forget":
			# pigeon memory is short: a word just... falls out
			var i := 1 + randi() % (w.size() - 1)
			w.remove_at(i)
			juice = 0.0
	var text := " ".join(PackedStringArray(w))
	if text == " ".join(PackedStringArray(words)):
		return {}
	return {"text": text, "juice": juice}
