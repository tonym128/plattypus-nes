// Plattypus NES - scripted tests & screenshots
// Usage: node game_test.mjs ../plattypus.nes [shots_dir]
import { boot, B, suite } from "./harness.mjs";

const rom = process.argv[2] || "../plattypus.nes";
const shots = process.argv[3];
const t = suite("plattypus");
const g = boot(rom);
const shot = (name) => shots && g.shot(`${shots}/${name}.png`);

// 1. Title Screen
g.step(50);
t.ok(g.get("state") === 0, "boots to title screen");
t.ok(g.screenText().includes("TACTICAL ESPIONAGE ACTION"), "title subtitle present");
t.ok(g.screenText().includes("PRESS START"), "press start prompt present");
shot("01_title");

// 2. Start -> Sector Intro -> Room 1-1 (Healesville Drainage)
g.tap(0, B.BUTTON_START);
g.step(10);
t.ok(g.get("state") === 1, "enters sector intro");
t.ok(g.screenText().includes("HEALESVILLE"), "chapter 1 title shown");
g.tap(0, B.BUTTON_A);
g.step(10);
t.ok(g.get("state") === 2 && g.get("room") === 0, "loads Room 1-1 (Drainage Outflow)");
t.ok(g.screenText().includes("1-1"), "HUD shows stage 1-1");
shot("02_ch1_drainage");

// 3. Movement, Belly Crawl, and The Bill Box
const x0 = g.get("px");
g.hold(0, [B.BUTTON_RIGHT]); g.step(14); g.hold(0, []); g.step(2);
t.ok(g.get("px") > x0, "Platty moves right");

g.tap(0, B.BUTTON_A, 3); g.step(4);
t.ok(g.get("pstance") === 1, "tap A toggles Belly Crawl");

g.hold(0, [B.BUTTON_A]); g.step(22); g.hold(0, []); g.step(4);
t.ok(g.get("pstance") === 2, "hold A deploys The Bill Box");
shot("03_bill_box");

g.tap(0, B.BUTTON_A, 3); g.step(4);
t.ok(g.get("pstance") === 0, "tap A exits Bill Box to Stand");

// 4. Venom Spur Silent Rear CQC Takedown!
// Place Platty right behind Guard 0 facing same direction
const gx = g.get("e_x", 0), gy = g.get("e_y", 0), gd = g.get("e_dir", 0);
g.set("pdir", gd);
g.set("px", gd === 1 ? gx - 12 : gx + 12);
g.set("py", gy);
g.set("e_state", 0, 0);
const ko0 = g.get("stat_ko"), alrt0 = g.get("stat_alerts");
g.tap(0, B.BUTTON_B, 2); g.step(4);
t.ok(g.get("e_type", 0) === 0, "rear Venom Spur silently KO's guard");
t.ok(g.get("stat_ko") === ko0 + 1 && g.get("stat_alerts") === alrt0, "CQC KO counted with 0 alerts");

// 5. Electro-Sonar Pulse (reveals buried Golden Yabby & jams lasers!)
// Cell (11,6) = 6*16 + 11 = 107 is T_HIDDEN (19) in Room 0
t.ok(g.get("room_map", 107) === 19, "buried yabby starts hidden");
g.hold(0, [B.BUTTON_B]); g.step(24); g.hold(0, []); g.step(4);
t.ok(g.get("sonar_rad") > 0, "Electro-Sonar ring expands");
t.ok(g.get("laser_jam") > 0, "Electro-Sonar jams laser tripwires");
t.ok(g.get("room_map", 107) === 17, "Electro-Sonar reveals buried Golden Yabby");
shot("04_sonar");

// 6. CODEC Wireless Radio
g.tap(0, B.BUTTON_SELECT); g.step(6);
t.ok(g.get("state") === 3, "SELECT opens CODEC transceiver");
t.ok(g.screenText().includes("CODEC TRANSCEIVER"), "CODEC header rendered");
t.ok(g.screenText().includes("140.85"), "default frequency 140.85 Burrow HQ");
shot("05_codec");

