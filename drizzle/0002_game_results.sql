DROP TABLE entries;
--> statement-breakpoint
DROP TABLE entry_details;
--> statement-breakpoint
CREATE TABLE game_results (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  outcome TEXT NOT NULL,
  difficulty TEXT NOT NULL,
  turns INTEGER NOT NULL,
  survivors INTEGER NOT NULL,
  created_at INTEGER NOT NULL
);
