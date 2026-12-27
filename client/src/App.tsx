import { useEffect, useMemo, useRef, useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { OneScreen } from "@hatch/space-sdk/client";
import {
  Bandage,
  Flame,
  Map as MapIcon,
  Moon,
  Wheat,
  BookOpen,
  Castle,
  CloudFog,
  CloudRain,
  Crosshair,
  Crown,
  Flag,
  Heart,
  Package,
  RotateCcw,
  ScrollText,
  Shield,
  Skull,
  Sun,
  Swords,
  TreePine,
  Trophy,
  Undo2,
  ZoomIn,
  ZoomOut,
  Waves,
  X,
} from "lucide-react";
import { api } from "./api";
import {
  CASTLES,
  CLASS_STATS,
  COMPANY_BUDGET,
  COMPANY_COST,
  DEFAULT_COMPANY,
  COLS,
  DIFFICULTY_LABEL,
  GATE_SIEGE_BONUS,
  KEEP_POS,
  RELIEF_TURN,
  ROWS,
  WEATHER_LABEL,
  setDynamicTiles,
  ammoGain,
  createGame,
  derivedStats,
  effectiveMaxRange,
  forecastAttack,
  gateDef,
  isGateTile,
  key,
  manhattan,
  mergePiles,
  insideCastle,
  onBattlements,
  planBesiegerAction,
  planEnemyAction,
  reachableTiles,
  resolveAttack,
  targetsFrom,
  terrainAt,
  terrainChar,
  type ArrowPile,
  type Difficulty,
  type FloatKind,
  type Company,
  type Role,
  type RosterEntry,
  type SupplyWagon,
  type Wind,
  type Unit,
  type UnitClass,
  type Weather,
} from "./game";

type Phase = "deploy" | "player" | "enemy" | "won" | "lost";

interface FloatText {
  id: number;
  x: number;
  y: number;
  text: string;
  kind: FloatKind;
}

const DIFFICULTIES: Difficulty[] = ["squire", "knight", "warlord"];

/** Win/lose from the human's side of the walls. Attacking: kill Captain
 *  Morvain or seize the keep; lose if the company is wiped out. Defending:
 *  break the besieging company; lose if Morvain falls, the keep is seized,
 *  or the garrison is wiped out. (Relief and starvation end the game in
 *  the turn flow, not here.) */
function checkEnd(units: Unit[], role: Role): "won" | "lost" | null {
  const besiegers = units.filter((u) => u.faction === "player");
  const garrison = units.filter((u) => u.faction === "enemy" && u.cls !== "messenger");
  const captainAlive = units.some((u) => u.cls === "captain");
  const seizedKeep = besiegers.some((u) => u.x === KEEP_POS.x && u.y === KEEP_POS.y);
  if (role === "defender") {
    if (!captainAlive || seizedKeep || !garrison.length) return "lost";
    if (!besiegers.length) return "won";
    return null;
  }
  if (!besiegers.length) return "lost";
  if (!captainAlive || seizedKeep) return "won";
  return null;
}

/* ---------------- unit sprite ---------------- */

function UnitSprite({ unit }: { unit: Unit }) {
  const fill = unit.faction === "player" ? "#2563eb" : "#b91c1c";
  const trim = unit.cls === "captain" ? "#d4a017" : unit.faction === "player" ? "#bfdbfe" : "#fecaca";
  const cracked = unit.armor < unit.maxArmor;
  return (
    <svg viewBox="0 0 48 48" className="h-full w-full drop-shadow-[0_2px_2px_rgba(0,0,0,0.45)]" aria-hidden="true">
      <path
        d="M24 3 L41 8 V24 C41 35 34 42 24 45 C14 42 7 35 7 24 V8 Z"
        fill={fill}
        stroke={trim}
        strokeWidth={unit.cls === "captain" ? 3 : 2}
      />
      <path d="M24 7 L37 11 V24 C37 32 31 38 24 41 C17 38 11 32 11 24 V11 Z" fill="rgba(255,255,255,0.14)" />
      {unit.cls === "soldier" && (
        <g stroke="#f8fafc" strokeWidth="3" strokeLinecap="round">
          <line x1="17" y1="33" x2="31" y2="15" />
          <line x1="27" y1="13" x2="33" y2="19" />
          <line x1="14" y1="30" x2="20" y2="36" />
        </g>
      )}
      {unit.cls === "knight" && (
        <g>
          <path d="M15 34 V22 a9 9 0 0 1 18 0 V34 Z" fill="#e2e8f0" stroke="#64748b" strokeWidth="1.5" />
          <rect x="21.5" y="20" width="5" height="13" fill="#334155" />
          <path d="M24 8 q7 2 8 9 q-5-3-8-3 q-3 0-8 3 q1-7 8-9Z" fill={trim} />
        </g>
      )}
      {unit.cls === "archer" && (
        <g stroke="#f8fafc" strokeWidth="2.6" strokeLinecap="round" fill="none">
          <path d="M18 12 Q32 24 18 36" />
          <line x1="18" y1="12" x2="18" y2="36" strokeWidth="1.4" />
          <line x1="13" y1="24" x2="33" y2="24" />
          <path d="M29 20 L34 24 L29 28" />
        </g>
      )}
      {unit.cls === "medic" && (
        <g fill="#f8fafc"><rect x="21" y="13" width="6" height="22" rx="1" /><rect x="13" y="21" width="22" height="6" rx="1" /></g>
      )}
      {unit.cls === "ram" && (
        <g><rect x="10" y="20" width="28" height="9" rx="4" fill="#a16207" stroke="#713f12" strokeWidth="2" /><path d="M12 20 L24 10 L36 20" fill="none" stroke="#f8fafc" strokeWidth="3" /><circle cx="16" cy="35" r="4" fill="#334155" /><circle cx="32" cy="35" r="4" fill="#334155" /></g>
      )}
      {unit.cls === "catapult" && (
        <g stroke="#f8fafc" strokeWidth="3" strokeLinecap="round"><line x1="14" y1="36" x2="34" y2="36" /><line x1="18" y1="36" x2="30" y2="14" /><circle cx="33" cy="12" r="5" fill="#f8fafc" stroke="none" /><line x1="18" y1="36" x2="30" y2="30" /></g>
      )}
      {unit.cls === "tower" && (
        <g fill="#e2e8f0" stroke="#64748b" strokeWidth="1.5"><rect x="15" y="16" width="18" height="20" /><rect x="13" y="10" width="5" height="8" /><rect x="21.5" y="10" width="5" height="8" /><rect x="30" y="10" width="5" height="8" /></g>
      )}
      {unit.cls === "messenger" && (
        <g stroke="#f8fafc" strokeWidth="2.6" strokeLinecap="round" fill="none"><path d="M12 30 q8-10 18-8 l6-6" /><circle cx="37" cy="14" r="3" fill="#f8fafc" /><path d="M16 30 l-3 7 M30 29 l3 7" /></g>
      )}
      {unit.cls === "captain" && (
        <g>
          <path d="M14 32 L16 18 L21 26 L24 15 L27 26 L32 18 L34 32 Z" fill="#d4a017" stroke="#92400e" strokeWidth="1.4" />
          <rect x="14" y="32" width="20" height="4" rx="1" fill="#d4a017" stroke="#92400e" strokeWidth="1.2" />
        </g>
      )}
      {cracked && (
        <path
          d="M14 10 L20 18 L16 24 L23 32 L19 40"
          fill="none"
          stroke="rgba(0,0,0,0.65)"
          strokeWidth="1.8"
          strokeLinejoin="round"
        />
      )}
    </svg>
  );
}

/* ---------------- supply wagon & arrow piles ---------------- */

function WagonSprite({ wagon }: { wagon: SupplyWagon }) {
  const wrecked = wagon.hp <= 0;
  return (
    <svg viewBox="0 0 48 48" className="h-full w-full drop-shadow-[0_2px_2px_rgba(0,0,0,0.45)]" aria-hidden="true">
      {/* canvas cover */}
      <path
        d="M8 30 V20 a16 12 0 0 1 32 0 V30 Z"
        fill={wrecked ? "#4b4238" : "#d8c49a"}
        stroke={wrecked ? "#292019" : "#8a6d3b"}
        strokeWidth="2"
      />
      <path d="M16 30 V17 M24 30 V13 M32 30 V17" stroke={wrecked ? "#33291f" : "#b39b66"} strokeWidth="1.6" fill="none" />
      {/* bed */}
      <rect x="6" y="30" width="36" height="5" rx="1" fill={wrecked ? "#3a2f24" : "#7c4a21"} stroke="#4a2c10" strokeWidth="1.4" />
      {/* wheels */}
      <circle cx="14" cy="39" r="5" fill="none" stroke={wrecked ? "#292019" : "#5f3717"} strokeWidth="2.4" />
      <circle cx="34" cy="39" r="5" fill="none" stroke={wrecked ? "#292019" : "#5f3717"} strokeWidth="2.4" />
      <circle cx="14" cy="39" r="1.4" fill="#4a2c10" />
      <circle cx="34" cy="39" r="1.4" fill="#4a2c10" />
      {wrecked && (
        <path d="M12 12 L36 34 M36 12 L12 34" stroke="rgba(0,0,0,0.55)" strokeWidth="2.4" strokeLinecap="round" />
      )}
    </svg>
  );
}

/** A fallen archer's spilled quiver, with the arrows left in it. */
function PileMarker({ pile }: { pile: ArrowPile }) {
  return (
    <div className="absolute bottom-[4%] left-[4%] flex items-center gap-0.5 rounded-full bg-amber-950/85 py-px pl-1 pr-1.5 text-amber-100 shadow ring-1 ring-amber-400/70">
      <svg viewBox="0 0 24 24" className="h-3 w-3" aria-hidden="true">
        <g stroke="currentColor" strokeWidth="2" strokeLinecap="round" fill="none">
          <line x1="5" y1="19" x2="17" y2="7" />
          <path d="M12 6 L18 6 L18 12" />
          <line x1="9" y1="20" x2="20" y2="9" opacity="0.65" />
        </g>
      </svg>
      <span className="text-[10px] font-black leading-none">{pile.arrows}</span>
    </div>
  );
}

/** One cell of the selected unit's full stat grid. Tapping it shows the
 *  full explanation in the panel — nothing hides in a hover tooltip, and
 *  no label or value is ever truncated. */
function StatChip({
  label,
  value,
  sub,
  explain,
  onExplain,
}: {
  label: string;
  value: string;
  sub?: string;
  explain: string;
  onExplain: (text: string) => void;
}) {
  return (
    <button
      type="button"
      aria-label={`${label}: ${value}${sub ? `, ${sub}` : ""}. Tap for explanation.`}
      onClick={() => onExplain(`${label} — ${explain}`)}
      className="min-h-0 rounded-lg bg-[var(--bg)] px-0.5 py-[2px] text-center ring-1 ring-[var(--border)] active:ring-2 active:ring-[var(--accent)]"
    >
      <span className="block break-words text-[9px] font-bold uppercase leading-[10px] tracking-wide text-[var(--dim)]">{label}</span>
      <span className="block break-words text-[12px] font-black leading-[14px]">{value}</span>
      {sub && <span className="block break-words text-[8px] leading-[10px] text-[var(--dim)]">{sub}</span>}
    </button>
  );
}

/* ---------------- terrain styling ---------------- */

function tileStyle(ch: string, x: number, y: number, gateHp: number): React.CSSProperties {
  const checker = (x + y) % 2 === 0;
  switch (ch) {
    case "C":
      return { background: checker ? "#b8ab90" : "#aa9c7d" };
    case "K":
      return { background: "radial-gradient(circle at 50% 40%, #f3d27a, #c99b2f 75%)" };
    case "#":
      return {
        background:
          "repeating-linear-gradient(0deg,#7d838d 0 7px,#6b7078 7px 8px),repeating-linear-gradient(90deg,#828892 0 11px,#6b7078 11px 12px)",
        backgroundColor: "#7d838d",
      };
    case "T":
      return { background: "radial-gradient(circle at 50% 45%, #9aa0a9, #666c75 78%)" };
    case "G":
      return gateHp > 0
        ? {
            background:
              "repeating-linear-gradient(90deg,#7c4a21 0 6px,#5f3717 6px 8px),linear-gradient(#8a5527,#6e421d)",
            backgroundColor: "#7c4a21",
          }
        : { background: checker ? "#a08b62" : "#937f57" };
    case "~":
      return { background: checker ? "#2e6da4" : "#2a6498" };
    case "s":
      return { background: checker ? "#5b93b8" : "#5489ad" };
    case "r":
      return { background: checker ? "#c2a878" : "#b89e6c" };
    case "f":
      return { background: checker ? "#4a7c43" : "#43723c" };
    case "^":
      return { background: checker ? "#a8a06b" : "#9d955f" };
    case "m":
      return { background: checker ? "#6d5a3e" : "#635134" };
    case "v":
      return { background: checker ? "#b08968" : "#a37c5c" };
    case "F":
      return { background: checker ? "#d9b84a" : "#cdae3e" };
    case "R":
      return { background: checker ? "#8d8577" : "#7f7768" };
    default:
      return { background: checker ? "#7fae5f" : "#76a457" };
  }
}

const FLOAT_COLORS: Record<FloatKind, string> = {
  "hurt-enemy": "text-yellow-300",
  "hurt-player": "text-red-400",
  good: "text-green-300",
  gate: "text-orange-300",
  miss: "text-slate-200",
  block: "text-cyan-300",
  armor: "text-amber-300",
  crit: "text-yellow-200",
};

/* ---------------- main app ---------------- */

function loadCampaign(): { castleLevel: number; roster: RosterEntry[] } {
  try {
    const raw = localStorage.getItem("castle-siege-campaign");
    if (raw) return JSON.parse(raw) as { castleLevel: number; roster: RosterEntry[] };
  } catch { /* fresh campaign */ }
  return { castleLevel: 0, roster: [] };
}

export function App() {
  const queryClient = useQueryClient();
  const [campaign, setCampaign] = useState(loadCampaign);
  const [company, setCompany] = useState<Company>(DEFAULT_COMPANY);
  const [initial] = useState(() =>
    createGame("knight", Math.random, { company: DEFAULT_COMPANY, castleLevel: campaign.castleLevel, roster: campaign.roster }),
  );
  const [difficulty, setDifficulty] = useState<Difficulty>("knight");
  const [role, setRole] = useState<Role>("attacker");
  /** Role chosen in the setup dialog; applied when the new game starts. */
  const [setupRole, setSetupRole] = useState<Role>("attacker");
  const [besiegerStarveDays, setBesiegerStarveDays] = useState(0);
  const [units, setUnits] = useState<Unit[]>(initial.units);
  const [gateHp, setGateHp] = useState(initial.gateHp);
  const [gateMax, setGateMax] = useState(initial.gateMax);
  const [weather, setWeather] = useState<Weather>(initial.weather);
  const [turn, setTurn] = useState(1);
  const [phase, setPhase] = useState<Phase>("deploy");
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [inspectGate, setInspectGate] = useState(false);
  const [inspectWagon, setInspectWagon] = useState(false);
  const [piles, setPiles] = useState<ArrowPile[]>(initial.piles);
  const [wagon, setWagon] = useState<SupplyWagon>(initial.wagon);
  const [castleArrows, setCastleArrows] = useState(initial.castleArrows);
  const [castleArrowsMax, setCastleArrowsMax] = useState(initial.castleArrowsMax);
  const [movedFrom, setMovedFrom] = useState<{ x: number; y: number } | null>(null);
  const [movedCost, setMovedCost] = useState(0);
  const [log, setLog] = useState<string[]>([
    `${WEATHER_LABEL[initial.weather]}. Storm the castle — defeat Captain Morvain or seize the keep before the relief army arrives on turn ${RELIEF_TURN}.`,
  ]);
  const [floats, setFloats] = useState<FloatText[]>([]);
  /** Latest event card shown over the board: stays long enough to read,
   *  tap it to dismiss (during the enemy turn that also hurries them on). */
  const [eventToast, setEventToast] = useState<{ id: number; lines: string[] } | null>(null);
  /** Enemy unit currently taking its action, spotlighted on the board. */
  const [actingId, setActingId] = useState<string | null>(null);
  const [showHelp, setShowHelp] = useState(false);
  const [showLog, setShowLog] = useState(false);
  const [showSetup, setShowSetup] = useState(true);
  const [showCampaign, setShowCampaign] = useState(false);
  const [wallHp, setWallHp] = useState<Record<string, number>>({});
  const [burning, setBurning] = useState<Record<string, number>>({});
  const [ladders, setLadders] = useState<Set<string>>(new Set());
  const [oil, setOil] = useState(3);
  const [playerFood, setPlayerFood] = useState(8);
  const [castleFood, setCastleFood] = useState(6);
  const [siegeDay, setSiegeDay] = useState(1);
  const [starveDays, setStarveDays] = useState(0);
  const [wind, setWind] = useState<Wind>("E");
  const [reliefTurn, setReliefTurn] = useState(RELIEF_TURN);
  const [reliefArrived, setReliefArrived] = useState(false);
  const [evacuated, setEvacuated] = useState(0);
  const [looted, setLooted] = useState<Set<string>>(new Set());
  const flagsRef = useRef({ messengerSpawned: false, messengerGone: false, playerReinforced: false, enemyReinforced: false, oilUsedTurn: -1 });
  const wallHpRef = useRef<Record<string, number>>({});
  const burningRef = useRef<Record<string, number>>({});
  const laddersRef = useRef<Set<string>>(new Set());
  // Board camera: scale 1 = whole battlefield fitted to the screen;
  // x/y are pixel offsets from the centred position. Driven by pinch,
  // drag, double-tap, mouse wheel and the zoom buttons.
  const [view, setView] = useState({ scale: 1, x: 0, y: 0 });
  const [viewAnimating, setViewAnimating] = useState(false);
  const viewportRef = useRef<HTMLDivElement | null>(null);
  const boardRef = useRef<HTMLDivElement | null>(null);
  const pointersRef = useRef(new Map<number, { x: number; y: number }>());
  const gestureRef = useRef<{
    mode: "none" | "drag" | "pinch";
    startDist: number;
    startScale: number;
    startMid: { x: number; y: number };
    startView: { scale: number; x: number; y: number };
    last: { x: number; y: number };
    downAt: number;
    downPos: { x: number; y: number };
    moved: boolean;
  }>({ mode: "none", startDist: 0, startScale: 1, startMid: { x: 0, y: 0 }, startView: { scale: 1, x: 0, y: 0 }, last: { x: 0, y: 0 }, downAt: 0, downPos: { x: 0, y: 0 }, moved: false });
  const suppressClickRef = useRef(false);
  const lastTapRef = useRef<{ at: number; x: number; y: number } | null>(null);
  const viewRef = useRef(view);
  viewRef.current = view;
  const [statNote, setStatNote] = useState<string | null>(null);
  const [confirmEnd, setConfirmEnd] = useState(false);
  const [gameId, setGameId] = useState(1);

  const tokenRef = useRef(1);
  const recordedRef = useRef(0);
  const floatIdRef = useRef(1);
  const eventIdRef = useRef(1);
  /** Resolves the current enemy-phase wait early when the event card is tapped. */
  const eventWaitRef = useRef<(() => void) | null>(null);
  /** When the current event card appeared and how long it must stay up
   *  before the next enemy event may replace it. */
  const eventShownRef = useRef<{ at: number; minMs: number } | null>(null);

  const stats = useQuery({ queryKey: ["stats"], queryFn: () => api.getStats({}) });
  const record = useMutation({
    mutationFn: (args: { outcome: "win" | "loss"; difficulty: Difficulty; turns: number; survivors: number }) =>
      api.recordResult(args),
    onSuccess: (data) => queryClient.setQueryData(["stats"], data),
    onError: () => {},
  });

  useEffect(() => setStatNote(null), [selectedId, inspectGate, inspectWagon]);

  /* ---------------- board camera (zoom & pan) ---------------- */

  /** Keep the board covering the viewport where it can, centred where it
   *  is smaller than the viewport, so no edge is ever unreachable. */
  function clampView(v: { scale: number; x: number; y: number }) {
    const scale = Math.min(3.5, Math.max(1, v.scale));
    const vp = viewportRef.current;
    const board = boardRef.current;
    if (!vp || !board) return { scale, x: scale === 1 ? 0 : v.x, y: scale === 1 ? 0 : v.y };
    const maxX = Math.max(0, (board.offsetWidth * scale - vp.clientWidth) / 2);
    const maxY = Math.max(0, (board.offsetHeight * scale - vp.clientHeight) / 2);
    return {
      scale,
      x: Math.min(maxX, Math.max(-maxX, v.x)),
      y: Math.min(maxY, Math.max(-maxY, v.y)),
    };
  }

  /** Zoom to `nextScale`, keeping the board point under (px, py) — client
   *  coordinates — under that same spot on screen. */
  function zoomAt(nextScale: number, px: number, py: number, animate: boolean) {
    const vp = viewportRef.current;
    const cur = viewRef.current;
    if (!vp) return;
    const rect = vp.getBoundingClientRect();
    const cx = px - (rect.left + rect.width / 2);
    const cy = py - (rect.top + rect.height / 2);
    const scale = Math.min(3.5, Math.max(1, nextScale));
    const ratio = scale / cur.scale;
    setViewAnimating(animate);
    setView(clampView({ scale, x: cx - (cx - cur.x) * ratio, y: cy - (cy - cur.y) * ratio }));
  }

  function zoomStep(factor: number) {
    const vp = viewportRef.current;
    if (!vp) return;
    const rect = vp.getBoundingClientRect();
    zoomAt(viewRef.current.scale * factor, rect.left + rect.width / 2, rect.top + rect.height / 2, true);
  }

  function resetView() {
    setViewAnimating(true);
    setView({ scale: 1, x: 0, y: 0 });
  }

  /** When zoomed in, pan just enough that the acting enemy is on screen. */
  function panToUnit(u: { x: number; y: number }) {
    const vp = viewportRef.current;
    const board = boardRef.current;
    if (!vp || !board) return;
    const cur = viewRef.current;
    if (cur.scale <= 1.01) return;
    const cx = ((u.x + 0.5) / COLS - 0.5) * board.offsetWidth * cur.scale;
    const cy = ((u.y + 0.5) / ROWS - 0.5) * board.offsetHeight * cur.scale;
    const marginX = Math.max(0, vp.clientWidth / 2 - 52);
    const marginY = Math.max(0, vp.clientHeight / 2 - 52);
    let nx = cur.x;
    let ny = cur.y;
    if (cur.x + cx > marginX) nx = marginX - cx;
    else if (cur.x + cx < -marginX) nx = -marginX - cx;
    if (cur.y + cy > marginY) ny = marginY - cy;
    else if (cur.y + cy < -marginY) ny = -marginY - cy;
    if (nx !== cur.x || ny !== cur.y) {
      setViewAnimating(true);
      setView(clampView({ scale: cur.scale, x: nx, y: ny }));
    }
  }

  // Mouse-wheel zoom (non-passive so the page itself never scrolls/zooms).
  useEffect(() => {
    const vp = viewportRef.current;
    if (!vp) return;
    const onWheel = (e: WheelEvent) => {
      e.preventDefault();
      zoomAt(viewRef.current.scale * Math.exp(-e.deltaY * 0.0016), e.clientX, e.clientY, false);
    };
    vp.addEventListener("wheel", onWheel, { passive: false });
    return () => vp.removeEventListener("wheel", onWheel);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // Re-clamp after rotation/resize so edges stay reachable.
  useEffect(() => {
    const onResize = () => setView((v) => clampView(v));
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  function onBoardPointerDown(e: React.PointerEvent<HTMLDivElement>) {
    setViewAnimating(false);
    pointersRef.current.set(e.pointerId, { x: e.clientX, y: e.clientY });
    const g = gestureRef.current;
    const pts = [...pointersRef.current.values()];
    if (pts.length === 2) {
      const [a, b] = pts as [{ x: number; y: number }, { x: number; y: number }];
      g.mode = "pinch";
      g.startDist = Math.max(1, Math.hypot(a.x - b.x, a.y - b.y));
      g.startScale = viewRef.current.scale;
      g.startMid = { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 };
      g.startView = { ...viewRef.current };
      g.moved = true;
      suppressClickRef.current = true;
    } else if (pts.length === 1) {
      g.mode = "drag";
      g.last = { x: e.clientX, y: e.clientY };
      g.downAt = performance.now();
      g.downPos = { x: e.clientX, y: e.clientY };
      g.moved = false;
    }
  }

  function onBoardPointerMove(e: React.PointerEvent<HTMLDivElement>) {
    if (!pointersRef.current.has(e.pointerId)) return;
    pointersRef.current.set(e.pointerId, { x: e.clientX, y: e.clientY });
    const g = gestureRef.current;
    const pts = [...pointersRef.current.values()];
    if (g.mode === "pinch" && pts.length >= 2) {
      const [a, b] = pts as [{ x: number; y: number }, { x: number; y: number }];
      const dist = Math.max(1, Math.hypot(a.x - b.x, a.y - b.y));
      const mid = { x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 };
      const vp = viewportRef.current;
      if (!vp) return;
      const rect = vp.getBoundingClientRect();
      const scale = Math.min(3.5, Math.max(1, (g.startScale * dist) / g.startDist));
      const ratio = scale / g.startScale;
      // Board point that started under the fingers' midpoint stays there.
      const startCx = g.startMid.x - (rect.left + rect.width / 2);
      const startCy = g.startMid.y - (rect.top + rect.height / 2);
      const midCx = mid.x - (rect.left + rect.width / 2);
      const midCy = mid.y - (rect.top + rect.height / 2);
      setView(clampView({
        scale,
        x: midCx - (startCx - g.startView.x) * ratio,
        y: midCy - (startCy - g.startView.y) * ratio,
      }));
    } else if (g.mode === "drag" && pts.length === 1) {
      const dx = e.clientX - g.last.x;
      const dy = e.clientY - g.last.y;
      g.last = { x: e.clientX, y: e.clientY };
      if (Math.hypot(e.clientX - g.downPos.x, e.clientY - g.downPos.y) > 7) {
        g.moved = true;
        suppressClickRef.current = true;
      }
      if (g.moved && viewRef.current.scale > 1) {
        setView((v) => clampView({ scale: v.scale, x: v.x + dx, y: v.y + dy }));
      }
    }
  }

  function onBoardPointerEnd(e: React.PointerEvent<HTMLDivElement>) {
    const g = gestureRef.current;
    const wasDrag = g.mode === "drag";
    pointersRef.current.delete(e.pointerId);
    const remaining = [...pointersRef.current.values()];
    if (remaining.length === 1) {
      // Pinch ended with one finger still down: re-anchor the drag so the
      // board does not jump.
      g.mode = "drag";
      g.last = remaining[0]!;
      g.downPos = remaining[0]!;
      g.moved = true;
      return;
    }
    if (remaining.length > 0) return;
    g.mode = "none";
    // Double-tap toggles between fitted and 2×, centred on the tap.
    if (wasDrag && !g.moved && performance.now() - g.downAt < 350) {
      const last = lastTapRef.current;
      const now = performance.now();
      if (last && now - last.at < 320 && Math.hypot(e.clientX - last.x, e.clientY - last.y) < 48) {
        lastTapRef.current = null;
        suppressClickRef.current = true;
        zoomAt(viewRef.current.scale > 1.05 ? 1 : 2, e.clientX, e.clientY, true);
      } else {
        lastTapRef.current = { at: now, x: e.clientX, y: e.clientY };
      }
    }
  }

  /** A drag/pinch must not also tap the tile it ends on. */
  function onBoardClickCapture(e: React.MouseEvent<HTMLDivElement>) {
    if (suppressClickRef.current) {
      suppressClickRef.current = false;
      e.preventDefault();
      e.stopPropagation();
    }
  }
  const selected = units.find((u) => u.id === selectedId) ?? null;
  const playersAlive = units.filter((u) => u.faction === "player");
  /** Faction the human commands this game ("player" besiegers when
   *  attacking, "enemy" garrison when defending); the AI plays the other. */
  const humanFaction = role === "defender" ? "enemy" : "player";
  const aiFaction = role === "defender" ? "player" : "enemy";
  const humanAlive = units.filter((u) => u.faction === humanFaction);
  const aiAlive = units.filter((u) => u.faction === aiFaction);
  const readyCount = humanAlive.filter((u) => !u.acted).length;
  const dayPhase = (turn - 1) % 12 < 7 ? "Day" : (turn - 1) % 12 < 9 ? "Dusk" : "Night";
  const night = dayPhase === "Night";

  function syncDynamic() {
    setDynamicTiles({
      destroyedWalls: new Set(Object.entries(wallHpRef.current).filter(([, hp]) => hp <= 0).map(([k]) => k)),
      burning: new Set(Object.keys(burningRef.current)),
      ladders: laddersRef.current,
    });
  }
  /** Apply wall damage / ignition / dropped quivers from a combat result. */
  function applyExtras(result: ReturnType<typeof resolveAttack>) {
    if (result.drops.length) setPiles((prev) => mergePiles(prev, result.drops));
    if (result.wallDamage) {
      const k = key(result.wallDamage.x, result.wallDamage.y);
      const isTower = terrainChar(result.wallDamage.x, result.wallDamage.y) === "T";
      const before = wallHpRef.current[k] ?? (isTower ? 36 : 28);
      const after = before - result.wallDamage.dmg;
      wallHpRef.current = { ...wallHpRef.current, [k]: after };
      setWallHp(wallHpRef.current);
      if (before > 0 && after <= 0) {
        pushLog([role === "defender" ? `The wall section crumbles into rubble — a breach! Plug it before the besiegers pour through.` : `The wall section crumbles into rubble — a breach! Your troops can climb through.`], false);
        pushFloats([{ x: result.wallDamage.x, y: result.wallDamage.y, text: "BREACH!", kind: "crit" }]);
      } else if (after > 0) {
        pushLog([`Wall section: ${after} HP left.`], false);
      }
      syncDynamic();
    }
    if (result.ignite && weather !== "rain") {
      const k = key(result.ignite.x, result.ignite.y);
      if (!burningRef.current[k]) {
        burningRef.current = { ...burningRef.current, [k]: 3 };
        setBurning(burningRef.current);
        pushLog([`Fire catches! The tile burns — smoke blocks line of sight, and flames can spread.`], false);
        syncDynamic();
      }
    }
  }

  const reachable = useMemo(() => {
    if (!selected || selected.faction !== humanFaction || selected.acted || movedFrom || phase !== "player")
      return new Map<string, number>();
    return reachableTiles(
      selected,
      units,
      gateHp,
      wagon.hp > 0 ? new Set([key(wagon.x, wagon.y)]) : undefined,
    );
  }, [selected, movedFrom, units, gateHp, phase, wagon]);

  const targetIds = useMemo(() => {
    if (!selected || selected.faction !== humanFaction || selected.acted || phase !== "player")
      return new Set<string>();
    return new Set(targetsFrom(selected, selected.x, selected.y, units, gateHp, weather, wagon));
  }, [selected, units, gateHp, phase, weather, wagon, humanFaction]);

  /** Hit-chance forecast for every highlighted target, shown as a badge. */
  const forecasts = useMemo(() => {
    const map = new Map<string, ReturnType<typeof forecastAttack>>();
    if (!selected || selected.faction !== humanFaction || selected.acted || phase !== "player") return map;
    for (const id of targetIds) {
      const isWall = id.startsWith("wall:");
      if (id === "wagon") {
        map.set(id, { hit: 92, crit: 12, block: 0, expected: 8, minDmg: 6, maxDmg: 14, weapon: "melee" });
        continue;
      }
      const defender = id === "gate" || isWall ? null : units.find((u) => u.id === id) ?? null;
      if (id !== "gate" && !isWall && !defender) continue;
      const [wx = 0, wy = 0] = isWall ? id.slice(5).split(",").map(Number) : [0, 0];
      map.set(
        id,
        forecastAttack(selected, defender, units, gateHp, {
          weather, movedDist: movedCost, gateMax, night, wind,
          targetTile: isWall ? { x: wx, y: wy, kind: "wall" } : undefined,
        }),
      );
    }
    return map;
  }, [selected, targetIds, units, gateHp, gateMax, weather, movedCost, phase, night, wind, humanFaction]);

  /** Arrows the selected archer could loot from quivers on/beside its tile. */
  const lootPilesNear =
    selected?.cls === "archer" && selected.faction === humanFaction
      ? piles.filter((pile) => manhattan(selected.x, selected.y, pile.x, pile.y) <= 1)
      : [];
  const lootGain = selected
    ? ammoGain(selected, lootPilesNear.reduce((sum, pile) => sum + pile.arrows, 0))
    : 0;
  /** Arrows the selected archer could take from the supply wagon. */
  const wagonGain =
    selected?.cls === "archer" &&
    selected.faction === "player" &&
    role === "attacker" &&
    wagon.hp > 0 &&
    manhattan(selected.x, selected.y, wagon.x, wagon.y) === 1
      ? ammoGain(selected, wagon.arrows)
      : 0;

  /** Arrows the selected garrison archer could take from the castle stores. */
  const storesGain =
    selected?.cls === "archer" &&
    selected.faction === "enemy" &&
    role === "defender" &&
    insideCastle(selected.x, selected.y)
      ? ammoGain(selected, castleArrows)
      : 0;
  /** Besiegers at the wall foot the selected defender could pour oil on. */
  const oilVictims =
    role === "defender" &&
    selected &&
    selected.faction === "enemy" &&
    selected.cls !== "messenger" &&
    oil > 0 &&
    flagsRef.current.oilUsedTurn !== turn &&
    (onBattlements(selected.x, selected.y) || selected.y === 3)
      ? units.filter(
          (u) =>
            u.faction === "player" &&
            manhattan(u.x, u.y, selected.x, selected.y) <= 2 &&
            (isGateTile(u.x, u.y) ||
              [[1, 0], [-1, 0], [0, 1], [0, -1]].some(([dx, dy]) => {
                const ch = terrainChar(u.x + dx!, u.y + dy!);
                return ch === "#" || ch === "T" || ch === "G";
              })),
        )
      : [];
  const canSendMessenger =
    role === "defender" && phase === "player" && !flagsRef.current.messengerSpawned;

  /** Record battle-report lines and raise them as an event card the
   *  player has time to read. Minor asides (wall HP, fire catching) pass
   *  `toast: false` so they don't replace the main result card. */
  function pushLog(lines: string[], toast = true) {
    if (!lines.length) return;
    setLog((prev) => [...lines.slice().reverse(), ...prev].slice(0, 40));
    if (toast) {
      const chars = lines.join(" ").length;
      eventShownRef.current = {
        at: Date.now(),
        minMs: Math.min(5500, Math.max(2200, 1800 + chars * 16)),
      };
      setEventToast({ id: eventIdRef.current++, lines });
    }
  }

  /** Tap on the event card: close it, and hurry the enemy turn along. */
  function dismissEvent() {
    setEventToast(null);
    eventShownRef.current = null;
    const finish = eventWaitRef.current;
    eventWaitRef.current = null;
    finish?.();
  }

  /** Enemy-phase pacing wait that a tap on the event card can skip. The
   *  wait also stretches so the current event card always gets its full
   *  reading time before the next enemy event replaces it. */
  function waitEvent(ms: number): Promise<void> {
    const shown = eventShownRef.current;
    const remaining = shown ? shown.at + shown.minMs - Date.now() : 0;
    const effective = Math.max(ms, remaining);
    return new Promise((resolve) => {
      let finish: () => void = () => {};
      const timer = setTimeout(() => {
        if (eventWaitRef.current === finish) eventWaitRef.current = null;
        resolve();
      }, effective);
      finish = () => {
        clearTimeout(timer);
        resolve();
      };
      eventWaitRef.current = finish;
    });
  }

  // Event cards linger in proportion to their length (about 4–9 seconds)
  // unless tapped away or replaced by the next event.
  useEffect(() => {
    if (!eventToast) return;
    const chars = eventToast.lines.join(" ").length;
    const ms = Math.min(9000, Math.max(4200, 3000 + chars * 38));
    const id = eventToast.id;
    const timer = setTimeout(
      () => setEventToast((cur) => (cur?.id === id ? null : cur)),
      ms,
    );
    return () => clearTimeout(timer);
  }, [eventToast]);

  function pushFloats(items: Array<Omit<FloatText, "id">>) {
    if (!items.length) return;
    const withIds = items.map((f) => ({ ...f, id: floatIdRef.current++ }));
    setFloats((prev) => [...prev, ...withIds]);
    const ids = new Set(withIds.map((f) => f.id));
    setTimeout(
      () => setFloats((prev) => prev.filter((f) => !ids.has(f.id))),
      2450 + items.length * 120,
    );
  }

  function newGame(diff: Difficulty, comp: Company = company, castleLevel = campaign.castleLevel, roster = campaign.roster, nextRole: Role = role) {
    tokenRef.current += 1;
    const setup = createGame(diff, Math.random, { company: comp, castleLevel, roster, role: nextRole });
    setRole(nextRole);
    setSetupRole(nextRole);
    setDifficulty(diff);
    setCompany(comp);
    setUnits(setup.units);
    setGateHp(setup.gateHp);
    setGateMax(setup.gateMax);
    setWeather(setup.weather);
    setWind((["N", "E", "S", "W"] as Wind[])[Math.floor(Math.random() * 4)]!);
    setTurn(1);
    setPhase("deploy");
    setSelectedId(null);
    setInspectGate(false);
    setInspectWagon(false);
    setPiles(setup.piles);
    setWagon(setup.wagon);
    setCastleArrows(setup.castleArrows);
    setCastleArrowsMax(setup.castleArrowsMax);
    setMovedFrom(null);
    setMovedCost(0);
    setConfirmEnd(false);
    setView({ scale: 1, x: 0, y: 0 });
    setFloats([]);
    setEventToast(null);
    setActingId(null);
    eventWaitRef.current = null;
    eventShownRef.current = null;
    setWallHp({}); wallHpRef.current = {};
    setBurning({}); burningRef.current = {};
    setLadders(new Set()); laddersRef.current = new Set();
    setOil(3);
    // The side the human plays holds the deeper stores.
    setPlayerFood(nextRole === "defender" ? 6 : 8);
    setCastleFood(nextRole === "defender" ? 8 : 6);
    setSiegeDay(1);
    setStarveDays(0);
    setBesiegerStarveDays(0);
    setReliefTurn(RELIEF_TURN);
    setReliefArrived(false);
    setEvacuated(0);
    setLooted(new Set());
    flagsRef.current = { messengerSpawned: false, messengerGone: false, playerReinforced: false, enemyReinforced: false, oilUsedTurn: -1 };
    syncDynamic();
    setGameId((g) => g + 1);
    setLog([
      nextRole === "defender"
        ? `${WEATHER_LABEL[setup.weather]}. Deployment: tap one of your red garrison, then a courtyard tile (archers may also take the battlements) to reposition. Tap Begin the Defence when ready. Holding ${CASTLES[castleLevel]} (${DIFFICULTY_LABEL[diff]}) — keep Captain Morvain and the keep safe until the relief army arrives on turn ${RELIEF_TURN}, or break the besiegers first.`
        : `${WEATHER_LABEL[setup.weather]}. Deployment: tap one of your units, then a tile in the rear rows (bottom three) to reposition. Tap Begin Assault when ready. Besieging ${CASTLES[castleLevel]} (${DIFFICULTY_LABEL[diff]}).`,
    ]);
  }

  function saveCampaign(castleLevel: number, survivors: Unit[]) {
    const roster: RosterEntry[] = survivors
      .filter((u) => u.cls !== "ram" && u.cls !== "catapult" && u.cls !== "tower")
      .map((u) => ({ name: u.name, cls: u.cls, level: u.level, xp: u.xp }));
    const next = { castleLevel, roster };
    setCampaign(next);
    try { localStorage.setItem("castle-siege-campaign", JSON.stringify(next)); } catch { /* ignore */ }
  }

  // Record the result once per finished game.
  useEffect(() => {
    if ((phase === "won" || phase === "lost") && recordedRef.current !== gameId) {
      recordedRef.current = gameId;
      record.mutate({
        outcome: phase === "won" ? "win" : "loss",
        difficulty,
        turns: turn,
        survivors: humanAlive.length + (role === "attacker" ? evacuated : 0),
      });
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [phase, gameId]);

  function finishActivation(unitId: string, current: Unit[], brace: boolean) {
    setUnits(
      current.map((u) =>
        u.id === unitId
          ? { ...u, acted: true, braced: brace, overwatch: brace && u.cls === "archer", shaken: false }
          : u,
      ),
    );
    setSelectedId(null);
    setMovedFrom(null);
    setMovedCost(0);
  }

  function afterPlayerAction(nextUnits: Unit[], nextGateHp: number) {
    setUnits(nextUnits);
    setGateHp(nextGateHp);
    // A messenger cut down on the road delays the relief army.
    if (
      flagsRef.current.messengerSpawned &&
      !flagsRef.current.messengerGone &&
      !nextUnits.some((u) => u.cls === "messenger")
    ) {
      flagsRef.current.messengerGone = true;
      setReliefTurn((t) => t + 5);
      pushLog([
        role === "defender"
          ? "Your messenger is down — the relief army will be 5 turns later. Hold on!"
          : "The messenger is down — the relief army will be 5 turns later.",
      ]);
    }
    const end = checkEnd(nextUnits, role);
    if (end) {
      setPhase(end);
      pushLog([
        end === "won"
          ? role === "defender"
            ? "The besieging company is broken — the castle stands! Victory!"
            : "The castle falls! Victory!"
          : role === "defender"
            ? "The castle has fallen. Defeat."
            : "Your company is wiped out. The castle stands.",
      ]);
    }
  }

  /** Scavenge arrows from fallen archers' quivers (friend or foe) on or
   *  beside the selected archer. Takes the archer's whole activation. */
  function onLoot() {
    if (!selected || selected.cls !== "archer" || lootGain <= 0) return;
    let remaining = lootGain;
    const sources: string[] = [];
    const nextPiles = piles
      .map((pile) => {
        if (remaining <= 0 || manhattan(selected.x, selected.y, pile.x, pile.y) > 1) return pile;
        const taken = Math.min(remaining, pile.arrows);
        remaining -= taken;
        sources.push(pile.fromName);
        return { ...pile, arrows: pile.arrows - taken };
      })
      .filter((pile) => pile.arrows > 0);
    setPiles(nextPiles);
    pushLog([
      `${selected.name} loots ${lootGain} arrows from ${[...new Set(sources)].join(" and ")}'s fallen quiver${sources.length > 1 ? "s" : ""}. (${selected.ammo + lootGain}/${selected.maxAmmo} arrows)`,
    ]);
    pushFloats([{ x: selected.x, y: selected.y, text: `+${lootGain} arrows`, kind: "good" }]);
    finishActivation(
      selected.id,
      units.map((u) => (u.id === selected.id ? { ...u, ammo: u.ammo + lootGain } : u)),
      false,
    );
  }

  /** Refill the selected archer's quiver from the supply wagon. */
  function onResupply() {
    if (!selected || selected.cls !== "archer" || wagonGain <= 0) return;
    setWagon({ ...wagon, arrows: wagon.arrows - wagonGain });
    pushLog([
      `${selected.name} takes ${wagonGain} arrows from the supply wagon. (${selected.ammo + wagonGain}/${selected.maxAmmo} arrows; ${wagon.arrows - wagonGain} left aboard)`,
    ]);
    pushFloats([{ x: selected.x, y: selected.y, text: `+${wagonGain} arrows`, kind: "good" }]);
    finishActivation(
      selected.id,
      units.map((u) => (u.id === selected.id ? { ...u, ammo: u.ammo + wagonGain } : u)),
      false,
    );
  }

  /** Refill the selected garrison archer from the castle stores. */
  function onStoresResupply() {
    if (!selected || selected.cls !== "archer" || storesGain <= 0) return;
    setCastleArrows(castleArrows - storesGain);
    pushLog([
      `${selected.name} takes ${storesGain} arrows from the castle stores. (${selected.ammo + storesGain}/${selected.maxAmmo} arrows; ${castleArrows - storesGain} left in store)`,
    ]);
    pushFloats([{ x: selected.x, y: selected.y, text: `+${storesGain} arrows`, kind: "good" }]);
    finishActivation(
      selected.id,
      units.map((u) => (u.id === selected.id ? { ...u, ammo: u.ammo + storesGain } : u)),
      false,
    );
  }

  /** Pour a cauldron of boiling oil/water on a besieger at the wall foot.
   *  Three cauldrons per battle, at most one pour per turn. */
  function onPourOil(victim: Unit) {
    if (!selected || oil <= 0 || flagsRef.current.oilUsedTurn === turn) return;
    flagsRef.current.oilUsedTurn = turn;
    setOil(Math.max(0, oil - 1));
    const dmg = Math.max(2, 8 - victim.armor);
    const next = units
      .map((u) =>
        u.id === victim.id
          ? { ...u, hp: u.hp - dmg, morale: Math.max(0, u.morale - 15), bleeding: u.hp - dmg > 0 ? true : u.bleeding }
          : u,
      )
      .filter((u) => u.hp > 0);
    pushLog([
      `${selected.name} pours boiling ${isGateTile(victim.x, victim.y) ? "water through the gatehouse murder holes" : "oil from the wall"} on ${victim.name} for ${dmg}! (${oil - 1} cauldrons left)`,
    ]);
    pushFloats([{ x: victim.x, y: victim.y, text: `OIL -${dmg}`, kind: "crit" }]);
    const marked = next.map((u) =>
      u.id === selected.id ? { ...u, acted: true, braced: false, overwatch: false, shaken: false } : u,
    );
    setSelectedId(null);
    setMovedFrom(null);
    setMovedCost(0);
    afterPlayerAction(marked, gateHp);
  }

  /** Send the messenger riding south to summon the relief army sooner.
   *  He is yours to steer — get him off the bottom edge alive. */
  function onSendMessenger() {
    if (!canSendMessenger) return;
    const spots = [
      { x: 6, y: 3 },
      { x: 5, y: 3 },
      { x: 6, y: 4 },
      { x: 5, y: 4 },
      { x: 7, y: 3 },
      { x: 4, y: 3 },
    ];
    const spot = spots.find((sp) => !units.some((u) => u.x === sp.x && u.y === sp.y));
    if (!spot) {
      pushLog(["The gatehouse is too crowded to send the messenger out — clear a space by the gate."]);
      return;
    }
    flagsRef.current.messengerSpawned = true;
    const base = units.find((u) => u.cls === "captain") ?? units[0]!;
    const stats = CLASS_STATS.messenger;
    const messenger: Unit = {
      ...base,
      id: `messenger-${turn}`,
      name: "Messenger",
      cls: "messenger",
      faction: "enemy",
      x: spot.x,
      y: spot.y,
      hp: stats.hp + 4,
      maxHp: stats.hp + 4,
      atk: stats.atk,
      armor: stats.armor,
      maxArmor: stats.armor,
      armorWear: 0,
      wearMax: stats.wearMax,
      mov: stats.mov,
      minRange: stats.minRange,
      maxRange: stats.maxRange,
      level: 1,
      xp: 0,
      ammo: stats.ammo,
      maxAmmo: stats.maxAmmo,
      braced: false,
      overwatch: false,
      bandages: 1,
      shaken: false,
      skillMod: 3,
      acted: false,
      garrison: false,
      morale: 92,
      stamina: 100,
      bleeding: false,
      trait: "Swift",
      fireShot: false,
      routed: false,
    };
    // A unit who had moved but not acted braces as the messenger takes focus.
    const baseUnits =
      selected && movedFrom
        ? units.map((u) =>
            u.id === selected.id
              ? { ...u, acted: true, braced: true, overwatch: u.cls === "archer", shaken: false }
              : u,
          )
        : units;
    setUnits([...baseUnits, messenger]);
    setSelectedId(messenger.id);
    setMovedFrom(null);
    setMovedCost(0);
    pushLog([
      "Your messenger rides out to summon the relief army — steer him off the south edge alive and help comes 5 turns sooner. If he falls, it comes 5 turns later.",
    ]);
  }

  /** Field dressing: heal instead of attacking. One per person. */
  function onBandage() {
    if (!selected || selected.bandages <= 0 || selected.hp >= selected.maxHp) return;
    const healed = Math.min(6, selected.maxHp - selected.hp);
    pushLog([
      `${selected.name} binds their wounds with a field dressing (+${healed} HP, ${selected.hp + healed}/${selected.maxHp}).`,
    ]);
    pushFloats([{ x: selected.x, y: selected.y, text: `+${healed} HP`, kind: "good" }]);
    finishActivation(
      selected.id,
      units.map((u) =>
        u.id === selected.id ? { ...u, hp: u.hp + healed, bandages: u.bandages - 1 } : u,
      ),
      false,
    );
  }

  const healTarget =
    selected?.cls === "medic" && selected.faction === humanFaction
      ? units.find(
          (u) => u.faction === humanFaction && u.id !== selected.id && u.hp < u.maxHp &&
            manhattan(u.x, u.y, selected.x, selected.y) === 1,
        ) ?? (selected.hp < selected.maxHp ? selected : null)
      : null;
  const carryTarget =
    role === "attacker" &&
    selected && selected.cls !== "ram" && selected.cls !== "catapult" && selected.cls !== "tower"
      ? units.find(
          (u) => u.faction === "player" && u.id !== selected.id && u.hp <= u.maxHp * 0.3 &&
            manhattan(u.x, u.y, selected.x, selected.y) === 1,
        ) ?? null
      : null;
  const ladderTile =
    role === "attacker" &&
    selected && selected.cls !== "archer" && selected.cls !== "catapult" && selected.cls !== "ram" && selected.cls !== "tower"
      ? (() => {
          for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1]] as const) {
            const wx = selected.x + dx, wy = selected.y + dy;
            const ch = terrainChar(wx, wy);
            if ((ch === "#" || ch === "T") && !ladders.has(key(wx, wy))) return { x: wx, y: wy };
          }
          return null;
        })()
      : null;

  function onHeal() {
    if (!selected || !healTarget) return;
    const healed = Math.min(8, healTarget.maxHp - healTarget.hp);
    pushLog([`${selected.name} treats ${healTarget.name} (+${healed} HP${healTarget.bleeding ? ", bleeding stopped" : ""}).`]);
    pushFloats([{ x: healTarget.x, y: healTarget.y, text: `+${healed} HP`, kind: "good" }]);
    finishActivation(
      selected.id,
      units.map((u) =>
        u.id === healTarget.id
          ? { ...u, hp: u.hp + healed, bleeding: false, morale: Math.min(100, u.morale + 10) }
          : u,
      ),
      false,
    );
  }

  function onCarry() {
    if (!selected || !carryTarget) return;
    pushLog([`${selected.name} carries ${carryTarget.name} off the field to safety. They will live — and keep their experience.`]);
    setEvacuated((n) => n + 1);
    saveCampaign(campaign.castleLevel, [...units.filter((u) => u.faction === "player"), carryTarget]);
    finishActivation(selected.id, units.filter((u) => u.id !== carryTarget.id), false);
  }

  function onLadder() {
    if (!selected || !ladderTile) return;
    const next = new Set(laddersRef.current);
    next.add(key(ladderTile.x, ladderTile.y));
    laddersRef.current = next;
    setLadders(next);
    syncDynamic();
    pushLog([`${selected.name} raises a ladder against the wall! Comrades can now climb onto the battlements there — mind the oil.`]);
    finishActivation(selected.id, units, false);
  }

  /** Blockade (attacking) / Hold out a day (defending): spend the turn to
   *  advance the siege one day. Both sides eat, hunger saps the other
   *  side's morale, your people rest — then the AI still takes its turn.
   *  Two days of starvation past empty forces a surrender / lifts the siege. */
  function onBlockade() {
    if (phase !== "player") return;
    const day = siegeDay + 1;
    setSiegeDay(day);
    const pf = playerFood - 1;
    const cf = castleFood - 1;
    setPlayerFood(pf);
    setCastleFood(cf);
    const roll = Math.random();
    setWeather(roll < 0.55 ? "clear" : roll < 0.78 ? "rain" : "fog");
    setWind((["N", "E", "S", "W"] as Wind[])[Math.floor(Math.random() * 4)]!);
    const hunger = (food: number) => (food <= 0 ? 18 : food <= 2 ? 8 : 3);
    let next = units.map((u) => {
      const mine = u.faction === humanFaction;
      const myFood = u.faction === "player" ? pf : cf;
      if (!mine) {
        return { ...u, morale: Math.max(0, u.morale - hunger(myFood)), stamina: Math.min(100, u.stamina + 20) };
      }
      return {
        ...u,
        morale: Math.max(0, Math.min(100, u.morale + (myFood <= 0 ? -12 : 2))),
        stamina: Math.min(100, u.stamina + 35),
        bleeding: u.bleeding && Math.random() < 0.5 ? false : u.bleeding,
      };
    });
    const lines = [
      role === "defender"
        ? `Day ${day} of the siege. Castle food: ${Math.max(0, cf)} days. Besiegers' food: ${Math.max(0, pf)} days.${pf <= 0 ? " The besiegers are starving!" : ""}${cf <= 0 ? " Your garrison is hungry too — sally out and forage the village and fields." : ""}`
        : `Day ${day} of the siege. Your food: ${Math.max(0, pf)} days. Castle food: ${Math.max(0, cf)} days.${cf <= 0 ? " The garrison is starving!" : ""}${pf <= 0 ? " Your company is hungry too — loot the village and fields." : ""}`,
    ];
    if (role === "attacker" && cf <= 0) {
      const sd = starveDays + 1;
      setStarveDays(sd);
      if (sd >= 2) {
        pushLog([...lines, "Starved out, Captain Morvain surrenders the castle without another blow!"]);
        setUnits(next);
        setPhase("won");
        return;
      }
      lines.push("One more day of starvation and they must surrender — if you can hold the blockade.");
    }
    if (role === "defender" && pf <= 0) {
      const sd = besiegerStarveDays + 1;
      setBesiegerStarveDays(sd);
      if (sd >= 2) {
        pushLog([...lines, "Starved out, the besiegers strike their tents and lift the siege! The castle stands."]);
        setUnits(next);
        setPhase("won");
        return;
      }
      lines.push("One more day of starvation and the besiegers must lift the siege — if the walls hold.");
    }
    if (role === "defender" && cf <= 0) {
      const sd = starveDays + 1;
      setStarveDays(sd);
      if (sd >= 2) {
        pushLog([...lines, "Starved out, your garrison can hold no longer — the castle surrenders."]);
        setUnits(next);
        setPhase("lost");
        return;
      }
      lines.push("Your own stores are empty — one more starving day and the garrison must surrender.");
    }
    setUnits(next);
    pushLog(lines);
    void runEnemyPhase(next);
  }

  function onTileTap(x: number, y: number) {
    if (phase === "deploy") {
      const tappedUnit = units.find((u) => u.x === x && u.y === y && u.faction === humanFaction);
      const deployOk =
        role === "defender"
          ? insideCastle(x, y) ||
            isGateTile(x, y) ||
            (onBattlements(x, y) && selected?.cls === "archer")
          : y >= ROWS - 3 && !(x === wagon.x && y === wagon.y);
      if (selected && selected.faction === humanFaction && deployOk) {
        setUnits(
          units.map((u) => {
            if (u.id === selected.id) return { ...u, x, y };
            if (tappedUnit && u.id === tappedUnit.id) return { ...u, x: selected.x, y: selected.y };
            return u;
          }),
        );
        setSelectedId(null);
      } else if (tappedUnit) {
        setSelectedId(tappedUnit.id);
      }
      return;
    }
    if (phase !== "player") return;
    setConfirmEnd(false);
    const tapped = units.find((u) => u.x === x && u.y === y && u.hp > 0);
    const gateTile = isGateTile(x, y);

    if (selected && selected.faction === humanFaction && !selected.acted) {
      const targetId =
        tapped && targetIds.has(tapped.id)
          ? tapped.id
          : gateTile && targetIds.has("gate")
            ? "gate"
            : x === wagon.x && y === wagon.y && targetIds.has("wagon")
              ? "wagon"
              : targetIds.has(`wall:${x},${y}`)
                ? `wall:${x},${y}`
                : null;
      if (targetId) {
        const result = resolveAttack(units, gateHp, selected.id, targetId, {
          weather,
          movedDist: movedCost,
          gateMax,
          night,
          wind,
          wagon,
        });
        pushLog(result.events.map((e) => e.log));
        pushFloats(result.events.map((e) => ({ x: e.x, y: e.y, text: e.text, kind: e.kind })));
        applyExtras(result);
        if (result.wagonHp !== null && result.wagonHp !== wagon.hp) {
          setWagon({
            ...wagon,
            hp: result.wagonHp,
            arrows: result.wagonHp <= 0 ? 0 : wagon.arrows,
          });
        }
        const marked = result.units.map((u) =>
          u.id === selected.id
            ? { ...u, acted: true, braced: false, overwatch: false, shaken: false, stamina: Math.max(0, u.stamina - 10) }
            : u,
        );
        setSelectedId(null);
        setMovedFrom(null);
        setMovedCost(0);
        afterPlayerAction(marked, result.gateHp);
        return;
      }
      if (!movedFrom && reachable.has(key(x, y)) && !(x === selected.x && y === selected.y)) {
        const cost = reachable.get(key(x, y)) ?? 0;
        let next = units.map((u) =>
          u.id === selected.id
            ? { ...u, x, y, braced: false, overwatch: false, stamina: Math.max(0, u.stamina - cost * 4) }
            : u,
        );
        const destCh = terrainChar(x, y);
        if ((destCh === "v" || destCh === "F") && !looted.has(key(x, y))) {
          const gain = destCh === "v" ? 2 : 1;
          setLooted(new Set(looted).add(key(x, y)));
          if (role === "defender") {
            setCastleFood((f) => f + gain);
            pushLog([`${selected.name} forages the ${destCh === "v" ? "village" : "wheat field"}: +${gain} days of food for the castle.`]);
          } else {
            setPlayerFood((f) => f + gain);
            pushLog([`${selected.name} forages the ${destCh === "v" ? "village" : "wheat field"}: +${gain} days of food for the company.`]);
          }
        }
        // Enemy archers on overwatch loose at anyone who moves into
        // their range and line of sight — watch for the crosshair badge.
        for (const watcher of next.filter(
          (u) => u.faction === aiFaction && u.cls === "archer" && u.overwatch && u.ammo > 0,
        )) {
          if (!next.some((u) => u.id === selected.id)) break;
          if (!targetsFrom(watcher, watcher.x, watcher.y, next, gateHp, weather).includes(selected.id))
            continue;
          const result = resolveAttack(next, gateHp, watcher.id, selected.id, {
            weather,
            movedDist: 0,
            gateMax,
            night,
            wind,
            wagon,
          });
          next = result.units.map((u) => (u.id === watcher.id ? { ...u, overwatch: false } : u));
          applyExtras(result);
          pushLog([`${watcher.name} looses on overwatch!`, ...result.events.map((e) => e.log)]);
          pushFloats(result.events.map((e) => ({ x: e.x, y: e.y, text: e.text, kind: e.kind })));
        }
        setInspectGate(false);
        setInspectWagon(false);
        // Your messenger reaching the south edge escapes to the relief army.
        if (
          role === "defender" &&
          selected.cls === "messenger" &&
          y >= ROWS - 1 &&
          next.some((u) => u.id === selected.id)
        ) {
          next = next.filter((u) => u.id !== selected.id);
          flagsRef.current.messengerGone = true;
          setReliefTurn((t) => Math.max(turn + 2, t - 5));
          pushLog(["Your messenger escapes south! The relief army will arrive 5 turns sooner."]);
          setSelectedId(null);
          setMovedFrom(null);
          setMovedCost(0);
          afterPlayerAction(next, gateHp);
          return;
        }
        if (!next.some((u) => u.id === selected.id)) {
          setSelectedId(null);
          setMovedFrom(null);
          setMovedCost(0);
        } else {
          setMovedFrom({ x: selected.x, y: selected.y });
          setMovedCost(cost);
        }
        afterPlayerAction(next, gateHp);
        return;
      }
      if (tapped?.id === selected.id) {
        if (movedFrom) finishActivation(selected.id, units, true);
        else setSelectedId(null);
        return;
      }
      if (tapped && tapped.faction === humanFaction && !tapped.acted) {
        if (movedFrom) {
          setUnits(
            units.map((u) =>
              u.id === selected.id
                ? { ...u, acted: true, braced: true, overwatch: u.cls === "archer", shaken: false }
                : u,
            ),
          );
          setMovedFrom(null);
          setMovedCost(0);
        }
        setSelectedId(tapped.id);
        setInspectGate(false);
        setInspectWagon(false);
        return;
      }
      if (movedFrom) return; // must attack, loot, resupply or brace after moving
    }

    if (tapped) {
      setSelectedId(tapped.id);
      setInspectGate(false);
      setInspectWagon(false);
      setMovedFrom(null);
      setMovedCost(0);
    } else if (x === wagon.x && y === wagon.y) {
      setSelectedId(null);
      setInspectGate(false);
      setInspectWagon(true);
    } else if (gateTile && gateHp > 0) {
      setSelectedId(null);
      setInspectGate(true);
      setInspectWagon(false);
    } else {
      setSelectedId(null);
      setInspectGate(false);
      setInspectWagon(false);
    }
  }

  async function runEnemyPhase(unitsOverride?: Unit[]) {
    const token = tokenRef.current;
    setPhase("enemy");
    setSelectedId(null);
    setMovedFrom(null);
    setMovedCost(0);
    setConfirmEnd(false);
    setActingId(null);
    pushLog([role === "defender" ? "The besiegers advance…" : "The defenders respond…"]);
    await waitEvent(700);
    if (token !== tokenRef.current) return;

    const endLog = (end: "won" | "lost") =>
      end === "won"
        ? role === "defender"
          ? "The besieging company is broken — the castle stands! Victory!"
          : "The castle falls! Victory!"
        : role === "defender"
          ? "The castle has fallen. Defeat."
          : "Your company is wiped out. The castle stands.";

    let current = (unitsOverride ?? units).map((u) =>
      u.faction === aiFaction
        ? {
            ...u,
            braced: false,
            overwatch: false,
            hp: u.bleeding ? u.hp - 2 : u.hp,
            stamina: Math.min(100, u.stamina + 16),
            morale: Math.min(
              100,
              u.morale +
                ((unitsOverride ?? units).some(
                  (c) => c.cls === "captain" && c.hp > 0 && c.faction === u.faction && manhattan(c.x, c.y, u.x, u.y) <= 3,
                )
                  ? 6
                  : 0),
            ),
          }
        : u,
    ).filter((u) => u.hp > 0);
    setUnits(current);
    let currentGate = gateHp;
    let currentPiles = piles;
    let currentWagon = wagon;
    let currentCastleArrows = castleArrows;
    let currentPlayerFood = playerFood;
    let currentLooted = looted;
    const humansNow = current.filter((u) => u.faction === humanFaction);
    const order = current
      .filter((u) => u.faction === aiFaction)
      .sort((a, b) => {
        if (role === "defender") {
          const rank = (u: Unit) =>
            u.cls === "catapult" ? 0 : u.cls === "archer" ? 1 : u.cls === "ram" ? 2 : u.cls === "tower" ? 3 : u.cls === "medic" ? 4 : 5;
          return rank(a) - rank(b) || a.y - b.y;
        }
        const rank = (u: Unit) =>
          u.cls === "captain" ? 100 : Math.min(...humansNow.map((p) => manhattan(u.x, u.y, p.x, p.y)), 99);
        return rank(a) - rank(b);
      })
      .map((u) => u.id);

    for (const id of order) {
      if (token !== tokenRef.current) return;
      const unit = current.find((u) => u.id === id);
      if (!unit || unit.hp <= 0) continue;
      if (!current.some((u) => u.faction === humanFaction)) break;
      // Spotlight whoever is about to act: pulsing amber ring, name tag,
      // everyone else dimmed, camera panned to them if zoomed in.
      setActingId(id);
      panToUnit(unit);
      // Surrender: broken morale, surrounded or starving.
      const adjacentHumans = current.filter(
        (u) => u.faction === humanFaction && manhattan(u.x, u.y, unit.x, unit.y) === 1,
      ).length;
      const aiFood = aiFaction === "player" ? currentPlayerFood : castleFood;
      if (unit.cls !== "captain" && unit.cls !== "messenger" && ((unit.morale <= 12 && adjacentHumans >= 2) || (aiFood <= 0 && unit.morale <= 20 && adjacentHumans >= 1))) {
        await waitEvent(520);
        if (token !== tokenRef.current) return;
        current = current.filter((u) => u.id !== id);
        setUnits(current);
        pushLog([`${unit.name} throws down their weapon and surrenders!`]);
        await waitEvent(1500);
        continue;
      }
      // Boiling oil / water from the walls and gatehouse (limited stock).
      // Only when the AI holds the castle — when you defend, you pour it.
      if (
        role === "attacker" &&
        oil > 0 && flagsRef.current.oilUsedTurn !== turn && unit.cls !== "messenger" &&
        (onBattlements(unit.x, unit.y) || unit.y === 3)
      ) {
        const victim = current.find(
          (u) =>
            u.faction === "player" &&
            (isGateTile(u.x, u.y) ||
              [[1,0],[-1,0],[0,1],[0,-1]].some(([dx, dy]) => {
                const ch = terrainChar(u.x + dx!, u.y + dy!);
                return ch === "#" || ch === "T" || ch === "G";
              })) &&
            manhattan(u.x, u.y, unit.x, unit.y) <= 2,
        );
        if (victim && Math.random() < 0.75) {
          await waitEvent(520);
          if (token !== tokenRef.current) return;
          flagsRef.current.oilUsedTurn = turn;
          setOil((o) => Math.max(0, o - 1));
          const dmg = Math.max(2, 8 - victim.armor);
          current = current
            .map((u) => (u.id === victim.id ? { ...u, hp: u.hp - dmg, morale: Math.max(0, u.morale - 15), bleeding: true } : u))
            .filter((u) => u.hp > 0);
          setUnits(current);
          pushLog([`${unit.name} pours boiling ${isGateTile(victim.x, victim.y) ? "water through the gatehouse murder holes" : "oil from the wall"} on ${victim.name} for ${dmg}! (${oil - 1} cauldrons left)`]);
          pushFloats([{ x: victim.x, y: victim.y, text: `OIL -${dmg}`, kind: "crit" }]);
          await waitEvent(1700);
          if (token !== tokenRef.current) return;
          const endOil = checkEnd(current, role);
          if (endOil) { setActingId(null); setPhase(endOil); pushLog([endLog(endOil)]); return; }
          continue;
        }
      }
      const planOpts = {
        weather,
        gateMax,
        turn,
        night,
        wind,
        castleArrows: currentCastleArrows,
        piles: currentPiles,
        wagon: currentWagon,
        oil,
        besiegerFood: currentPlayerFood,
        lootedTiles: currentLooted,
      };
      const plan =
        role === "defender"
          ? planBesiegerAction(unit, current, currentGate, planOpts)
          : planEnemyAction(unit, current, currentGate, planOpts);
      if (plan.fireShot !== undefined) {
        current = current.map((u) => (u.id === id ? { ...u, fireShot: plan.fireShot! } : u));
      }
      // Hold the spotlight a beat so it's clear who is acting before they
      // move or strike; a plain brace gets only a brief flash.
      const visibleAction =
        plan.moveTo || plan.targetId || plan.resupply || plan.loot ||
        plan.healTargetId || plan.ladderTile || plan.wagonResupply || plan.bandage;
      await waitEvent(visibleAction ? 520 : 220);
      if (token !== tokenRef.current) return;
      if (plan.moveTo) {
        const wasInside = unit.y < 4;
        const nowOutside = plan.moveTo.y >= 5;
        const destCh = terrainChar(plan.moveTo.x, plan.moveTo.y);
        current = current.map((u) => (u.id === id ? { ...u, x: plan.moveTo!.x, y: plan.moveTo!.y } : u));
        setUnits(current);
        if (role === "attacker" && wasInside && nowOutside && currentGate > 0 && unit.cls !== "archer") {
          pushLog([`${unit.name} sallies out through the gate!`]);
        } else if (role === "attacker" && unit.cls === "archer" && onBattlements(unit.x, unit.y) && plan.moveTo.y < 4) {
          pushLog([`${unit.name} falls back inside the castle.`]);
        } else if (role === "defender" && onBattlements(plan.moveTo.x, plan.moveTo.y) && !onBattlements(unit.x, unit.y)) {
          pushLog([`${unit.name} climbs onto the battlements!`]);
        } else if (role === "defender" && insideCastle(plan.moveTo.x, plan.moveTo.y) && !insideCastle(unit.x, unit.y)) {
          pushLog([`${unit.name} is inside the castle!`]);
        }
        // Hungry besiegers forage the village and wheat fields.
        if (
          role === "defender" &&
          (destCh === "v" || destCh === "F") &&
          !currentLooted.has(key(plan.moveTo.x, plan.moveTo.y))
        ) {
          const gain = destCh === "v" ? 2 : 1;
          currentLooted = new Set(currentLooted).add(key(plan.moveTo.x, plan.moveTo.y));
          setLooted(currentLooted);
          currentPlayerFood += gain;
          setPlayerFood(currentPlayerFood);
          pushLog([`${unit.name} forages the ${destCh === "v" ? "village" : "wheat field"}: +${gain} days of food for the besiegers.`]);
        }
        await waitEvent(700);
        if (token !== tokenRef.current) return;
        if (unit.cls === "messenger" && plan.moveTo.y >= ROWS - 1) {
          current = current.filter((u) => u.id !== id);
          setUnits(current);
          flagsRef.current.messengerGone = true;
          setReliefTurn((t) => Math.max(turn + 2, t - 5));
          pushLog(["The messenger escapes south! The relief army will arrive 5 turns sooner."]);
          await waitEvent(1600);
          continue;
        }
        // A routed besieger who reaches the south edge is gone for good.
        if (role === "defender" && unit.morale <= 18 && plan.moveTo.y >= ROWS - 1) {
          current = current.filter((u) => u.id !== id);
          setUnits(current);
          pushLog([`${unit.name}'s morale breaks — they rout off the field!`]);
          await waitEvent(1500);
          const endRout = checkEnd(current, role);
          if (endRout) { setActingId(null); setPhase(endRout); pushLog([endLog(endRout)]); return; }
          continue;
        }
        // Your archers on overwatch loose at enemies who move into
        // their range and line of sight.
        for (const watcher of current.filter(
          (u) => u.faction === humanFaction && u.cls === "archer" && u.overwatch && u.ammo > 0,
        )) {
          if (!current.some((u) => u.id === id)) break;
          if (!targetsFrom(watcher, watcher.x, watcher.y, current, currentGate, weather, currentWagon).includes(id))
            continue;
          // Spotlight the overwatch archer before they loose.
          setActingId(watcher.id);
          panToUnit(watcher);
          await waitEvent(450);
          if (token !== tokenRef.current) return;
          const result = resolveAttack(current, currentGate, watcher.id, id, {
            weather,
            movedDist: 0,
            gateMax,
            night,
            wind,
            wagon: currentWagon,
          });
          current = result.units.map((u) => (u.id === watcher.id ? { ...u, overwatch: false } : u));
          currentGate = result.gateHp;
          applyExtras(result);
          if (result.drops.length) currentPiles = mergePiles(currentPiles, result.drops);
          setUnits(current);
          pushLog([`${watcher.name} looses on overwatch!`, ...result.events.map((e) => e.log)]);
          pushFloats(result.events.map((e) => ({ x: e.x, y: e.y, text: e.text, kind: e.kind })));
          await waitEvent(1500);
          if (token !== tokenRef.current) return;
          // Back to the mover for the rest of their activation.
          setActingId(id);
          const moverNow = current.find((u) => u.id === id);
          if (moverNow) panToUnit(moverNow);
        }
        if (!current.some((u) => u.id === id)) {
          const endAfterWatch = checkEnd(current, role);
          if (endAfterWatch) {
            setActingId(null);
            setPhase(endAfterWatch);
            pushLog([endLog(endAfterWatch)]);
            return;
          }
          continue;
        }
      }
      if (plan.resupply) {
        // Refill to the standard issue, limited by what the stores still hold.
        const amount = Math.max(0, Math.min(CLASS_STATS.archer.ammo - unit.ammo, currentCastleArrows));
        currentCastleArrows -= amount;
        setCastleArrows(currentCastleArrows);
        current = current.map((u) => (u.id === id ? { ...u, ammo: u.ammo + amount } : u));
        setUnits(current);
        pushLog([
          amount > 0
            ? `${unit.name} refills the quiver from the castle stores (+${amount} arrows; ${currentCastleArrows} left in store).`
            : `${unit.name} finds the castle stores empty of arrows!`,
        ]);
        pushFloats([{ x: unit.x, y: unit.y, text: amount > 0 ? `+${amount} arrows` : "STORES EMPTY", kind: "good" }]);
        await waitEvent(1400);
        if (token !== tokenRef.current) return;
      } else if (plan.wagonResupply) {
        const here = current.find((u) => u.id === id) ?? unit;
        const amount = ammoGain(here, currentWagon.arrows);
        currentWagon = { ...currentWagon, arrows: currentWagon.arrows - amount };
        setWagon(currentWagon);
        current = current.map((u) => (u.id === id ? { ...u, ammo: u.ammo + amount } : u));
        setUnits(current);
        pushLog([`${unit.name} refills the quiver from the supply wagon (+${amount} arrows; ${currentWagon.arrows} left aboard).`]);
        pushFloats([{ x: here.x, y: here.y, text: `+${amount} arrows`, kind: "good" }]);
        await waitEvent(1400);
        if (token !== tokenRef.current) return;
      } else if (plan.loot) {
        const here = current.find((u) => u.id === id) ?? unit;
        let remaining = ammoGain(
          here,
          currentPiles
            .filter((pile) => manhattan(here.x, here.y, pile.x, pile.y) <= 1)
            .reduce((sum, pile) => sum + pile.arrows, 0),
        );
        const gained = remaining;
        const sources: string[] = [];
        currentPiles = currentPiles
          .map((pile) => {
            if (remaining <= 0 || manhattan(here.x, here.y, pile.x, pile.y) > 1) return pile;
            const taken = Math.min(remaining, pile.arrows);
            remaining -= taken;
            sources.push(pile.fromName);
            return { ...pile, arrows: pile.arrows - taken };
          })
          .filter((pile) => pile.arrows > 0);
        setPiles(currentPiles);
        current = current.map((u) => (u.id === id ? { ...u, ammo: u.ammo + gained } : u));
        setUnits(current);
        pushLog([
          `${unit.name} loots ${gained} arrows from ${[...new Set(sources)].join(" and ")}'s fallen quiver${sources.length > 1 ? "s" : ""}.`,
        ]);
        pushFloats([{ x: here.x, y: here.y, text: `+${gained} arrows`, kind: "good" }]);
        await waitEvent(1400);
        if (token !== tokenRef.current) return;
      } else if (plan.healTargetId) {
        const patient = current.find((u) => u.id === plan.healTargetId);
        if (patient) {
          const healed = Math.min(8, patient.maxHp - patient.hp);
          current = current.map((u) =>
            u.id === patient.id
              ? { ...u, hp: u.hp + healed, bleeding: false, morale: Math.min(100, u.morale + 10) }
              : u,
          );
          setUnits(current);
          pushLog([`${unit.name} treats ${patient.name} (+${healed} HP${patient.bleeding ? ", bleeding stopped" : ""}).`]);
          pushFloats([{ x: patient.x, y: patient.y, text: `+${healed} HP`, kind: "good" }]);
          await waitEvent(1400);
          if (token !== tokenRef.current) return;
        }
      } else if (plan.ladderTile) {
        const next = new Set(laddersRef.current);
        next.add(key(plan.ladderTile.x, plan.ladderTile.y));
        laddersRef.current = next;
        setLadders(next);
        syncDynamic();
        pushLog([`${unit.name} raises a ladder against the wall! The besiegers can climb onto the battlements there.`]);
        await waitEvent(1400);
        if (token !== tokenRef.current) return;
      } else if (plan.bandage) {
        const here = current.find((u) => u.id === id) ?? unit;
        const healed = Math.min(6, here.maxHp - here.hp);
        current = current.map((u) =>
          u.id === id ? { ...u, hp: u.hp + healed, bandages: Math.max(0, u.bandages - 1), bleeding: false } : u,
        );
        setUnits(current);
        pushLog([`${unit.name} binds their wounds with a field dressing (+${healed} HP).`]);
        pushFloats([{ x: here.x, y: here.y, text: `+${healed} HP`, kind: "good" }]);
        await waitEvent(1400);
        if (token !== tokenRef.current) return;
      } else if (plan.targetId) {
        const result = resolveAttack(current, currentGate, id, plan.targetId, {
          weather,
          movedDist: plan.movedDist,
          gateMax,
          night,
          wind,
          wagon: currentWagon,
        });
        current = result.units;
        currentGate = result.gateHp;
        setUnits(current);
        setGateHp(currentGate);
        applyExtras(result);
        if (result.drops.length) currentPiles = mergePiles(currentPiles, result.drops);
        if (result.wagonHp !== null && result.wagonHp !== currentWagon.hp) {
          currentWagon = {
            ...currentWagon,
            hp: result.wagonHp,
            arrows: result.wagonHp <= 0 ? 0 : currentWagon.arrows,
          };
          setWagon(currentWagon);
        }
        pushLog(result.events.map((e) => e.log));
        pushFloats(result.events.map((e) => ({ x: e.x, y: e.y, text: e.text, kind: e.kind })));
        await waitEvent(1600);
        if (token !== tokenRef.current) return;
        const end = checkEnd(current, role);
        if (end) {
          setActingId(null);
          setPhase(end);
          pushLog([endLog(end)]);
          return;
        }
      } else if (plan.brace) {
        current = current.map((u) =>
          u.id === id ? { ...u, braced: true, overwatch: u.cls === "archer" } : u,
        );
        setUnits(current);
        const here = current.find((u) => u.id === id) ?? unit;
        pushFloats([{ x: here.x, y: here.y, text: unit.cls === "archer" ? "OVERWATCH" : "BRACED", kind: "block" }]);
      }
      current = current.map((u) => (u.id === id ? { ...u, shaken: false, stamina: Math.max(0, u.stamina - 8) } : u));
    }

    if (token !== tokenRef.current) return;
    setActingId(null);
    // Everything that happens between turns is announced as ONE event
    // card, so no line overwrites another before it can be read.
    const announce: string[] = [];
    // Messenger killed? Relief is delayed.
    if (flagsRef.current.messengerSpawned && !flagsRef.current.messengerGone &&
        !current.some((u) => u.cls === "messenger")) {
      flagsRef.current.messengerGone = true;
      setReliefTurn((t) => t + 5);
      announce.push(
        role === "defender"
          ? "Your messenger is down — the relief army will be 5 turns later. Hold on!"
          : "The messenger is down — the relief army will be 5 turns later.",
      );
    }
    // Fire tick: burns, spreads, smoke; rain puts it out.
    if (Object.keys(burningRef.current).length) {
      if (weather === "rain") {
        burningRef.current = {};
        setBurning({});
        announce.push("Rain douses the fires.");
      } else {
        const nextBurning: Record<string, number> = {};
        for (const [k, turnsLeft] of Object.entries(burningRef.current)) {
          const [bx = 0, by = 0] = k.split(",").map(Number);
          current = current
            .map((u) => (u.x === bx && u.y === by ? { ...u, hp: u.hp - 3, morale: Math.max(0, u.morale - 10) } : u))
            .filter((u) => u.hp > 0);
          if (isGateTile(bx, by)) currentGate = Math.max(0, currentGate - 2);
          if (turnsLeft > 1) nextBurning[k] = turnsLeft - 1;
          for (const [dx, dy] of [[1,0],[-1,0],[0,1],[0,-1]] as const) {
            const nx = bx + dx, ny = by + dy;
            const ch = terrainChar(nx, ny);
            if (["f", "v", "F"].includes(ch) && !nextBurning[key(nx, ny)] && Math.random() < 0.35) {
              nextBurning[key(nx, ny)] = 3;
              announce.push(`Fire spreads to the ${ch === "v" ? "village" : ch === "F" ? "wheat field" : "forest"}!`);
            }
          }
        }
        burningRef.current = nextBurning;
        setBurning(nextBurning);
        setGateHp(currentGate);
      }
      syncDynamic();
    }
    const end = checkEnd(current, role);
    if (end) {
      setUnits(current);
      setPhase(end);
      pushLog([...announce, endLog(end)]);
      return;
    }
    const nextTurn = turn + 1;
    // Spawns: messenger, reinforcements both sides, relief army.
    const spawn = (unit: Unit) => {
      if (!current.some((u) => u.x === unit.x && u.y === unit.y)) current = [...current, unit];
    };
    const mk = (name: string, cls: UnitClass, faction: "player" | "enemy", x: number, y: number): Unit => {
      const base = current[0]!;
      const stats = CLASS_STATS[cls];
      return {
        ...base, id: `spawn-${name}-${nextTurn}-${x}`, name, cls, faction, x, y,
        hp: stats.hp + 4, maxHp: stats.hp + 4, atk: stats.atk, armor: stats.armor, maxArmor: stats.armor,
        armorWear: 0, wearMax: stats.wearMax, mov: stats.mov, minRange: stats.minRange, maxRange: stats.maxRange,
        level: 1, xp: 0, ammo: stats.ammo, maxAmmo: stats.maxAmmo, braced: false, overwatch: false,
        bandages: faction === humanFaction || faction === "player" ? 1 : 0,
        shaken: false, skillMod: faction === humanFaction ? 3 : 0,
        acted: false, garrison: false, morale: 85, stamina: 100, bleeding: false, trait: "Steady",
        fireShot: false, routed: false,
      };
    };
    if (role === "attacker" && nextTurn === 6 && !flagsRef.current.messengerSpawned) {
      flagsRef.current.messengerSpawned = true;
      spawn(mk("Messenger", "messenger", "enemy", 6, 3));
      announce.push("A messenger slips out to summon the relief army — stop him before he escapes south!");
    }
    if (nextTurn === 10 && !flagsRef.current.playerReinforced) {
      flagsRef.current.playerReinforced = true;
      spawn(mk("Reinforcement", "soldier", "player", 1, 15));
      spawn(mk("Reinforcement", "archer", "player", 11, 15));
      announce.push(
        role === "defender"
          ? "Besieger reinforcements arrive from the south: a soldier and an archer!"
          : "Reinforcements arrive from the south: a soldier and an archer join your company!",
      );
    }
    if (nextTurn === 12 && !flagsRef.current.enemyReinforced) {
      flagsRef.current.enemyReinforced = true;
      spawn(mk("Castle Soldier", "soldier", "enemy", 9, 1));
      spawn(mk("Wall Archer", "archer", "enemy", 5, 4));
      announce.push(
        role === "defender"
          ? "More of your garrison musters inside the castle: a soldier and a wall archer!"
          : "More defenders muster inside the castle!",
      );
    }
    if (nextTurn >= reliefTurn && !reliefArrived) {
      setReliefArrived(true);
      if (role === "defender") {
        // The relief army arrives: the siege is lifted, the castle stands.
        setUnits(current);
        setTurn(nextTurn);
        setPhase("won");
        pushLog([...announce, "Horns on the road — the relief army has arrived! The besiegers break camp and flee. The castle stands!"]);
        return;
      }
      const ambush = current.some((u) => u.faction === "player" && terrainChar(u.x, u.y) === "f");
      spawn(mk("Relief Knight", "knight", "enemy", 4, 15));
      spawn(mk("Relief Soldier", "soldier", "enemy", 6, 15));
      spawn(mk("Relief Soldier", "soldier", "enemy", 8, 15));
      if (ambush) {
        current = current.map((u) =>
          u.name.startsWith("Relief") ? { ...u, hp: u.hp - 6, shaken: true, morale: 55 } : u,
        );
        announce.push("Horns on the road — the relief army arrives, straight into your forest ambush! They arrive wounded and shaken. Defeat Morvain or seize the keep before they overwhelm you.");
      } else {
        announce.push("Horns on the road — the relief army has arrived from the south! Defeat Morvain or seize the keep before they overwhelm you.");
      }
    }
    // Changing weather every few turns.
    if (nextTurn % 4 === 0) {
      const roll = Math.random();
      const w: Weather = roll < 0.55 ? "clear" : roll < 0.78 ? "rain" : "fog";
      setWeather(w);
      setWind((["N", "E", "S", "W"] as Wind[])[Math.floor(Math.random() * 4)]!);
      announce.push(`The weather turns: ${WEATHER_LABEL[w].toLowerCase()}.`);
    }
    // Human upkeep: bleeding, stamina, morale, rout.
    let fled = 0;
    current = current
      .map((u) => {
        if (u.faction !== humanFaction) return u;
        const captainNear = current.some(
          (c) => c.cls === "captain" && c.hp > 0 && c.faction === u.faction && manhattan(c.x, c.y, u.x, u.y) <= 3,
        );
        return {
          ...u,
          hp: u.bleeding ? u.hp - 2 : u.hp,
          acted: false,
          braced: false,
          overwatch: false,
          stamina: Math.min(100, u.stamina + 18),
          morale: Math.min(100, u.morale + 3 + (captainNear ? 6 : 0)),
        };
      })
      .filter((u) => u.hp > 0);
    for (const u of current.filter(
      (x) =>
        x.faction === humanFaction &&
        x.morale <= 18 &&
        x.cls !== "ram" && x.cls !== "catapult" && x.cls !== "tower" &&
        x.cls !== "captain" && x.cls !== "messenger",
    )) {
      const reach = reachableTiles(u, current, currentGate, currentWagon.hp > 0 ? new Set([key(currentWagon.x, currentWagon.y)]) : undefined);
      if (role === "defender") {
        // Broken garrison troops flee toward the keep and cower there.
        let bestTile = { x: u.x, y: u.y };
        for (const k of reach.keys()) {
          const [x = 0, y = 0] = k.split(",").map(Number);
          if (manhattan(x, y, KEEP_POS.x, KEEP_POS.y) < manhattan(bestTile.x, bestTile.y, KEEP_POS.x, KEEP_POS.y)) {
            bestTile = { x, y };
          }
        }
        current = current.map((x) =>
          x.id === u.id ? { ...x, x: bestTile.x, y: bestTile.y, routed: true, acted: true, braced: true } : x,
        );
        announce.push(`${u.name}'s morale breaks — they flee toward the keep! (morale ${u.morale})`);
      } else {
        let bestTile = { x: u.x, y: u.y };
        for (const k of reach.keys()) {
          const [x = 0, y = 0] = k.split(",").map(Number);
          if (y > bestTile.y) bestTile = { x, y };
        }
        if (bestTile.y >= ROWS - 1) {
          current = current.filter((x) => x.id !== u.id);
          fled += 1;
          announce.push(`${u.name}'s morale breaks — they rout off the field! They survive, but the siege loses them.`);
        } else {
          current = current.map((x) => (x.id === u.id ? { ...x, x: bestTile.x, y: bestTile.y, routed: true, acted: true } : x));
          announce.push(`${u.name}'s morale breaks — they flee south! (morale ${u.morale})`);
        }
      }
    }
    if (fled) setEvacuated((n) => n + fled);
    const endAfterUpkeep = checkEnd(current, role);
    setUnits(current);
    if (endAfterUpkeep) {
      setPhase(endAfterUpkeep);
      pushLog([...announce, endLog(endAfterUpkeep)]);
      return;
    }
    setTurn(nextTurn);
    setPhase("player");
    const nextPhase = (nextTurn - 1) % 12 < 7 ? "Day" : (nextTurn - 1) % 12 < 9 ? "Dusk" : "Night";
    pushLog([
      ...announce,
      nextTurn === reliefTurn && !reliefArrived
        ? role === "defender"
          ? `Turn ${nextTurn} (${nextPhase.toLowerCase()}) — the relief army arrives after this turn. Hold the walls!`
          : `Turn ${nextTurn} (${nextPhase.toLowerCase()}) — the relief army arrives after this turn. Now or never!`
        : `Turn ${nextTurn} (${nextPhase.toLowerCase()}) — your move.`,
    ]);
  }

  function onEndTurn() {
    if (phase !== "player") return;
    if (readyCount > 0 && !confirmEnd) {
      setConfirmEnd(true);
      return;
    }
    void runEnemyPhase();
  }

  const statsLine = stats.data
    ? `${stats.data.wins}W – ${stats.data.losses}L${stats.data.bestWinTurns ? ` · best win ${stats.data.bestWinTurns} turns` : ""}`
    : "";

  const WeatherIcon = weather === "rain" ? CloudRain : weather === "fog" ? CloudFog : Sun;
  const bestForecast = [...forecasts.entries()].sort((a, b) => b[1].expected - a[1].expected)[0];
  const selectedStats = selected ? derivedStats(selected, units, gateHp) : null;
  const bestForecastName = bestForecast
    ? bestForecast[0] === "gate"
      ? "the gate"
      : units.find((u) => u.id === bestForecast[0])?.name ?? ""
    : "";

  return (
    <OneScreen className="bg-[var(--bg)] text-[var(--text)]" maxWidth="34rem">
      <header className="flex flex-wrap items-center gap-1 px-3 pt-2">
        <span className="font-heraldic flex shrink-0 items-center gap-1 whitespace-nowrap text-[15px] font-bold tracking-wide">
          <Castle className="h-5 w-5" aria-hidden="true" />
          Turn {turn}
          <span className="text-xs font-semibold text-[var(--dim)]">/ {reliefTurn}</span>
        </span>
        <span
          className="flex shrink-0 items-center gap-1 whitespace-nowrap rounded-full bg-[var(--surface)] px-1.5 py-1 text-xs font-semibold"
          aria-label={`Gate health ${gateHp} of ${gateMax}, armour ${gateDef(gateHp, gateMax)}`}
        >
          <Shield className="h-3.5 w-3.5" aria-hidden="true" />
          Gate {gateHp > 0 ? `${gateHp}/${gateMax}` : "broken"}
        </span>
        <span
          className="flex shrink-0 items-center gap-1 whitespace-nowrap rounded-full bg-[var(--surface)] px-2 py-1 text-xs font-semibold"
          aria-label={`${aiAlive.length} ${role === "defender" ? "besiegers" : "defenders"} remaining. You are ${role === "defender" ? "defending the castle" : "attacking the castle"}.`}
        >
          <Swords className="h-3.5 w-3.5" aria-hidden="true" />
          {aiAlive.length} foes · {role === "defender" ? "Defending" : "Attacking"}
        </span>
        <span
          className="flex shrink-0 items-center gap-1 whitespace-nowrap rounded-full bg-[var(--surface)] px-2 py-1 text-xs font-semibold"
          aria-label={`Boiling oil: ${oil} cauldrons left${role === "defender" ? ". Select a defender on the battlements or behind the wall to pour it on besiegers at the wall foot, once per turn." : " for the defenders to pour on troops at the wall foot."}`}
        >
          <Flame className="h-3.5 w-3.5" aria-hidden="true" />
          Oil {oil}
        </span>
        <span className="flex-1" />
        <button
          type="button"
          aria-label="How to play"
          onClick={() => setShowHelp(true)}
          className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-[var(--surface)]"
        >
          <BookOpen className="h-5 w-5" aria-hidden="true" />
        </button>
        <button
          type="button"
          aria-label="Campaign map: castles and carried-over veterans"
          onClick={() => setShowCampaign(true)}
          className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-[var(--surface)]"
        >
          <MapIcon className="h-5 w-5" aria-hidden="true" />
        </button>
        <button
          type="button"
          aria-label="Restart game: choose to attack or defend, then deploy again"
          onClick={() => setShowSetup(true)}
          className="flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-[var(--surface)]"
        >
          <RotateCcw className="h-5 w-5" aria-hidden="true" />
        </button>
      </header>

      <div className="flex flex-wrap items-center gap-2 px-3 pt-2">
        <div className="flex shrink-0 overflow-hidden rounded-full border border-[var(--border)]" role="group" aria-label="Difficulty (starts a new game)">
          {DIFFICULTIES.map((d) => (
            <button
              key={d}
              type="button"
              aria-pressed={difficulty === d}
              onClick={() => {
                setDifficulty(d);
                setShowSetup(true);
              }}
              className={`px-2 py-1.5 text-xs font-bold min-[420px]:px-2.5 ${
                difficulty === d
                  ? "bg-[var(--accent)] text-[var(--on-accent)]"
                  : "bg-[var(--surface)] text-[var(--dim)]"
              }`}
            >
              {DIFFICULTY_LABEL[d]}
            </button>
          ))}
        </div>
        <span className="flex shrink-0 items-center gap-1 text-xs font-semibold text-[var(--dim)]" aria-label={WEATHER_LABEL[weather]}>
          <WeatherIcon className="h-4 w-4" aria-hidden="true" />
          <span className="hidden min-[420px]:inline">{weather === "clear" ? "Clear" : weather === "rain" ? "Rain" : "Fog"}</span>
        </span>
        <span className="flex shrink-0 items-center gap-1 whitespace-nowrap rounded-full bg-[var(--surface)] px-2 py-1 text-xs font-semibold" aria-label={`${dayPhase}, wind blowing ${wind}. Night: archery and melee suffer. Wind bends arrows.`}>
          {night ? <Moon className="h-3.5 w-3.5" aria-hidden="true" /> : <Sun className="h-3.5 w-3.5" aria-hidden="true" />}
          {dayPhase} · wind {wind}
        </span>
        <span className="flex shrink-0 items-center gap-1 whitespace-nowrap rounded-full bg-[var(--surface)] px-2 py-1 text-xs font-semibold" aria-label={role === "defender" ? `Food: castle ${Math.max(0, castleFood)} days, besiegers ${Math.max(0, playerFood)} days. Hold out a day to let hunger work on them; sally out to forage the village and fields.` : `Food: your company ${Math.max(0, playerFood)} days, castle ${Math.max(0, castleFood)} days. Blockade to starve them out; forage village and fields.`}>
          <Wheat className="h-3.5 w-3.5" aria-hidden="true" />
          {role === "defender"
            ? `castle ${Math.max(0, castleFood)}d / besiegers ${Math.max(0, playerFood)}d`
            : `${Math.max(0, playerFood)}d / castle ${Math.max(0, castleFood)}d`}
        </span>
        <button
          type="button"
          className="flex shrink-0 items-center gap-1 whitespace-nowrap rounded-full bg-[var(--surface)] px-2 py-1 text-xs font-semibold"
          aria-label={
            wagon.hp > 0
              ? `${role === "defender" ? "Besiegers' supply" : "Supply"} wagon: ${wagon.arrows} of ${wagon.maxArrows} arrows left, ${wagon.hp} health. Tap for details.`
              : "Supply wagon destroyed. Tap for details."
          }
          onClick={() => {
            setSelectedId(null);
            setInspectGate(false);
            setInspectWagon(true);
          }}
        >
          <Package className="h-3.5 w-3.5" aria-hidden="true" />
          {wagon.hp > 0 ? wagon.arrows : "wrecked"}
        </button>
        <button
          type="button"
          className="flex shrink-0 items-center gap-1 whitespace-nowrap rounded-full bg-[var(--surface)] px-2 py-1 text-xs font-semibold"
          aria-label={`Castle stores: ${castleArrows} of ${castleArrowsMax} arrows left for ${role === "defender" ? "your garrison archers" : "the defenders"}. Tap for details.`}
          onClick={() => {
            setSelectedId(null);
            setInspectWagon(false);
            setInspectGate(true);
          }}
        >
          <Castle className="h-3.5 w-3.5" aria-hidden="true" />
          {castleArrows}
        </button>
        <div className="flex shrink-0 items-center overflow-hidden rounded-full bg-[var(--surface)] ring-1 ring-[var(--border)]" role="group" aria-label="Board zoom: pinch or double-tap the battlefield, drag to pan">
          <button
            type="button"
            aria-label="Zoom board out"
            disabled={view.scale <= 1.01}
            onClick={() => zoomStep(1 / 1.4)}
            className="flex h-8 w-8 items-center justify-center disabled:opacity-35"
          >
            <ZoomOut className="h-5 w-5" aria-hidden="true" />
          </button>
          <button
            type="button"
            aria-label={`Board zoom ${Math.round(view.scale * 100)} percent. Tap to fit the whole battlefield on screen.`}
            onClick={resetView}
            className="min-w-11 px-0.5 text-center text-xs font-bold tabular-nums"
          >
            {Math.round(view.scale * 100)}%
          </button>
          <button
            type="button"
            aria-label="Zoom board in for bigger tiles"
            disabled={view.scale >= 3.49}
            onClick={() => zoomStep(1.4)}
            className="flex h-8 w-8 items-center justify-center disabled:opacity-35"
          >
            <ZoomIn className="h-5 w-5" aria-hidden="true" />
          </button>
        </div>
        {statsLine && <span className="ml-auto hidden text-xs font-medium text-[var(--dim)] min-[560px]:block">{statsLine}</span>}
      </div>

      <OneScreen.Fill className="px-3 py-2 [container-type:size]">
        <div
          ref={viewportRef}
          className={`relative flex h-full w-full touch-none select-none items-center justify-center overflow-hidden ${view.scale > 1 ? "cursor-grab active:cursor-grabbing" : ""}`}
          aria-label="Battlefield. Pinch or double-tap to zoom, drag to pan when zoomed in."
          onPointerDown={onBoardPointerDown}
          onPointerMove={onBoardPointerMove}
          onPointerUp={onBoardPointerEnd}
          onPointerCancel={onBoardPointerEnd}
          onClickCapture={onBoardClickCapture}
        >
        <div
          ref={boardRef}
          className="relative shrink-0 overflow-hidden rounded-xl shadow-[0_10px_30px_rgba(0,0,0,0.35)] ring-2 ring-black/30"
          style={{
            width: `min(100%, ${(COLS / ROWS) * 100}cqh, 520px)`,
            aspectRatio: `${COLS} / ${ROWS}`,
            transform: `translate(${view.x}px, ${view.y}px) scale(${view.scale})`,
            transition: viewAnimating ? "transform 0.22s ease-out" : undefined,
          }}
          onTransitionEnd={() => setViewAnimating(false)}
        >
          <div
            className="grid h-full w-full"
            style={{ gridTemplateColumns: `repeat(${COLS}, minmax(0, 1fr))`, gridTemplateRows: `repeat(${ROWS}, minmax(0, 1fr))` }}
          >
            {Array.from({ length: ROWS }, (_, y) =>
              Array.from({ length: COLS }, (_, x) => {
                const ch = terrainChar(x, y);
                const terrain = terrainAt(x, y, gateHp);
                const unit = units.find((u) => u.x === x && u.y === y);
                const pile = piles.find((pl) => pl.x === x && pl.y === y);
                const isWagonTile = x === wagon.x && y === wagon.y;
                const isReachable = reachable.has(key(x, y)) && !(selected && x === selected.x && y === selected.y);
                const forecast = unit ? forecasts.get(unit.id) : isGateTile(x, y) ? forecasts.get("gate") : isWagonTile ? forecasts.get("wagon") : forecasts.get(`wall:${x},${y}`);
                const isTarget = forecast !== undefined;
                const pileLabel = pile
                  ? `, ${pile.arrows} arrows from ${pile.fromName}'s fallen quiver${selected?.cls === "archer" && selected.faction === humanFaction && manhattan(selected.x, selected.y, x, y) <= 1 && lootGain > 0 ? ", your selected archer can loot them" : ""}`
                  : "";
                const label = unit
                  ? `${unit.name}, ${CLASS_STATS[unit.cls].label}, ${unit.hp} of ${unit.maxHp} health, armour ${unit.armor}${unit.cls === "archer" ? `, ${unit.ammo} of ${unit.maxAmmo} arrows` : ""}, ${unit.faction === humanFaction ? "your unit" : unit.faction === "enemy" ? "defender" : "besieger"}${unit.overwatch ? ", on overwatch — will shoot if an enemy moves into range" : ""}, trait ${unit.trait}, morale ${unit.morale}, stamina ${unit.stamina}${unit.bleeding ? ", bleeding" : ""}${pileLabel}${isTarget ? `, tap to attack, ${forecast.hit}% to hit` : ", tap to see all stats"}`
                  : isWagonTile
                    ? wagon.hp > 0
                      ? `${role === "defender" ? "Besiegers' supply" : "Supply"} wagon, ${wagon.arrows} of ${wagon.maxArrows} arrows aboard, ${wagon.hp} of ${wagon.maxHp} health${isTarget ? `, tap to hack it apart, ${forecast.hit}% to hit` : ", tap to inspect"}${pileLabel}`
                      : `Wrecked supply wagon${pileLabel}`
                    : `${terrain.name} tile${burning[key(x, y)] ? ", burning, smoke blocks line of sight" : ""}${ladders.has(key(x, y)) ? ", ladder raised here" : ""}${pileLabel}${isReachable ? ", tap to move here" : ""}${isGateTile(x, y) && gateHp > 0 ? `, gate ${gateHp} health${isTarget ? `, tap to attack the gate, ${forecast.hit}% to hit` : ""}` : ""}${(ch === "#" || ch === "T") ? `, wall section ${wallHp[key(x, y)] ?? (ch === "T" ? 36 : 28)} health${isTarget ? `, tap to batter it, ${forecast.hit}% to hit` : ""}` : ""}`;
                return (
                  <button
                    key={key(x, y)}
                    type="button"
                    aria-label={label}
                    onClick={() => onTileTap(x, y)}
                    className={`relative flex min-h-0 min-w-0 items-center justify-center border border-black/10 p-0 ${isTarget ? "target-pulse z-10" : ""}`}
                    style={tileStyle(ch, x, y, gateHp)}
                  >
                    {ch === "f" && <TreePine className="pointer-events-none h-[62%] w-[62%] text-green-950/60" aria-hidden="true" />}
                    {ch === "~" && <Waves className="pointer-events-none h-[55%] w-[55%] text-sky-100/50" aria-hidden="true" />}
                    {ch === "s" && <Waves className="pointer-events-none h-[45%] w-[45%] text-sky-50/60" aria-hidden="true" />}
                    {ch === "K" && <Crown className="pointer-events-none h-[64%] w-[64%] text-amber-900/70" aria-hidden="true" />}
                    {ch === "^" && (
                      <svg viewBox="0 0 24 24" className="pointer-events-none h-[62%] w-[62%] text-lime-950/55" aria-hidden="true">
                        <path d="M2 19 L9 7 L13 13 L16 9 L22 19 Z" fill="currentColor" />
                      </svg>
                    )}
                    {ch === "v" && (
                      <svg viewBox="0 0 24 24" className="pointer-events-none h-[66%] w-[66%] text-amber-950/60" aria-hidden="true">
                        <path d="M4 20 V11 L12 4 L20 11 V20 Z" fill="currentColor" opacity="0.55" />
                        <rect x="10" y="14" width="4" height="6" fill="currentColor" />
                      </svg>
                    )}
                    {ch === "F" && <Wheat className="pointer-events-none h-[58%] w-[58%] text-yellow-900/60" aria-hidden="true" />}
                    {ch === "R" && (
                      <span className="pointer-events-none flex gap-[14%]" aria-hidden="true">
                        <span className="block h-2 w-2 rotate-12 bg-black/35" />
                        <span className="mt-1 block h-1.5 w-1.5 -rotate-12 bg-black/30" />
                      </span>
                    )}
                    {burning[key(x, y)] && (
                      <span className="pointer-events-none absolute inset-0 z-10 flex items-center justify-center bg-orange-600/35" aria-hidden="true">
                        <Flame className="h-[70%] w-[70%] text-orange-200 drop-shadow-[0_0_4px_rgba(0,0,0,0.7)]" />
                      </span>
                    )}
                    {ladders.has(key(x, y)) && (
                      <svg viewBox="0 0 24 24" className="pointer-events-none absolute inset-0 z-10 h-full w-full text-amber-200" aria-hidden="true">
                        <g stroke="currentColor" strokeWidth="2"><line x1="8" y1="2" x2="8" y2="22" /><line x1="16" y1="2" x2="16" y2="22" /><line x1="8" y1="7" x2="16" y2="7" /><line x1="8" y1="12" x2="16" y2="12" /><line x1="8" y1="17" x2="16" y2="17" /></g>
                      </svg>
                    )}
                    {ch === "m" && (
                      <span className="pointer-events-none flex gap-[18%]" aria-hidden="true">
                        <span className="block h-1.5 w-1.5 rounded-full bg-black/35" />
                        <span className="mt-1 block h-1.5 w-1.5 rounded-full bg-black/30" />
                        <span className="block h-1.5 w-1.5 rounded-full bg-black/35" />
                      </span>
                    )}
                    {ch === "T" && (
                      <span className="pointer-events-none absolute inset-[18%] rounded-full border-2 border-black/25" aria-hidden="true" />
                    )}
                    {ch === "G" && gateHp > 0 && (
                      <span className="pointer-events-none absolute inset-x-[8%] bottom-[6%] h-[14%] overflow-hidden rounded-full bg-black/50" aria-hidden="true">
                        <span className="block h-full bg-amber-400" style={{ width: `${(gateHp / gateMax) * 100}%` }} />
                      </span>
                    )}
                    {isReachable && (
                      <span className="pointer-events-none absolute inset-0 flex items-center justify-center bg-blue-500/35" aria-hidden="true">
                        <span className="h-[26%] w-[26%] rounded-full bg-white/85 shadow" />
                      </span>
                    )}
                    {isTarget && (
                      <span
                        className="pointer-events-none absolute right-[2%] top-[2%] z-20 rounded-full bg-red-700 px-1 py-px text-[9px] font-black leading-none text-white shadow"
                        aria-hidden="true"
                      >
                        {forecast.hit}%
                      </span>
                    )}
                    {selected && x === selected.x && y === selected.y && (
                      <span className="pointer-events-none absolute inset-0 z-10 shadow-[inset_0_0_0_3px_#facc15]" aria-hidden="true" />
                    )}
                    {unit && unit.id === actingId && (
                      <span className="acting-tile pointer-events-none absolute inset-0 z-10 bg-amber-300/25" aria-hidden="true" />
                    )}
                  </button>
                );
              }),
            )}
          </div>

          <div className="pointer-events-none absolute inset-0">
            <div
              className="absolute left-0 top-0 flex flex-col items-center justify-center"
              style={{
                width: `${100 / COLS}%`,
                height: `${100 / ROWS}%`,
                transform: `translate(${wagon.x * 100}%, ${wagon.y * 100}%)`,
              }}
              aria-hidden="true"
            >
              <div className="relative h-[82%] w-[92%]">
                <WagonSprite wagon={wagon} />
                {wagon.hp > 0 && (
                  <span className="absolute -right-1 -top-1 flex items-center gap-0.5 rounded-full bg-amber-950/90 px-1.5 py-px text-[10px] font-black leading-none text-amber-100 ring-1 ring-amber-400/80">
                    <Package className="h-2.5 w-2.5" aria-hidden="true" />
                    {wagon.arrows}
                  </span>
                )}
              </div>
              {wagon.hp > 0 && wagon.hp < wagon.maxHp && (
                <span className="mt-[2%] block h-[9%] min-h-[3px] w-[88%] overflow-hidden rounded-full bg-black/55">
                  <span className="block h-full bg-orange-400" style={{ width: `${(wagon.hp / wagon.maxHp) * 100}%` }} />
                </span>
              )}
            </div>
            {piles.map((pile) => (
              <div
                key={pile.id}
                className="absolute left-0 top-0"
                style={{
                  width: `${100 / COLS}%`,
                  height: `${100 / ROWS}%`,
                  transform: `translate(${pile.x * 100}%, ${pile.y * 100}%)`,
                }}
                aria-hidden="true"
              >
                <PileMarker pile={pile} />
              </div>
            ))}
            {units.map((unit) => {
              const hpPct = Math.max(0, (unit.hp / unit.maxHp) * 100);
              const exhausted = unit.faction === humanFaction && unit.acted && phase === "player";
              const ready = unit.faction === humanFaction && !unit.acted && phase === "player";
              const acting = unit.id === actingId;
              const dimmed = phase === "enemy" && actingId !== null && !acting;
              return (
                <div
                  key={unit.id}
                  className="absolute left-0 top-0 flex flex-col items-center justify-center"
                  style={{
                    width: `${100 / COLS}%`,
                    height: `${100 / ROWS}%`,
                    transform: `translate(${unit.x * 100}%, ${unit.y * 100}%)`,
                    transition: "transform 0.38s ease-in-out, opacity 0.25s ease-in-out",
                    opacity: exhausted ? 0.5 : dimmed ? 0.45 : 1,
                    filter: exhausted || dimmed ? "saturate(0.35)" : undefined,
                    zIndex: acting ? 30 : undefined,
                  }}
                >
                  <div className={`relative h-[78%] w-[86%] transition-transform duration-200 ${ready && selectedId !== unit.id ? "ready-bob" : ""} ${acting ? "scale-110" : ""}`}>
                    <UnitSprite unit={unit} />
                    {acting && (
                      <span
                        className={`acting-tag absolute left-1/2 z-30 whitespace-nowrap rounded-full bg-amber-400 px-2 py-0.5 text-[11px] font-black leading-tight text-amber-950 shadow-lg ring-2 ring-amber-700 ${unit.y === 0 ? "top-full mt-1" : "-top-7"}`}
                        aria-hidden="true"
                      >
                        ▼ {unit.name}
                      </span>
                    )}
                    {unit.level > 1 && (
                      <span className="absolute -right-1 -top-1 flex h-4 w-4 items-center justify-center rounded-full bg-amber-400 text-[9px] font-black text-amber-950 ring-1 ring-amber-700">
                        {unit.level}
                      </span>
                    )}
                    {unit.shaken && (
                      <span className="absolute -left-1 -top-1 flex h-4 w-4 items-center justify-center rounded-full bg-purple-600 text-[10px] font-black text-white ring-1 ring-purple-900">
                        !
                      </span>
                    )}
                    {unit.overwatch && (
                      <span className="absolute -bottom-0.5 -left-1 flex h-4 w-4 items-center justify-center rounded-full bg-amber-500 text-amber-950 ring-1 ring-amber-800" aria-hidden="true">
                        <Crosshair className="h-2.5 w-2.5" />
                      </span>
                    )}
                    {unit.braced && (
                      <span className="absolute -bottom-0.5 -right-1 flex h-4 w-4 items-center justify-center rounded-full bg-cyan-600 text-white ring-1 ring-cyan-900">
                        <Shield className="h-2.5 w-2.5" aria-hidden="true" />
                      </span>
                    )}
                  </div>
                  <span className="mt-[2%] block h-[9%] min-h-[3px] w-[88%] overflow-hidden rounded-full bg-black/55">
                    <span
                      className={`block h-full ${hpPct > 50 ? "bg-green-400" : hpPct > 25 ? "bg-amber-400" : "bg-red-500"}`}
                      style={{ width: `${hpPct}%` }}
                    />
                  </span>
                </div>
              );
            })}
            {floats.map((f, i) => (
              <span
                key={f.id}
                className={`float-damage absolute z-20 whitespace-nowrap text-[13px] font-black drop-shadow-[0_1px_2px_rgba(0,0,0,0.85)] ${FLOAT_COLORS[f.kind]}`}
                style={{
                  left: `${Math.min(88, Math.max(12, ((f.x + 0.5) / COLS) * 100))}%`,
                  top: `${((f.y + 0.25) / ROWS) * 100}%`,
                  animationDelay: `${i * 0.12}s`,
                }}
              >
                {f.text}
              </span>
            ))}
          </div>

          {phase === "enemy" && (
            <div className="pointer-events-none absolute inset-x-0 top-2 z-20 flex justify-center">
              <span className="font-heraldic rounded-full bg-red-950/85 px-4 py-1 text-sm font-bold tracking-widest text-red-100">
                {role === "defender" ? "BESIEGERS' TURN" : "DEFENDERS' TURN"}
              </span>
            </div>
          )}
        </div>
        {eventToast && !showSetup && !showHelp && !showLog && !showCampaign && phase !== "won" && phase !== "lost" && (
          <div className="pointer-events-none absolute inset-x-3 bottom-2 z-30 flex justify-center">
            <button
              type="button"
              key={eventToast.id}
              onClick={dismissEvent}
              onPointerDown={(e) => e.stopPropagation()}
              aria-label={`Event: ${eventToast.lines.join(" ")} Tap to dismiss.`}
              className="event-toast pointer-events-auto w-full max-w-md rounded-2xl bg-black/85 px-4 py-3 text-left text-amber-50 shadow-xl ring-1 ring-amber-300/60 backdrop-blur-sm"
            >
              {eventToast.lines.map((line, i) => (
                <span key={i} className="block whitespace-normal break-words text-sm font-semibold leading-snug">
                  {line}
                </span>
              ))}
              <span className="mt-1 flex items-center gap-1 text-[11px] font-bold uppercase tracking-wide text-amber-300/90" aria-hidden="true">
                <X className="h-3 w-3" /> Tap to dismiss{phase === "enemy" ? " · hurries the enemy on" : ""}
              </span>
            </button>
          </div>
        )}
        {view.scale > 1.01 && !eventToast && (
          <span className="pointer-events-none absolute bottom-1 right-1 z-20 rounded-full bg-black/65 px-2 py-0.5 text-[11px] font-bold text-white" aria-hidden="true">
            {Math.round(view.scale * 100)}% · drag to pan · double-tap to fit
          </span>
        )}
        </div>
      </OneScreen.Fill>

      <button
        type="button"
        onClick={() => setShowLog(true)}
        aria-label={`Latest battle report: ${log[0]} Tap to read the full battle log.`}
        className="mx-3 mb-1 flex h-12 shrink-0 items-center gap-2 overflow-hidden rounded-xl bg-[var(--surface)] px-3 py-1.5 text-left ring-1 ring-[var(--border)]"
      >
        <ScrollText className="h-4 w-4 shrink-0 text-[var(--dim)]" aria-hidden="true" />
        <span className="line-clamp-2 min-w-0 flex-1 whitespace-normal break-words text-sm font-medium leading-snug" role="status">
          {log[0]}
        </span>
        <span className="shrink-0 text-xs font-bold text-[var(--accent)]">Log</span>
      </button>

      {/* Fixed-height dock: opening soldier/gate/wagon details scrolls
          inside this panel instead of shrinking the battlefield, so the
          map keeps its size, position and zoom level and is never covered. */}
      <section className="mx-3 mb-3 flex h-[10.5rem] shrink-0 gap-2 rounded-2xl bg-[var(--surface)] p-3 shadow-sm ring-1 ring-[var(--border)]">
        <div className="min-h-0 min-w-0 flex-1 overflow-y-auto pr-0.5">
          {inspectGate && gateHp > 0 ? (
            <>
              <h2 className="font-heraldic text-base font-bold">The Castle Gate</h2>
              <p className="flex items-center gap-1 text-sm">
                <Heart className="h-4 w-4 text-red-500" aria-hidden="true" /> {gateHp}/{gateMax} HP
                <span className="text-[var(--dim)]">· armour {gateDef(gateHp, gateMax)} (splinters as it weakens)</span>
              </p>
              <p className="mt-1 text-[13px] leading-snug text-[var(--dim)]">
                {role === "defender"
                  ? `Two tiles wide. Your garrison can sally out through it and fall back in; the besiegers cannot pass until it falls. Melee deals +${GATE_SIEGE_BONUS} siege damage against it, and their archers loose fire arrows. You hold ${oil} cauldrons of boiling oil — pour them on troops at the wall foot.`
                  : `Two tiles wide. Melee deals +${GATE_SIEGE_BONUS} siege damage; archers can loose fire arrows. Defenders can sally out through it — you cannot pass until it falls. The two-tile fords flank the moat, and the hills beyond give archers range and cover.`}
              </p>
              <p className="mt-1 text-[13px] font-semibold">
                Castle stores: {castleArrows}/{castleArrowsMax} arrows
                <span className="font-normal text-[var(--dim)]">
                  {role === "defender"
                    ? " — your archers refill from these inside the courtyard; when they run dry they must loot fallen quivers or fight with daggers."
                    : " — defender archers refill from these; when they run dry they must loot fallen quivers or fight with daggers."}
                </span>
              </p>
            </>
          ) : inspectWagon ? (
            <>
              <h2 className="font-heraldic flex items-center gap-1.5 text-base font-bold">
                <Package className="h-4 w-4" aria-hidden="true" /> {role === "defender" ? "Besiegers' Supply Wagon" : "Supply Wagon"}
              </h2>
              {wagon.hp > 0 ? (
                <>
                  <p className="flex items-center gap-1 text-sm">
                    <Heart className="h-4 w-4 text-red-500" aria-hidden="true" /> {wagon.hp}/{wagon.maxHp} HP
                    <span className="text-[var(--dim)]">
                      · {wagon.arrows}/{wagon.maxArrows} arrows aboard
                    </span>
                  </p>
                  <p className="mt-1 text-[13px] leading-snug text-[var(--dim)]">
                    {role === "defender"
                      ? "Besieger archers refill their quivers beside the wagon, and the stock is finite. Sally out and hack it apart — whatever arrows remain aboard are lost, and their bows fall silent. Fallen archers, friend or foe, also leave lootable arrows where they fell."
                      : `Your archers refill their quivers (up to ${CLASS_STATS.archer.maxAmmo}) standing beside the wagon — it takes their whole turn, and the stock is finite. Guard it: defenders who reach it will hack it apart and the arrows aboard are lost. Fallen archers, friend or foe, also leave lootable arrows where they fell.`}
                  </p>
                </>
              ) : (
                <p className="mt-1 text-[13px] leading-snug text-[var(--dim)]">
                  {role === "defender"
                    ? "Wrecked. Whatever arrows remained aboard are lost — the besieger archers must now loot fallen quivers or fight with daggers."
                    : "Wrecked. Whatever arrows remained aboard are lost — your archers must now loot fallen quivers, friend or foe, or fight with daggers."}
                </p>
              )}
            </>
          ) : selected && selectedStats ? (
            <>
              <h2 className="font-heraldic break-words text-[15px] font-bold leading-tight">
                {selected.name}
                <span className="ml-2 text-[11px] font-semibold text-[var(--dim)]">
                  {CLASS_STATS[selected.cls].label} · {selected.trait}
                  {selected.faction === humanFaction
                    ? ` · Lv ${selected.level}`
                    : selected.faction === "enemy"
                      ? " · Defender"
                      : " · Besieger"}
                  {selected.overwatch ? " · on overwatch" : selected.braced ? " · braced" : ""}
                  {selected.shaken ? " · shaken" : ""}
                  {selectedStats.wounded ? " · wounded" : ""}
                  {selected.faction === humanFaction && phase === "player"
                    ? selected.acted
                      ? " · acted"
                      : " · ready"
                    : ""}
                </span>
              </h2>
              <div className="mt-0.5 flex flex-wrap items-center gap-x-2 gap-y-0.5">
                <span className="h-2.5 w-8 shrink-0 overflow-hidden rounded-full bg-black/20">
                  <span
                    className={`block h-full ${selected.hp / selected.maxHp > 0.5 ? "bg-green-500" : selected.hp / selected.maxHp > 0.25 ? "bg-amber-500" : "bg-red-500"}`}
                    style={{ width: `${(selected.hp / selected.maxHp) * 100}%` }}
                  />
                </span>
                <span className="whitespace-nowrap text-[13px] font-bold">
                  {selected.hp}/{selected.maxHp} HP
                </span>
                {selected.faction === humanFaction && (
                  <span className="text-[11px] text-[var(--dim)]">
                    XP {selected.xp}/80 · Lv {selected.level + 1} next ·{" "}
                    {selected.bandages > 0 ? "field dressing ready" : "field dressing used"}
                  </span>
                )}
                <span className="whitespace-nowrap text-[11px] text-[var(--dim)]">
                  Morale {selected.morale} · Stamina {selected.stamina}
                  {selected.bleeding ? " · BLEEDING" : ""}
                  {selected.cls === "catapult" ? ` · ${selected.fireShot ? "fire pots loaded" : "stone loaded"}` : ""}
                </span>
              </div>
              <div
                className="mt-1 grid grid-cols-4 gap-1"
                aria-label={`All stats for ${selected.name}`}
              >
                <StatChip
                  onExplain={setStatNote}
                  label="ATK"
                  value={String(selected.atk)}
                  sub={
                    selected.cls === "archer"
                      ? "dagger 5"
                      : `gate +${GATE_SIEGE_BONUS}`
                  }
                  explain={
                    selected.cls === "archer"
                      ? "Bow attack power; dagger attack power 5 when cornered"
                      : `Attack power; +${GATE_SIEGE_BONUS} siege damage against the gate`
                  }
                />
                <StatChip
                  onExplain={setStatNote}
                  label="Skill"
                  value={`${selectedStats.skill}%`}
                  sub="to hit"
                  explain={`Base hit chance before cover, distance, weather and flanking (class ${CLASS_STATS[selected.cls].skill}${selected.skillMod ? `, modifier ${selected.skillMod > 0 ? "+" : ""}${selected.skillMod}` : ""}${selected.level > 1 ? `, level +${Math.min(6, (selected.level - 1) * 2)}` : ""}${selected.shaken ? ", shaken −15" : ""}${selectedStats.wounded ? ", wounded −8" : ""})`}
                />
                <StatChip
                  onExplain={setStatNote}
                  label="Crit"
                  value={`${selectedStats.crit}%`}
                  sub="on a hit"
                  explain="Chance a connecting hit is critical: half armour, half again the damage, extra armour wear"
                />
                <StatChip
                  onExplain={setStatNote}
                  label="Block"
                  value={`${selectedStats.block}%`}
                  sub={
                    selected.braced
                      ? "braced"
                      : selectedStats.shieldWall
                        ? "shield wall"
                        : selected.cls === "archer"
                          ? "dodge"
                          : "parry"
                  }
                  explain="Chance a connecting melee hit is blocked, parried or dodged (braced and shield-wall bonuses included)"
                />
                <StatChip
                  onExplain={setStatNote}
                  label="Armour"
                  value={`${selected.armor}/${selected.maxArmor}`}
                  sub={`${"●".repeat(selected.armorWear)}${"○".repeat(Math.max(0, selected.wearMax - selected.armorWear))} ${selected.armorWear}/${selected.wearMax}`}
                  explain={`Armour absorbs ${selected.armor} damage per hit${selected.armor < selected.maxArmor ? " (cracked)" : ""}; ${selected.armorWear} of ${selected.wearMax} dents toward cracking and losing 1 protection`}
                />
                <StatChip
                  onExplain={setStatNote}
                  label="MOV"
                  value={
                    selectedStats.effectiveMov === selected.mov
                      ? String(selected.mov)
                      : `${selectedStats.effectiveMov}/${selected.mov}`
                  }
                  sub={
                    selectedStats.effectiveMov === selected.mov
                      ? "tiles"
                      : `base ${selected.mov}`
                  }
                  explain="Movement points per turn. Forest, hills and fords cost 2 to enter, mud costs 3; shaken or wounded −1."
                />
                <StatChip
                  onExplain={setStatNote}
                  label="Range"
                  value={
                    selected.cls === "archer"
                      ? `${selected.minRange}–${effectiveMaxRange(selected, weather)}`
                      : String(selected.minRange)
                  }
                  sub={
                    selected.cls === "archer"
                      ? selectedStats.elevated
                        ? "high +1"
                        : weather === "fog"
                          ? "fog −1"
                          : "dagger@1"
                      : "adjacent"
                  }
                  explain={
                    selected.cls === "archer"
                      ? "Bow range in tiles (needs line of sight); dagger against adjacent enemies"
                      : "Melee range in tiles"
                  }
                />
                {selected.cls === "archer" ? (
                  <StatChip
                    onExplain={setStatNote}
                    label="Arrows"
                    value={`${selected.ammo}/${selected.maxAmmo}`}
                    sub={
                      selected.ammo <= 0
                        ? "empty!"
                        : selected.ammo <= 3
                          ? "running low"
                          : `terr. ${selectedStats.terrainDef > 0 ? "+" : ""}${selectedStats.terrainDef}`
                    }
                    explain={`Arrows in quiver (capacity ${selected.maxAmmo}). Loot fallen archers or refill at ${selected.faction === "player" ? "the supply wagon" : "the castle stores"}. Standing on ${selectedStats.terrainName} (${selectedStats.terrainDef >= 0 ? "+" : ""}${selectedStats.terrainDef} protection).`}
                  />
                ) : (
                  <StatChip
                    onExplain={setStatNote}
                    label="Terrain"
                    value={{ "Shallow ford": "Ford", "Broken gate": "Gate", Courtyard: "Court" }[selectedStats.terrainName] ?? selectedStats.terrainName}
                    sub={`${selectedStats.terrainDef > 0 ? "+" : ""}${selectedStats.terrainDef} prot.`}
                    explain={`Standing on ${selectedStats.terrainName}: ${selectedStats.terrainDef >= 0 ? "+" : ""}${selectedStats.terrainDef} armour-equivalent protection`}
                  />
                )}
              </div>
              <p className="mt-1.5 whitespace-normal break-words text-sm leading-snug text-[var(--dim)]">
                {statNote ??
                  (selected.faction === humanFaction && phase === "player" && !selected.acted
                  ? oilVictims.length > 0
                    ? `Besiegers at the wall foot — pour boiling oil (${oil} cauldrons left, once per turn), or tap a red-ringed target to fight instead.`
                    : lootGain > 0
                      ? `${lootGain} arrows in reach — Loot takes the turn. Or tap a red-ringed target to shoot instead.`
                      : storesGain > 0 && selected.ammo <= 6
                        ? `Inside the castle — Refill +${storesGain} arrows from the stores (${castleArrows} in store), or climb back to the battlements.`
                        : wagonGain > 0 && selected.ammo <= 6
                          ? `Beside the supply wagon — Resupply +${wagonGain} arrows (${wagon.arrows} aboard), or move and shoot.`
                          : bestForecast
                            ? `Best shot: ${bestForecastName} — ${bestForecast[1].hit}% hit, ${bestForecast[1].block}% blocked, ${bestForecast[1].crit}% crit, ${bestForecast[1].minDmg}–${bestForecast[1].maxDmg} dmg. Tap a red-ringed target.`
                            : movedFrom
                              ? selected.cls === "archer"
                                ? "No target in range or line of sight — Overwatch to shoot the first enemy who moves into range."
                                : "No target in range or line of sight — Brace to raise your shield."
                              : selected.cls === "archer" && selected.ammo <= 0
                                ? role === "defender"
                                  ? `Out of arrows! Refill from the castle stores inside the courtyard, or loot a fallen archer's quiver — dagger only until then.`
                                  : `Out of arrows! Loot a fallen archer's quiver${wagon.hp > 0 ? " or refill at the supply wagon" : ""} — dagger only until then.`
                                : selected.cls === "messenger"
                                  ? "Ride south off the bottom edge to summon the relief army 5 turns sooner — the besiegers will try to stop you."
                                  : "Tap a blue tile to move. Forest and walls block arrows."
                  : CLASS_STATS[selected.cls].blurb)}
              </p>
              {!statNote && (
                <p className="mt-1 text-xs text-[var(--dim)]">Tap any stat above to read what it means.</p>
              )}
            </>
          ) : (
            <>
              <h2 className="font-heraldic flex items-center gap-1.5 text-base font-bold">
                <Flag className="h-4 w-4" aria-hidden="true" /> {role === "defender" ? "Hold the castle" : "Storm the castle"}
              </h2>
              <p className="mt-1 text-[13px] leading-snug text-[var(--dim)]">
                {phase === "deploy"
                  ? role === "defender"
                    ? `Deployment at ${CASTLES[campaign.castleLevel]}: tap a red garrison unit, then a courtyard tile to reposition or swap (archers may also take the battlements). Then Begin the Defence.`
                    : `Deployment at ${CASTLES[campaign.castleLevel]}: tap a unit, then a tile in the bottom three rows to reposition or swap. Then Begin Assault.`
                  : phase === "player"
                    ? role === "defender"
                      ? `Tap a red unit to see all its stats, move and attack — red badges show hit chance. ${readyCount} of ${humanAlive.length} ready. Hold until the relief army arrives on turn ${reliefTurn}, break the besiegers, or starve them out (their food ${Math.max(0, playerFood)} days). Keep Morvain and the keep safe!`
                      : `Tap a blue unit to see all its stats, move and attack — red badges show hit chance. ${readyCount} of ${humanAlive.length} ready. Defeat Captain Morvain, seize the keep, or starve them out (castle food ${Math.max(0, castleFood)} days).`
                    : role === "defender"
                      ? "The besiegers are making their move…"
                      : "The defenders are making their move…"}
              </p>
              <p className="mt-1 text-[13px] font-semibold">
                Arrows: wagon {wagon.hp > 0 ? `${wagon.arrows}/${wagon.maxArrows}` : "wrecked"} ·
                castle stores {castleArrows}/{castleArrowsMax}
                {piles.length > 0 && (
                  <span className="font-normal text-[var(--dim)]">
                    {" "}· {piles.reduce((sum, pile) => sum + pile.arrows, 0)} lootable on the field
                  </span>
                )}
                {statsLine && <span className="font-normal text-[var(--dim)]"> · Record {statsLine}</span>}
              </p>
            </>
          )}
        </div>

        <div className="flex min-h-0 w-[6.5rem] shrink-0 flex-col gap-2">
          <div className="flex min-h-0 flex-1 flex-col gap-2 overflow-y-auto [&>*]:shrink-0">
          {(selected || inspectGate || inspectWagon) && !movedFrom && (
            <button
              type="button"
              aria-label={selected ? `Close details for ${selected.name}` : "Close details panel"}
              onClick={() => {
                setSelectedId(null);
                setInspectGate(false);
                setInspectWagon(false);
              }}
              className="flex shrink-0 items-center justify-center gap-1 rounded-xl bg-[var(--bg)] px-2 py-1.5 text-sm font-bold ring-1 ring-[var(--border)]"
            >
              <X className="h-4 w-4" aria-hidden="true" /> Close
            </button>
          )}
          {selected?.faction === humanFaction && phase === "player" && !selected.acted && lootGain > 0 && (
            <button
              type="button"
              aria-label={`Loot ${lootGain} arrows from fallen archers beside ${selected.name} (takes the whole turn)`}
              onClick={onLoot}
              className="flex items-center justify-center gap-1 rounded-xl bg-amber-500 px-2 py-2 text-sm font-black text-amber-950 shadow ring-1 ring-amber-700"
            >
              <Crosshair className="h-4 w-4" aria-hidden="true" /> Loot +{lootGain}
            </button>
          )}
          {selected?.faction === humanFaction && phase === "player" && !selected.acted && wagonGain > 0 && (
            <button
              type="button"
              aria-label={`Resupply ${selected.name} with ${wagonGain} arrows from the supply wagon, ${wagon.arrows} aboard (takes the whole turn)`}
              onClick={onResupply}
              className="flex items-center justify-center gap-1 rounded-xl bg-amber-500 px-2 py-2 text-sm font-black text-amber-950 shadow ring-1 ring-amber-700"
            >
              <Package className="h-4 w-4" aria-hidden="true" /> Resupply +{wagonGain}
            </button>
          )}
          {selected?.faction === humanFaction && phase === "player" && !selected.acted && storesGain > 0 && (
            <button
              type="button"
              aria-label={`Refill ${selected.name} with ${storesGain} arrows from the castle stores, ${castleArrows} in store (takes the whole turn)`}
              onClick={onStoresResupply}
              className="flex items-center justify-center gap-1 rounded-xl bg-amber-500 px-2 py-2 text-sm font-black text-amber-950 shadow ring-1 ring-amber-700"
            >
              <Castle className="h-4 w-4" aria-hidden="true" /> Refill +{storesGain}
            </button>
          )}
          {selected?.faction === humanFaction && phase === "player" && !selected.acted &&
            oilVictims.map((victim) => (
              <button
                key={victim.id}
                type="button"
                aria-label={`Pour boiling oil on ${victim.name} with ${selected.name}: ${Math.max(2, 8 - victim.armor)} damage and bleeding, ${oil} cauldrons left, once per turn (takes the turn)`}
                onClick={() => onPourOil(victim)}
                className="flex items-center justify-center gap-1 rounded-xl bg-orange-600 px-2 py-2 text-sm font-black text-white shadow"
              >
                <Flame className="h-4 w-4" aria-hidden="true" /> Oil: {victim.name}
              </button>
            ))}
          {canSendMessenger && (
            <button
              type="button"
              aria-label="Send the messenger riding south to summon the relief army 5 turns sooner. You steer him; if he is killed, relief comes 5 turns later instead."
              onClick={onSendMessenger}
              className="flex items-center justify-center gap-1 rounded-xl bg-[var(--bg)] px-2 py-2 text-sm font-bold ring-1 ring-[var(--border)]"
            >
              <Flag className="h-4 w-4" aria-hidden="true" /> Send messenger
            </button>
          )}
          {selected?.faction === humanFaction && phase === "player" && !selected.acted && healTarget && (
            <button type="button" onClick={onHeal}
              aria-label={`Heal ${healTarget.name} with ${selected.name}: +8 HP and stop bleeding (takes the turn)`}
              className="flex items-center justify-center gap-1 rounded-xl bg-emerald-600 px-2 py-2 text-sm font-black text-white shadow">
              <Bandage className="h-4 w-4" aria-hidden="true" /> Heal {healTarget.name.split(" ").pop()}
            </button>
          )}
          {selected?.faction === humanFaction && phase === "player" && !selected.acted && carryTarget && (
            <button type="button" onClick={onCarry}
              aria-label={`Carry wounded ${carryTarget.name} off the field to safety with ${selected.name} (takes the turn)`}
              className="flex items-center justify-center gap-1 rounded-xl bg-teal-700 px-2 py-2 text-sm font-black text-white shadow">
              Carry {carryTarget.name.split(" ").pop()} off
            </button>
          )}
          {selected?.faction === humanFaction && phase === "player" && !selected.acted && ladderTile && (
            <button type="button" onClick={onLadder}
              aria-label={`Raise a ladder against the wall with ${selected.name} so comrades can climb onto the battlements (takes the turn)`}
              className="flex items-center justify-center gap-1 rounded-xl bg-amber-600 px-2 py-2 text-sm font-black text-white shadow">
              Raise ladder
            </button>
          )}
          {selected?.cls === "catapult" && phase === "player" && !selected.acted && (
            <button type="button"
              onClick={() => setUnits(units.map((u) => (u.id === selected.id ? { ...u, fireShot: !u.fireShot } : u)))}
              aria-label={selected.fireShot ? "Load stone instead of fire pots" : "Load fire pots: shots can set gate, village, fields and forest alight (rain prevents it)"}
              className="flex items-center justify-center gap-1 rounded-xl bg-orange-600 px-2 py-2 text-sm font-black text-white shadow">
              <Flame className="h-4 w-4" aria-hidden="true" /> {selected.fireShot ? "Stone" : "Fire pots"}
            </button>
          )}
          {selected?.faction === humanFaction &&
            phase === "player" &&
            !selected.acted &&
            selected.bandages > 0 &&
            selected.hp < selected.maxHp && (
              <button
                type="button"
                aria-label={`Use ${selected.name}'s field dressing: heal up to 6 HP instead of attacking (one per person)`}
                onClick={onBandage}
                className="flex items-center justify-center gap-1 rounded-xl bg-emerald-600 px-2 py-2 text-sm font-black text-white shadow"
              >
                <Bandage className="h-4 w-4" aria-hidden="true" /> Dress wounds
              </button>
            )}
          {selected?.faction === humanFaction && phase === "player" && !selected.acted && (
            <div className="flex gap-2">
              {movedFrom && (
                <button
                  type="button"
                  aria-label="Undo move"
                  onClick={() => {
                    setUnits(units.map((u) => (u.id === selected.id ? { ...u, x: movedFrom.x, y: movedFrom.y } : u)));
                    setMovedFrom(null);
                    setMovedCost(0);
                  }}
                  className="flex flex-1 items-center justify-center gap-1 rounded-xl bg-[var(--bg)] px-2 py-2 text-sm font-bold ring-1 ring-[var(--border)]"
                >
                  <Undo2 className="h-4 w-4" aria-hidden="true" /> Undo
                </button>
              )}
              <button
                type="button"
                aria-label={
                  selected.cls === "archer"
                    ? `Put ${selected.name} on overwatch: shoot the first ${role === "defender" ? "besieger" : "defender"} who moves into range and line of sight during their turn`
                    : `Brace with ${selected.name}: raise shield, much better at blocking until next turn`
                }
                onClick={() => finishActivation(selected.id, units, true)}
                className="flex flex-1 items-center justify-center gap-1 rounded-xl bg-[var(--bg)] px-2 py-2 text-sm font-bold ring-1 ring-[var(--border)]"
              >
                {selected.cls === "archer" ? (
                  <>
                    <Crosshair className="h-4 w-4" aria-hidden="true" /> Overwatch
                  </>
                ) : selected.cls === "ram" || selected.cls === "catapult" || selected.cls === "tower" ? (
                  <>
                    <Shield className="h-4 w-4" aria-hidden="true" /> Hold
                  </>
                ) : (
                  <>
                    <Shield className="h-4 w-4" aria-hidden="true" /> Brace
                  </>
                )}
              </button>
            </div>
          )}
          {phase === "player" && (
            <button type="button" onClick={onBlockade}
              aria-label={role === "defender"
                ? `Hold out for a day: both sides eat (castle food ${Math.max(0, castleFood)} days, besiegers ${Math.max(0, playerFood)} days), hunger saps besieger morale, your garrison rests, weather may turn`
                : `Blockade for a day: both sides eat (your food ${Math.max(0, playerFood)} days, castle ${Math.max(0, castleFood)} days), hunger saps defender morale, weather may turn`}
              className="flex items-center justify-center gap-1 rounded-xl bg-[var(--bg)] px-2 py-2 text-sm font-bold ring-1 ring-[var(--border)]">
              <Wheat className="h-4 w-4" aria-hidden="true" /> {role === "defender" ? "Hold out a day" : "Blockade a day"}
            </button>
          )}
          </div>
          <button
            type="button"
            onClick={() => {
              if (phase === "deploy") {
                setPhase("player");
                setSelectedId(null);
                pushLog([
                  role === "defender"
                    ? `The siege of ${CASTLES[campaign.castleLevel]} begins! Hold the walls until the relief army arrives on turn ${reliefTurn} — or break the besiegers, or starve them out. Send the messenger to bring relief sooner.`
                    : `The assault on ${CASTLES[campaign.castleLevel]} begins! Defeat Captain Morvain, seize the keep, or starve them out before the relief army arrives.`,
                ]);
              } else onEndTurn();
            }}
            disabled={phase !== "player" && phase !== "deploy"}
            className={`font-heraldic shrink-0 rounded-xl px-3 py-2.5 text-base font-black tracking-wide shadow ${
              phase !== "player"
                ? "bg-[var(--bg)] text-[var(--dim)]"
                : confirmEnd
                  ? "bg-red-600 text-white"
                  : readyCount === 0
                    ? "animate-pulse bg-[var(--accent)] text-[var(--on-accent)]"
                    : "bg-[var(--accent)] text-[var(--on-accent)]"
            }`}
          >
            {phase === "deploy"
              ? role === "defender"
                ? "Begin the Defence"
                : "Begin Assault"
              : phase === "enemy"
                ? role === "defender"
                  ? "Besiegers…"
                  : "Defending…"
                : confirmEnd
                  ? `End anyway? (${readyCount} ready)`
                  : "End Turn"}
          </button>
        </div>
      </section>

      {showSetup && (
        <div className="fixed inset-0 z-40 flex items-end justify-center bg-black/60 p-3 pb-safe sm:items-center" role="dialog" aria-label="Choose your side and company">
          <div className="flex max-h-[92dvh] w-full max-w-md flex-col rounded-2xl bg-[var(--surface)] p-5 text-[var(--text)] shadow-xl">
            <h2 className="font-heraldic shrink-0 text-xl font-black">
              {setupRole === "defender" ? `Defend ${CASTLES[campaign.castleLevel]}` : `Besiege ${CASTLES[campaign.castleLevel]}`}
            </h2>
            <div className="mt-3 flex gap-2" role="group" aria-label="Play as attacker or defender">
              <button type="button" aria-pressed={setupRole === "attacker"} onClick={() => setSetupRole("attacker")}
                className={`flex flex-1 items-center justify-center gap-1.5 rounded-full px-3 py-2.5 text-sm font-black ${setupRole === "attacker" ? "bg-blue-700 text-white" : "bg-[var(--bg)] ring-1 ring-[var(--border)]"}`}>
                <Swords className="h-4 w-4" aria-hidden="true" /> Attack the castle
              </button>
              <button type="button" aria-pressed={setupRole === "defender"} onClick={() => setSetupRole("defender")}
                className={`flex flex-1 items-center justify-center gap-1.5 rounded-full px-3 py-2.5 text-sm font-black ${setupRole === "defender" ? "bg-red-700 text-white" : "bg-[var(--bg)] ring-1 ring-[var(--border)]"}`}>
                <Shield className="h-4 w-4" aria-hidden="true" /> Defend the castle
              </button>
            </div>
            <p className="mt-2 whitespace-normal break-words text-sm leading-snug text-[var(--dim)]">
              {setupRole === "defender" ? (
                <>
                  You command the red garrison — Captain Morvain, gate knights, castle soldiers and
                  wall archers — against a besieging company with a ram and catapult. Hold until the
                  relief army arrives on turn {RELIEF_TURN}, break the besiegers, or starve them out.
                  Pour boiling oil from the walls, sally through the gate, wreck their supply wagon,
                  and send the messenger south to bring relief sooner. Difficulty sets the strength
                  of the besiegers. Then deploy your garrison inside the castle.
                </>
              ) : (
                <>
                  Choose your company within a budget of {COMPANY_BUDGET} points, then deploy them in
                  the rear rows. Veterans keep their level and experience between castles.
                  {campaign.roster.length > 0 && ` Your veterans: ${campaign.roster.map((r) => `${r.name} (Lv ${r.level})`).join(", ")}.`}
                </>
              )}
            </p>
            <div className="mt-3 flex gap-2" role="group" aria-label="Difficulty">
              {DIFFICULTIES.map((d) => (
                <button key={d} type="button" aria-pressed={difficulty === d} onClick={() => setDifficulty(d)}
                  className={`flex-1 rounded-full px-3 py-2 text-sm font-bold ${difficulty === d ? "bg-[var(--accent)] text-[var(--on-accent)]" : "bg-[var(--bg)] ring-1 ring-[var(--border)]"}`}>
                  {DIFFICULTY_LABEL[d]}
                </button>
              ))}
            </div>
            {setupRole === "defender" ? (
              <ul className="mt-3 min-h-0 flex-1 space-y-2 overflow-y-auto pr-1" aria-label="Your garrison">
                {[
                  ["Captain Morvain", "Your champion. If he falls, the castle falls — his presence steadies nearby defenders."],
                  ["Gate Knights ×2", "Plate armour at the gatehouse. Sally out to break up the assault, then fall back inside."],
                  ["Castle Soldiers ×4", "Mail and shield in the courtyard. Hold the gate, plug breaches, hunt the ram crew."],
                  ["Wall Archers ×4", "On the battlements and towers. Refill from the finite castle stores, loot fallen quivers, overwatch the road."],
                  ["Boiling oil ×3 cauldrons", "Pour on besiegers hugging the wall or gate — once per turn, devastating and starts bleeding."],
                  ["The messenger", "Send him riding south when you choose: escape brings relief 5 turns sooner, death delays it 5 turns."],
                ].map(([title, blurb]) => (
                  <li key={title} className="rounded-xl bg-[var(--bg)] px-3 py-2 ring-1 ring-[var(--border)]">
                    <span className="block whitespace-normal break-words text-sm font-bold">{title}</span>
                    <span className="block whitespace-normal break-words text-xs leading-snug text-[var(--dim)]">{blurb}</span>
                  </li>
                ))}
              </ul>
            ) : (
            <ul className="mt-3 min-h-0 flex-1 space-y-2 overflow-y-auto pr-1">
              {(Object.keys(COMPANY_COST) as UnitClass[]).map((cls) => {
                const count = company[cls] ?? 0;
                return (
                  <li key={cls} className="flex items-center gap-2 rounded-xl bg-[var(--bg)] px-3 py-2 ring-1 ring-[var(--border)]">
                    <span className="min-w-0 flex-1">
                      <span className="block whitespace-normal break-words text-sm font-bold">{CLASS_STATS[cls].label} · {COMPANY_COST[cls]} pts</span>
                      <span className="block whitespace-normal break-words text-xs leading-snug text-[var(--dim)]">{CLASS_STATS[cls].blurb}</span>
                    </span>
                    <button type="button" aria-label={`Remove one ${CLASS_STATS[cls].label}`}
                      onClick={() => setCompany({ ...company, [cls]: Math.max(0, count - 1) })}
                      className="h-9 w-9 shrink-0 rounded-full bg-[var(--surface)] text-lg font-black ring-1 ring-[var(--border)]">−</button>
                    <span className="w-6 shrink-0 text-center font-black" aria-label={`${count} chosen`}>{count}</span>
                    <button type="button" aria-label={`Add one ${CLASS_STATS[cls].label}`}
                      onClick={() => setCompany({ ...company, [cls]: Math.min(6, count + 1) })}
                      className="h-9 w-9 shrink-0 rounded-full bg-[var(--surface)] text-lg font-black ring-1 ring-[var(--border)]">+</button>
                  </li>
                );
              })}
            </ul>
            )}
            {(() => {
              const spent = (Object.keys(COMPANY_COST) as UnitClass[]).reduce(
                (sum, cls) => sum + (company[cls] ?? 0) * (COMPANY_COST[cls] ?? 0), 0);
              const total = (Object.values(company) as number[]).reduce((a, b) => a + b, 0);
              const ok = setupRole === "defender" || (spent <= COMPANY_BUDGET && total >= 3);
              return (
                <div className="shrink-0 border-t border-[var(--border)] pt-1">
                  <p className={`mt-3 text-sm font-bold ${ok ? "" : "text-red-600"}`}>
                    {setupRole === "defender"
                      ? `The besiegers bring knights, soldiers, archers, a ram and a catapult (${DIFFICULTY_LABEL[difficulty]}). Your castle food and arrow stores are finite — make them last.`
                      : `Spent ${spent} / ${COMPANY_BUDGET} points · ${total} in the company${spent > COMPANY_BUDGET ? " — over budget, remove someone." : total < 3 ? " — take at least 3." : ""}`}
                  </p>
                  <button type="button" disabled={!ok}
                    onClick={() => { setShowSetup(false); newGame(difficulty, company, campaign.castleLevel, campaign.roster, setupRole); }}
                    className="font-heraldic mt-3 w-full rounded-xl bg-[var(--accent)] py-3 font-black text-[var(--on-accent)] disabled:opacity-40">
                    To deployment
                  </button>
                  {setupRole === "attacker" && (
                    <button type="button"
                      onClick={() => { setCompany(DEFAULT_COMPANY); setShowSetup(false); newGame(difficulty, DEFAULT_COMPANY, campaign.castleLevel, campaign.roster, "attacker"); }}
                      className="mt-2 w-full rounded-xl bg-[var(--bg)] py-2.5 text-sm font-bold ring-1 ring-[var(--border)]">
                      Quick start with the standard company
                    </button>
                  )}
                </div>
              );
            })()}
          </div>
        </div>
      )}

      {showCampaign && (
        <div className="fixed inset-0 z-40 flex items-end justify-center bg-black/60 p-3 pb-safe sm:items-center" role="dialog" aria-label="Campaign map">
          <div className="max-h-[88dvh] w-full max-w-md overflow-y-auto rounded-2xl bg-[var(--surface)] p-5 text-[var(--text)] shadow-xl">
            <div className="flex items-start justify-between">
              <h2 className="font-heraldic text-xl font-black">Campaign</h2>
              <button type="button" aria-label="Close campaign map" onClick={() => setShowCampaign(false)} className="flex h-9 w-9 items-center justify-center rounded-full bg-[var(--bg)]">
                <X className="h-5 w-5" aria-hidden="true" />
              </button>
            </div>
            <ol className="mt-3 space-y-2">
              {CASTLES.map((name, i) => (
                <li key={name} className={`flex items-center gap-3 rounded-xl px-3 py-2.5 ring-1 ring-[var(--border)] ${i === campaign.castleLevel ? "bg-[var(--bg)] font-bold" : ""}`}>
                  <Castle className="h-5 w-5 shrink-0" aria-hidden="true" />
                  <span className="min-w-0 flex-1 whitespace-normal break-words text-sm">
                    {name}
                    <span className="block text-xs font-normal text-[var(--dim)]">
                      {i < campaign.castleLevel ? "Conquered" : i === campaign.castleLevel ? (role === "defender" ? "You are defending this castle now" : "You are besieging this castle now") : "Still to come — stronger garrison, thicker gate"}
                    </span>
                  </span>
                  {i < campaign.castleLevel && <Trophy className="h-4 w-4 shrink-0 text-amber-500" aria-hidden="true" />}
                </li>
              ))}
            </ol>
            <p className="mt-3 whitespace-normal break-words text-sm leading-snug text-[var(--dim)]">
              Survivors keep their level and experience for the next castle. Carry wounded comrades
              off the field to save them. Win here and the road opens to the next fortress.
              Defending a castle is a standalone battle — it does not advance the campaign.
              {campaign.roster.length > 0 && ` Veterans: ${campaign.roster.map((r) => `${r.name} (Lv ${r.level}, ${r.xp} XP)`).join(", ")}.`}
            </p>
            <button type="button" onClick={() => setShowCampaign(false)}
              className="font-heraldic mt-4 w-full rounded-xl bg-[var(--accent)] py-3 font-black text-[var(--on-accent)]">
              Back to the siege
            </button>
          </div>
        </div>
      )}

      {showLog && (
        <div className="fixed inset-0 z-40 flex items-end justify-center bg-black/60 p-3 pb-safe sm:items-center" role="dialog" aria-label="Battle log">
          <div className="max-h-[88dvh] w-full max-w-md overflow-y-auto rounded-2xl bg-[var(--surface)] p-5 text-[var(--text)] shadow-xl">
            <div className="flex items-start justify-between">
              <h2 className="font-heraldic text-xl font-black">Battle log</h2>
              <button type="button" aria-label="Close battle log" onClick={() => setShowLog(false)} className="flex h-9 w-9 items-center justify-center rounded-full bg-[var(--bg)]">
                <X className="h-5 w-5" aria-hidden="true" />
              </button>
            </div>
            <ol className="mt-3 space-y-2">
              {log.map((entry, i) => (
                <li
                  key={i}
                  className={`whitespace-normal break-words rounded-lg px-3 py-2 text-sm leading-snug ${
                    i === 0 ? "bg-[var(--bg)] font-semibold ring-1 ring-[var(--border)]" : "text-[var(--dim)]"
                  }`}
                >
                  {entry}
                </li>
              ))}
            </ol>
            <button
              type="button"
              onClick={() => setShowLog(false)}
              className="font-heraldic mt-5 w-full rounded-xl bg-[var(--accent)] py-3 font-black text-[var(--on-accent)]"
            >
              Back to battle
            </button>
          </div>
        </div>
      )}

      {showHelp && (
        <div className="fixed inset-0 z-40 flex items-end justify-center bg-black/60 p-3 pb-safe sm:items-center" role="dialog" aria-label="How to play">
          <div className="max-h-[88dvh] w-full max-w-md overflow-y-auto rounded-2xl bg-[var(--surface)] p-5 text-[var(--text)] shadow-xl">
            <div className="flex items-start justify-between">
              <h2 className="font-heraldic text-xl font-black">How to play</h2>
              <button type="button" aria-label="Close help" onClick={() => setShowHelp(false)} className="flex h-9 w-9 items-center justify-center rounded-full bg-[var(--bg)]">
                <X className="h-5 w-5" aria-hidden="true" />
              </button>
            </div>
            <h3 className="font-heraldic mt-3 font-bold">Attack or defend</h3>
            <ul className="mt-1 space-y-1 text-sm">
              <li>Use the restart button (top right) to choose your side: <strong>Attack the castle</strong> with the blue company, or <strong>Defend the castle</strong> as the red garrison under Captain Morvain. Everything below is written for the attacker unless it says otherwise — the same rules bind both sides.</li>
              <li><strong>Defending:</strong> deploy in the courtyard (archers on the battlements), then hold. Win by surviving until the <strong>relief army arrives</strong> (turn {reliefTurn}), breaking the besieging company, or starving them out with <strong>Hold out a day</strong>. Lose if Morvain falls, a besieger seizes the keep, your garrison is wiped out, or you starve.</li>
              <li>As defender you pour the <strong>boiling oil</strong> yourself: select a defender on the battlements or just behind the wall and tap <strong>Oil</strong> when besiegers hug the wall foot or gate (3 cauldrons, once per turn). Archers <strong>Refill</strong> from the castle stores inside the courtyard. Sally through your own gate to wreck the <strong>supply wagon</strong>, forage the village and fields, and send the <strong>messenger</strong> south when you judge the road safe — you steer him, and the besiegers will hunt him.</li>
            </ul>
            <ol className="mt-3 list-decimal space-y-1.5 pl-5 text-sm leading-snug">
              <li>First <strong>choose your company</strong> within budget and <strong>deploy</strong> in the rear rows, then Begin Assault. Tap one of your <strong>blue units</strong>, then a highlighted tile to move.</li>
              <li>Tap a <strong>red-ringed enemy</strong> to attack — the badge is your chance to hit. Survivors counterattack if they can reach you.</li>
              <li><strong>Brace</strong> instead of attacking to raise your shield and block far more blows. Archers brace as <strong>Overwatch</strong> instead (see below).</li>
              <li>The battlefield is now <strong>12×16 tiles</strong> — room to flank through the woods, ford the moat, or fight for the hills. <strong>Pinch</strong> the battlefield (or double-tap it, or use the <strong>− / +</strong> buttons) to zoom in for bigger tiles, <strong>drag</strong> to pan around, and double-tap again — or tap the percentage — to fit the whole field back on screen. Nothing is truncated: tap the <strong>battle report</strong> under the board for the full log, and tap any <strong>stat</strong> to read what it means.</li>
              <li>Win by <strong>defeating Captain Morvain</strong> or seizing the <strong>gold keep tile</strong> before the relief army arrives after <strong>turn {reliefTurn}</strong> (a messenger may change that).</li>
            </ol>
            <h3 className="font-heraldic mt-4 font-bold">Realistic combat</h3>
            <ul className="mt-1 space-y-1 text-sm">
              <li><strong>Misses:</strong> cover (forest, parapet), distance, rain/fog, wounds, fatigue after moving, and shooting into a melee all lower your hit chance. Flanking and high ground raise it. A stray arrow can hit your own man.</li>
              <li><strong>Successful defense:</strong> hits can be <strong>blocked, parried or dodged</strong> — braced shield-bearers in a shield wall are hardest to hurt, and a block sets up a riposte.</li>
              <li><strong>Armour damage:</strong> armour absorbs damage and takes dents (● in the panel). Enough dents and it <strong>cracks</strong>, losing protection for the rest of the battle. Plate turns arrows; leather does not.</li>
              <li><strong>Critical hits</strong> punch through half the armour, deal half again as much damage, wreck armour faster, and may leave the victim <strong>shaken</strong> — as may watching a comrade fall beside them.</li>
              <li>Wounded units (under 30% HP) hit less often, move slower and block worse. Archers start with <strong>14 arrows</strong> (quiver holds 20), need line of sight (forest and walls block shots), and fall back on a dagger up close.</li>
              <li>Selecting any unit shows <strong>all its known stats</strong>: ATK, skill (base hit chance), crit and block chances, armour and its dents, movement, range, arrows, terrain and status.</li>
            </ul>
            <h3 className="font-heraldic mt-4 font-bold">Your company</h3>
            <ul className="mt-1 space-y-1 text-sm">
              {(["soldier", "knight", "archer"] as UnitClass[]).map((cls) => (
                <li key={cls}>
                  <strong>{CLASS_STATS[cls].label}</strong> — ATK {CLASS_STATS[cls].atk}, armour {CLASS_STATS[cls].armor}, MOV {CLASS_STATS[cls].mov}
                  {cls === "archer" ? ", range 2–3" : ""}. {CLASS_STATS[cls].blurb}
                </li>
              ))}
              <li>Units gain XP for fighting and <strong>level up</strong> at 80 XP (+1 ATK, healed, armour patched).</li>
            </ul>
            <h3 className="font-heraldic mt-4 font-bold">Arrows &amp; supply</h3>
            <ul className="mt-1 space-y-1 text-sm">
              <li><strong>Loot the fallen:</strong> when an archer dies — friend or foe — the arrows left in their quiver spill where they fell (amber badge). Move one of your archers onto or beside that tile and tap <strong>Loot</strong>; it takes their whole turn and fills the quiver up to 20. Defender archers scavenge the same way.</li>
              <li><strong>Supply wagon:</strong> your wagon on the road behind the company carries a <strong>limited stock</strong> of arrows. An archer beside it can tap <strong>Resupply</strong> (whole turn). The wagon can be <strong>destroyed</strong> if defenders reach it, losing whatever is aboard — guard it.</li>
              <li><strong>Castle stores:</strong> defender archers refill inside the castle, but the stores are <strong>finite</strong> too. Once they run dry, wall archers must loot fallen quivers or come down and fight with daggers. Both stocks are shown at the top of the screen.</li>
            </ul>
            <h3 className="font-heraldic mt-4 font-bold">Ground, overwatch &amp; dressings</h3>
            <ul className="mt-1 space-y-1 text-sm">
              <li><strong>Hills</strong> (pale mounds) are high ground: +1 protection, archers shoot one tile farther and more accurately from them, and they can see over the woods. Climbing costs 2 movement.</li>
              <li><strong>Mud</strong> (dark patches) costs 3 movement to enter and leaves you exposed — easier to hit, less armour protection. Forcing a ford is the same. Keep knights out of both if you can.</li>
              <li><strong>Overwatch:</strong> an archer who Braces instead of shooting watches a lane (crosshair badge) and looses at the first enemy who <em>moves</em> into range and line of sight on their turn. Defender archers do this to you too — check for the badge before you advance.</li>
              <li><strong>Field dressing:</strong> each of your people carries one. A wounded unit can spend its turn dressing wounds to heal up to 6 HP instead of attacking.</li>
            </ul>
            <h3 className="font-heraldic mt-4 font-bold">The defenders fight back</h3>
            <ul className="mt-1 space-y-1 text-sm">
              <li>Wall archers <strong>walk the battlements</strong> for a clear shot, fall back inside when wounded or low on arrows, and resupply from the castle stores while they last.</li>
              <li>Courtyard troops <strong>sally out through the gate</strong> to meet you — nobody sits still as a target. Hurt defenders retreat to cover and brace.</li>
              <li>The gate and the fords are <strong>two tiles wide</strong>. Melee deals +{GATE_SIEGE_BONUS} siege damage to the gate; its armour splinters as it weakens. Captain Morvain guards the keep and steadies nearby defenders.</li>
            </ul>
            <h3 className="font-heraldic mt-4 font-bold">Siege engines &amp; breaches</h3>
            <ul className="mt-1 space-y-1 text-sm">
              <li><strong>Battering ram:</strong> slow and tough, devastating against the gate and wall sections. <strong>Catapult:</strong> lobs stone 3–6 tiles over the walls with splash damage; load <strong>fire pots</strong> to set gate, village, fields and forest alight (rain prevents it). 8 shots.</li>
              <li><strong>Wall sections are destructible</strong> (28 HP, towers 36): batter one into rubble and climb through the breach. <strong>Ladders:</strong> a foot unit beside the wall can Raise ladder; comrades climb onto the battlements there. A <strong>siege tower</strong> does the same and shelters neighbours.</li>
              <li><strong>Fire &amp; smoke:</strong> burning tiles hurt anyone standing in them, spread to village/fields/forest, and their smoke blocks line of sight. Rain douses fires and kills fire arrows. Defenders pour <strong>boiling oil/water</strong> on troops at the wall and gate — limited cauldrons.</li>
            </ul>
            <h3 className="font-heraldic mt-4 font-bold">People: morale, stamina, wounds</h3>
            <ul className="mt-1 space-y-1 text-sm">
              <li><strong>Morale</strong> falls with wounds, deaths nearby and hunger; Captain Morvain steadies defenders near him. Broken morale means <strong>rout</strong> (fleeing south) or <strong>surrender</strong> when surrounded. <strong>Stamina</strong> drains as you move and fight and returns with rest; exhausted troops hit and move worse.</li>
              <li>Heavy hits can cause <strong>bleeding</strong> — HP loss every turn until a field dressing or a <strong>medic</strong> treats it. Medics heal adjacent comrades 8 HP. You can also <strong>carry a wounded comrade off</strong> the field to save them (and their experience).</li>
              <li>Everyone has a <strong>trait</strong> (Brave, Eagle-eyed, Tough, Swift, Shield-trained…) shown in their stat panel, with morale and stamina.</li>
            </ul>
            <h3 className="font-heraldic mt-4 font-bold">Conditions &amp; events</h3>
            <ul className="mt-1 space-y-1 text-sm">
              <li><strong>Day, dusk and night</strong> cycle as turns pass; night hurts archery most. <strong>Weather changes</strong> every few turns and <strong>wind</strong> bends arrows — shooting with the wind helps, against it hurts. Mud bogs down heavy armour.</li>
              <li>A <strong>messenger</strong> rides out on turn 6: stop him and relief is delayed, let him escape and it comes sooner. <strong>Reinforcements</strong> join both sides, and when the <strong>relief army</strong> arrives it fights on the field — hide troops in the forest to <strong>ambush</strong> it.</li>
              <li>On the enemy turn the piece about to act is <strong>spotlit in amber with its name</strong> while everyone else dims. What happens is shown on an <strong>event card</strong> over the board that stays long enough to read — <strong>tap it to dismiss</strong> it (and hurry the enemy on). Everything is also kept in the battle log under the board.</li>
            </ul>
            <h3 className="font-heraldic mt-4 font-bold">Strategy: company, food, campaign</h3>
            <ul className="mt-1 space-y-1 text-sm">
              <li>Before each battle you <strong>choose your company within a budget</strong> (knights, soldiers, archers, medic, ram, tower, catapult) and <strong>deploy</strong> them in the rear rows.</li>
              <li><strong>Food:</strong> both sides eat. <strong>Blockade a day</strong> to let hunger sap the garrison — starve them for two days past empty and they surrender. Forage the <strong>village and wheat fields</strong> for more food, but they burn.</li>
              <li><strong>Campaign:</strong> five castles of rising strength (map button, top right). Survivors keep level and XP between castles.</li>
            </ul>
            {statsLine && <p className="mt-4 text-sm font-semibold">Your record: {statsLine}</p>}
            <button
              type="button"
              onClick={() => setShowHelp(false)}
              className="font-heraldic mt-5 w-full rounded-xl bg-[var(--accent)] py-3 font-black text-[var(--on-accent)]"
            >
              To battle!
            </button>
          </div>
        </div>
      )}

      {(phase === "won" || phase === "lost") && !showSetup && (
        <div className="fixed inset-0 z-40 flex items-center justify-center bg-black/60 p-4" role="dialog" aria-label={phase === "won" ? "Victory" : "Defeat"}>
          <div className="w-full max-w-sm rounded-2xl bg-[var(--surface)] p-6 text-center text-[var(--text)] shadow-xl">
            {phase === "won" ? (
              <Trophy className="mx-auto h-14 w-14 text-amber-500" aria-hidden="true" />
            ) : (
              <Skull className="mx-auto h-14 w-14 text-[var(--dim)]" aria-hidden="true" />
            )}
            <h2 className="font-heraldic mt-2 text-3xl font-black tracking-wide">
              {phase === "won" ? "Victory!" : "Defeat"}
            </h2>
            <p className="mt-2 text-sm text-[var(--dim)]">
              {role === "defender"
                ? phase === "won"
                  ? `The castle stands after ${turn} turns, with ${humanAlive.filter((u) => u.cls !== "messenger").length} of your garrison still on the walls (${DIFFICULTY_LABEL[difficulty]}).`
                  : `The castle fell on turn ${turn} (${DIFFICULTY_LABEL[difficulty]}). The besiegers' banners fly over the keep.`
                : phase === "won"
                  ? `The castle is yours in ${turn} turns, with ${playersAlive.length} of your company still standing (${DIFFICULTY_LABEL[difficulty]}).`
                  : turn >= RELIEF_TURN && playersAlive.length > 0
                    ? `The relief army arrived on turn ${RELIEF_TURN} and broke the siege (${DIFFICULTY_LABEL[difficulty]}).`
                    : `Your company fell on turn ${turn} (${DIFFICULTY_LABEL[difficulty]}). The banners of Morvain still fly.`}
            </p>
            {statsLine && <p className="mt-3 text-sm font-semibold">Record: {statsLine}</p>}
            {phase === "won" && role === "attacker" && campaign.castleLevel < CASTLES.length - 1 && (
              <button type="button"
                onClick={() => {
                  const nextLevel = campaign.castleLevel + 1;
                  const survivors = units.filter((u) => u.faction === "player");
                  saveCampaign(nextLevel, survivors);
                  newGame(difficulty, company, nextLevel, survivors
                    .filter((u) => u.cls !== "ram" && u.cls !== "catapult" && u.cls !== "tower")
                    .map((u) => ({ name: u.name, cls: u.cls, level: u.level, xp: u.xp })));
                }}
                className="font-heraldic mt-4 w-full rounded-xl bg-amber-500 py-3 font-black text-amber-950 shadow">
                March on {CASTLES[campaign.castleLevel + 1]} →
              </button>
            )}
            {phase === "won" && role === "attacker" && campaign.castleLevel >= CASTLES.length - 1 && (
              <p className="mt-3 text-sm font-bold">The last bastion has fallen — the campaign is yours!</p>
            )}
            <div className="mt-4 flex justify-center gap-2" role="group" aria-label="Play again at difficulty">
              {DIFFICULTIES.map((d) => (
                <button
                  key={d}
                  type="button"
                  onClick={() => {
                    // Close this dialog before opening setup: leaving the
                    // phase at won/lost kept the victory dialog rendered
                    // on top of the setup dialog, trapping the player.
                    setDifficulty(d);
                    setSetupRole(role);
                    setPhase("deploy");
                    setEventToast(null);
                    eventShownRef.current = null;
                    setActingId(null);
                    setShowSetup(true);
                  }}
                  className={`rounded-full px-3.5 py-2 text-sm font-bold ${
                    d === difficulty
                      ? "bg-[var(--accent)] text-[var(--on-accent)]"
                      : "bg-[var(--bg)] ring-1 ring-[var(--border)]"
                  }`}
                >
                  {d === difficulty ? "Play again" : DIFFICULTY_LABEL[d]}
                </button>
              ))}
            </div>
          </div>
        </div>
      )}
    </OneScreen>
  );
}
