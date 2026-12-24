import { describe, expect, it } from "vitest";
import {
  QUICK_DURATION_MS, applyMove, applyRoll, computeFinishRanks,
  createInitialSnapshot, finishQuickIfDue, getLegalMoves, getTrackIndex,
  timeoutTurn, upsertSeat
} from "../src/game/rules";
import { matchRewardStatements } from "../src/game/rewards";
import type { RoomSnapshot } from "../src/types";

function room(mode: "team_4p" | "quick_2p") {
  const ids = mode === "team_4p" ? ["a", "b", "c", "d"] : ["a", "b"];
  let live = createInitialSnapshot({
    roomId: "private", code: "ABC123", mode, now: 0, region: "auto", expectedPlayerIds: ids
  });
  for (const playerId of ids.slice().reverse()) {
    live = upsertSeat(live, { playerId, displayName: playerId });
  }
  return live;
}

function position(s: RoomSnapshot, progress: number[][]): RoomSnapshot {
  const pieces = s.pieces.map(p => {
    const value = progress[p.seat]?.[Number(p.pieceId.slice(-1))] ?? -1;
    const state = value === -1 ? "yard" : value === 57 ? "finished" : value >= 52 ? "home" : "track";
    return { ...p, progress: value, state, trackIndex: getTrackIndex(p.seat, value) } as typeof p;
  });
  return { ...s, pieces };
}

function awards(snapshot: RoomSnapshot) {
  const db = {prepare: (sql: string) => ({bind: (...args: unknown[]) => ({sql, args})})} as unknown as D1Database;
  const statements = matchRewardStatements(db, snapshot) as unknown as {sql: string; args: number[]}[];
  return statements.filter(s => s.sql.startsWith("UPDATE match_players")).map(s => s.args.slice(0, 3));
}

describe("Quick Ludo", () => {
  it("starts a five minute game clock at the first turn and keeps it on a bonus roll", () => {
    const s = room("quick_2p");
    expect(s.pieces.length).toBe(4);
    expect(s.matchDeadlineAt).toBe(s.turnStartedAt! + 300000);
    expect(s.turnDeadlineAt).toBe(s.turnStartedAt! + 15000);
    const at = s.matchDeadlineAt! - 2000;
    const rolled = applyRoll(s, "a", 6, at).snapshot;
    const next = applyMove(rolled, "a", "s0_p0", at).snapshot;
    expect(next.matchDeadlineAt).toBe(s.matchDeadlineAt);
    expect(next.turnDeadlineAt).toBe(s.matchDeadlineAt);
    expect(next.currentTurnSeat).toBe(0);
    expect(finishQuickIfDue(next, at)).toBe(next);
    expect(finishQuickIfDue(next, s.matchDeadlineAt).winnerPlayerId).toBe("a");
  });

  it("resolves at the buzzer before any pending move or late roll", () => {
    const s = room("quick_2p");
    const at = s.turnStartedAt! + QUICK_DURATION_MS;
    const rolled = applyRoll(s, "a", 6, at - 1).snapshot;
    expect(() => applyMove(rolled, "a", "s0_p0", at)).toThrow();
    expect(() => applyRoll(s, "a", 6, at)).toThrow();
    const result = timeoutTurn(rolled, at).snapshot;
    expect(result.status).toBe("finished");
    expect(result.winnerPlayerId).toBeUndefined();
    expect(result.diceValue).toBeUndefined();
    expect(result.availableMoves).toEqual([]);
    expect(awards(result)).toEqual([[0, 0, 15], [0, 0, 15]]);
    expect(finishQuickIfDue(result, at + 10)).toBe(result);
  });

  it("ranks home tokens ahead of total steps and resolves exact ties fairly", () => {
    const s = room("quick_2p");
    const timed = (p: number[][]) => finishQuickIfDue(position(s, p), s.matchDeadlineAt);
    expect(timed([[57, -1], [56, 56]]).winnerPlayerId).toBe("a");
    expect(timed([[30, 8], [0, 39]]).winnerPlayerId).toBe("b");
    expect(timed([[22, 23], [40, 5]]).winnerPlayerId).toBeUndefined();
  });

  it("ends immediately on the second token home", () => {
    const s = position(room("quick_2p"), [[57, 54]]);
    const result = applyMove(applyRoll(s, "a", 3).snapshot, "a", "s0_p1");
    expect(result.finished).toBe(true);
    expect(result.snapshot.winnerPlayerId).toBe("a");
  });
});

describe("Opposite seat 2v2", () => {
  it("keeps rematch seats stable and protects a teammate sharing a capture square", () => {
    const s = position(room("team_4p"), [[15], [5], [44], [31]]);
    expect(s.seats.map(seat => seat.playerId)).toEqual(["a", "b", "c", "d"]);
    expect(s.pieces.length).toBe(16);
    const result = applyMove(applyRoll(s, "a", 3).snapshot, "a", "s0_p0");
    expect(result.capturedPieceIds).toEqual(["s1_p0", "s3_p0"]);
    expect(result.snapshot.pieces.find(p => p.pieceId === "s2_p0")?.state).toBe("track");
    expect(result.snapshot.currentTurnSeat).toBe(0);
  });

  it("keeps playing after the first four and allows helping a partner on the next turn", () => {
    const s = position(room("team_4p"), [[57,57,57,54], [], [57,57,57,54]]);
    expect(getLegalMoves(s, 0, 3)).toEqual(["s0_p3"]);
    const first = applyMove(applyRoll(s, "a", 3).snapshot, "a", "s0_p3");
    expect(first.finished).toBe(false);
    expect(first.snapshot.currentTurnSeat).toBe(1);
    const next = { ...first.snapshot, currentTurnSeat: 0 };
    const roll = applyRoll(next, "a", 3).snapshot;
    expect(roll.availableMoves).toEqual(["s2_p3"]);
    const end = applyMove(roll, "a", "s2_p3").snapshot;
    expect(end.status).toBe("finished");
    expect(end.finishOrder).toEqual(["a", "c"]);
    expect([...computeFinishRanks(end).values()]).toEqual([1,2,1,2]);
    expect(awards(end)).toEqual([[1,12,100], [2,-6,15], [1,12,100], [2,-6,15]]);
  });
});
