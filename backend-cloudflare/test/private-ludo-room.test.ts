import { readFileSync } from "node:fs";
import { DatabaseSync, type SQLInputValue } from "node:sqlite";
import { afterEach, describe, expect, it, vi } from "vitest";
import type { Env, RoomSnapshot } from "../src/types";
import { LudoRoom } from "../src/durable-objects/LudoRoom";
import * as rules from "../src/game/rules";

// Run the actual room protocol and reward SQL locally without a Worker,
// network connection, or persistent database.
vi.mock("cloudflare:workers", () => ({
  DurableObject: class {
    constructor(public ctx: DurableObjectState, public env: Env) {}
  }
}));

afterEach(() => vi.restoreAllMocks());

async function privateTable(mode: "quick_2p" | "team_4p") {
  const ids = mode === "team_4p" ? ["a","b","c","d"] : ["a","b"];
  const db = new DatabaseSync(":memory:");
  db.exec(readFileSync(new URL("../migrations/0001_initial.sql", import.meta.url), "utf8"));
  db.exec("CREATE TABLE club_members(user_id TEXT PRIMARY KEY, contribution INTEGER NOT NULL DEFAULT 0)");
  for (const id of ids) {
    db.prepare("INSERT INTO users VALUES (?,?, 'us-east', 1000, 1, 1)").run(id, id);
    db.prepare("INSERT INTO wallets VALUES (?,500,1)").run(id);
    db.prepare("INSERT INTO club_members VALUES (?,0)").run(id);
  }
  type Statement = {sql: string; args: SQLInputValue[]};
  const queue = vi.fn();
  const env = {
    DB: {
      prepare: (sql: string) => ({bind: (...args: SQLInputValue[]) => ({sql, args})}),
      batch: async (statements: Statement[]) => {
        db.exec("BEGIN");
        for (const {sql,args} of statements) db.prepare(sql).run(...args);
        db.exec("COMMIT");
      }
    },
    BACKGROUND_QUEUE: {send: queue}
  } as unknown as Env;
  const messages: {type: string; message?: string; winnerPlayerId?: string}[] = [];
  const sockets = ids.map(() => {
    let attachment: unknown;
    return {
      readyState: 1,
      serializeAttachment: (value:unknown) => {attachment = value;},
      deserializeAttachment: () => attachment,
      send: (text:string) => messages.push(JSON.parse(text))
    } as unknown as WebSocket;
  });
  const stored = new Map<string,unknown>();
  let nextAlarm: number | undefined;
  let now = 10000;
  vi.spyOn(Date, "now").mockImplementation(() => now);
  const die = vi.spyOn(rules, "rollDice").mockReturnValue(1);
  const ctx = {
    getWebSockets: () => sockets,
    storage: {
      get: (key:string) => stored.get(key),
      put: (key:string, value:unknown) => stored.set(key, value),
      setAlarm: (time:number) => {nextAlarm = time;},
      deleteAlarm: () => {nextAlarm = undefined;}
    }
  } as unknown as DurableObjectState;
  const room = new LudoRoom(ctx,env);
  const created = await room.fetch(new Request("https://room.invalid/create", {
    method:"POST", body:JSON.stringify({roomId:"test", mode, code:"ABC123", region:"auto"})
  }));
  expect(created.status).toBe(201);
  const send = async (playerId:string,type:string,pieceId?:string) => {
    await room.webSocketMessage(sockets[ids.indexOf(playerId)], JSON.stringify({type,playerId,displayName:playerId,pieceId}));
    expect(messages.at(-1)?.message).toBeUndefined();
  };
  for (const id of ids) await send(id,"join");
  const snapshot = () => stored.get("snapshot") as RoomSnapshot;
  expect(snapshot().status).toBe("playing");
  const rewards = () => db.prepare(`SELECT m.user_id AS id, u.rating, w.coins, m.finish_rank AS rank
      FROM match_players m JOIN users u ON m.user_id=u.id JOIN wallets w ON m.user_id=w.user_id
      ORDER BY m.user_id`).all();
  return {
    snapshot, send, messages, rewards, queue, next: () => nextAlarm,
    at: (time:number) => {now=time;},
    alarm: async (time:number) => {now=time; await room.alarm();},
    roll: async (player:string,n:number) => {die.mockReturnValue(n); await send(player, "roll_dice");},
    close: () => db.close()
  };
}