g.tap(0, B.BUTTON_RIGHT); g.step(6);
t.ok(g.get("codec_freq") === 1 && g.screenText().includes("141.12"), "RIGHT tunes to 141.12 Kooky Jack");

g.tap(0, B.BUTTON_B); g.step(6);
t.ok(g.get("state") === 2, "B closes CODEC back to live room");

// 7. Pause / Gear Menu (move onto dry concrete first before deploying Bill Box!)
g.set("px", 48); g.set("py", 192); g.step(2);
g.tap(0, B.BUTTON_START); g.step(6);
t.ok(g.get("state") === 4 && g.screenText().includes("TACTICAL GEAR"), "START opens Tactical Gear menu");
g.tap(0, B.BUTTON_DOWN); g.step(4);
g.tap(0, B.BUTTON_A); g.step(6);
t.ok(g.get("state") === 2 && g.get("pstance") === 2, "Gear menu equips Bill Box & resumes");

// Helper to jump to a room via exit trigger
function warpToRoom(targetRoom) {
  g.set("room", targetRoom - 1);
  // Step onto an exit tile by placing player at row 0 col 7 (exit burrow)
  g.set("px", 7 * 16);
  g.set("py", 32);
  g.step(4);
  if (g.get("state") === 1) { g.tap(0, B.BUTTON_A); g.step(8); }
}

// 8. Room 1-2 (Research Barracks: Lasers & Keycard unlocking Locked Door)
warpToRoom(1);
t.ok(g.get("room") === 1 && g.get("state") === 2, "warped to Room 1-2 Barracks");
shot("06_ch1_barracks");
// Door at (7,1) = index 23 should be T_DOOR (10)
t.ok(g.get("room_map", 23) === 10, "Barracks blast door starts locked");
// Walk onto Keycard at (7,8) -> px=112, py=32+128=160
g.set("px", 112); g.set("py", 160); g.step(4);
t.ok(g.get("pkey") === 1 && g.get("room_map", 23) === 0, "Keycard unlocks Barracks blast door");

// 9. Room 2-1 (Yarra Gorge Rapids: Swimming & Diving + O2 drain)
warpToRoom(3);
t.ok(g.get("room") === 3 && g.get("state") === 2, "warped to Room 2-1 Yarra Rapids");
// Move left into water (col 5, row 10 -> px=80, py=192)
g.set("px", 80); g.set("py", 192); g.step(4);
t.ok(g.get("pstance") === 3, "entering water switches to Swim");
const o2_0 = g.get("po2");
g.hold(0, [B.BUTTON_A]); g.step(20); g.hold(0, []); g.step(2);
t.ok(g.get("po2") < o2_0, "holding A in water dives & drains O2");
shot("07_ch2_rapids");

// 10. Room 2-2 (Dark Mangrove Caverns: Sonar lights up darkness!)
warpToRoom(4);
t.ok(g.get("room") === 4 && g.get("room_is_dark") === 1, "Room 2-2 is dark Mangrove");
t.ok(g.get("dark_lit") === 0, "Mangrove starts unlit");
shot("08_ch2_mangrove_dark");
g.hold(0, [B.BUTTON_B]); g.step(24); g.hold(0, []); g.step(4);
t.ok(g.get("dark_lit") > 100, "Electro-Sonar illuminates Dark Mangrove");
shot("09_ch2_mangrove_lit");

// 11. Room 3-1 (Melbourne Neon Highway)
warpToRoom(6);
t.ok(g.get("room") === 6 && g.get("state") === 2, "warped to Room 3-1 Melbourne Highway");
const tx0 = g.get("e_x", 0);
g.step(20);
t.ok(g.get("e_x", 0) !== tx0, "Melbourne taxis cruise along highway");
shot("10_ch3_highway");

