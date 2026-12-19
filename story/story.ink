// Starter Ink dialogue script for interrogations, clues, and branching choices.
VAR clues_found = 0

=== start ===
The rain taps softly against the window. The investigation begins.
+ [Inspect the room] -> inspect_room
+ [Question the first witness] -> witness_intro

=== inspect_room ===
You scan the quiet room for anything out of place.
~ clues_found += 1
(Clues found: {clues_found})
-> END

=== witness_intro ===
"I was nowhere near the hallway when the lights went out," the witness says calmly.
-> END
