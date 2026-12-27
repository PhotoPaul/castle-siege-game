// Actions for Castle Siege Game. The game itself runs entirely in the
// client; the server only keeps the player's personal record — one row per
// finished siege — so wins, losses and the fastest victory survive reloads.

import { defineAction, z, type ActionsModule } from "@hatch/space-sdk";
import { asc } from "drizzle-orm";
import * as schema from "./schema";

const statsResponse = z.object({
  wins: z.number(),
  losses: z.number(),
  bestWinTurns: z.number().nullable(),
  lastPlayedAt: z.string().nullable(),
});

export const Actions = {
  getStats: defineAction({
    description:
      "Returns the player's castle siege record: total wins, losses, and the fewest turns taken to win.",
    request: z.object({}),
    response: statsResponse,
    async handler(ctx): Promise<z.infer<typeof statsResponse>> {
      const db = ctx.db<typeof schema>();
      const rows = await db
        .select()
        .from(schema.gameResults)
        .orderBy(asc(schema.gameResults.id));
      const wins = rows.filter((r) => r.outcome === "win");
      const last = rows[rows.length - 1];
      return {
        wins: wins.length,
        losses: rows.length - wins.length,
        bestWinTurns: wins.length ? Math.min(...wins.map((r) => r.turns)) : null,
        lastPlayedAt: last ? last.createdAt.toISOString() : null,
      };
    },
  }),

  recordResult: defineAction({
    description:
      "Records the outcome of a finished castle siege game (win or loss, difficulty, turns taken, surviving units).",
    request: z.object({
      outcome: z.enum(["win", "loss"]),
      difficulty: z.enum(["squire", "knight", "warlord"]),
      turns: z.number().int().min(1).max(999),
      survivors: z.number().int().min(0).max(50),
    }),
    response: statsResponse,
    async handler(ctx, args): Promise<z.infer<typeof statsResponse>> {
      const db = ctx.db<typeof schema>();
      await db.insert(schema.gameResults).values({
        outcome: args.outcome,
        difficulty: args.difficulty,
        turns: args.turns,
        survivors: args.survivors,
      });
      const rows = await db
        .select()
        .from(schema.gameResults)
        .orderBy(asc(schema.gameResults.id));
      const wins = rows.filter((r) => r.outcome === "win");
      const last = rows[rows.length - 1];
      ctx.invalidateQueries();
      return {
        wins: wins.length,
        losses: rows.length - wins.length,
        bestWinTurns: wins.length ? Math.min(...wins.map((r) => r.turns)) : null,
        lastPlayedAt: last ? last.createdAt.toISOString() : null,
      };
    },
  }),
} satisfies ActionsModule;
