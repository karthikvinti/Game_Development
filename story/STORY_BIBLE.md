# Story Bible — WHITEOUT: STATION 9 *(Working Title)*

> First-draft blueprint for the 3D realistic mystery built with **Blender + Godot 4 + Ink**. Every name, clue, and twist below can be tweaked as we develop the game.

---

## 1. Core Concept
- **Genre:** 3D Realistic Mystery / Thriller (grounded crime with eerie, unexplained tension — *no literal ghosts*)
- **Setting:** **Kestrel Ridge Station**, a faded 1970s alpine hotel and decommissioned cable-car terminus isolated above a foggy mountain valley during a whiteout storm.
- **Engine & Pipeline:** Blender (3D rooms, props, rigged characters, `.glb` exports) → Godot 4 (lighting, fog, shaders, puzzles, UI, `AnimationTree`) → Ink (branching narrative & clue flags).
- **Premise:** Three months ago, your younger sister **Maya Rao** — a glaciologist and radio technician — disappeared at Kestrel Ridge Station. Her final encrypted voice memo mentioned *"a sealed lower shaft, a second clock in the boiler room, and a name that doesn't belong on the guest ledger."* Tonight, a violent storm isolates the ridge with five strangers inside. Before midnight, someone disables the return cable car — and Maya's voice begins crackling through the hotel's intercom.

---

## 2. Protagonist (Playable Character)
- **Name:** **Tobi** — Investigating Officer assigned to Kestrel Ridge Station.
- **Motivation:** Uncover what truly happened to missing glaciologist **Maya Rao** — alive or dead — and refuse to leave the ridge with another buried lie.
- **3D Visual Notes:** Dark navy officer overcoat with shoulder epaulets, crisp shirt & slate tie, gold shield badge on left chest, leather duty belt with radio pouch, polished boots, sculpted dark hair.
- **Signature Tools:**
  - **Maya's Cracked Field Radio** (picks up timed reel-to-reel PA echoes & frequencies)
  - **Flashlight** (essential when the backup generator trips)
  - **Case Notebook** (tracks clues, suspects, timestamps, and contradictions)

---

## 3. Five Main Characters (Suspects & Allies)

| Character | Role | Look (3D Design Brief) | Public Alibi | Motive / Secret |
| :--- | :--- | :--- | :--- | :--- |
| **Nadia Novak** (46) | Hotel Caretaker & Former Tram Operator | Heavy wool cardigan, brass master key lanyard, graying braid, steel-rimmed glasses | Checking storm shutters and tending the Lobby desk | Helped seal the lower maintenance shaft 11 years ago after an avalanche cover-up; knows Maya discovered the hatch behind the boiler pipes. |
| **Dr. Henrik Lind** (54) | Alpine Hydrologist & Maya's Mentor | Navy insulated parka over turtleneck, silver beard, leather sample satchel | Reviewing survey papers in the Observation Lounge | Falsified snowpack stability data for a mining consortium. Maya refused to sign off and threatened to publish the raw core logs. **Primary antagonist.** |
| **Soren Takahashi** (33) | Night-Shift Cable-Car Technician | Faded orange hi-vis utility jacket, knit beanie, oil-stained gloves, brow scar | Running routine grease checks in the Upper Tram Room | Tampered with the **return tram brake sensor** tonight to smuggle out a black-box drive before Lind erased it — accidentally trapping everyone. *(Key Red Herring.)* |
| **Elena Morales** (38) | "Travel Photographer" (Investigative Stringer) | Olive trench coat, DSLR camera strap, snow-dusted boots, dark wavy hair | Shooting winter architecture for a magazine feature | Actually investigating the 11-year-old mining accident. Holds candid photos of Dr. Lind meeting an unmarked courier at the lower station. *(Potential ally.)* |
| **Victor Halvorsen** (61) | Reclusive Guest (Room 204), Retired Magistrate | Charcoal tweed overcoat, scarf, brass-tipped cane, sharp weary eyes | Reading alone inside Room 204 | Signed the sealed court order 11 years ago under political pressure; returned to burn the duplicate docket hidden in Room 204's fireplace. |

---

