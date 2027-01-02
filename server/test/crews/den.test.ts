import { randomUUID } from "node:crypto";
import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { stripJpegMetadata } from "../../src/crews/jpeg.js";
import { votesNeeded, type Den } from "../../src/crews/den.js";
import { DEFAULT_TEST_NOW, setup } from "../harness.js";
import { api, errorCode, json, type Session } from "./helpers.js";

const segment = (marker: number, payload: Buffer) => {
  const head = Buffer.from([0xff, marker, 0, 0]);
  head.writeUInt16BE(payload.length + 2, 2);
  return Buffer.concat([head, payload]);
};
const JPEG = Buffer.concat([
  Buffer.from([0xff, 0xd8]),
  segment(0xe0, Buffer.from("JFIF\0")),
  segment(0xe1, Buffer.from("Exif\0\0GPS-SECRET")),
  segment(0xfe, Buffer.from("COMMENT-SECRET")),
  segment(0xda, Buffer.from([1, 2])),
  Buffer.from([9, 8, 7, 0xff, 0xd9]),
  Buffer.from("TRAILING-SECRET"),
]);
const PHOTO = JPEG.toString("base64");
const quest = (n: number) => `11000000-0000-4000-8000-${String(n).padStart(12, "0")}`;
const KITCHEN_QUEST = "12000000-0000-4000-8000-000000000001";

describe("den helpers", () => {
  it("strips EXIF, comments and trailing bytes but keeps the image", () => {
    const clean = stripJpegMetadata(JPEG);
    expect(clean.toString("latin1")).not.toContain("SECRET");
    expect(clean.toString("latin1")).toContain("JFIF");
    expect(clean.subarray(-5)).toEqual(Buffer.from([9, 8, 7, 0xff, 0xd9]));
  });

  it("rejects anything that is not a whole JPEG", () => {
    for (const bytes of [Buffer.from("<svg/>"), JPEG.subarray(0, 12), Buffer.from([0xff, 0xd8, 0xff, 0xe1, 0xff, 0xff])]) {
      expect(() => stripJpegMetadata(bytes)).toThrow("JPEG");
    }
  });

  it("asks for everyone else, capped at two votes", () => {
    expect([1, 2, 3, 8].map(votesNeeded)).toEqual([1, 1, 2, 2]);
  });
});

