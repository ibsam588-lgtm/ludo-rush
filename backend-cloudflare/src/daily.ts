import { ECONOMY } from "./economy";
import type { Env } from "./types";

// Unique (user, reward, UTC date) claims are the source of truth. The nth
// previous date must be exactly n days ago. After the first gap no earlier
// date can match. Today's receipt is deliberately excluded from that count.
export const streakQuery = `
  WITH previous AS (
    SELECT period_key, row_number() OVER (ORDER BY period_key DESC) AS n
    FROM reward_claims
    WHERE user_id = ?1 AND reward_id = 'daily_coins' AND period_key < ?2
  )
  SELECT COUNT(*) % 7 + 1 AS day,
    EXISTS(SELECT 1 FROM reward_claims
      WHERE user_id = ?1 AND reward_id = 'daily_coins' AND period_key = ?2) AS claimed
  FROM previous WHERE period_key = date(?2, '-' || n || ' days')`;

const rewards = [ECONOMY.dailyCoins, 175, 200, 225, 250, 275, 500];

export async function dailyStatus(env: Env, playerId: string, now = Date.now()) {
  const periodKey = new Date(now).toISOString().slice(0, 10);
  const status = await env.DB.prepare(streakQuery)
    .bind(playerId, periodKey).first<{ day: number; claimed: number }>();
  if (!status) throw new Error("Daily reward history unavailable");
  return {
    periodKey, streakDay: status.day, claimed: status.claimed === 1,
    amount: rewards[status.day - 1]
  };
}