## 4. Six Modular 3D Locations (Blender → Godot 4)
1. **Cable-Car Platform & Snow Terrace** *(Opening Scene)* — Blizzard wind, swinging gondola, severed brake sensor cable, amber station beacon slicing through fog.
2. **Grand Lobby & Reception Desk** — Warm wood paneling, brass key wall, rotary switchboard, frozen lobby clock, echoing PA speaker.
3. **Dining Hall & Observation Lounge** — Floor-to-ceiling fogged windows over the cliffside, iron woodstove, guest ledger, scattered survey binders.
4. **Boiler Room & Service Tunnel** — Hissing pipes, humming diesel generator, **breaker-balance puzzle**, hidden steel hatch leading to the old lower shaft.
5. **Room 204 & Radio Archive** — Ashes in the fireplace, reel-to-reel tape deck spliced into the PA circuit, darkroom prints, Maya's annotated ridge map.
6. **Upper Control Tower (Tram Room)** — Mechanical winches, storm glass canopy, black-box drive console, final confrontation & escape decision.

---

## 5. The Grounded "Eerie" Twist
- **Why does Maya's voice play on the intercom during the blackout?**
  - *No ghosts.* Before vanishing into the lower shaft's sealed monitoring bunker (or fleeing pursuit), Maya spliced a **timed reel-to-reel tape loop** into the hotel's emergency PA relay in the Radio Archive. Every time voltage drops, the relay triggers her recorded clues — leading Aarav straight to the proof.
- **Who actually disabled the cable car?**
  - **Soren** pulled the brake sensor to stop Dr. Lind from leaving with the black-box drive (not knowing a storm surge would lock the winch).
- **Who caused Maya's disappearance & the cover-up?**
  - **Dr. Henrik Lind**, using Nadia's fear of the 11-year-old avalanche incident to keep the lower shaft hatch locked and silent.

---

## 6. Key Clues & Red Herrings (First Pass)
- `tram_sensor` — **Platform** — Cleanly cut brake-sensor wire with orange jacket fiber *(Red Herring → points to Soren's sabotage, not murder)*.
- `guest_ledger` — **Lobby** — Page torn out for the week Maya vanished; carbon impression shows *"H. Lind — Freight #4"*.
- `lobby_clock` — **Lobby** — Stopped at `22:18`, matching the boiler room's secondary relay timestamp.
- `snow_report` — **Lounge** — Raw ice-core sheet shows danger level **Critical**, contradicting Lind's published **Safe** signature.
- `camera_sd` — **Lounge / Elena** — Photo timestamped 3 days before Maya disappeared: Lind handing a sealed case to a lower-station courier.
- `docket_ash` — **Room 204** — Half-burned court seal proving the original avalanche deaths were ruled accidental under pressure.
- `pa_tape` — **Radio Archive** — Reel-to-reel loop holding Maya's voice + the 4-digit mechanical hatch code for the lower shaft.
- `hatch_key` — **Boiler Room** — Missing from Nadia's brass lanyard; grease marks reveal recent use.

---

## 7. Planned Endings
1. **True Ending — "Clear Signal":** Uncover the cover-up, earn Elena's & Soren's trust, decode Maya's reel-to-reel hatch code, open the lower shaft, and restore power with the proof intact.
2. **Bittersweet Ending — "First Light":** Escape on the morning tram with the evidence to arrest Lind, but fail to unlock the lower shaft in time — leaving Maya's fate open for a rescue crew.
3. **Bad Ending — "Whiteout":** Accuse Soren or Nadia without exposing Lind; the archive tape is burned during the blackout and the ridge stays buried.

---

## 8. Next Development Steps
- [ ] Review & personalize character names, look, and Maya's exact fate.
- [ ] Build **Aarav** (or first NPC **Nadia**) in **Blender + MPFB2/Mixamo** using `docs/CHARACTER_PIPELINE.md`.
- [ ] Block out **Location 1: Grand Lobby** in Blender (simple graybox → realistic materials → `.glb`).
- [ ] Import the Lobby `.glb` into **Godot 4** with fog, warm sconces, flashlight, and `story/story.ink`.
