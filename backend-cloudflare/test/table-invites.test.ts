import { DatabaseSync } from "node:sqlite";
import { readFileSync } from "node:fs";
import { afterEach, describe, expect, it } from "vitest";
import { routeSocialRequest } from "../src/social";
import { issueSession } from "../src/auth";
import type { Env } from "../src/types";

const databases: DatabaseSync[] = [];
afterEach(() => { for (const db of databases.splice(0)) db.close(); });

async function harness() {
  const sql = new DatabaseSync(":memory:");
  databases.push(sql);
  for (const name of ["0001_initial", "0004_social_features", "0006_voice_moderation", "0010_table_invites"]) {
    sql.exec(readFileSync(new URL(`../migrations/${name}.sql`, import.meta.url), "utf8"));
  }
  type Value = string | number | null;
  class Statement {
    constructor(readonly text: string, readonly args: Value[] = []) {}
    bind(...args: Value[]) { return new Statement(this.text, args); }
    async first() { return sql.prepare(this.text).get(...this.args) ?? null; }
    async all() { return { results: sql.prepare(this.text).all(...this.args) }; }
    run() { return { meta: { changes: sql.prepare(this.text).run(...this.args).changes } }; }
  }
  const rooms = new Map<string, { mode: string, expectedPlayerIds: string[] }>();
  const env = {
    DB: { prepare: (text: string) => new Statement(text), batch: async (all: Statement[]) => all.map(s => s.run()) },
    LUDO_ROOMS: { idFromName: (id: string) => id, get: (id: string) => ({
      fetch: async (_url: string, req: {body: string}) => {
        rooms.set(id, JSON.parse(req.body)); return new Response("{}");
      }
    }) }
  } as unknown as Env;
  const tokens = new Map<string, string>();
  for (const id of ["a", "b", "c"]) {
    sql.prepare("INSERT INTO users (id,display_name,created_at,last_seen_at) VALUES (?,?,1,1)").run(id, "Player "+id);
    tokens.set(id, await issueSession(env, id));
  }
  sql.exec("INSERT INTO friendships VALUES ('a','b','b','accepted',1,1)");
  async function post(actor: string, path: string, body: object) {
    const url = new URL("https://local/api/v1/social/" + path);
    const req = new Request(url, { method: "POST", body: JSON.stringify(body),
      headers: { authorization: "Bearer " + tokens.get(actor) } });
    const response = await routeSocialRequest(req, env, url);
    return await response.json() as { status: string, challengeId: string, error: string,
      invite?: { id: string }, friends: unknown[], socketUrl: string, confirmed: number };
  }
  return { sql, rooms, post };
}

describe("table invites", () => {
  it("only shows fresh accepted friends and requires the intended recipient to accept", async () => {
    const { post, rooms } = await harness();
    const here = { state: "available" };
    await post("a", "presence", here);
    await post("c", "presence", here);
    expect((await post("b", "presence", here)).friends).toEqual([{ id: "a", state: "available" }]);
    const send = { action: "send", targetPlayerId: "b" };
    expect((await post("c", "challenge", send)).error).toBeTruthy();
    const { challengeId } = await post("a", "challenge", send);
    expect((await post("b", "presence", here)).invite?.id).toEqual(challengeId);
    expect((await post("a", "challenge", send)).error).toBeTruthy();
    expect((await post("a", "challenge", { action: "accept", challengeId })).status).toBe("closed");
    expect((await post("c", "challenge", { action: "accept", challengeId })).status).toBe("closed");
    expect(rooms.size).toBe(0);
    const join = await post("b", "challenge", { action: "accept", challengeId });
    expect(join.status).toBe("matched");
    expect((await post("a", "challenge", { action: "poll", challengeId })).socketUrl).toBe(join.socketUrl);
    expect(rooms.size).toBe(1);
    expect([...rooms.values()][0].expectedPlayerIds).toEqual(["a", "b"]);
  });
  it("rejects busy, offline, stale and blocked players, including blocks after sending", async () => {
    const { sql, post, rooms } = await harness();
    const send = { action: "send", targetPlayerId: "a" };
    for (const state of ["online", "offline"]) {
      await post("a", "presence", { state });
      expect((await post("b", "challenge", send)).error).toBeTruthy();
    }
    await post("a", "presence", { state: "available" });
    sql.exec("UPDATE player_presence SET updated_at=1");
    expect((await post("b", "challenge", send)).error).toBeTruthy();
    await post("a", "presence", { state: "available" });
    const { challengeId } = await post("b", "challenge", send);
    sql.exec("INSERT INTO user_blocks VALUES ('b','a',1)");
    expect((await post("b", "presence", { state: "available" })).friends).toEqual([]);
    expect((await post("a", "challenge", { action: "accept", challengeId })).status).toBe("closed");
    expect(rooms.size).toBe(0);
  });
  it("rematches only consenting original players with their mode and order in one fresh room", async () => {
    const { sql, post, rooms } = await harness();
    sql.prepare("INSERT INTO matches(id,mode,region,status,started_at,ended_at) VALUES ('old','team_4p','auto','finished',1,?)").run(Date.now());
    sql.exec("INSERT INTO match_players (match_id,user_id,seat) VALUES ('old','a',1), ('old','b',0)");
    const vote = (actor: string, action = "join") => post(actor, "rematch", { action, matchId: "old", mode: "classic_2p" });
    expect((await vote("c")).status).toBe("closed");
    expect((await vote("b")).status).toBe("waiting");
    expect((await vote("b")).confirmed).toBe(1);
    await vote("b", "cancel");
    expect((await vote("a")).confirmed).toBe(1);
    expect(rooms.size).toBe(0);
    const [first, second] = await Promise.all([vote("b"), vote("b")]);
    expect(first.socketUrl).toEqual(second.socketUrl);
    expect((await vote("a", "poll")).socketUrl).toEqual(first.socketUrl);
    expect(rooms.size).toBe(1);
    expect([...rooms.values()][0]).toMatchObject({ mode: "team_4p", expectedPlayerIds: ["b", "a"] });
    sql.exec("UPDATE matches SET ended_at = 1");
    expect((await vote("a")).status).toBe("closed");
  });
});