describe("Private Quick and 2v2 rooms", () => {
  it("locks the quick score at the deadline, settles exactly once and broadcasts the winner", async () => {
    const t = await privateTable("quick_2p");
    const deadline = t.snapshot().matchDeadlineAt!;
    expect(deadline).toBe(310000);
    await t.roll("a",6);
    await t.send("a","move_piece","s0_p0");
    await t.roll("a",2);
    await t.send("a","move_piece","s0_p0");
    expect(t.snapshot().currentTurnSeat).toBe(1);
    // Keep the normal turn clock running until the last ten seconds.
    for (let i=0; i<10; i++) {
      t.at(10000 + (2*i+1)*14500);
      await t.roll("b",1);
      t.at(10000 + (2*i+2)*14500);
      await t.roll("a",1);
      await t.send("a","move_piece","s0_p0");
    }
    t.at(deadline-1);
    await t.roll("b",6);
    expect(t.next()).toBe(deadline);
    t.at(deadline);
    await t.send("b","move_piece","s1_p0");
    expect(t.snapshot().pieces.find(p=>p.pieceId==="s1_p0")?.progress).toBe(-1);
    expect(t.messages.at(-1)).toMatchObject({type:"match_finished",winnerPlayerId:"a"});
    expect(t.next()).toBeUndefined();
    await t.alarm(deadline+1);
    expect(t.queue).toHaveBeenCalledTimes(1);
    expect(t.rewards()).toEqual([
      {id:"a",rating:1012,coins:600,rank:1}, {id:"b",rating:994,coins:515,rank:2}
    ]);
    t.close();
  });

  it("settles a draw with finish coins and neutral ratings even if nobody clicks", async () => {
    const t = await privateTable("quick_2p");
    await t.alarm(t.snapshot().matchDeadlineAt!);
    expect(t.messages.at(-1)).toMatchObject({type:"match_finished",winnerPlayerId:""});
    expect(t.rewards()).toEqual([
      {id:"a",rating:1000,coins:515,rank:0}, {id:"b",rating:1000,coins:515,rank:0}
    ]);
    t.close();
  });

  it("excludes the resigning player from finish coins",async () => {
    const t = await privateTable("quick_2p");
    await t.send("a","resign");
    expect(t.rewards()).toEqual([
      {id:"a",rating:994,coins:500,rank:2}, {id:"b",rating:1012,coins:600,rank:1}
    ]);
    t.close();
  });

  it("excludes a seat taken over after three missed turns, including after late reconnect",async () => {
    const t = await privateTable("quick_2p");
    for (let i=0;i<3;i++) {
      await t.alarm(t.next()!);
      await t.roll("b",1);
    }
    expect(t.snapshot().seats[0].isBot).toBe(true);
    await t.alarm(t.snapshot().matchDeadlineAt!);
    await t.send("a","join");
    expect(t.snapshot().seats[0].isBot).toBe(true);
    expect(t.rewards()).toEqual([
      {id:"a",rating:994,coins:500,rank:2}, {id:"b",rating:1000,coins:515,rank:0}
    ]);
    t.close();
  });

  it("plays all eight tokens through the room and credits both opposite-seat winners",async () => {
    const t = await privateTable("team_4p");
    for (let piece=0;piece<4;piece++) {
      for (const [player,seat,opponent] of [["a",0,"b"], ["c",2,"d"]] as const) {
        for (const die of [...Array(10).fill(6),3]) {
          await t.roll(player,die);
          await t.send(player,"move_piece",`s${seat}_p${piece}`);
        }
        if (t.snapshot().status==="playing") await t.roll(opponent,1);
      }
    }
    expect(t.messages.at(-1)).toMatchObject({type:"match_finished",winnerPlayerId:"c"});
    expect(t.snapshot().finishOrder).toEqual(["a","c"]);
    expect(t.rewards()).toEqual([
      {id:"a",rating:1012,coins:600,rank:1}, {id:"b",rating:994,coins:515,rank:2},
      {id:"c",rating:1012,coins:600,rank:1}, {id:"d",rating:994,coins:515,rank:2}
    ]);
    t.close();
  });
});
