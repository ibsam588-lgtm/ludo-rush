import type { Env, GameMode, Region } from "./types";
import { createRoom } from "./create-room";
import { badRequest, json, readJson } from "./utils/http";
import { createId } from "./utils/id";

interface TableBody {
  state?: string;
  action?: string;
  targetPlayerId?: string;
  challengeId?: string;
  matchId?: string;
}

const ONLINE_MS = 32_000;
const CHALLENGE_MS = 60_000;
const REMATCH_MS = 180_000;

// A friendship must still be accepted and unblocked when an invite is opened.
const visibleFriends = `
  SELECT CASE WHEN user_a = ?1 THEN user_b ELSE user_a END AS id
  FROM friendships f
  WHERE f.status = 'accepted' AND (user_a = ?1 OR user_b = ?1)
    AND NOT EXISTS (
      SELECT 1 FROM user_blocks b
      WHERE (b.user_id = f.user_a AND b.blocked_user_id = f.user_b)
         OR (b.user_id = f.user_b AND b.blocked_user_id = f.user_a)
    )`;

export async function tableInvites(
  request: Request, env: Env, actor: string, path: string
): Promise<Response> {
  const body = await readJson<TableBody>(request);
  if (!body || typeof body !== "object") return badRequest("Invalid invite.");
  const now = Date.now();
  if (path.endsWith("/presence")) return presence(env.DB, actor, body, now);
  if (path.endsWith("/challenge")) return challenge(env, actor, body, now);
  return rematch(env, actor, body, now);
}

async function presence(db: D1Database, actor: string, body: TableBody, now: number) {
  if (body.state === "offline") {
    await db.prepare("DELETE FROM player_presence WHERE user_id = ?").bind(actor).run();
    return json({});
  }
  if (body.state !== "available" && body.state !== "online") return badRequest("Invalid presence.");
  await db.prepare(`
    INSERT INTO player_presence(user_id, state, updated_at) VALUES (?, ?, ?)
    ON CONFLICT(user_id) DO UPDATE SET state = excluded.state, updated_at = excluded.updated_at
    WHERE excluded.updated_at >= player_presence.updated_at`).bind(actor, body.state, now).run();
  if (body.state !== "available") return json({});
  const [friends, invite] = await Promise.all([
    db.prepare(`WITH friends AS (${visibleFriends})
      SELECT friends.id, p.state FROM friends JOIN player_presence p ON p.user_id = friends.id
      WHERE p.updated_at > ?2`).bind(actor, now - ONLINE_MS).all(),
    db.prepare(`WITH friends AS (${visibleFriends})
      SELECT c.id, u.display_name AS senderName, c.sender_id AS senderId
      FROM friend_challenges c JOIN friends ON friends.id = c.sender_id
      JOIN users u ON u.id = c.sender_id
      WHERE c.recipient_id = ?1 AND c.expires_at > ?2 AND c.room_id IS NULL
      ORDER BY c.expires_at LIMIT 1`).bind(actor, now).first()
  ]);
  return json({ friends: friends.results, invite });
}

async function matched(env: Env, id: string, mode: GameMode, region: Region, players: string[]) {
  // The Durable Object's create handler is idempotent; both callers can safely
  // resume a claimed table if the first HTTP response was lost.
  await createRoom(env, id, mode, region, undefined, players);
  return json({ status: "matched", mode, socketUrl: `/api/v1/rooms/${id}/socket` });
}

type Challenge = { sender_id: string; recipient_id: string; room_id: string | null };