// 11b. Verify Bosses 1, 2, 3 (Mech, Jet Ski, Sniper Kooky) & Pier Trench + active projectiles!
// Regression check: alert a guard on Stage 1-2 and let it fire bullets without freezing!
warpToRoom(1);
g.set("px", g.get("e_x", 0));
g.set("py", g.get("e_y", 0));
let sawBullet = false;
for (let f = 0; f < 100; f++) {
  g.set("p_hp", 5);
  g.step(1);
  if (g.get("pr_on", 0) || g.get("pr_on", 1)) sawBullet = true;
}
t.ok(sawBullet, "alerted guard fires bullets cleanly without freezing");

warpToRoom(2);
t.ok(g.get("b_type") === 1 && g.get("b_conduits") === 3, "Boss 1: Perimeter Walker Mech active with 3 conduits");
let sawMortar = false;
for (let f = 0; f < 140; f++) {
  g.set("p_hp", 5);
  g.step(1);
  if (g.get("pr_on", 0)) sawMortar = true;
}
t.ok(sawMortar, "Boss 1 Mech fires mortars cleanly without freezing");

warpToRoom(5);
t.ok(g.get("b_type") === 2, "Boss 2: Park Ranger Jet Ski active");
let sawMine = false;
for (let f = 0; f < 120; f++) {
  g.set("p_hp", 5);
  g.step(1);
  if (g.get("pr_on", 0)) sawMine = true;
}
t.ok(sawMine, "Boss 2 Jet Ski drops mines cleanly without freezing");
g.hold(0, [B.BUTTON_B]); g.step(24); g.hold(0, []); g.step(3);
t.ok(g.get("b_vent") > 0, "Electro-Sonar forces Jet Ski overheat stall");

warpToRoom(8);
t.ok(g.get("b_type") === 3, "Boss 3: Sniper Kooky active");
g.step(120);
t.ok(g.get("state") === 2, "Boss 3 Sniper Kooky runs 120f cleanly");

warpToRoom(10);
t.ok(g.get("room") === 10 && g.get("e_type", 0) === 4, "Room 4-2 Pier Shark Trench has patrolling sharks");

// 12. Room 4-3 Final Boss: Dr. Cane Toad's Excavator -> Victory & Codename Rank!
warpToRoom(11);
t.ok(g.get("room") === 11 && g.get("b_type") === 4, "Final Boss: Dr. Cane Toad Excavator active");
t.ok(g.get("b_conduits") === 3 && g.get("b_shield") === 1, "Excavator starts with 3 engines & shields up");
g.step(15);
shot("11_boss_excavator");

// Destroy all 3 hydraulic engines (at cols 2, 7, 13, row 5 -> y=32+80=112)
// Each engine takes 2 Venom Spur strikes!
for (const col of [2, 7, 13]) {
  g.set("p_hp", 5);
  g.set("px", col * 16);
  g.set("py", 32 + 6 * 16);
  g.set("pdir", 0); // face UP at conduit
  g.tap(0, B.BUTTON_B, 2); g.step(14);
  g.tap(0, B.BUTTON_B, 2); g.step(14);
}
t.ok(g.get("b_conduits") === 0 && g.get("b_shield") === 0, "all 3 engines destroyed & shields dropped!");
t.ok(g.get("b_vent") > 0, "destroying engine triggers VENTING window");

// Strike Excavator Hull 4 times to defeat Dr. Cane Toad!
for (let hit = 0; hit < 4; hit++) {
  g.set("p_hp", 5);
  g.set("px", g.get("b_x") + 8);
  g.set("py", g.get("b_y") + 28);
  g.set("pdir", 0);
  g.tap(0, B.BUTTON_B, 2);
  g.step(24);
}
t.ok(g.get("state") === 6, "defeating Excavator transitions to Victory screen");
t.ok(g.screenText().includes("MISSION ACCOMPLISHED"), "Victory banner displayed");
t.ok(g.screenText().includes("CODENAME EVALUATION"), "Codename ranking displayed");
shot("12_victory");

// 13. Frame & NMI CPU Budgets
const wf = g.worst(30);
const nm = g.nmiMax();
t.ok(wf < 27000, `worst frame ${wf} cycles (< 27000)`);
t.ok(nm < 2250, `max NMI ${nm} cycles (< 2250)`);

t.done();
