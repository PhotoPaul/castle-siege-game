// Castle Siege — core game logic: map, units, movement, realistic combat,
// and defender AI. Pure functions only; the React layer owns state and input.
//
// Combat model (the realism overhaul):
//  - Every attack rolls to hit. Skill, cover, elevation, distance, weather,
//    wounds, fatigue, flanking and shooting into a melee all move the odds.
//  - A hit can still be blocked, parried or dodged (successful defense),
//    especially by a braced shield-bearer in a shield wall.
//  - Armour absorbs damage and *wears*: dents accumulate until the armour
//    cracks and its protection drops. Plate turns arrows; crits punch
//    through half the armour and wreck it faster.
//  - Critical hits, wounds (hurt units fight worse), morale (shaken units),
//    limited arrows, line of sight (forest/walls block shots), zone of
//    control, charge momentum, and archers who fall back on a dagger.
//  - Defenders are alive: wall archers walk the battlements to get shots,
//    fall back when wounded or low on arrows and resupply inside; courtyard
//    troops sally out of the gate to meet the besiegers instead of sitting
//    still as targets; the captain guards the keep and rallies his men.
//  - Arrows are finite everywhere: fallen archers (friend or foe) drop the
//    arrows left in their quiver for other archers to loot, the besiegers'
//    supply wagon carries a limited stock (and can be destroyed), and the
//    castle stores the defenders refill from run dry too.

export type Faction = "player" | "enemy";
/** Which side the human commands: storm the castle, or hold it. The
 *  factions never change meaning — "player" is always the besieging
 *  company and "enemy" always the garrison; the role only decides who
 *  gives the orders and who the AI plays. */
export type Role = "attacker" | "defender";
export type UnitClass = "soldier" | "knight" | "archer" | "captain" | "medic" | "ram" | "catapult" | "tower" | "messenger";
export type Wind = "N" | "E" | "S" | "W";
export type Difficulty = "squire" | "knight" | "warlord";
export type Weather = "clear" | "rain" | "fog";

export interface Unit {
  id: string;
  name: string;
  cls: UnitClass;
  faction: Faction;
  x: number;
  y: number;
  hp: number;
  maxHp: number;
  atk: number;
  /** Current armour protection (absorbs damage). Drops as armour cracks. */
  armor: number;
  maxArmor: number;
  /** Dents taken toward the next crack. */
  armorWear: number;
  /** Dents needed to crack the armour and lose 1 protection. */
  wearMax: number;
  mov: number;
  minRange: number;
  maxRange: number;
  level: number;
  xp: number;
  /** Arrows left (archers only; -1 for melee troops). */
  ammo: number;
  /** Quiver capacity (archers only; -1 for melee troops). Looting and the
   *  supply wagon can fill a quiver past its starting issue, up to this. */
  maxAmmo: number;
  /** Braced behind a shield: much better at blocking until its next turn. */
  braced: boolean;
  /** Archer on overwatch: shoots the first foe who moves into range/LOS. */
  overwatch: boolean;
  /** Field dressings carried (besiegers): heal instead of attacking. */
  bandages: number;
  /** Shaken by a nearby death or a critical wound: fights poorly. */
  shaken: boolean;
  /** Skill modifier (difficulty). */
  skillMod: number;
  /** Has finished its activation this turn. */
  acted: boolean;
  /** 0-100. Low morale: shaken, then rout or surrender. */
  morale: number;
  /** 0-100. Moving/fighting drains it; resting restores it. */
  stamina: number;
  /** Bleeding wound: loses HP each turn until dressed or treated. */
  bleeding: boolean;
  /** Individual trait, e.g. Brave, Eagle-eyed, Tough, Swift. */
  trait: string;
  /** Catapult loaded with fire pots instead of stone. */
  fireShot: boolean;
  /** Routed: fleeing, no longer under orders. */
  routed: boolean;
  /** Started the game on the battlements (display flavour). */
  garrison: boolean;
}

export const COLS = 12;
export const ROWS = 16;
/** The gate is two tiles wide — a proper gatehouse passage, not a doorway. */
export const GATE_TILES = [
  { x: 5, y: 4 },
  { x: 6, y: 4 },
];
export const GATE_POS = GATE_TILES[0]!;
export const KEEP_POS = { x: 5, y: 0 };
export const isGateTile = (x: number, y: number) =>
  GATE_TILES.some((g) => g.x === x && g.y === y);

// C courtyard · K keep · # wall · T tower · G gate · ~ moat · s shallow ford
// r road · f forest · ^ hill · m mud · . grass. Fords and the causeway are
// two tiles wide. The field is deliberately roomy: flanks, hills and woods
// give both sides room to manoeuvre instead of a single-file shove.
const MAP: string[] = [
  "CCCCCKCCCCCC",
  "CCCCCCCCCCCC",
  "CCCCCCCCCCCC",
  "CCCCCCCCCCCC",
  "T####GG####T",
  "~ss~~rr~~ss~",
  ".f...rr...f.",
  "..f.^rr^.f..",
  "vv...rr...vv",
  "...f.rr.f...",
  ".^..FrrF..^.",
  "..m..rr..m..",
  "f...mrrm...f",
  ".FF.frrf.FF.",
  ".....rr.....",
  ".....rr.....",
];

export interface TerrainInfo {
  name: string;
  /** Extra armour-equivalent protection for a unit standing here. */
  defBonus: number;
  /** Movement cost to enter; null = impassable (before unit-specific rules). */
  moveCost: number | null;
}

const TERRAIN: Record<string, TerrainInfo> = {
  C: { name: "Courtyard", defBonus: 0, moveCost: 1 },
  K: { name: "Keep", defBonus: 1, moveCost: 1 },
  "#": { name: "Wall", defBonus: 2, moveCost: null },
  T: { name: "Tower", defBonus: 2, moveCost: null },
  G: { name: "Gate", defBonus: 0, moveCost: null },
  "~": { name: "Moat", defBonus: 0, moveCost: null },
  s: { name: "Shallow ford", defBonus: -1, moveCost: 2 },
  r: { name: "Road", defBonus: 0, moveCost: 1 },
  f: { name: "Forest", defBonus: 1, moveCost: 2 },
  "^": { name: "Hill", defBonus: 1, moveCost: 2 },
  m: { name: "Mud", defBonus: -1, moveCost: 3 },
  v: { name: "Village", defBonus: 2, moveCost: 1 },
  F: { name: "Wheat field", defBonus: 1, moveCost: 2 },
  R: { name: "Rubble", defBonus: 1, moveCost: 2 },
  ".": { name: "Grass", defBonus: 0, moveCost: 1 },
};

/** Dynamic battlefield state the React layer owns and syncs in: wall
 *  sections battered into rubble, burning tiles (smoke blocks sight),
 *  and ladders raised against the wall. */
export const dynamicTiles = {
  destroyedWalls: new Set<string>(),
  burning: new Set<string>(),
  ladders: new Set<string>(),
};
export function setDynamicTiles(next: {
  destroyedWalls: Set<string>;
  burning: Set<string>;
  ladders: Set<string>;
}) {
  dynamicTiles.destroyedWalls = next.destroyedWalls;
  dynamicTiles.burning = next.burning;
  dynamicTiles.ladders = next.ladders;
}
export const FLAMMABLE = new Set(["f", "v", "F", "G"]);
export function terrainChar(x: number, y: number): string {
  if (dynamicTiles.destroyedWalls.has(`${x},${y}`)) return "R";
  return MAP[y]?.[x] ?? ".";
}

export function terrainAt(x: number, y: number, gateHp: number): TerrainInfo {
  const ch = terrainChar(x, y);
  if (ch === "G" && gateHp <= 0) return { name: "Broken gate", defBonus: 0, moveCost: 1 };
  return TERRAIN[ch] ?? TERRAIN["."]!;
}

export const key = (x: number, y: number) => `${x},${y}`;
export const manhattan = (ax: number, ay: number, bx: number, by: number) =>
  Math.abs(ax - bx) + Math.abs(ay - by);
export const insideCastle = (x: number, y: number) => y < 4 && x >= 0 && x < COLS;
export const onBattlements = (x: number, y: number) => {
  const ch = terrainChar(x, y);
  return ch === "#" || ch === "T";
};
/** High ground: battlements or a hill. Archers shoot farther from here. */
export const onHighGround = (x: number, y: number) =>
  onBattlements(x, y) || terrainChar(x, y) === "^";
export const isWounded = (u: Unit) => u.hp > 0 && u.hp <= u.maxHp * 0.3;

interface ClassStats {
  hp: number;
  atk: number;
  armor: number;
  wearMax: number;
  mov: number;
  minRange: number;
  maxRange: number;
  skill: number;
  block: number;
  crit: number;
  ammo: number;
  maxAmmo: number;
  label: string;
  blurb: string;
}

export const CLASS_STATS: Record<UnitClass, ClassStats> = {
  soldier: {
    hp: 22, atk: 9, armor: 3, wearMax: 3, mov: 4, minRange: 1, maxRange: 1,
    skill: 76, block: 15, crit: 10, ammo: -1, maxAmmo: -1, label: "Soldier",
    blurb: "Mail and shield. Fast on foot, steady in a shield wall, good against the gate.",
  },
  knight: {
    hp: 30, atk: 12, armor: 5, wearMax: 5, mov: 3, minRange: 1, maxRange: 1,
    skill: 79, block: 19, crit: 9, ammo: -1, maxAmmo: -1, label: "Knight",
    blurb: "Plate armour turns arrows aside. Hits like a hammer; slow, and easy to hit — if you can hurt him.",
  },
  archer: {
    hp: 16, atk: 8, armor: 1, wearMax: 2, mov: 3, minRange: 2, maxRange: 3,
    skill: 74, block: 11, crit: 13, ammo: 14, maxAmmo: 20, label: "Archer",
    blurb: "Shoots 2–3 tiles, 14 arrows (quiver holds 20), leather armour. Nimble, fragile, dagger if cornered.",
  },
  medic: {
    hp: 18, atk: 5, armor: 2, wearMax: 2, mov: 4, minRange: 1, maxRange: 1,
    skill: 70, block: 14, crit: 6, ammo: -1, maxAmmo: -1, label: "Medic",
    blurb: "Field surgeon. Heals an adjacent comrade 8 HP and stops bleeding, instead of attacking.",
  },
  ram: {
    hp: 42, atk: 14, armor: 6, wearMax: 6, mov: 2, minRange: 1, maxRange: 1,
    skill: 82, block: 5, crit: 10, ammo: -1, maxAmmo: -1, label: "Battering ram",
    blurb: "Roofed ram. Devastating against gate and wall sections, clumsy against people. Slow — protect its crew.",
  },
  catapult: {
    hp: 24, atk: 12, armor: 2, wearMax: 3, mov: 1, minRange: 3, maxRange: 6,
    skill: 68, block: 4, crit: 10, ammo: 8, maxAmmo: 10, label: "Catapult",
    blurb: "Lobs stone (or fire pots) 3–6 tiles over walls, with splash damage. 8 shots; cannot shoot what is close.",
  },
  tower: {
    hp: 38, atk: 3, armor: 5, wearMax: 5, mov: 1, minRange: 1, maxRange: 1,
    skill: 60, block: 8, crit: 4, ammo: -1, maxAmmo: -1, label: "Siege tower",
    blurb: "Roll it against the wall: comrades beside it can climb onto the battlements, and it shelters them (+1 armour).",
  },
  messenger: {
    hp: 16, atk: 5, armor: 1, wearMax: 2, mov: 5, minRange: 1, maxRange: 1,
    skill: 68, block: 16, crit: 6, ammo: -1, maxAmmo: -1, label: "Messenger",
    blurb: "Riding for the relief army. If he escapes south, help comes sooner; stop him and it is delayed.",
  },
  captain: {
    hp: 34, atk: 13, armor: 5, wearMax: 5, mov: 3, minRange: 1, maxRange: 1,
    skill: 83, block: 22, crit: 12, ammo: -1, maxAmmo: -1, label: "Captain",
    blurb: "The castle's champion in full plate. His presence steadies nearby defenders.",
  },
};

export const WEATHER_LABEL: Record<Weather, string> = {
  clear: "Clear skies",
  rain: "Rain — archery suffers",
  fog: "Fog — long shots suffer",
};

