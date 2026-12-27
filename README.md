# Castle Siege Game

A turn-based RPG/strategy game for phone and desktop browsers. Command
soldiers, knights and archers to storm a defended castle — or switch sides
and hold the walls yourself while the AI besieges you.

## The game

- **Two sides.** Attack the castle through the gate, over ladders or a siege
  tower, and past destructible wall sections — or defend it: man the
  battlements, pour boiling oil, sally through your own gate, and hold out
  until the relief army arrives.
- **Realistic combat.** Hit/miss and critical rolls, defence and armour
  damage, morale and rout, stamina, bleeding, medics, and carrying the
  wounded off the field.
- **Finite supplies.** Archers carry limited arrows and can loot quivers from
  fallen archers on either side. The besiegers' supply wagon and the castle
  stores both run dry, and both sides eat: blockade the castle and starve
  the garrison out, or forage villages and wheat fields to keep going.
- **Siege engines.** Battering ram, ladders, siege tower and a catapult that
  throws stone (splash damage) and fire pots. Buildings burn, fire spreads
  with the wind, and smoke blocks sight.
- **A living battlefield.** A 12×16 map with hills, mud, forest, villages and
  fields; day/night, changing weather and wind; a messenger riding for
  relief, reinforcements, and a possible relief-army ambush.
- **Campaign.** Five castles of rising strength, a company budget and
  pre-battle deployment, and experience carried between battles. Defender
  battles are standalone.
- **Phone-first controls.** Tap to select and move, pinch or double-tap to
  zoom, drag to pan. Every unit's full stats are shown when selected, event
  cards stay up until tapped away, and the enemy piece taking its action is
  spotlit.

## Tech

TypeScript throughout, no game engine:

- `client/src/game.ts` — the whole game engine: map generation, combat
  rules, morale/supply simulation and both AIs (defender and besieger).
  Plain TypeScript with no UI or platform dependencies.
- `client/src/App.tsx` — the React board and UI (inline SVG sprites, Tailwind
  CSS, Lucide icons).
- `server/src/actions.ts` + `server/src/schema.ts` — two small server actions
  (`getStats`, `recordResult`) that persist the player's win/loss record and
  fastest victory in SQLite via Drizzle. Schema migrations live in
  `drizzle/`.

The game was built as a [Muse](https://muse.ai) Space, and this repo is a
snapshot of that Space's source. User data (the results database), build
output and `node_modules` are not included.

## Running it

### As a Muse Space (the intended way)

The Muse platform supplies the `@hatch/space-sdk` package, the database,
migrations and hosting. With the source in a Space directory:

```sh
bun install
bun run typecheck   # tsc --noEmit for client and server
bun run build       # bundles server actions and the client into dist/
```

`space.json` is the Space manifest (name, entry point, runtime).

### Standalone

`@hatch/space-sdk` is provided by the Muse runtime and is **not published on
npm**, so a plain `bun install` / `npm install` outside Muse will not resolve
it (it is listed as `"*"` in `package.json` for that reason). The game itself
needs very little of the SDK, so porting it to a plain Vite/Bun React app is
small:

1. `client/src/main.tsx` — replace `spaceQueryClient` from
   `@hatch/space-sdk/client` with a regular TanStack Query `QueryClient`,
   and drop the `hatch-space-root` wrapper requirements.
2. `client/src/App.tsx` — replace the `OneScreen` layout component from
   `@hatch/space-sdk/client` with a plain full-height flex container.
3. `client/src/api.ts` — replace the SDK action client with your own
   `getStats` / `recordResult` implementation (a tiny HTTP API, or
   `localStorage` if you only want a local record). The shapes are defined in
   `server/src/actions.ts`.
4. `client/build.mjs` — swap the SDK bundler for Vite or your bundler of
   choice, serving `client/index.html`.

Everything else — the engine in `game.ts`, the board UI, styles — runs as-is.
The only runtime fetch is the Cinzel display font from Google Fonts, with a
Georgia serif fallback.

## Layout

```
client/
  index.html          entry page
  build.mjs           client bundler (SDK)
  src/
    App.tsx           board, UI, input, camera
    game.ts           game engine and AI
    api.ts            typed client for the server actions
    main.tsx          React root
    theme.css         Tailwind theme and animations
server/
  src/
    actions.ts        getStats / recordResult
    schema.ts         game_results table (Drizzle)
drizzle/              SQLite migrations
space.json            Muse Space manifest
```
