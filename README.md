# Plattypus: Tactical Espionage Action (NES)

A 1987-style top-down **Metal Gear (NES)** re-imagination of **Plattypus: Tactical Espionage Action** for the original Nintendo Entertainment System. NROM-256 (mapper 0: 32KB PRG-ROM + 8KB CHR-ROM, no extra chips), written in `ca65` 6502 assembly on the shared NROM kit.

Deep in Victoria, Australia, Burrow Command calls Agent Platty on `140.85 MHz`: a golden egg has been laid — baby sister Pip is hatching! — and Dr. Cane Toad's syndicate has locked down the habitats. Sneak through 4 chapters (12 rooms & 4 boss battles) to reach Coastal Burrow and stop Dr. Cane Toad's Excavator!

## Controls

| Button | On Land | In Water | CODEC / Menu |
|---|---|---|---|
| **D-Pad** | 4-way movement | Swim / Dive | Tune frequency / Move cursor |
| **Tap B** | Venom Spur Strike (CQC) | Venom Spur Strike | Close CODEC / Cancel |
| **Hold B** | Electro-Sonar Pulse | Electro-Sonar Pulse | — |
| **Tap A** | Toggle Belly Crawl (Prone) | Surface | Confirm |
| **Hold A** | Equip / Remove **The Bill Box** | Submerge / Dive (drains O2) | — |
| **Select** | Open **CODEC** Wireless Radio | Open **CODEC** Radio | Exit CODEC |
| **Start** | Tactical Gear / Pause Menu | Tactical Gear / Pause | Confirm |

## Tactical Espionage Features
- **Silent Rear CQC**: Strike an unaware guard from behind with **Venom Spurs (B)** for an instant silent takedown without raising an alert.
- **The Bill Box (Hold A)**: Motionless cardboard boxes fool enemy vision cones and sniper sights. Shuffling while watched blows your cover!
- **Belly Crawl (Tap A)**: Slip through low **Air Ducts**, crawl safely beneath **Laser Tripwires**, muffle footsteps on loud **Metal Grates**, and hide inside **Tall Grass**.
- **Swimming & Diving**: Swim river canals and hold **A** to dive below drones, surface mines, and great white sharks — watch your **O2** gauge!
- **Electro-Sonar (Hold B)**: Emits a bio-electric ring that illuminates pitch-black **Mangrove Caverns**, reveals buried **Golden Yabbies**, jams laser tripwires, and stuns drones/sentries (plus overheats the Ranger Jet Ski!).
- **CODEC Transceiver (Select)**: Authentic green-phosphor radio with frequency tuning (`140.85` Burrow HQ, `141.12` Kooky Jack, `141.80` Dr. Wombat) and chapter-specific tactical intel.
- **4 Chapters, 12 Rooms, 4 Bosses**:
  1. **Healesville Sanctuary**: Drainage Outflow, Research Barracks, **Perimeter Walker Mk-I** (destroy 3 power conduits -> strike core).
  2. **The Yarra Wilds**: Upper Gorge Rapids, Mangrove Sonar Maze, **Park Ranger Jet Ski**.
  3. **Melbourne Downtown**: Neon Highway Frogger, Flinders Laneways, **Sniper Kooky** (Antenna Tower).
  4. **Coastal Beachhead**: Sandstone Dunes, Pier Shark Trench, **Dr. Cane Toad's Excavator** (3 hydraulic engines with 2.5s venting windows + hull climax -> **Codename Ranking**!).

## Building & Testing
```sh
make          # builds plattypus.nes + checks PRG/ZP/RAM budgets
make test     # runs automated jsnes test suite (all 4 chapters, CODEC, bosses, CPU/NMI budgets)
make shots    # runs tests and saves PNG screenshots to tests/shots/
make run      # launches plattypus.nes in RetroArch (Mesen core)
```
Room maps and entity patrols live in `levels/rooms.txt`.