let nextId = 1;
function makeUnit(
  name: string,
  cls: UnitClass,
  faction: Faction,
  x: number,
  y: number,
  opts: { garrison?: boolean; hpMod?: number; atkMod?: number; skillMod?: number; bandages?: number } = {},
): Unit {
  const s = CLASS_STATS[cls];
  const TRAITS = ["Brave", "Eagle-eyed", "Tough", "Swift", "Shield-trained", "Steady", "Fierce", "Hardy"];
  const trait =
    cls === "ram" || cls === "catapult" || cls === "tower"
      ? "Siege engine"
      : TRAITS[[...name].reduce((a, c) => a + c.charCodeAt(0), 0) % TRAITS.length]!;
  const maxHp = s.hp + (opts.hpMod ?? 0) + (trait === "Tough" ? 4 : 0);
  return {
    id: `u${nextId++}`,
    name,
    cls,
    faction,
    x,
    y,
    hp: maxHp,
    maxHp,
    atk: s.atk + (opts.atkMod ?? 0),
    armor: s.armor,
    maxArmor: s.armor,
    armorWear: 0,
    wearMax: s.wearMax,
    mov: s.mov + (trait === "Swift" && cls !== "ram" && cls !== "tower" && cls !== "catapult" ? 1 : 0),
    minRange: s.minRange,
    maxRange: s.maxRange,
    level: 1,
    xp: 0,
    ammo: s.ammo,
    maxAmmo: s.maxAmmo,
    braced: false,
    overwatch: false,
    bandages: opts.bandages ?? (faction === "player" ? 1 : 0),
    shaken: false,
    skillMod: (opts.skillMod ?? 0) + (trait === "Eagle-eyed" ? 5 : trait === "Fierce" ? 3 : 0),
    morale: trait === "Brave" || trait === "Steady" ? 92 : 78,
    stamina: 100,
    bleeding: false,
    trait,
    fireShot: false,
    routed: false,
    acted: false,
    garrison: opts.garrison ?? false,
  };
}

/** Arrows left in a fallen archer's quiver, lying on the tile where they
 *  fell. Any archer (either side) standing on or beside the tile can loot
 *  them, up to quiver capacity; the rest stay for the next scavenger. */
export interface ArrowPile {
  id: string;
  x: number;
  y: number;
  arrows: number;
  /** Name of the fallen archer the arrows came from. */
  fromName: string;
  faction: Faction;
}

/** The besiegers' supply wagon: a limited stock of arrows archers can
 *  refill from when adjacent. It blocks its tile and can be destroyed by
 *  defenders who reach it, losing whatever arrows remain aboard. */
export interface SupplyWagon {
  x: number;
  y: number;
  hp: number;
  maxHp: number;
  arrows: number;
  maxArrows: number;
}

export interface GameSetup {
  units: Unit[];
  gateHp: number;
  gateMax: number;
  weather: Weather;
  wagon: SupplyWagon;
  /** Arrows in the castle stores the defenders refill from. Finite. */
  castleArrows: number;
  castleArrowsMax: number;
  piles: ArrowPile[];
}

export type Company = Partial<Record<UnitClass, number>>;
export const COMPANY_COST: Partial<Record<UnitClass, number>> = {
  knight: 25, soldier: 15, archer: 15, medic: 15, ram: 20, tower: 25, catapult: 30,
};
export const COMPANY_BUDGET = 190;
export const DEFAULT_COMPANY: Company = { knight: 2, soldier: 3, archer: 3, ram: 1, catapult: 1 };
export const CASTLES = [
  "Morvain Keep",
  "Castle Brighthold",
  "The Salt Fortress",
  "Highwatch Citadel",
  "The Last Bastion",
];
export interface RosterEntry { name: string; cls: UnitClass; level: number; xp: number }

export function createGame(
  difficulty: Difficulty,
  rng: () => number = Math.random,
  opts: { company?: Company; castleLevel?: number; roster?: RosterEntry[]; role?: Role } = {},
): GameSetup {
  nextId = 1;
  const role: Role = opts.role ?? "attacker";
  xpFaction = role === "defender" ? "enemy" : "player";
  dynamicTiles.destroyedWalls = new Set();
  dynamicTiles.burning = new Set();
  dynamicTiles.ladders = new Set();
  const castleLevel = Math.min(CASTLES.length - 1, Math.max(0, opts.castleLevel ?? 0));
  const hpMod = difficulty === "squire" ? -2 : difficulty === "warlord" ? 3 : 0;
  const atkMod = difficulty === "squire" ? 0 : difficulty === "warlord" ? 1 : 0;
  const skillMod = difficulty === "squire" ? -4 : difficulty === "warlord" ? 2 : 0;
  // Attacking: difficulty strengthens the garrison. Defending: it
  // strengthens the besiegers instead, and the garrison (yours) gets the
  // hero bonus the besieging company used to get, plus field dressings.
  const foe =
    role === "defender"
      ? { hpMod: 4, atkMod: 0, skillMod: 3, bandages: 1 }
      : { hpMod, atkMod, skillMod, bandages: 0 };
  const besiegerMods =
    role === "defender"
      ? difficulty === "squire"
        ? { hpMod: 0, atkMod: 0, skillMod: -2 }
        : difficulty === "warlord"
          ? { hpMod: 9, atkMod: 1, skillMod: 6 }
          : { hpMod: 6, atkMod: 0, skillMod: 4 }
      : { hpMod: 4, atkMod: 0, skillMod: 3 };

  const company: Company =
    role === "defender"
      ? {
          ...DEFAULT_COMPANY,
          // A stronger castle draws a stronger besieging company.
          soldier: (DEFAULT_COMPANY.soldier ?? 0) + (castleLevel >= 1 ? 1 : 0),
          archer: (DEFAULT_COMPANY.archer ?? 0) + (castleLevel >= 2 ? 1 : 0),
          knight: (DEFAULT_COMPANY.knight ?? 0) + (castleLevel >= 3 ? 1 : 0),
          medic: castleLevel >= 2 ? 1 : 0,
        }
      : opts.company ?? DEFAULT_COMPANY;
  const NAMES: Partial<Record<UnitClass, string[]>> = {
    knight: ["Ser Roland", "Dame Cedd", "Ser Bran", "Dame Ysolde"],
    soldier: ["Bram", "Tomas", "Felix", "Osric", "Hob", "Perrin"],
    archer: ["Wren", "Ash", "Mira", "Sable", "Rowan", "Fen"],
    medic: ["Sister Maud", "Brother Anselm"],
    ram: ["The Ram"], tower: ["The Tower"], catapult: ["The Catapult"],
  };
  const SLOTS: Array<[number, number]> = [
    [4, 14], [7, 14], [2, 14], [5, 14], [9, 14], [6, 14], [3, 15], [8, 15], [10, 15],
    [1, 15], [1, 14], [10, 14], [3, 14], [8, 14], [6, 15], [2, 13], [9, 13], [5, 13],
  ];
  let slot = 0;
  const units: Unit[] = [];
  for (const cls of ["knight", "soldier", "archer", "medic", "ram", "tower", "catapult"] as UnitClass[]) {
    const count = company[cls] ?? 0;
    for (let i = 0; i < count; i++) {
      const [x = 5, y = 14] = SLOTS[slot++] ?? [5, 13];
      const name = NAMES[cls]?.[i] ?? `${CLASS_STATS[cls].label} ${i + 1}`;
      const unit = makeUnit(name, cls, "player", x, y, besiegerMods);
      const veteran = role === "attacker" ? opts.roster?.find((r) => r.name === name && r.cls === cls) : undefined;
      if (veteran && veteran.level > 1) {
        unit.level = veteran.level;
        unit.xp = veteran.xp;
        unit.maxHp += (veteran.level - 1) * 4;
        unit.hp = unit.maxHp;
        unit.atk += veteran.level - 1;
      }
      units.push(unit);
    }
  }
  units.push(
    // The garrison (defenders); later castles in the campaign are stronger.
    makeUnit("Captain Morvain", "captain", "enemy", 5, 1, { ...foe, hpMod: foe.hpMod + castleLevel * 3, atkMod: foe.atkMod + (castleLevel >= 3 ? 1 : 0) }),
    makeUnit("Gate Knight", "knight", "enemy", 4, 3, foe),
    makeUnit("Gate Knight", "knight", "enemy", 7, 3, foe),
    makeUnit("Castle Soldier", "soldier", "enemy", 2, 3, foe),
    makeUnit("Castle Soldier", "soldier", "enemy", 5, 3, foe),
    makeUnit("Castle Soldier", "soldier", "enemy", 8, 3, foe),
    makeUnit("Castle Soldier", "soldier", "enemy", 10, 2, foe),
    makeUnit("Tower Archer", "archer", "enemy", 0, 4, { ...foe, hpMod: foe.hpMod - 2, garrison: true }),
    makeUnit("Wall Archer", "archer", "enemy", 3, 4, { ...foe, hpMod: foe.hpMod - 2, garrison: true }),
    makeUnit("Wall Archer", "archer", "enemy", 8, 4, { ...foe, hpMod: foe.hpMod - 2, garrison: true }),
    makeUnit("Tower Archer", "archer", "enemy", 11, 4, { ...foe, hpMod: foe.hpMod - 2, garrison: true }),
  );
  if (castleLevel >= 1) units.push(makeUnit("Castle Soldier", "soldier", "enemy", 1, 2, foe));
  if (castleLevel >= 2) units.push(makeUnit("Wall Archer", "archer", "enemy", 6, 4, { ...foe, hpMod: foe.hpMod - 2, garrison: true }));
  if (castleLevel >= 3) units.push(makeUnit("Gate Knight", "knight", "enemy", 6, 2, foe));
  if (difficulty === "warlord" && role === "attacker") {
    units.push(makeUnit("Keep Guard", "soldier", "enemy", 6, 0, foe));
  }
  const gateMax =
    (role === "defender"
      ? difficulty === "squire" ? 48 : difficulty === "warlord" ? 38 : 44
      : difficulty === "squire" ? 34 : difficulty === "warlord" ? 42 : 36) +
    castleLevel * 4;
  const roll = rng();
  const weather: Weather = roll < 0.6 ? "clear" : roll < 0.8 ? "rain" : "fog";
  // Finite arrow supplies on both sides. The wagon sits on the road behind
  // the company; the castle stores are what wall archers refill from.
  const wagonArrows =
    role === "defender"
      ? difficulty === "squire" ? 30 : difficulty === "warlord" ? 42 : 36
      : difficulty === "squire" ? 42 : difficulty === "warlord" ? 30 : 36;
  const castleArrows =
    role === "defender"
      ? difficulty === "squire" ? 54 : difficulty === "warlord" ? 30 : 42
      : difficulty === "squire" ? 30 : difficulty === "warlord" ? 54 : 42;
  return {
    units,
    gateHp: gateMax,
    gateMax,
    weather,
    wagon: { x: 5, y: 15, hp: 26, maxHp: 26, arrows: wagonArrows, maxArrows: wagonArrows },
    castleArrows,
    castleArrowsMax: castleArrows,
    piles: [],
  };
}

/** Arrows an archer would gain by looting / resupplying from `available`. */
export function ammoGain(unit: Unit, available: number): number {
  if (unit.cls !== "archer" || available <= 0) return 0;
  return Math.max(0, Math.min(unit.maxAmmo - unit.ammo, available));
}

/** Merge newly dropped piles into the ones already on the field. */
export function mergePiles(piles: ArrowPile[], drops: ArrowPile[]): ArrowPile[] {
  if (!drops.length) return piles;
  const next = piles.map((p) => ({ ...p }));
  for (const drop of drops) {
    const existing = next.find((p) => p.x === drop.x && p.y === drop.y);
    if (existing) {
      existing.arrows += drop.arrows;
      if (existing.fromName !== drop.fromName) existing.fromName = "fallen archers";
    } else {
      next.push({ ...drop });
    }
  }
  return next;
}

/** Effective max range from a tile (battlements +1 for archers, fog -1). */
export function effectiveMaxRange(unit: Unit, weather: Weather = "clear", fromX = unit.x, fromY = unit.y): number {
  let max = unit.maxRange;
  if (unit.cls === "archer" && onHighGround(fromX, fromY)) max += 1;
  if (unit.cls === "archer" && weather === "fog") max -= 1;
  return Math.max(unit.minRange, max);
}

export function inRangeFrom(
  unit: Unit,
  fromX: number,
  fromY: number,
  tx: number,
  ty: number,
  weather: Weather = "clear",
): boolean {
  const d = manhattan(fromX, fromY, tx, ty);
  if (unit.cls === "archer" && d === 1) return true; // dagger
  return d >= unit.minRange && d <= effectiveMaxRange(unit, weather, fromX, fromY);
}

/**
 * Line of sight for arrows: walls, towers, standing gate and forest between
 * shooter and target block the shot. A shooter on the battlements can lob
 * over forest and the gate, but not through another wall. Adjacent is clear.
 */
