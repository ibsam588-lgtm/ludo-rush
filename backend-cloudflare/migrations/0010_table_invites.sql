-- Only accepted friends can see fresh presence; no online history is kept.
CREATE TABLE IF NOT EXISTS player_presence (
  user_id TEXT PRIMARY KEY REFERENCES users(id),
  state TEXT NOT NULL CHECK (state IN ('online', 'available')),
  updated_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS friend_challenges (
  id TEXT PRIMARY KEY,
  sender_id TEXT NOT NULL REFERENCES users(id),
  recipient_id TEXT NOT NULL REFERENCES users(id),
  expires_at INTEGER NOT NULL,
  room_id TEXT,
  CHECK (sender_id <> recipient_id)
);

CREATE INDEX IF NOT EXISTS idx_challenges_expiry ON friend_challenges(expires_at);
CREATE INDEX IF NOT EXISTS idx_challenges_inbox ON friend_challenges(recipient_id, expires_at);
CREATE INDEX IF NOT EXISTS idx_challenges_sent ON friend_challenges(sender_id, expires_at);

CREATE TABLE IF NOT EXISTS rematch_votes (
  match_id TEXT NOT NULL REFERENCES matches(id),
  user_id TEXT NOT NULL REFERENCES users(id),
  expires_at INTEGER NOT NULL,
  PRIMARY KEY (match_id, user_id)
);
CREATE INDEX IF NOT EXISTS idx_rematch_expiry ON rematch_votes(expires_at);

CREATE TABLE IF NOT EXISTS rematch_rooms (
  match_id TEXT PRIMARY KEY REFERENCES matches(id),
  room_id TEXT NOT NULL UNIQUE,
  expires_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_rematch_rooms_expiry ON rematch_rooms(expires_at);
