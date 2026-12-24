import { describe, expect, it } from 'vitest';
import { DatabaseSync } from 'node:sqlite';
import { readFileSync, readdirSync } from 'node:fs';
import { issueSession } from '../src/auth';
import { routeSocialRequest } from '../src/social';
import { dailyStatus } from '../src/daily';
import type { Env } from '../src/types';

describe('UTC daily reward schedule', () => {
  it('isolates accounts, handles gaps and wraps after the chest even across a year boundary', async () => {
    const db = new DatabaseSync(':memory:');
    db.exec('CREATE TABLE reward_claims (user_id TEXT, reward_id TEXT, period_key TEXT, UNIQUE(user_id,reward_id,period_key))');
    const env = { DB: { prepare: (query: string) => ({
      bind: (user: string, date: string) => ({
        first: () => db.prepare(query).get({ '1': user, '2': date })
      })
    }) } } as unknown as Env;
    const date = (day: number) => Date.UTC(2026, 11, day);
    const claim = db.prepare("INSERT OR IGNORE INTO reward_claims VALUES (?, 'daily_coins', ?)");
    const amounts = [150,175,200,225,250,275,500,150,175];
    for (const [i, amount] of amounts.entries()) {
      const now = date(27+i);
      const status = await dailyStatus(env, 'a', now);
      expect(status).toMatchObject({streakDay: i % 7 + 1, amount, claimed: false});
      claim.run('a',status.periodKey);
      expect(await dailyStatus(env,'a',now)).toEqual({...status,claimed:true});
      expect((await dailyStatus(env,'b',now)).streakDay).toBe(1);
    }
    expect((await dailyStatus(env,'a',date(37))).streakDay).toBe(1);
    db.close();
  });
});

it('credits the seven-day chest once and returns the same receipt in the social overview', async () => {
  const db = new DatabaseSync(':memory:');
  try {
    const dir = new URL('../migrations/',import.meta.url);
    for (const file of readdirSync(dir).filter(f=>f.endsWith('.sql')).sort()) {
      db.exec(readFileSync(new URL(file, dir),'utf-8'));
    }
    type Value = string | number | null;
    class Statement {
      constructor(readonly query:string,readonly args:Value[] = []) {}
      bind(...values: Value[]) { return new Statement(this.query,values); }
      first() {
        const q=db.prepare(this.query);
        if (this.query.includes('?1')) {
          return q.get(Object.fromEntries(this.args.map((v,i)=>[String(i+1),v])));
        }
        return q.get(...this.args);
      }
      all() { return {results: db.prepare(this.query).all(...this.args)}; }
      run() { return {meta: {changes: db.prepare(this.query).run(...this.args).changes}}; }
    }
    const env = {DB:{
      prepare:(sql:string)=>new Statement(sql),
      batch:(statements: Statement[])=>statements.map(s=>s.run())
    }} as unknown as Env;
    db.exec("INSERT INTO users (id,display_name,rating,created_at,last_seen_at) VALUES ('player','Demo',1253,0,0)");
    db.exec("INSERT INTO wallets VALUES ('player',500,0)");
    for(let i=1;i<=6;i++) {
      const date=new Date(Date.now()-86400000*i).toISOString().slice(0,10);
      db.prepare("INSERT INTO reward_claims VALUES ('player','daily_coins',?,1)").run(date);
    }
    const token=await issueSession(env,'player');
    const request=async (path:string,method:string)=>{
      const url=new URL('https://local/api/v1/social/'+path);
      const result=await routeSocialRequest(new Request(url,{method,headers:{authorization:'Bearer '+token}}),env,url);
      return result.json();
    };
    const receipt={amount:500,streakDay:7};
    expect(await request('overview','GET')).toMatchObject({coins:500,rating:1253,daily:{...receipt,claimed:false}});
    const posts=await Promise.all([request('rewards/daily','POST'),request('rewards/daily','POST')]);
    expect(posts).toEqual(expect.arrayContaining([
      expect.objectContaining({...receipt,coins:1000,claimed:true}),
      expect.objectContaining({...receipt,coins:1000,claimed:false})
    ]));
    expect(await request('overview','GET')).toMatchObject({coins:1000,daily:{...receipt,claimed:true}});
  } finally {
    db.close();
  }
});