export function hasLineOfSight(
  ax: number,
  ay: number,
  bx: number,
  by: number,
  gateHp: number,
): boolean {
  if (manhattan(ax, ay, bx, by) <= 1) return true;
  const elevated = onHighGround(ax, ay);
  let x = ax;
  let y = ay;
  const dx = Math.abs(bx - ax);
  const dy = Math.abs(by - ay);
  const sx = ax < bx ? 1 : -1;
  const sy = ay < by ? 1 : -1;
  let err = dx - dy;
  for (let guard = 0; guard < 40; guard++) {
    const e2 = 2 * err;
    if (e2 > -dy) { err -= dy; x += sx; }
    if (e2 < dx) { err += dx; y += sy; }
    if (x === bx && y === by) return true;
    const ch = terrainChar(x, y);
    if (dynamicTiles.burning.has(key(x, y))) return false; // smoke
    if (ch === "#" || ch === "T") return false;
    if (ch === "f" && !elevated) return false;
    if (ch === "G" && gateHp > 0 && !elevated) return false;
  }
  return true;
}

function effectiveMov(unit: Unit): number {
  let mov = unit.mov;
  if (unit.shaken) mov -= 1;
  if (isWounded(unit)) mov -= 1;
  if (unit.stamina < 25) mov -= 1; // exhausted
  if (unit.bleeding) mov -= 1;
  return Math.max(1, mov);
}

/**
 * Dijkstra over movement costs. Allies can be passed through but not stopped
 * on; enemies block. Archers walk the battlements and use the tower stairs
 * (the only way between wall and courtyard); nobody climbs the wall from
 * outside. Defenders can sally through their own gate; besiegers must break
 * it. Stepping into an enemy melee unit's zone of control costs +1, as does
 * breaking away from one.
 */
export function reachableTiles(
  unit: Unit,
  units: Unit[],
  gateHp: number,
  /** Extra impassable tiles (e.g. the supply wagon while it stands). */
  blocked?: Set<string>,
): Map<string, number> {
  const occupied = new Map<string, Unit>();
  for (const u of units) if (u.hp > 0) occupied.set(key(u.x, u.y), u);
  const mov = effectiveMov(unit);
  const dist = new Map<string, number>([[key(unit.x, unit.y), 0]]);
  const queue: Array<[number, number, number]> = [[unit.x, unit.y, 0]];

  const enterCost = (x: number, y: number, fromX: number, fromY: number): number | null => {
    const ch = terrainChar(x, y);
    const fromCh = terrainChar(fromX, fromY);
    const destWall = ch === "#" || ch === "T";
    const fromWall = fromCh === "#" || fromCh === "T";
    const ladderHere = dynamicTiles.ladders.has(key(x, y)) || dynamicTiles.ladders.has(key(fromX, fromY));
    const towerBeside = units.some(
      (u) => u.hp > 0 && u.cls === "tower" && u.faction === unit.faction &&
        (manhattan(u.x, u.y, x, y) === 1 || manhattan(u.x, u.y, fromX, fromY) === 1),
    );
    const canClimb = ladderHere || towerBeside;
    if (destWall && unit.cls !== "archer" && !canClimb) return null;
    if (destWall && !fromWall) {
      // Climbing up: via a tower from the courtyard, or a ladder / siege
      // tower from outside.
      if (canClimb && !insideCastle(fromX, fromY)) return 3;
      if (ch !== "T" || !insideCastle(fromX, fromY)) return null;
      return 2;
    }
    if (fromWall && !destWall) {
      // Coming down: tower stairs, or back down the ladder/tower.
      if (canClimb && !insideCastle(x, y)) return 3;
      if (fromCh !== "T" || !insideCastle(x, y)) return null;
      return 2;
    }
    if (destWall && fromWall) return 1; // walk the battlements
    if (ch === "G" && gateHp > 0) {
      // The garrison holds the gatehouse and can sally out; besiegers cannot.
      return unit.faction === "enemy" ? 1 : null;
    }
    const terrain = terrainAt(x, y, gateHp);
    if (terrain.moveCost === null) return null;
    // Heavy armour bogs down in mud.
    if (ch === "m" && unit.armor >= 5) return terrain.moveCost + 1;
    return terrain.moveCost;
  };

  const inEnemyZoC = (x: number, y: number) =>
    units.some(
      (u) =>
        u.hp > 0 &&
        u.faction !== unit.faction &&
        u.cls !== "archer" &&
        manhattan(u.x, u.y, x, y) === 1,
    );

  while (queue.length) {
    queue.sort((a, b) => a[2] - b[2]);
    const [x, y, cost] = queue.shift()!;
    if (cost > (dist.get(key(x, y)) ?? Infinity)) continue;
    for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]] as const) {
      const nx = x + dx;
      const ny = y + dy;
      if (nx < 0 || ny < 0 || nx >= COLS || ny >= ROWS) continue;
      if (blocked?.has(key(nx, ny))) continue;
      const step = enterCost(nx, ny, x, y);
      if (step === null) continue;
      const occupant = occupied.get(key(nx, ny));
      if (occupant && occupant.faction !== unit.faction) continue;
      let next = cost + step;
      // Zone of control: engaging or disengaging from enemy melee is slow.
      if (inEnemyZoC(nx, ny) && !(nx === unit.x && ny === unit.y)) next += 1;
      else if (cost === 0 && inEnemyZoC(x, y)) next += 1;
      if (next > mov) continue;
      if (next < (dist.get(key(nx, ny)) ?? Infinity)) {
        dist.set(key(nx, ny), next);
        queue.push([nx, ny, next]);
      }
    }
  }
  for (const [k] of dist) {
    const occupant = occupied.get(k);
    if (occupant && occupant.id !== unit.id) dist.delete(k);
  }
  return dist;
}

/** Enemy unit ids (plus "gate") the unit could attack from a given tile. */
export function targetsFrom(
  unit: Unit,
  fromX: number,
  fromY: number,
  units: Unit[],
  gateHp: number,
  weather: Weather = "clear",
  wagon?: SupplyWagon | null,
): string[] {
  const targets: string[] = [];
  for (const u of units) {
    if (u.hp <= 0 || u.faction === unit.faction) continue;
    const d = manhattan(fromX, fromY, u.x, u.y);
    if (!inRangeFrom(unit, fromX, fromY, u.x, u.y, weather)) continue;
    if (unit.cls === "archer" && d >= 2) {
      if (unit.ammo <= 0) continue;
      if (!hasLineOfSight(fromX, fromY, u.x, u.y, gateHp)) continue;
    }
    if (unit.cls === "catapult" && unit.ammo <= 0) continue;
    targets.push(u.id);
  }
  if (unit.faction === "player" && gateHp > 0) {
    const nearGate = GATE_TILES.some((g) => manhattan(fromX, fromY, g.x, g.y) === 1);
    const shootGate =
      unit.cls === "archer" &&
      unit.ammo > 0 &&
      GATE_TILES.some(
        (g) =>
          inRangeFrom(unit, fromX, fromY, g.x, g.y, weather) &&
          manhattan(fromX, fromY, g.x, g.y) >= 2 &&
          hasLineOfSight(fromX, fromY, g.x, g.y, gateHp),
      );
    const catapultGate =
      unit.cls === "catapult" && unit.ammo > 0 &&
      GATE_TILES.some((g) => inRangeFrom(unit, fromX, fromY, g.x, g.y, weather));
    if ((unit.cls !== "archer" && unit.cls !== "catapult" && nearGate) || shootGate || catapultGate) targets.push("gate");
  }
  // The besiegers' supply wagon: garrison troops who sally beside it can
  // hack it apart (archers too, with the dagger).
  if (
    unit.faction === "enemy" && wagon && wagon.hp > 0 &&
    manhattan(fromX, fromY, wagon.x, wagon.y) === 1
  ) {
    targets.push("wagon");
  }
  // Destructible wall sections: melee/ram beside them, catapult from afar.
  if (unit.faction === "player") {
    for (let wy = 0; wy < ROWS; wy++) {
      for (let wx = 0; wx < COLS; wx++) {
        const ch = terrainChar(wx, wy);
        if (ch !== "#" && ch !== "T") continue;
        const d = manhattan(fromX, fromY, wx, wy);
        if (unit.cls === "catapult") {
          if (unit.ammo > 0 && d >= unit.minRange && d <= unit.maxRange) targets.push(`wall:${wx},${wy}`);
        } else if (unit.cls !== "archer" && d === 1 && !onBattlements(fromX, fromY)) {
          targets.push(`wall:${wx},${wy}`);
        }
      }
    }
  }
  return targets;
}

/* ---------------- combat forecast & resolution ---------------- */

export const GATE_SIEGE_BONUS = 3;
/** A relief army arrives after this turn — no infinite sniping. */
export const RELIEF_TURN = 35;

/** The gate's own armour, which splinters away as it takes damage. */
export function gateDef(gateHp: number, gateMax: number): number {
  if (gateHp <= gateMax * 0.25) return 1;
  if (gateHp <= gateMax * 0.5) return 2;
  return 3;
}

export interface Forecast {
  /** % chance the attack connects at all. */
  hit: number;
  /** % chance a connecting hit is a critical (of all attacks). */
  crit: number;
  /** % chance a connecting hit is blocked/parried/dodged (of all attacks). */
  block: number;
  /** Expected HP damage, all outcomes averaged. */
  expected: number;
  /** Damage range if it lands cleanly. */
  minDmg: number;
  maxDmg: number;
  weapon: "melee" | "ranged" | "dagger" | "siege" | "fire-arrow";
}

interface AttackContext {
  weather: Weather;
  movedDist: number;
  gateMax: number;
  night?: boolean;
  wind?: Wind;
  /** When defender is null: the structure tile being attacked. */
  targetTile?: { x: number; y: number; kind: "gate" | "wall" };
  /** The supply wagon, when it can be attacked (target id "wagon"). */
  wagon?: SupplyWagon | null;
}

/** Whether a friendly melee unit stands beside `unit` (shield wall). */
export function hasShieldWall(unit: Unit, units: Unit[]): boolean {
  return units.some(
    (u) =>
      u.hp > 0 &&
      u.faction === unit.faction &&
      u.id !== unit.id &&
      u.cls !== "archer" &&
      manhattan(u.x, u.y, unit.x, unit.y) === 1,
  );
}

/** % chance a connecting hit is blocked/parried/dodged. */
function blockChanceFor(
  defender: Unit,
  units: Unit[],
  weapon: Forecast["weapon"],
  flankers: number,
): number {
  let block = CLASS_STATS[defender.cls].block + (defender.trait === "Shield-trained" ? 7 : 0);
  if (weapon === "ranged" && defender.cls === "archer") block -= 3;
  if (defender.braced) block += 18;
  if (hasShieldWall(defender, units) && defender.cls !== "archer") block += 6;
  if (defender.shaken) block -= 8;
  if (isWounded(defender)) block -= 5;
  if (weapon !== "ranged") block -= Math.min(8, flankers * 4);
  return Math.max(0, Math.min(60, block));
}

export interface DerivedStats {
  /** Base % chance to hit before cover, distance, weather etc. Includes
   *  skill modifier, level, and shaken/wounded penalties. */
  skill: number;
  /** % chance a connecting hit is critical (before flanking/braced). */
  crit: number;
  /** % chance a connecting melee hit is blocked/parried/dodged right now. */
  block: number;
  /** Movement points this turn after shaken/wounded penalties. */
  effectiveMov: number;
  terrainName: string;
  /** Armour-equivalent protection from the tile (-1 exposed in a ford). */
  terrainDef: number;
  shieldWall: boolean;
  elevated: boolean;
  wounded: boolean;
}

/** Every known stat of a unit, derived the same way combat uses them —
 *  what the selection panel shows. */
export function derivedStats(unit: Unit, units: Unit[], gateHp: number): DerivedStats {
  const stats = CLASS_STATS[unit.cls];
  const terrain = terrainAt(unit.x, unit.y, gateHp);
  return {
    skill:
      stats.skill +
      unit.skillMod +
      Math.min(6, (unit.level - 1) * 2) -
      (unit.shaken ? 15 : 0) -
      (isWounded(unit) ? 8 : 0) -
      (unit.stamina < 25 ? 8 : unit.stamina < 50 ? 4 : 0) -
      (unit.bleeding ? 5 : 0),
    crit: stats.crit,
    block: blockChanceFor(unit, units, "melee", 0),
    effectiveMov: effectiveMov(unit),
    terrainName: terrain.name,
    terrainDef: terrain.defBonus,
    shieldWall: hasShieldWall(unit, units) && unit.cls !== "archer",
    elevated: onHighGround(unit.x, unit.y),
    wounded: isWounded(unit),
  };
}

function alliesAdjacentTo(unit: Unit, x: number, y: number, units: Unit[], excludeId: string): number {
  return units.filter(
    (u) =>
      u.hp > 0 &&
      u.faction === unit.faction &&
      u.id !== excludeId &&
      manhattan(u.x, u.y, x, y) === 1,
  ).length;
}

