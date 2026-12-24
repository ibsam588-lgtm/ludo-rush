import type { Env, GameMode, Region } from "./types";

export async function createRoom(env: Env, roomId: string, mode: GameMode, region: Region, code?: string, expectedPlayerIds?: string[]): Promise<void> {
  const id = env.LUDO_ROOMS.idFromName(roomId);
  const stub = env.LUDO_ROOMS.get(id);

  const response = await stub.fetch("https://room/create", {
    method: "POST",
    body: JSON.stringify({ roomId, mode, region, code, expectedPlayerIds }),
    headers: { "content-type": "application/json" }
  });
  if (!response.ok) throw new Error("Could not create the matched room.");
}
