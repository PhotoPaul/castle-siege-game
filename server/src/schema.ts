// Drizzle schema for this space: one row per finished castle siege game,
// used for the player's personal record (wins, losses, fastest victory).

import { integer, sqliteTable, text } from "drizzle-orm/sqlite-core";

export const gameResults = sqliteTable("game_results", {
  id: integer("id").primaryKey({ autoIncrement: true }),
  outcome: text("outcome", { enum: ["win", "loss"] }).notNull(),
  difficulty: text("difficulty", { enum: ["squire", "knight", "warlord"] }).notNull(),
  turns: integer("turns").notNull(),
  survivors: integer("survivors").notNull(),
  createdAt: integer("created_at", { mode: "timestamp_ms" })
    .notNull()
    .$defaultFn(() => new Date()),
});