export function forecastAttack(
  attacker: Unit,
  defender: Unit | null, // null = the gate
  units: Unit[],
  gateHp: number,
  ctx: AttackContext,
  fromX = attacker.x,
  fromY = attacker.y,
): Forecast {
  const tx = defender ? defender.x : ctx.targetTile?.x ?? GATE_POS.x;
  const ty = defender ? defender.y : ctx.targetTile?.y ?? GATE_POS.y;
  const dist = manhattan(fromX, fromY, tx, ty);
  const stats = CLASS_STATS[attacker.cls];
  const weapon: Forecast["weapon"] = !defender
    ? attacker.cls === "archer"
      ? "fire-arrow"
      : "siege"
    : attacker.cls === "archer"
      ? dist >= 2
        ? "ranged"
        : "dagger"
      : attacker.cls === "catapult"
        ? "ranged"
        : "melee";

  if (!defender) {
    const isWall = ctx.targetTile?.kind === "wall";
    let hit = weapon === "siege" ? (attacker.cls === "catapult" ? 66 : 92) : ctx.weather === "rain" ? 62 : 76;
    if (ctx.night) hit -= 8;
    const raw =
      attacker.cls === "ram"
        ? attacker.atk + 6
        : attacker.cls === "catapult"
          ? attacker.atk + 4
          : weapon === "siege"
            ? attacker.atk + GATE_SIEGE_BONUS
            : 5;
    const mit = (isWall ? 4 : gateDef(gateHp, ctx.gateMax)) + (weapon === "fire-arrow" ? 2 : 0);
    const avg = Math.max(weapon === "siege" ? 1 : 0, raw - mit);
    return {
      hit,
      crit: 12,
      block: 0,
      expected: (hit / 100) * avg * 1.08,
      minDmg: Math.max(0, avg - 2),
      maxDmg: avg + 3,
      weapon,
    };
  }

  let hit = derivedStats(attacker, units, gateHp).skill;
  if (weapon === "dagger") hit -= 8;
  if (ctx.night) hit -= weapon === "ranged" ? 12 : 5;
  if (attacker.stamina < 25) hit -= 8;
  else if (attacker.stamina < 50) hit -= 4;
  if (weapon === "ranged" && attacker.cls === "archer" && ctx.wind) {
    // Wind bends arrows: shooting with it helps, against it hurts.
    const dx = defender.x - fromX;
    const dy = defender.y - fromY;
    const along = ctx.wind === "E" ? dx : ctx.wind === "W" ? -dx : ctx.wind === "S" ? dy : -dy;
    if (along > 0) hit += 4;
    else if (along < 0) hit -= 7;
  }
  // Fatigue / momentum.
  if (weapon === "ranged" && ctx.movedDist > 0) hit -= ctx.movedDist >= 3 ? 12 : 6;
  if (weapon === "melee" && ctx.movedDist >= 3) hit -= 5;
  // Captain's rallying presence.
  if (
    attacker.faction === "enemy" &&
    attacker.cls !== "captain" &&
    units.some((u) => u.cls === "captain" && u.hp > 0 && manhattan(u.x, u.y, fromX, fromY) <= 2)
  ) {
    hit += 5;
  }
  // Flanking vs shooting into a melee.
  const flankers = alliesAdjacentTo(attacker, defender.x, defender.y, units, attacker.id);
  if (weapon === "ranged") {
    if (flankers > 0) hit -= 12; // must not hit your own men
  } else {
    hit += Math.min(8, flankers * 4);
  }
  // Cover and elevation.
  const defCh = terrainChar(defender.x, defender.y);
  const atkElevated = onHighGround(fromX, fromY);
  const defElevated = onBattlements(defender.x, defender.y);
  if (defCh === "f") hit -= weapon === "ranged" ? 14 : 8;
  if (defCh === "v") hit -= weapon === "ranged" ? 12 : 4;
  if (defCh === "F") hit -= weapon === "ranged" ? 8 : 0;
  if (defElevated && !onBattlements(fromX, fromY)) hit -= weapon === "ranged" ? 16 : 18; // parapet / fighting uphill
  if (atkElevated && !defElevated && weapon === "ranged") hit += 6;
  if (defCh === "^" && !atkElevated) hit -= weapon === "ranged" ? 8 : 5; // uphill
  if (defCh === "K") hit -= weapon === "ranged" ? 10 : 5;
  if (defCh === "s" || defCh === "m") hit += 10; // exposed in the ford / mud
  // Range and weather for arrows.
  if (weapon === "ranged") {
    if (dist === 2) hit += 4;
    if (dist === 3) hit -= 2;
    if (dist >= 4) hit -= 10;
    if (ctx.weather === "rain") hit -= 12;
    if (ctx.weather === "fog" && dist >= 3) hit -= 12;
  }
  // Target profile: archers are nimble, plate is a big target.
  if (defender.cls === "archer") hit -= 5;
  if (defender.cls === "knight" || defender.cls === "captain") hit += 4;
  if (defender.cls === "soldier") hit -= 2;
  hit = Math.max(20, Math.min(95, Math.round(hit)));

  // Successful defense: block / parry / dodge.
  const block = blockChanceFor(defender, units, weapon, flankers);

  let crit = stats.crit + (weapon !== "ranged" ? Math.min(4, flankers * 2) : 0);
  if (defender.braced) crit -= 3;
  crit = Math.max(2, crit);

  // Damage if it lands cleanly.
  let atkPower = weapon === "dagger" ? 5 : attacker.cls === "ram" ? 5 : attacker.atk;
  if (weapon === "melee" && ctx.movedDist >= 2) atkPower += ctx.movedDist >= 3 ? 2 : 1; // charge
  if (isWounded(attacker)) atkPower -= 1;
  let mitigation = defender.armor + Math.max(0, terrainAt(defender.x, defender.y, gateHp).defBonus);
  if (defCh === "s" || defCh === "m") mitigation = Math.max(0, mitigation - 1);
  if (weapon === "ranged" && defender.armor >= 5) mitigation += 2; // plate turns arrows
  if (weapon === "dagger" && defender.armor >= 3) mitigation += 1;
  if (defender.braced) mitigation += 1;
  if (
    units.some(
      (u) => u.hp > 0 && u.cls === "tower" && u.faction === defender.faction &&
        manhattan(u.x, u.y, defender.x, defender.y) === 1,
    )
  ) mitigation += 1; // shelter of the siege tower
  const avgClean = Math.max(0, atkPower - mitigation);
  const critAvg = Math.max(1, Math.round((atkPower - Math.floor(mitigation / 2)) * 1.5));
  const expected =
    (hit / 100) *
    (1 - block / 100) *
    ((1 - crit / 100) * Math.max(avgClean, 0.4) + (crit / 100) * critAvg);

  return {
    hit,
    crit: Math.round((hit * crit) / 100),
    block: Math.round((hit * block) / 100),
    expected,
    minDmg: Math.max(0, avgClean - 2),
    maxDmg: avgClean + 3,
    weapon,
  };
}

export type FloatKind =
  | "hurt-enemy"
  | "hurt-player"
  | "good"
  | "gate"
  | "miss"
  | "block"
  | "armor"
  | "crit";

export interface CombatEvent {
  x: number;
  y: number;
  text: string;
  kind: FloatKind;
  log: string;
}

export interface CombatOutcome {
  units: Unit[];
  gateHp: number;
  events: CombatEvent[];
  /** Quivers dropped by archers who fell in this combat, ready to loot. */
  drops: ArrowPile[];
  /** Wagon HP after the combat (null when no wagon was in play). */
  wagonHp: number | null;
  /** Damage dealt to a wall section tile, for the caller to apply. */
  wallDamage: { x: number; y: number; dmg: number } | null;
  /** Tile set alight by fire arrows / fire pots. */
  ignite: { x: number; y: number } | null;
}

/** The human-commanded faction earns XP and levels; set by createGame. */
let xpFaction: Faction = "player";
function gainXp(unit: Unit, amount: number, events: CombatEvent[]) {
  if (unit.faction !== xpFaction || unit.hp <= 0) return;
  unit.xp += amount;
  while (unit.xp >= 80) {
    unit.xp -= 80;
    unit.level += 1;
    unit.maxHp += 4;
    unit.hp = Math.min(unit.maxHp, unit.hp + 8);
    unit.atk += 1;
    unit.armor = Math.min(unit.maxArmor, unit.armor + 1); // field repairs
    unit.armorWear = 0;
    events.push({
      x: unit.x, y: unit.y, text: "LEVEL UP!", kind: "good",
      log: `${unit.name} reaches level ${unit.level}! (+1 ATK, healed, armour patched)`,
    });
  }
}

const MIN_ARMOR: Record<UnitClass, number> = { soldier: 1, knight: 2, archer: 0, captain: 2, medic: 0, ram: 2, catapult: 0, tower: 2, messenger: 0 };

/** Add armour wear; crack the armour (lose 1 protection) when it gives way. */
function wearArmor(unit: Unit, amount: number, events: CombatEvent[]) {
  if (amount <= 0 || unit.hp <= 0) return;
  unit.armorWear += amount;
  while (unit.armorWear >= unit.wearMax) {
    if (unit.armor <= MIN_ARMOR[unit.cls]) {
      unit.armorWear = unit.wearMax - 1;
      break;
    }
    unit.armorWear -= unit.wearMax;
    unit.armor -= 1;
    events.push({
      x: unit.x, y: unit.y, text: "ARMOUR CRACKED", kind: "armor",
      log: `${unit.name}'s armour cracks! Protection down to ${unit.armor}.`,
    });
  }
}

function shakeCheck(units: Unit[], victim: Unit, rng: () => number, events: CombatEvent[]) {
  for (const u of units) {
    if (
      u.hp > 0 &&
      u.faction === victim.faction &&
      u.id !== victim.id &&
      u.cls !== "captain" &&
      !u.shaken &&
      manhattan(u.x, u.y, victim.x, victim.y) === 1 &&
      rng() < 0.4
    ) {
      u.shaken = true;
      u.morale = Math.max(0, u.morale - (u.trait === "Brave" ? 6 : 16));
      events.push({
        x: u.x, y: u.y, text: "SHAKEN", kind: "miss",
        log: `${u.name} is shaken by ${victim.name}'s fall! (morale ${u.morale})`,
      });
    }
  }
}

interface StrikeResult {
  killed: boolean;
  blocked: boolean;
}