async function challenge(env: Env, actor: string, body: TableBody, now: number) {
  const db = env.DB;
  const { action, challengeId: id, targetPlayerId: target } = body;
  if (action === "send" && typeof target === "string" && target !== actor) {
    const newId = createId("challenge");
    // One live offer per player. Checking and reserving both participants in a
    // single statement also handles simultaneous invitations in opposite directions.
    const [, sent] = await db.batch([
      db.prepare("DELETE FROM friend_challenges WHERE expires_at <= ?").bind(now),
      db.prepare(`WITH friends AS (${visibleFriends})
        INSERT INTO friend_challenges(id, sender_id, recipient_id, expires_at)
        SELECT ?2, ?1, ?3, ?4 FROM friends f JOIN player_presence p ON p.user_id = f.id
        WHERE f.id = ?3 AND p.state = 'available' AND p.updated_at > ?5
          AND NOT EXISTS (SELECT 1 FROM friend_challenges
            WHERE room_id IS NULL AND (sender_id IN (?1, ?3) OR recipient_id IN (?1, ?3)))`)
        .bind(actor, newId, target, now + CHALLENGE_MS, now - ONLINE_MS)
    ]);
    if (!sent.meta.changes) return badRequest("This friend is no longer available.");
    return json({ status: "waiting", challengeId: newId });
  }

  if (typeof id !== "string" || !id) return badRequest("Invalid challenge.");
  if (action === "cancel" || action === "decline") {
    await db.prepare(`DELETE FROM friend_challenges WHERE id = ? AND room_id IS NULL AND
      ${action === "cancel" ? "sender_id" : "recipient_id"} = ?`).bind(id, actor).run();
    return json({ status: "closed" });
  }
  if (action !== "accept" && action !== "poll") return badRequest("Invalid action.");
  if (action === "accept") {
    await db.prepare(`WITH friends AS (${visibleFriends})
      UPDATE friend_challenges SET room_id = ?2, expires_at = ?3
      WHERE id = ?4 AND recipient_id = ?1 AND room_id IS NULL AND expires_at > ?5
        AND sender_id IN (SELECT id FROM friends)`).bind(actor, createId("room"), now + CHALLENGE_MS, id, now).run();
  }
  const invite = await db.prepare(`WITH friends AS (${visibleFriends})
    SELECT sender_id, recipient_id, room_id FROM friend_challenges
    WHERE id = ?2 AND expires_at > ?3 AND ${action === "accept"
      ? "recipient_id = ?1 AND sender_id IN (SELECT id FROM friends)"
      : "sender_id = ?1 AND recipient_id IN (SELECT id FROM friends)"}`).bind(actor, id, now).first<Challenge>();
  if (!invite) return json({ status: "closed" });
  if (!invite.room_id) return json({ status: "waiting", challengeId: id });
  return matched(env, invite.room_id, "classic_2p", "auto", [invite.sender_id, invite.recipient_id]);
}

async function rematch(env: Env, actor: string, body: TableBody, now: number) {
  const { matchId: id, action } = body;
  const db = env.DB;
  if (typeof id !== "string" || !id) return badRequest("Invalid table.");
  if (action === "cancel") {
    await db.prepare(`DELETE FROM rematch_votes WHERE match_id = ? AND user_id = ?
      AND NOT EXISTS (SELECT 1 FROM rematch_rooms WHERE match_id = ?)`).bind(id, actor, id).run();
    return json({ status: "closed" });
  }
  if (action !== "join" && action !== "poll") return badRequest("Invalid action.");
  // Never trust a client-supplied mode, opponent list or team order. Only
  // humans are persisted, and bot seats will be filled by the normal room flow.
  const { results } = await db.prepare(`
    SELECT m.mode, m.region, m.ended_at, mp.user_id
    FROM matches m JOIN match_players mp ON m.id = mp.match_id
    WHERE m.id = ?1 AND m.status = 'finished' AND m.ended_at > ?2
      AND NOT EXISTS (
        SELECT 1 FROM match_players a JOIN match_players b ON a.match_id = b.match_id
        JOIN user_blocks u ON u.user_id = a.user_id AND u.blocked_user_id = b.user_id
        WHERE a.match_id = ?1
      ) ORDER BY mp.seat`).bind(id, now - REMATCH_MS)
    .all<{ mode: GameMode; region: Region; ended_at: number; user_id: string }>();
  const players = results.map(r => r.user_id);
  if (players.length < 2 || !players.includes(actor)) return json({ status: "closed" });
  const { mode, region, ended_at } = results[0];
  if (action === "join") {
    await db.batch([
      db.prepare("DELETE FROM rematch_rooms WHERE expires_at <= ?").bind(now),
      db.prepare("DELETE FROM rematch_votes WHERE expires_at <= ?").bind(now),
      db.prepare("INSERT OR IGNORE INTO rematch_votes VALUES (?, ?, ?)").bind(id, actor, ended_at + REMATCH_MS),
      db.prepare(`INSERT OR IGNORE INTO rematch_rooms(match_id, room_id, expires_at)
        SELECT ?1, ?2, ?3 WHERE (SELECT COUNT(*) FROM rematch_votes WHERE match_id = ?1) = ?4`)
        .bind(id, createId("room"), ended_at + REMATCH_MS, players.length)
    ]);
  }
  const status = await db.prepare(`
    SELECT (SELECT room_id FROM rematch_rooms WHERE match_id = ?1) AS room,
           (SELECT COUNT(*) FROM rematch_votes WHERE match_id = ?1) AS confirmed`)
    .bind(id).first<{ room: string | null; confirmed: number }>();
  if (!status?.room) return json({ status: "waiting", confirmed: status?.confirmed ?? 0, required: players.length });
  return matched(env, status.room, mode, region, players);
}
