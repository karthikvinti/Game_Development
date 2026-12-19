// WHITEOUT: STATION 9 — Act I Opening (Ink Script)
// Open in Inky (Windows/Linux) or edit directly in any text editor.

VAR met_nadia = false
VAR met_soren = false
VAR found_tram_sensor = false
VAR knows_reel_tape = false
VAR trust_elena = 0

-> platform_arrival

=== platform_arrival ===
Wind tears across the steel deck of Kestrel Ridge Station. Through the whiteout fog, one amber beacon blinks above the hotel entrance.

Your cracked field radio hisses in your coat pocket—then, for half a second, a familiar voice cuts through:

"...boiler clock... don't trust the safe report..."

It's Maya. Three months gone, and her voice is coming from inside the ridge.

+ [Inspect the swinging cable car] -> inspect_tram
+ [Push open the heavy oak doors into the Grand Lobby] -> lobby_entry

=== inspect_tram ===
~ found_tram_sensor = true
You sweep your flashlight along the winch housing. The return brake-sensor cable wasn't snapped by ice—it was severed cleanly with insulated wire cutters.

Caught on the jagged steel bolt is a single thread of faded orange hi-vis fabric.

+ [Head inside to the Grand Lobby] -> lobby_entry

=== lobby_entry ===
The warmth of woodsmoke hits you first. A brass chandelier sways softly overhead, and the lobby clock beneath it is frozen at 22:18.

Behind the reception desk stands a woman in a heavy wool cardigan, brass keys jingling at her belt. Near the stairwell, a young technician wipes grease from his gloves.

+ {not met_nadia} [Speak to the caretaker (Nadia)] -> talk_nadia
+ {not met_soren} [Speak to the technician (Soren)] -> talk_soren
+ {found_tram_sensor and met_soren} [Confront Soren about the cut cable] -> confront_soren
+ [Check the frozen lobby clock] -> inspect_clock

=== talk_nadia ===
~ met_nadia = true
"You missed the storm window by ten minutes," Nadia says, her eyes dropping briefly to the radio in your hand. "We're sealed in till morning. Take a room upstairs and stay out of the lower corridor."

+ ["I'm here looking for Maya Rao."] -> nadia_maya
+ ["Why is the lobby clock stopped at 22:18?"] -> nadia_clock

=== nadia_maya ===
Nadia's grip tightens on her brass lanyard.
"The glaciologist? She packed out before the autumn freeze. Nobody stays up here once the ridge shuts."
* [Press her gently]
    "Her radio signal didn't come from the valley, Nadia. It came from this building."
    Nadia looks away toward the basement door. "Old wiring plays tricks in a storm. Get some rest."
    -> lobby_entry
* [Step back and observe]
    -> lobby_entry

=== nadia_clock ===
"Surge blew the circuit three weeks back. Doesn't matter up here anyway."
(Notebook updated: Nadia seems uneasy about the basement corridor.)
-> lobby_entry

=== talk_soren ===
~ met_soren = true
Soren barely looks up. "If you're hoping for a ride back down tonight, forget it. Ice jammed the brake line."

+ ["Everything okay with the tram winch?"] -> soren_winch
+ [Return to the Lobby] -> lobby_entry

=== soren_winch ===
"Yeah. Fine. Just... standard storm lock." He avoids eye contact and shoves his gloved hands into his orange jacket pockets.
-> lobby_entry

=== confront_soren ===
You hold up the single orange fiber.
"Ice doesn't make a clean diagonal cut on a braided sensor wire, Soren."

Soren freezes, glancing nervously toward the Observation Lounge before lowering his voice.
"Keep it down! I wasn't trying to trap us—Lind was planning to erase the black-box drive before sunrise. If you want proof of what happened to your sister, stop asking me and check the Radio Archive."

~ knows_reel_tape = true
-> lobby_entry

=== inspect_clock ===
Dust coats the cracked glass at 22:18. Tucked just behind the brass rim is a faded scrap of graph paper stamped with a faint number: **04**.
-> lobby_entry