/** One strike (attack or counterattack) between two units. Mutates copies. */
function strike(
  units: Unit[],
  attacker: Unit,
  defender: Unit,
  gateHp: number,
  ctx: AttackContext,
  rng: () => number,
  events: CombatEvent[],
  opts: { counter?: boolean; riposte?: boolean } = {},
): StrikeResult {
  const f = forecastAttack(attacker, defender, units, gateHp, ctx);
  let hitChance = f.hit;
  if (opts.counter) hitChance += opts.riposte ? -5 : -12;
  hitChance = Math.max(15, Math.min(95, hitChance));
  const verb = opts.counter ? "counterattacks" : "attacks";
  const hurtKind: FloatKind = defender.faction === "enemy" ? "hurt-enemy" : "hurt-player";

  if ((f.weapon === "ranged" || attacker.cls === "catapult") && attacker.ammo > 0) attacker.ammo -= 1;

  // 1) Does it connect?
  if (rng() * 100 >= hitChance) {
    const missWord =
      f.weapon === "ranged" ? "arrow flies wide" : f.weapon === "dagger" ? "dagger thrust misses" : "blow misses";
    events.push({
      x: defender.x, y: defender.y, text: "MISS", kind: "miss",
      log: `${attacker.name} ${verb} ${defender.name} — ${missWord}! (${hitChance}% to hit)`,
    });
    gainXp(attacker, 3, events);
    // Stray arrow into a melee can find a friend.
    if (f.weapon === "ranged") {
      const friends = units.filter(
        (u) =>
          u.hp > 0 &&
          u.faction === attacker.faction &&
          u.id !== attacker.id &&
          manhattan(u.x, u.y, defender.x, defender.y) === 1,
      );
      const stray = friends[0];
      if (stray && rng() < 0.25) {
        const dmg = Math.max(1, Math.round(attacker.atk / 2) - stray.armor);
        stray.hp -= dmg;
        events.push({
          x: stray.x, y: stray.y, text: `-${dmg} stray!`, kind: stray.faction === "enemy" ? "hurt-enemy" : "hurt-player",
          log: `The stray arrow strikes ${stray.name} for ${dmg}! Shooting into a melee is dangerous.`,
        });
        wearArmor(stray, 1, events);
        if (stray.hp <= 0) {
          events.push({ x: stray.x, y: stray.y, text: "FALLEN", kind: "crit", log: `${stray.name} is killed by friendly fire!` });
          shakeCheck(units, stray, rng, events);
        }
      }
    }
    return { killed: false, blocked: false };
  }

  const isCrit = rng() * 100 < CLASS_STATS[attacker.cls].crit + (f.weapon !== "ranged" ? 2 : 0);

  // 2) Successful defense?
  const blockChance = Math.round((f.block / Math.max(1, f.hit)) * 100) * (isCrit ? 0.5 : 1);
  if (rng() * 100 < blockChance) {
    const word =
      defender.cls === "archer" ? "DODGED" : defender.braced ? "BLOCKED" : rng() < 0.5 ? "BLOCKED" : "PARRIED";
    events.push({
      x: defender.x, y: defender.y, text: word, kind: "block",
      log: `${attacker.name} ${verb} ${defender.name} — ${word.toLowerCase()}! No damage, but the armour takes a dent.`,
    });
    wearArmor(defender, 1, events);
    gainXp(attacker, 5, events);
    gainXp(defender, 5, events);
    return { killed: false, blocked: true };
  }

  // 3) Damage through armour.
  const variance = Math.floor(rng() * 6) - 2; // -2..+3
  let atkPower = f.weapon === "dagger" ? 5 : attacker.cls === "ram" ? 5 : attacker.atk;
  if (f.weapon === "melee" && ctx.movedDist >= 2) atkPower += ctx.movedDist >= 3 ? 2 : 1;
  if (isWounded(attacker)) atkPower -= 1;
  if (opts.counter) atkPower = Math.round(atkPower * 0.75);
  const defCh = terrainChar(defender.x, defender.y);
  let mitigation = defender.armor + Math.max(0, terrainAt(defender.x, defender.y, gateHp).defBonus);
  if (defCh === "s" || defCh === "m") mitigation = Math.max(0, mitigation - 1);
  if (f.weapon === "ranged" && defender.armor >= 5) mitigation += 2;
  if (f.weapon === "dagger" && defender.armor >= 3) mitigation += 1;
  if (defender.braced) mitigation += 1;
  if (isCrit) mitigation = Math.floor(mitigation / 2);

  let dmg = atkPower + variance - mitigation;
  if (isCrit) dmg = Math.round(Math.max(1, dmg) * 1.5);
  if (dmg <= 0) {
    events.push({
      x: defender.x, y: defender.y, text: "ARMOUR HELD", kind: "armor",
      log: `${attacker.name} ${verb} ${defender.name} — the blow glances off the armour! (armour ${defender.armor})`,
    });
    wearArmor(defender, isCrit ? 2 : 1, events);
    gainXp(attacker, 6, events);
    return { killed: false, blocked: false };
  }

  defender.hp -= dmg;
  defender.morale = Math.max(0, defender.morale - (isCrit ? 14 : dmg >= 8 ? 8 : 3));
  if (
    defender.hp > 0 && !defender.bleeding &&
    defender.cls !== "ram" && defender.cls !== "catapult" && defender.cls !== "tower" &&
    (isCrit || dmg >= 9) && rng() < 0.45
  ) {
    defender.bleeding = true;
    events.push({
      x: defender.x, y: defender.y, text: "BLEEDING", kind: "hurt-player",
      log: `${defender.name} is bleeding — they will lose HP each turn until the wound is dressed or treated.`,
    });
  }
  const wear =
    f.weapon === "ranged" && defender.armor >= 5 && !isCrit ? 0 : isCrit ? 2 : 1;
  events.push({
    x: defender.x, y: defender.y,
    text: isCrit ? `CRIT -${dmg}` : `-${dmg}`,
    kind: isCrit ? "crit" : hurtKind,
    log:
      defender.hp <= 0
        ? `${attacker.name} ${verb} ${defender.name}${isCrit ? " with a critical hit" : ""} for ${dmg} — ${defender.name} falls!`
        : `${attacker.name} ${verb} ${defender.name}${isCrit ? " — CRITICAL HIT" : ""} for ${dmg}. (${defender.name}: ${defender.hp} HP, armour ${defender.armor})`,
  });
  wearArmor(defender, wear, events);

  if (defender.hp <= 0) {
    gainXp(attacker, 45, events);
    shakeCheck(units, defender, rng, events);
    return { killed: true, blocked: false };
  }
  gainXp(attacker, isCrit ? 16 : 10, events);
  if (isCrit && !defender.shaken && defender.cls !== "captain" && rng() < 0.3) {
    defender.shaken = true;
    events.push({
      x: defender.x, y: defender.y, text: "SHAKEN", kind: "miss",
      log: `${defender.name} reels from the critical wound, shaken!`,
    });
  }
  return { killed: false, blocked: false };
}

/**
 * Resolve a full attack: strike, possible counterattack/riposte, morale,
 * armour wear, XP. Target "gate" batters (or shoots fire arrows at) the gate.
 */
export function resolveAttack(
  unitsIn: Unit[],
  gateHpIn: number,
  attackerId: string,
  targetId: string,
  ctx: AttackContext & { rng?: () => number },
): CombatOutcome {
  const rng = ctx.rng ?? Math.random;
  const units = unitsIn.map((u) => ({ ...u }));
  const events: CombatEvent[] = [];
  let gateHp = gateHpIn;
  let wagonHp: number | null = ctx.wagon ? ctx.wagon.hp : null;
  let wallDamage: CombatOutcome["wallDamage"] = null;
  let ignite: CombatOutcome["ignite"] = null;
  const aliveAtStart = new Set(units.filter((u) => u.hp > 0).map((u) => u.id));
  /** Strip the dead, and drop any arrows left in a fallen archer's quiver. */
  const finish = (): CombatOutcome => {
    const drops: ArrowPile[] = units
      .filter((u) => u.hp <= 0 && aliveAtStart.has(u.id) && u.cls === "archer" && u.ammo > 0)
      .map((u) => ({
        id: `pile-${u.x}-${u.y}`,
        x: u.x,
        y: u.y,
        arrows: u.ammo,
        fromName: u.name,
        faction: u.faction,
      }));
    for (const drop of drops) {
      events.push({
        x: drop.x, y: drop.y, text: `${drop.arrows} arrows`, kind: "good",
        log: `${drop.fromName}'s quiver spills ${drop.arrows} arrows where they fell — an archer beside the spot can loot them.`,
      });
    }
    return { units: units.filter((u) => u.hp > 0), gateHp, events, drops, wagonHp, wallDamage, ignite };
  };
  const attacker = units.find((u) => u.id === attackerId);
  if (!attacker || attacker.hp <= 0) return finish();

  if (targetId.startsWith("wall:")) {
    const [wx = 0, wy = 0] = targetId.slice(5).split(",").map(Number);
    const f = forecastAttack(attacker, null, units, gateHp, {
      ...ctx,
      targetTile: { x: wx, y: wy, kind: "wall" },
    });
    if (attacker.cls === "catapult" && attacker.ammo > 0) attacker.ammo -= 1;
    if (rng() * 100 >= f.hit) {
      events.push({
        x: wx, y: wy, text: "MISS", kind: "miss",
        log: attacker.cls === "catapult"
          ? `${attacker.name}'s shot sails past the wall section!`
          : `${attacker.name} strikes at the wall and the blow glances off the stone!`,
      });
      gainXp(attacker, 3, events);
      return finish();
    }
    const isCrit = rng() * 100 < 12;
    const variance = Math.floor(rng() * 6) - 2;
    const raw =
      attacker.cls === "ram" ? attacker.atk + 6 + variance
      : attacker.cls === "catapult" ? attacker.atk + 4 + variance
      : attacker.atk + GATE_SIEGE_BONUS + variance;
    let dmg = Math.max(1, raw - (isCrit ? 2 : 4));
    if (isCrit) dmg = Math.round(dmg * 1.5);
    wallDamage = { x: wx, y: wy, dmg };
    if (attacker.cls === "catapult" && attacker.fireShot && ctx.weather !== "rain") {
      ignite = { x: wx, y: wy };
    }
    events.push({
      x: wx, y: wy, text: isCrit ? `CRIT -${dmg}` : `-${dmg}`, kind: "gate",
      log: `${attacker.name} batters the wall section for ${dmg}${isCrit ? " — stone cracks and splinters!" : "."}`,
    });
    gainXp(attacker, 10, events);
    return finish();
  }

  if (targetId === "gate") {
    const f = forecastAttack(attacker, null, units, gateHp, ctx);
    if (f.weapon === "fire-arrow" && attacker.ammo > 0) attacker.ammo -= 1;
    if (rng() * 100 >= f.hit) {
      events.push({
        x: GATE_POS.x, y: GATE_POS.y, text: "MISS", kind: "miss",
        log:
          f.weapon === "fire-arrow"
            ? `${attacker.name}'s fire arrow sails over the gatehouse!`
            : `${attacker.name} swings at the gate and the blow glances off the iron bands!`,
      });
      gainXp(attacker, 3, events);
      return finish();
    }
    const isCrit = rng() * 100 < 12;
    const variance = Math.floor(rng() * 6) - 2;
    const raw =
      attacker.cls === "ram" ? attacker.atk + 6 + variance
      : attacker.cls === "catapult" ? attacker.atk + 4 + variance
      : f.weapon === "siege" ? attacker.atk + GATE_SIEGE_BONUS + variance : 5 + variance;
    if (f.weapon === "fire-arrow" && ctx.weather === "rain") {
      events.push({
        x: GATE_POS.x, y: GATE_POS.y, text: "RAIN", kind: "miss",
        log: `${attacker.name}'s fire arrow hisses out in the rain — wet timbers will not catch.`,
      });
      return finish();
    }
    if ((f.weapon === "fire-arrow" || (attacker.cls === "catapult" && attacker.fireShot)) && ctx.weather !== "rain" && rng() < 0.6) {
      ignite = { x: GATE_POS.x, y: GATE_POS.y };
    }
    const mit = gateDef(gateHp, ctx.gateMax) + (f.weapon === "fire-arrow" ? 2 : 0);
    let dmg = Math.max(f.weapon === "siege" ? 1 : 0, raw - (isCrit ? Math.floor(mit / 2) : mit));
    if (isCrit) dmg = Math.round(dmg * 1.5);
    gateHp = Math.max(0, gateHp - dmg);
    events.push({
      x: GATE_POS.x, y: GATE_POS.y,
      text: dmg > 0 ? (isCrit ? `CRIT -${dmg}` : `-${dmg}`) : "NO EFFECT",
      kind: dmg > 0 ? "gate" : "armor",
      log:
        gateHp <= 0
          ? `${attacker.name} smashes the gate down! The way into the castle is open!`
          : dmg > 0
            ? `${attacker.name} ${f.weapon === "fire-arrow" ? "sets the gate smouldering" : "batters the gate"} for ${dmg}${isCrit ? " (critical — timbers splinter!)" : ""}. Gate: ${gateHp} HP, armour ${gateDef(gateHp, ctx.gateMax)}.`
            : `${attacker.name}'s fire arrow fizzles against the wet timbers.`,
    });
    gainXp(attacker, 10, events);
    return finish();
  }

  if (targetId === "wagon" && ctx.wagon && ctx.wagon.hp > 0) {
    // Axing / torching the besiegers' supply wagon: easy to hit, lightly
    // built, and whatever arrows remain aboard are lost with it.
    const wagon = ctx.wagon;
    if (rng() * 100 >= 92) {
      events.push({
        x: wagon.x, y: wagon.y, text: "MISS", kind: "miss",
        log: `${attacker.name} swings at the supply wagon and splinters only the tailboard!`,
      });
      return finish();
    }
    const isCrit = rng() * 100 < 12;
    const variance = Math.floor(rng() * 6) - 2;
    let dmg = Math.max(1, attacker.atk + 2 + variance - 1);
    if (isCrit) dmg = Math.round(dmg * 1.5);
    wagonHp = Math.max(0, wagon.hp - dmg);
    events.push({
      x: wagon.x, y: wagon.y,
      text: isCrit ? `CRIT -${dmg}` : `-${dmg}`,
      kind: "gate",
      log:
        wagonHp <= 0
          ? `${attacker.name} wrecks the supply wagon! ${wagon.arrows > 0 ? `The ${wagon.arrows} arrows aboard are lost.` : "It was already empty."}`
          : `${attacker.name} hacks at the supply wagon for ${dmg}. Wagon: ${wagonHp} HP, ${wagon.arrows} arrows aboard.`,
    });
    gainXp(attacker, 10, events);
    return finish();
  }

  const defender = units.find((u) => u.id === targetId);
  if (!defender || defender.hp <= 0) return finish();

  const result = strike(units, attacker, defender, gateHp, ctx, rng, events);
  if (attacker.cls === "catapult") {
    // Splash: stone shards / fire pots wound everyone beside the impact.
    for (const bystander of units.filter(
      (u) => u.hp > 0 && u.id !== defender.id && manhattan(u.x, u.y, defender.x, defender.y) === 1,
    )) {
      const splash = Math.max(1, Math.round(attacker.atk / 2) - bystander.armor);
      bystander.hp -= splash;
      bystander.morale = Math.max(0, bystander.morale - 8);
      events.push({
        x: bystander.x, y: bystander.y, text: `-${splash} splash`, kind: bystander.faction === "enemy" ? "hurt-enemy" : "hurt-player",
        log: `Splash from the catapult shot wounds ${bystander.name} for ${splash}!`,
      });
      if (bystander.hp <= 0) shakeCheck(units, bystander, rng, events);
    }
    if (attacker.fireShot && ctx.weather !== "rain" && FLAMMABLE.has(terrainChar(defender.x, defender.y))) {
      ignite = { x: defender.x, y: defender.y };
    }
  }
  if (
    attacker.cls === "archer" && ctx.weather !== "rain" &&
    FLAMMABLE.has(terrainChar(defender.x, defender.y)) && rng() < 0.18
  ) {
    // A stray fire arrow / burning pitch can set cover alight.
    ignite = { x: defender.x, y: defender.y };
  }

  // Counterattack: a surviving melee defender in reach strikes back; a
  // successful block becomes a riposte. Archers shot at from range cannot
  // reply, and nobody counters an arrow.
  const dist = manhattan(attacker.x, attacker.y, defender.x, defender.y);
  const attackerWeapon = forecastAttack(attacker, defender, units, gateHp, ctx).weapon;
  if (
    !result.killed &&
    defender.hp > 0 &&
    attacker.hp > 0 &&
    dist === 1 &&
    attackerWeapon !== "ranged" &&
    !onBattlements(defender.x, defender.y) === !onBattlements(attacker.x, attacker.y)
  ) {
    const counterCtx: AttackContext = { ...ctx, movedDist: 0 };
    strike(units, defender, attacker, gateHp, counterCtx, rng, events, {
      counter: true,
      riposte: result.blocked,
    });
  }

  return finish();
}