describe("den API", () => {
  let h: Awaited<ReturnType<typeof setup>>;
  let alex: Session;
  let sam: Session;
  let jo: Session;
  let crewId: string;

  beforeEach(async () => {
    h = await setup();
    alex = await h.login("alex");
    sam = await h.login("sam");
    jo = await h.login("jo");
    crewId = (await json<{ id: string }>(await api(h.app, alex, "POST", "/crews", { name: "Porch Goblins" }))).id;
  });
  afterEach(() => h.db.close());

  async function join(guest: Session) {
    const invite = await json<{ token: string }>(await api(h.app, alex, "POST", `/crews/${crewId}/invites`, {}));
    expect((await api(h.app, guest, "POST", "/invites/redeem", { token: invite.token })).status).toBe(200);
  }

  async function finish(who: Session, n: number): Promise<string> {
    const accepted = await h.app.request(`/v1/quests/${quest(n)}/accept`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${who.token}`,
        "Content-Type": "application/json",
        "Idempotency-Key": randomUUID(),
        "X-Detour-Catalog": "anywhere",
      },
      body: "{}",
    });
    expect(accepted.status).toBe(200);
    const session = await json<{ id: string }>(accepted);
    const done = await api(h.app, who, "POST", `/sessions/${session.id}/complete`, { method: "self" });
    return (await json<{ memory: { id: string } }>(done)).memory.id;
  }

  const share = (who: Session, memoryId: string, caption = "It was a croissant.", photo = PHOTO) =>
    api(h.app, who, "POST", `/crews/${crewId}/den/lore`, { memoryId, caption, photo });
  const den = async (who: Session) => json<Den>(await api(h.app, who, "GET", `/crews/${crewId}/den`));

  it("shares once, serves a clean photo to the crew, and hides everything from outsiders", async () => {
    await join(sam);
    const memoryId = await finish(alex, 1);
    const first = await json<Den>(await share(alex, memoryId, "  It was  a croissant. "));
    expect(first).toMatchObject({ crewId, name: "Porch Goblins", energy: 20, goal: 100, kitchen: false });
    expect(first.lore).toHaveLength(1);
    expect(first.lore[0]).toMatchObject({
      handle: "alex", caption: "It was a croissant.", canon: false, votes: 0, votesNeeded: 1, voted: false, canRemove: true,
    });
    const replay = await json<Den>(await share(alex, memoryId, "Different"));
    expect(replay).toEqual(first);

    const loreId = first.lore[0]!.id;
    const photo = await json<{ jpeg: string }>(await api(h.app, sam, "GET", `/lore/${loreId}/photo`));
    expect(Buffer.from(photo.jpeg, "base64")).toEqual(stripJpegMetadata(JPEG));
    expect((await den(sam)).lore[0]!.canRemove).toBe(false);

    for (const [method, path, body] of [
      ["GET", `/crews/${crewId}/den`, undefined],
      ["GET", `/lore/${loreId}/photo`, undefined],
      ["PUT", `/lore/${loreId}/vote`, {}],
      ["DELETE", `/lore/${loreId}`, undefined],
    ] as const) {
      expect((await api(h.app, jo, method, path, body)).status).toBe(404);
    }
    expect((await share(jo, await finish(jo, 1))).status).toBe(404);
  });

  it("rejects other people's memories, bad captions and bad photos", async () => {
    await join(sam);
    const memoryId = await finish(alex, 1);
    expect((await share(sam, memoryId)).status).toBe(404);
    for (const [caption, photo] of [
      ["   ", PHOTO],
      ["x".repeat(71), PHOTO],
      ["ok", Buffer.from("<svg/>").toString("base64")],
      ["ok", "not base64!"],
      ["ok", "A".repeat(1_700_000)],
    ] as const) {
      const response = await share(alex, memoryId, caption, photo);
      expect(response.status).toBe(422);
      expect(await errorCode(response)).toBe("invalid");
    }
    expect((await den(alex)).energy).toBe(0);
  });

  it("makes lore canon after two friends vote, and pays energy once", async () => {
    await join(sam);
    await join(jo);
    const memoryId = await finish(alex, 1);
    const loreId = (await json<Den>(await share(alex, memoryId))).lore[0]!.id;
    expect((await api(h.app, alex, "PUT", `/lore/${loreId}/vote`, {})).status).toBe(403);
    const once = await json<Den>(await api(h.app, sam, "PUT", `/lore/${loreId}/vote`, {}));
    expect(once.lore[0]).toMatchObject({ canon: false, votes: 1, votesNeeded: 2, voted: true });
    await api(h.app, sam, "PUT", `/lore/${loreId}/vote`, {});
    const twice = await json<Den>(await api(h.app, jo, "PUT", `/lore/${loreId}/vote`, {}));
    expect(twice).toMatchObject({ energy: 30 });
    expect(twice.lore[0]).toMatchObject({ canon: true, votes: 2 });

    const gone = await json<Den>(await api(h.app, alex, "DELETE", `/lore/${loreId}`));
    expect(gone).toMatchObject({ energy: 30, lore: [] });
    expect((await api(h.app, sam, "GET", `/lore/${loreId}/photo`)).status).toBe(404);
    expect(await json<Den>(await share(alex, memoryId))).toMatchObject({ energy: 30 });
  });

  it("gives no energy for repeating a quest that earned no XP", async () => {
    await share(alex, await finish(alex, 1));
    const second = await json<Den>(await share(alex, await finish(alex, 1)));
    expect(second.lore).toHaveLength(2);
    expect(second.energy).toBe(20);
  });

  it("lets the host moderate, and removes a member's photos and votes when they leave or delete", async () => {
    await join(sam);
    await join(jo);
    const samLore = (await json<Den>(await share(sam, await finish(sam, 1)))).lore[0]!.id;
    const alexLore = (await json<Den>(await share(alex, await finish(alex, 2)))).lore.find((l) => l.userId === alex.id)!.id;
    expect((await api(h.app, jo, "DELETE", `/lore/${samLore}`)).status).toBe(403);
    await api(h.app, sam, "PUT", `/lore/${alexLore}/vote`, {});
    expect((await api(h.app, sam, "DELETE", `/crews/${crewId}/membership`)).status).toBe(200);
    const after = await den(alex);
    expect(after.lore.map((l) => [l.id, l.votes])).toEqual([[alexLore, 0]]);
    expect(after.energy).toBe(40);

    const joLore = (await json<Den>(await share(jo, await finish(jo, 1)))).lore.find((l) => l.userId === jo.id)!.id;
    expect((await api(h.app, alex, "DELETE", `/lore/${joLore}`)).status).toBe(200);
    await share(jo, await finish(jo, 2));
    expect((await api(h.app, jo, "DELETE", "/account")).status).toBe(200);
    expect((await den(alex)).lore.map((l) => l.id)).toEqual([alexLore]);
    const photos = await h.db.query<{ count: number }>(`SELECT COUNT(*)::int AS count FROM den_photos`);
    expect(photos[0]!.count).toBe(1);
  });

  it("opens the kitchen at 100 energy and reveals its quests only to that crew", async () => {
    const catalog = async (who: Session) => {
      const response = await h.app.request("/v1/quests", {
        headers: { Authorization: `Bearer ${who.token}`, "X-Detour-Catalog": "anywhere" },
      });
      return (await json<{ quests: { id: string }[] }>(response)).quests.map((q) => q.id);
    };
    for (let day = 0; day < 4; day += 1) {
      h.setNow(new Date(DEFAULT_TEST_NOW.getTime() + day * 60_000));
      await share(alex, await finish(alex, day + 1));
    }
    expect(await den(alex)).toMatchObject({ energy: 80, kitchen: false });
    expect(await catalog(alex)).not.toContain(KITCHEN_QUEST);
    await share(alex, await finish(alex, 5));
    expect(await den(alex)).toMatchObject({ energy: 100, kitchen: true });
    expect(await catalog(alex)).toContain(KITCHEN_QUEST);
    expect(await catalog(jo)).not.toContain(KITCHEN_QUEST);
  });
});
