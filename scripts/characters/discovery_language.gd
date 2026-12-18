class_name DiscoveryLanguage
extends RefCounted

## A deliberately tiny shared sound inventory for early meeple naming.
## This is vocabulary generation, not yet grammar or conversational language.

const CONSONANTS := ["m", "n", "p", "t", "k", "s", "l", "r", "v", "h"]
const VOWELS := ["a", "e", "i", "o", "u"]


static func generate_object_name(seed_text: String) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(seed_text.hash()) & 0x7fffffff
	var syllable_count := 2 if rng.randf() < 0.8 else 3
	var word := ""
	for index in range(syllable_count):
		word += CONSONANTS[rng.randi_range(0, CONSONANTS.size() - 1)]
		word += VOWELS[rng.randi_range(0, VOWELS.size() - 1)]
		if index == syllable_count - 1 or rng.randf() < 0.55:
			word += CONSONANTS[rng.randi_range(0, CONSONANTS.size() - 1)]
	return word.capitalize()