/* ---------------- defender AI ---------------- */

export interface EnemyPlan {
  moveTo: { x: number; y: number } | null;
  targetId: string | null;
  /** Brace behind the shield instead of attacking. */
  brace: boolean;
  /** Archer inside the castle refills arrows from the (finite) stores. */
  resupply: boolean;
  /** Archer loots arrows from a fallen archer's quiver beside its tile. */
  loot: boolean;
  movedDist: number;
  /** Besieger medic: ally to treat after moving (instead of attacking). */
  healTargetId?: string | null;
  /** Besieger foot unit: wall tile to raise a ladder against. */
  ladderTile?: { x: number; y: number } | null;
  /** Besieger archer refills from the supply wagon after moving beside it. */
  wagonResupply?: boolean;
  /** Wounded besieger uses its field dressing instead of attacking. */
  bandage?: boolean;
  /** Catapult: load fire pots for this shot (true) or stone (false). */
  fireShot?: boolean;
}

interface PlanOptions {
  weather: Weather;
  gateMax: number;
  turn: number;
  night?: boolean;
  wind?: Wind;
  /** Arrows left in the castle stores. */
  castleArrows?: number;
  /** Quivers lying on the field, lootable by either side's archers. */
  piles?: ArrowPile[];
  /** The besiegers' supply wagon (blocks its tile; melee can wreck it). */
  wagon?: SupplyWagon | null;
  /** Boiling-oil cauldrons the garrison still holds (besieger caution). */
  oil?: number;
  /** Days of food the besieging company has left (foraging urgency). */
  besiegerFood?: number;
  /** Village/field tiles already foraged bare. */
  lootedTiles?: Set<string>;
}

/** Expected incoming damage if `unit` ends its move on (x, y). */
function exposure(
  unit: Unit,
  x: number,
  y: number,
  units: Unit[],
  gateHp: number,
  opts: PlanOptions,
): number {
  let total = 0;
  const ghost: Unit = { ...unit, x, y };
  for (const foe of units) {
    if (foe.hp <= 0 || foe.faction === unit.faction) continue;
    const d = manhattan(foe.x, foe.y, x, y);
    const reach = foe.cls === "archer" ? effectiveMaxRange(foe, opts.weather) + foe.mov : foe.mov + 1;
    if (d > reach) continue;
    if (foe.cls === "archer" && foe.ammo <= 0) continue;
    // Can they actually get a shot/blow in next turn? Approximate with a
    // forecast from their current tile if in range, else discounted.
    const inNow = inRangeFrom(foe, foe.x, foe.y, x, y, opts.weather) &&
      (foe.cls !== "archer" || d < 2 || hasLineOfSight(foe.x, foe.y, x, y, gateHp));
    const f = forecastAttack(foe, ghost, units, gateHp, { weather: opts.weather, movedDist: inNow ? 0 : 2, gateMax: opts.gateMax, night: opts.night, wind: opts.wind });
    total += f.expected * (inNow ? 1 : 0.45);
  }
  return total;
}

/**
 * Defender AI for one unit. Nobody sits still as a target:
 *  - Wall archers walk the battlements for a clear shot, keep their distance
 *    from melee troops, and fall back inside to resupply / when wounded.
 *    The castle stores are finite: once they run dry, archers loot fallen
 *    quivers (friend or foe) or come down and fight with the dagger.
 *  - Sallying melee troops who reach the besiegers' supply wagon will hack
 *    it apart if nothing more urgent is in reach.
 *  - Courtyard troops sally out through the gate to staging posts, then
 *    engage — hunting archers and wounded besiegers, relieving the gate,
 *    and retreating to cover when badly hurt.
 *  - The captain holds the keep, engages intruders, and braces on the keep
 *    tile when wounded.
 */
export function planEnemyAction(
  unit: Unit,
  units: Unit[],
  gateHp: number,
  opts: PlanOptions,
): EnemyPlan {
  const players = units.filter((u) => u.faction === "player" && u.hp > 0);
  const idle: EnemyPlan = { moveTo: null, targetId: null, brace: false, resupply: false, loot: false, movedDist: 0 };
  if (!players.length) return idle;

  const ctx = (movedDist: number): AttackContext => ({ weather: opts.weather, movedDist, gateMax: opts.gateMax, night: opts.night, wind: opts.wind });
  if (unit.cls === "messenger") {
    // Ride south off the field to summon the relief army.
    const tiles0 = reachableTiles(unit, units, gateHp, opts.wagon && opts.wagon.hp > 0 ? new Set([key(opts.wagon.x, opts.wagon.y)]) : undefined);
    let bestTile = { x: unit.x, y: unit.y };
    for (const k of tiles0.keys()) {
      const [x = 0, y = 0] = k.split(",").map(Number);
      if (y > bestTile.y || (y === bestTile.y && Math.abs(x - 5) < Math.abs(bestTile.x - 5))) bestTile = { x, y };
    }
    return { ...idle, moveTo: bestTile.x !== unit.x || bestTile.y !== unit.y ? bestTile : null, movedDist: tiles0.get(key(bestTile.x, bestTile.y)) ?? 0 };
  }
  if (unit.morale <= 18 && unit.cls !== "captain") {
    // Broken morale: rout toward the keep (or surrender is handled by caller).
    const tiles0 = reachableTiles(unit, units, gateHp, opts.wagon && opts.wagon.hp > 0 ? new Set([key(opts.wagon.x, opts.wagon.y)]) : undefined);
    let bestTile = { x: unit.x, y: unit.y };
    let bestScore = -Infinity;
    for (const k of tiles0.keys()) {
      const [x = 0, y = 0] = k.split(",").map(Number);
      const score = -manhattan(x, y, KEEP_POS.x, KEEP_POS.y) * 3 + Math.min(...players.map((pl) => manhattan(x, y, pl.x, pl.y))) * 2;
      if (score > bestScore) { bestScore = score; bestTile = { x, y }; }
    }
    return { ...idle, moveTo: bestTile.x !== unit.x || bestTile.y !== unit.y ? bestTile : null, brace: true, movedDist: tiles0.get(key(bestTile.x, bestTile.y)) ?? 0 };
  }
  const breached = gateHp <= 0 || players.some((p) => insideCastle(p.x, p.y));
  const alerted =
    breached ||
    gateHp < opts.gateMax ||
    players.some((p) => p.y <= 10) ||
    units.some((u) => u.faction === "enemy" && u.hp < u.maxHp);
  const woundedBadly = unit.hp <= unit.maxHp * 0.32;
  const wagon = opts.wagon && opts.wagon.hp > 0 ? opts.wagon : null;
  const tiles = reachableTiles(
    unit,
    units,
    gateHp,
    wagon ? new Set([key(wagon.x, wagon.y)]) : undefined,
  );

  const targetScore = (fromX: number, fromY: number, movedDist: number): { target: Unit; score: number } | null => {
    const ids = targetsFrom(unit, fromX, fromY, units, gateHp, opts.weather);
    let best: { target: Unit; score: number } | null = null;
    for (const id of ids) {
      const target = units.find((u) => u.id === id);
      if (!target) continue;
      const ghost: Unit = { ...unit, x: fromX, y: fromY };
      const f = forecastAttack(ghost, target, units, gateHp, ctx(movedDist), fromX, fromY);
      let score = f.expected * 2.2;
      if (f.expected >= target.hp * 0.8) score += 26; // likely kill
      if (target.cls === "archer") score += 6; // silence the bows
      if (isWounded(target)) score += 5;
      if (GATE_TILES.some((g) => manhattan(target.x, target.y, g.x, g.y) === 1)) score += 7; // gate attackers first
      if (insideCastle(target.x, target.y)) score += 10; // intruders!
      // Counterattack risk.
      if (manhattan(fromX, fromY, target.x, target.y) === 1 && target.cls !== "archer") {
        const back = forecastAttack(target, ghost, units, gateHp, ctx(0));
        score -= back.expected * 1.1;
      }
      if (!best || score > best.score) best = { target, score };
    }
    return best;
  };

  /* --- Archers: battlements, fallback, resupply, looting --- */
  if (unit.cls === "archer") {
    const inside = insideCastle(unit.x, unit.y);
    const lowAmmo = unit.ammo <= 2;
    const stores = opts.castleArrows ?? 0;
    const piles = (opts.piles ?? []).filter((pile) => pile.arrows > 0);
    // Inside and safe: refill from the castle stores, then climb back up.
    // The stores are finite — when they are dry there is no refill.
    if (inside && lowAmmo && stores > 0 && !players.some((p) => insideCastle(p.x, p.y))) {
      return { ...idle, resupply: true };
    }
    const wantsFallback =
      (woundedBadly || (lowAmmo && stores > 0)) && !players.some((p) => insideCastle(p.x, p.y));
    let best: { x: number; y: number; cost: number; target: Unit | null; score: number; loot: boolean } | null = null;
    for (const [k, cost] of tiles) {
      const [x = 0, y = 0] = k.split(",").map(Number);
      const ghost: Unit = { ...unit, x, y };
      const shot = targetScore(x, y, cost);
      const cover = terrainAt(x, y, gateHp).defBonus;
      const nearestFoe = Math.min(...players.map((p) => manhattan(x, y, p.x, p.y)));
      // Looting: a fallen archer's quiver on or beside this tile. Worth a
      // turn when arrows are short — vital once the castle stores are dry.
      const pileArrowsNear = piles
        .filter((pile) => manhattan(x, y, pile.x, pile.y) <= 1)
        .reduce((sum, pile) => sum + pile.arrows, 0);
      const gain = ammoGain(unit, pileArrowsNear);
      const lootValue =
        gain >= 2 && unit.ammo <= 4
          ? gain * (stores > 0 ? 1.8 : 3) + (unit.ammo === 0 ? 14 : 0)
          : 0;
      const willLoot = lootValue > 0 && (!shot || shot.score <= 26);
      const actionScore = willLoot ? lootValue : shot ? shot.score : 0;
      let score = actionScore + cover * 2 - cost * 0.7;
      score -= exposure(ghost, x, y, units, gateHp, opts) * (woundedBadly ? 1.6 : 0.8);
      if (nearestFoe <= 1 && !willLoot) score -= 18; // melee in the face: get away
      if (wantsFallback && !willLoot) {
        // Head for the tower stairs / gatehouse and inside; only linger
        // for a shot that is likely to kill.
        score += insideCastle(x, y) ? 34 : -Math.min(manhattan(x, y, 0, 3), manhattan(x, y, 11, 3), manhattan(x, y, 5, 3)) * 3.5;
        if (shot && !insideCastle(x, y)) score -= shot.score > 30 ? 4 : 26;
      } else if (!shot && !willLoot) {
        if (unit.ammo <= 4 && piles.length) {
          // Short on arrows with quivers on the field: head for the nearest.
          score -= Math.min(...piles.map((pile) => manhattan(x, y, pile.x, pile.y))) * 2.2;
        } else if (unit.ammo === 0) {
          // No arrows and nothing to loot: come down and fight with the dagger.
          score -= nearestFoe * 2;
          if (insideCastle(x, y)) score += 10;
        } else {
          // No shot: walk the wall toward the action / climb back up.
          const nearestPlayerX = players.reduce((a, p) => (Math.abs(p.x - x) < Math.abs(a - x) ? p.x : a), players[0]!.x);
          score -= Math.abs(x - nearestPlayerX) * 1.6;
          if (onBattlements(x, y)) score += 8;
          if (insideCastle(x, y) && !inside) score -= 12;
        }
      }
      if (!best || score > best.score) {
        best = { x, y, cost, target: willLoot ? null : shot?.target ?? null, score, loot: willLoot };
      }
    }
    if (!best) return idle;
    const moved = best.x !== unit.x || best.y !== unit.y;
    return {
      moveTo: moved ? { x: best.x, y: best.y } : null,
      targetId: best.target?.id ?? null,
      brace: !best.target && !best.loot && !moved,
      resupply: false,
      loot: best.loot,
      movedDist: best.cost,
    };
  }

  /* --- Captain: guard the keep, engage intruders --- */
  if (unit.cls === "captain") {
    let best: { x: number; y: number; cost: number; target: Unit | null; score: number } | null = null;
    for (const [k, cost] of tiles) {
      const [x = 0, y = 0] = k.split(",").map(Number);
      if (y > 3) continue; // never abandons the inner courtyard
      const shot = targetScore(x, y, cost);
      let score = (shot ? shot.score : 0) - cost * 0.5;
      score -= manhattan(x, y, KEEP_POS.x, KEEP_POS.y) * (woundedBadly ? 4 : 1.2);
      if (x === KEEP_POS.x && y === KEEP_POS.y) score += woundedBadly ? 16 : 4;
      if (breached && !shot) score -= Math.min(...players.map((p) => manhattan(x, y, p.x, p.y))) * 1.5;
      if (!best || score > best.score) best = { x, y, cost, target: shot?.target ?? null, score };
    }
    if (!best) return idle;
    const moved = best.x !== unit.x || best.y !== unit.y;
    return {
      moveTo: moved ? { x: best.x, y: best.y } : null,
      targetId: best.target?.id ?? null,
      brace: !best.target,
      resupply: false,
      loot: false,
      movedDist: best.cost,
    };
  }

  /* --- Courtyard melee: sally, engage, retreat when hurt --- */
  // Staging posts outside the gate, assigned by unit order.
  const meleeMates = units.filter((u) => u.faction === "enemy" && u.cls !== "archer" && u.cls !== "captain");
  const myIndex = Math.max(0, meleeMates.findIndex((u) => u.id === unit.id));
  const POSTS = [
    { x: 5, y: 5 }, { x: 6, y: 5 }, { x: 4, y: 6 }, { x: 7, y: 6 }, { x: 5, y: 3 },
  ];
  const post = POSTS[myIndex % POSTS.length]!;

  let best: { x: number; y: number; cost: number; target: Unit | null; score: number; brace: boolean } | null = null;
  for (const [k, cost] of tiles) {
    const [x = 0, y = 0] = k.split(",").map(Number);
    const ghost: Unit = { ...unit, x, y };
    const shot = targetScore(x, y, cost);
    const cover = terrainAt(x, y, gateHp).defBonus;
    const threat = exposure(ghost, x, y, units, gateHp, opts);
    let score = -cost * 0.35 + cover * 1.6;
    let brace = false;

    if (woundedBadly && !players.some((p) => insideCastle(p.x, p.y))) {
      // Fall back inside / to cover and brace; only fight for a sure kill.
      score += insideCastle(x, y) ? 26 : -manhattan(x, y, 5, 3) * 2;
      score -= threat * 1.8;
      if (shot && shot.score > 30) score += shot.score;
      brace = !shot || shot.score <= 30;
    } else if (shot) {
      score += shot.score - threat * 0.55;
    } else if (!alerted) {
      // Sally to the staging post and wait there, shields up.
      score -= manhattan(x, y, post.x, post.y) * 3;
      score -= threat * 0.4;
      brace = x === post.x && y === post.y;
    } else {
      // Advance on the most valuable reachable foe (archers/wounded first),
      // but don't charge alone into the whole company.
      const objective = players.reduce((a, p) => {
        const value = (q: Unit) =>
          manhattan(x, y, q.x, q.y) - (q.cls === "archer" ? 1.5 : 0) - (isWounded(q) ? 1 : 0) -
          (insideCastle(q.x, q.y) ? 3 : 0);
        return value(p) < value(a) ? p : a;
      }, players[0]!);
      // Path-aware: inside troops head for the gate first, not through walls.
      const waypoint =
        insideCastle(x, y) && !insideCastle(objective.x, objective.y)
          ? { x: 5, y: 5 }
          : !insideCastle(x, y) && insideCastle(objective.x, objective.y)
            ? { x: 5, y: 3 }
            : objective;
      score -= manhattan(x, y, waypoint.x, waypoint.y) * 3.2;
      if (isGateTile(x, y)) brace = true; // hold the gatehouse
      score -= threat * (unit.hp <= unit.maxHp * 0.55 ? 1.0 : 0.45);
      // Stay within supporting distance of the gate unless chasing intruders.
      if (!insideCastle(objective.x, objective.y)) score -= Math.max(0, y - 11) * 2.5;
      brace = threat > 6 && cost === 0;
    }
    // The besiegers' supply wagon is a tempting target if it is in reach.
    if (wagon && manhattan(x, y, wagon.x, wagon.y) === 1 && !woundedBadly) score += 7;
    if (!best || score > best.score) {
      best = { x, y, cost, target: brace ? null : shot?.target ?? null, score, brace };
    }
  }
  if (!best) return idle;
  const moved = best.x !== unit.x || best.y !== unit.y;
  // Beside the wagon with nothing more urgent to hit: wreck it and burn
  // whatever arrows remain aboard.
  const wreckWagon =
    wagon !== null &&
    manhattan(best.x, best.y, wagon.x, wagon.y) === 1 &&
    (!best.target || best.score < 16);
  return {
    moveTo: moved ? { x: best.x, y: best.y } : null,
    targetId: wreckWagon ? "wagon" : best.target?.id ?? null,
    brace: best.brace && !best.target && !wreckWagon,
    resupply: false,
    loot: false,
    movedDist: best.cost,
  };
}

/* ---------------- besieger AI (when the human defends) ---------------- */

/**
 * Besieger AI for one unit of the company storming the castle:
 *  - The ram rolls for the gate and batters it; the catapult advances into
 *    range and lobs stone at the gate/walls (fire pots at the gate), or
 *    into clustered defenders with splash.
 *  - Foot troops batter the gate, flankers ford the moat and raise ladders
 *    against the wall, then climb and fight for the battlements; once
 *    through a breach they hunt Captain Morvain and the keep.
 *  - Archers advance to bowshot, use hills and woods, loot fallen quivers,
 *    fall back to the supply wagon to refill, and go on overwatch when
 *    they have no shot. The medic follows the assault and treats the
 *    wounded; badly hurt troops fall back, dress wounds, or rout south.
 *  - Hungry besiegers forage the village and wheat fields.
 */
export function planBesiegerAction(
  unit: Unit,
  units: Unit[],
  gateHp: number,
  opts: PlanOptions,
): EnemyPlan {
  const foes = units.filter((u) => u.faction === "enemy" && u.hp > 0);
  const allies = units.filter((u) => u.faction === "player" && u.hp > 0);
  const idle: EnemyPlan = { moveTo: null, targetId: null, brace: false, resupply: false, loot: false, movedDist: 0 };
  if (!foes.length) return idle;

  const ctx = (movedDist: number): AttackContext => ({ weather: opts.weather, movedDist, gateMax: opts.gateMax, night: opts.night, wind: opts.wind });
  const wagon = opts.wagon && opts.wagon.hp > 0 ? opts.wagon : null;
  const tiles = reachableTiles(unit, units, gateHp, wagon ? new Set([key(wagon.x, wagon.y)]) : undefined);
  const woundedBadly = unit.hp <= unit.maxHp * 0.32;
  const breached =
    gateHp <= 0 ||
    allies.some((u) => insideCastle(u.x, u.y) || onBattlements(u.x, u.y)) ||
    dynamicTiles.destroyedWalls.size > 0;
  const captain = foes.find((u) => u.cls === "captain") ?? null;

  // Broken morale: rout south off the field.
  if (unit.morale <= 18 && unit.cls !== "ram" && unit.cls !== "catapult" && unit.cls !== "tower") {
    let bestTile = { x: unit.x, y: unit.y };
    let bestCost = 0;
    for (const [k, cost] of tiles) {
      const [x = 0, y = 0] = k.split(",").map(Number);
      if (y > bestTile.y || (y === bestTile.y && Math.abs(x - 5) < Math.abs(bestTile.x - 5))) {
        bestTile = { x, y };
        bestCost = cost;
      }
    }
    return { ...idle, moveTo: bestTile.x !== unit.x || bestTile.y !== unit.y ? bestTile : null, movedDist: bestCost };
  }

  /** Best attack (unit, gate or wall) available from a tile. */
  const targetScore = (
    fromX: number,
    fromY: number,
    movedDist: number,
  ): { targetId: string; score: number; kill: boolean } | null => {
    const ids = targetsFrom(unit, fromX, fromY, units, gateHp, opts.weather, wagon);
    let best: { targetId: string; score: number; kill: boolean } | null = null;
    const hasUnitTarget = ids.some((id) => id !== "gate" && !id.startsWith("wall:"));
    for (const id of ids) {
      let score: number;
      let kill = false;
      if (id === "gate" || id.startsWith("wall:")) {
        if (unit.cls === "archer" && hasUnitTarget) continue; // shoot people first
        const [wx = 0, wy = 0] = id.startsWith("wall:") ? id.slice(5).split(",").map(Number) : [0, 0];
        const f = forecastAttack(unit, null, units, gateHp, {
          ...ctx(movedDist),
          targetTile: id === "gate" ? undefined : { x: wx, y: wy, kind: "wall" },
        }, fromX, fromY);
        score = f.expected * (id === "gate" ? 2.1 : 1.7);
        if (id === "gate" && unit.cls === "ram") score += 22;
        if (id === "gate" && unit.cls === "archer") score += opts.weather === "rain" ? 0 : 5; // fire arrows
        if (id.startsWith("wall:") && unit.cls === "catapult") score += 3;
        if (gateHp <= 12 && id === "gate") score += 10; // finish the gate
      } else {
        const target = units.find((u) => u.id === id);
        if (!target) continue;
        const ghost: Unit = { ...unit, x: fromX, y: fromY };
        const f = forecastAttack(ghost, target, units, gateHp, ctx(movedDist), fromX, fromY);
        score = f.expected * 2.2;
        kill = f.expected >= target.hp * 0.8;
        if (kill) score += 26;
        if (target.cls === "captain") score += 14; // killing Morvain ends it
        if (target.cls === "messenger") score += 16; // stop the relief summons
        if (target.cls === "archer") score += 6;
        if (isWounded(target)) score += 5;
        if (unit.cls === "catapult") {
          const neighbours = units.filter(
            (u) => u.hp > 0 && u.id !== target.id && manhattan(u.x, u.y, target.x, target.y) === 1,
          ).length;
          score += neighbours * 3; // splash
        }
        if (manhattan(fromX, fromY, target.x, target.y) === 1 && target.cls !== "archer") {
          const back = forecastAttack(target, ghost, units, gateHp, ctx(0));
          score -= back.expected * 1.1;
        }
      }
      if (!best || score > best.score) best = { targetId: id, score, kill };
    }
    return best;
  };

  const forageBonus = (x: number, y: number): number => {
    const food = opts.besiegerFood ?? 8;
    if (food > 3) return 0;
    const ch = terrainChar(x, y);
    if ((ch === "v" || ch === "F") && !(opts.lootedTiles?.has(key(x, y)))) {
      return food <= 1 ? 24 : 13;
    }
    return 0;
  };
  const oilCaution = (x: number, y: number): number => {
    if ((opts.oil ?? 0) <= 0 || unit.cls === "ram" || unit.cls === "tower") return 0;
    const atWallFoot =
      isGateTile(x, y) ||
      [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([dx, dy]) => {
        const ch = terrainChar(x + dx!, y + dy!);
        return ch === "#" || ch === "T" || ch === "G";
      });
    return atWallFoot ? (unit.armor >= 5 ? 2 : 5) : 0;
  };

  /* --- Medic: follow the assault, treat the wounded --- */
  if (unit.cls === "medic") {
    const patient = allies
      .filter((u) => u.id !== unit.id && u.cls !== "ram" && u.cls !== "catapult" && u.cls !== "tower" && (u.hp < u.maxHp || u.bleeding))
      .sort((a, b) => (b.bleeding ? 1 : 0) - (a.bleeding ? 1 : 0) || a.hp / a.maxHp - b.hp / b.maxHp)[0] ?? null;
    let best: { x: number; y: number; cost: number; score: number; heal: boolean } | null = null;
    for (const [k, cost] of tiles) {
      const [x = 0, y = 0] = k.split(",").map(Number);
      const ghost: Unit = { ...unit, x, y };
      let score = -cost * 0.4 + terrainAt(x, y, gateHp).defBonus * 1.5;
      score -= exposure(ghost, x, y, units, gateHp, opts) * 1.2;
      const heal = patient !== null && manhattan(x, y, patient.x, patient.y) === 1;
      if (patient) score += heal ? 40 : -manhattan(x, y, patient.x, patient.y) * 3.2;
      else {
        const nearestAlly = Math.min(...allies.filter((u) => u.id !== unit.id).map((u) => manhattan(x, y, u.x, u.y)), 9);
        score -= Math.abs(nearestAlly - 2) * 2; // stay just behind the line
      }
      if (!best || score > best.score) best = { x, y, cost, score, heal };
    }
    if (!best) return idle;
    const moved = best.x !== unit.x || best.y !== unit.y;
    return {
      ...idle,
      moveTo: moved ? { x: best.x, y: best.y } : null,
      healTargetId: best.heal && patient ? patient.id : null,
      brace: !best.heal,
      movedDist: best.cost,
    };
  }

  /* --- Archers: advance to bowshot, resupply, overwatch --- */
  if (unit.cls === "archer") {
    const piles = (opts.piles ?? []).filter((pile) => pile.arrows > 0);
    let best: { x: number; y: number; cost: number; targetId: string | null; score: number; loot: boolean; resupply: boolean; bandage: boolean } | null = null;
    for (const [k, cost] of tiles) {
      const [x = 0, y = 0] = k.split(",").map(Number);
      const ghost: Unit = { ...unit, x, y };
      const shot = targetScore(x, y, cost);
      const nearestFoe = Math.min(...foes.map((f) => manhattan(x, y, f.x, f.y)));
      const pileArrowsNear = piles
        .filter((pile) => manhattan(x, y, pile.x, pile.y) <= 1)
        .reduce((sum, pile) => sum + pile.arrows, 0);
      const lootGainAmt = ammoGain(unit, pileArrowsNear);
      const lootValue = lootGainAmt >= 2 && unit.ammo <= 4 ? lootGainAmt * 2 + (unit.ammo === 0 ? 14 : 0) : 0;
      const willLoot = lootValue > 0 && (!shot || shot.score <= 26);
      const wagonGainAmt = wagon && manhattan(x, y, wagon.x, wagon.y) === 1 ? ammoGain(unit, wagon.arrows) : 0;
      const willResupply = wagonGainAmt >= 3 && unit.ammo <= 3 && (!shot || !shot.kill);
      const willBandage =
        unit.bandages > 0 && unit.hp <= unit.maxHp * 0.45 && nearestFoe > 2 && (!shot || !shot.kill);
      const actionScore = willLoot ? lootValue : willResupply ? 16 : willBandage ? 12 : shot ? shot.score : 0;
      let score = actionScore + terrainAt(x, y, gateHp).defBonus * 2 - cost * 0.6;
      score -= exposure(ghost, x, y, units, gateHp, opts) * (woundedBadly ? 1.6 : 0.8);
      if (nearestFoe <= 1 && !willLoot) score -= 18;
      if (onHighGround(x, y)) score += 4;
      score += forageBonus(x, y);
      if (!shot && !willLoot && !willResupply && !willBandage) {
        if (unit.ammo <= 3 && wagon && wagon.arrows > 0) {
          score -= manhattan(x, y, wagon.x, wagon.y) * 2.6; // back to the wagon
        } else if (unit.ammo <= 4 && piles.length) {
          score -= Math.min(...piles.map((pile) => manhattan(x, y, pile.x, pile.y))) * 2.2;
        } else if (unit.ammo === 0) {
          score -= nearestFoe * 3.4; // dagger work — close in
        } else {
          // Advance until the wall is in bowshot (range 3), then hold.
          score -= Math.max(0, y - 7) * 2.4;
          score -= Math.abs(x - 5.5) * 0.5;
        }
      }
      if (woundedBadly && !breached) score += Math.max(0, y - 10) * 1.5; // fall back south
      if (insideCastle(x, y) && !breached) score -= 30;
      if (!best || score > best.score) {
        best = {
          x, y, cost,
          targetId: willLoot || willResupply || willBandage ? null : shot?.targetId ?? null,
          score, loot: willLoot, resupply: willResupply, bandage: willBandage,
        };
      }
    }
    if (!best) return idle;
    const moved = best.x !== unit.x || best.y !== unit.y;
    return {
      ...idle,
      moveTo: moved ? { x: best.x, y: best.y } : null,
      targetId: best.targetId,
      brace: !best.targetId && !best.loot && !best.resupply && !best.bandage && unit.ammo > 0 && best.y <= 9,
      loot: best.loot,
      wagonResupply: best.resupply,
      bandage: best.bandage,
      movedDist: best.cost,
    };
  }

  /* --- Catapult: advance into range, batter gate and walls --- */
  if (unit.cls === "catapult") {
    let best: { x: number; y: number; cost: number; targetId: string | null; score: number } | null = null;
    for (const [k, cost] of tiles) {
      const [x = 0, y = 0] = k.split(",").map(Number);
      const shot = unit.ammo > 0 ? targetScore(x, y, cost) : null;
      const distToGate = Math.min(...GATE_TILES.map((g) => manhattan(x, y, g.x, g.y)));
      let score = (shot ? shot.score : 0) - cost * 0.5;
      if (!shot) score -= Math.max(0, distToGate - 6) * 5; // roll into range
      score -= exposure({ ...unit, x, y }, x, y, units, gateHp, opts) * 0.4;
      if (!best || score > best.score) best = { x, y, cost, targetId: shot?.targetId ?? null, score };
    }
    if (!best) return idle;
    const moved = best.x !== unit.x || best.y !== unit.y;
    const targetUnit = best.targetId ? units.find((u) => u.id === best.targetId) : undefined;
    return {
      ...idle,
      moveTo: moved ? { x: best.x, y: best.y } : null,
      targetId: best.targetId,
      brace: !best.targetId,
      fireShot:
        opts.weather !== "rain" &&
        (best.targetId === "gate" ||
          (targetUnit !== undefined && FLAMMABLE.has(terrainChar(targetUnit.x, targetUnit.y)))),
      movedDist: best.cost,
    };
  }

  /* --- Siege tower: roll to the wall and shelter the climbers --- */
  if (unit.cls === "tower") {
    const wallFoot = [
      { x: 1, y: 5 }, { x: 2, y: 5 }, { x: 9, y: 5 }, { x: 10, y: 5 },
      { x: 5, y: 5 }, { x: 6, y: 5 },
    ];
    let best: { x: number; y: number; cost: number; score: number } | null = null;
    for (const [k, cost] of tiles) {
      const [x = 0, y = 0] = k.split(",").map(Number);
      const besideWall = [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([dx, dy]) => {
        const ch = terrainChar(x + dx!, y + dy!);
        return ch === "#" || ch === "T";
      });
      let score = -Math.min(...wallFoot.map((w) => manhattan(x, y, w.x, w.y))) * 4 - cost * 0.4;
      if (besideWall) score += 30;
      if (!best || score > best.score) best = { x, y, cost, score };
    }
    if (!best) return idle;
    const moved = best.x !== unit.x || best.y !== unit.y;
    return { ...idle, moveTo: moved ? { x: best.x, y: best.y } : null, brace: true, movedDist: best.cost };
  }

  /* --- Ram and foot troops: gate, ladders, breach, keep --- */
  const meleeMates = allies.filter((u) => u.cls === "soldier" || u.cls === "knight");
  const myIndex = Math.max(0, meleeMates.findIndex((u) => u.id === unit.id));
  const flanker = unit.cls === "soldier" && myIndex >= 3 && !breached;
  const flankFord = myIndex % 2 === 0 ? { x: 2, y: 5 } : { x: 9, y: 5 };
  const ladderWalls = [...dynamicTiles.ladders].map((k) => {
    const [x = 0, y = 0] = k.split(",").map(Number);
    return { x, y };
  });

  let best: { x: number; y: number; cost: number; targetId: string | null; score: number; ladder: { x: number; y: number } | null; bandage: boolean } | null = null;
  for (const [k, cost] of tiles) {
    const [x = 0, y = 0] = k.split(",").map(Number);
    const ghost: Unit = { ...unit, x, y };
    const shot = targetScore(x, y, cost);
    const nearestFoe = Math.min(...foes.map((f) => manhattan(x, y, f.x, f.y)));
    // A ladder can be raised against an adjacent wall section.
    let ladder: { x: number; y: number } | null = null;
    if (unit.cls === "soldier" && gateHp > 10 && !onBattlements(x, y) && !insideCastle(x, y)) {
      for (const [dx, dy] of [[1, 0], [-1, 0], [0, 1], [0, -1]] as const) {
        const wx = x + dx;
        const wy = y + dy;
        const ch = terrainChar(wx, wy);
        if ((ch === "#" || ch === "T") && !dynamicTiles.ladders.has(key(wx, wy))) {
          ladder = { x: wx, y: wy };
          break;
        }
      }
    }
    const willLadder = ladder !== null && flanker && (!shot || !shot.kill) && ladderWalls.length < 2;
    const willBandage =
      unit.bandages > 0 && unit.hp <= unit.maxHp * 0.4 && nearestFoe > 1 && (!shot || !shot.kill);
    let score = -cost * 0.35 + terrainAt(x, y, gateHp).defBonus * 1.6;
    score += forageBonus(x, y) - oilCaution(x, y);
    if (allies.some((u) => u.id !== unit.id && u.cls !== "archer" && manhattan(u.x, u.y, x, y) === 1)) score += 3;
    const threat = exposure(ghost, x, y, units, gateHp, opts);

    if (woundedBadly && !insideCastle(x, y) && !onBattlements(x, y)) {
      // Fall back south toward the wagon/medic; only fight for a sure kill.
      score += Math.max(0, y - 9) * 2.2 - threat * 1.8;
      if (shot && shot.kill) score += shot.score;
      if (willBandage) score += 14;
    } else if (willLadder) {
      score += 34 - threat * 0.5;
    } else if (shot) {
      score += shot.score - threat * 0.55;
      if (x === KEEP_POS.x && y === KEEP_POS.y) score += 40;
    } else {
      // Advance on the objective: keep/captain once through, the ladder or
      // ford for flankers, otherwise the gate.
      let objective: { x: number; y: number };
      if (breached || insideCastle(x, y) || onBattlements(x, y)) {
        objective = captain ?? KEEP_POS;
      } else if (flanker && ladderWalls.length) {
        objective = ladderWalls.reduce((a, w) => (manhattan(x, y, w.x, w.y) < manhattan(x, y, a.x, a.y) ? w : a), ladderWalls[0]!);
      } else if (flanker) {
        objective = flankFord;
      } else {
        objective = { x: 5, y: 5 };
      }
      score -= manhattan(x, y, objective.x, objective.y) * 3.2;
      if (x === KEEP_POS.x && y === KEEP_POS.y) score += 40;
      if (onBattlements(x, y)) score += 9; // the wall is ours to fight from
      if (insideCastle(x, y)) score += 8;
      score -= threat * (unit.hp <= unit.maxHp * 0.55 ? 1.0 : 0.45);
      if (willBandage) score += 12;
    }
    if (!best || score > best.score) {
      best = {
        x, y, cost,
        targetId: willLadder || willBandage ? null : shot?.targetId ?? null,
        score,
        ladder: willLadder ? ladder : null,
        bandage: willBandage && !willLadder,
      };
    }
  }
  if (!best) return idle;
  const moved = best.x !== unit.x || best.y !== unit.y;
  return {
    ...idle,
    moveTo: moved ? { x: best.x, y: best.y } : null,
    targetId: best.targetId,
    brace: !best.targetId && !best.ladder && !best.bandage && !moved,
    ladderTile: best.ladder,
    bandage: best.bandage,
    movedDist: best.cost,
  };
}

export const DIFFICULTY_LABEL: Record<Difficulty, string> = {
  squire: "Squire",
  knight: "Knight",
  warlord: "Warlord",
};
