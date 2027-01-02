// Gives the local demo account a crew with two crewmates, one of them a friend and one with a
// request waiting, through the normal API.
// Start the local API first (cd server && npm run dev), then: node scripts/seed-demo-crew.mjs
// Safe to run again: it only adds what is missing.

const BASE = process.env.DETOUR_API ?? "http://127.0.0.1:8787/v1";
const CREW = "Night Owls";

// Refuses anything but this machine, since it uses the development login.
if (!["127.0.0.1", "localhost"].includes(new URL(BASE).hostname)) {
  throw new Error("The demo crew is for a local API only.");
}

async function call(method, path, token, body) {
  const response = await fetch(BASE + path, {
    method,
    headers: {
      "X-Detour-Catalog": "anywhere",
      ...(body ? { "Content-Type": "application/json" } : {}),
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  if (!response.ok) throw new Error(`${method} ${path}: ${response.status} ${await response.text()}`);
  return response.json();
}

async function signIn(persona, handle, alien) {
  const { token, me } = await call("POST", "/dev/login", null, { persona, adult: true });
  if (!me.profile) {
    await call("PUT", "/me", token, {
      handle,
      interests: ["outdoors", "food", "social"],
      origin: "anywhere",
      minutes: 60,
      budgetCents: 1500,
      radiusM: 1500,
      stepFree: false,
    });
  }
  if (alien && !me.alien) await call("PUT", "/me/alien", token, alien);
  return token;
}

// A persona already at the free crew limit borrows Pro for a day. Only a local server allows that.
async function makeRoom(token, limits, needed) {
  if (needed && !limits.pro) await call("POST", "/billing/sync", token, { claimedPro: true });
}

const you = await signIn("alex", "alex");
const { crews, limits } = await call("GET", "/crews", you);
let crew = crews.find((item) => item.name === CREW);
if (!crew) {
  await makeRoom(you, limits, !limits.canCreate);
  crew = await call("POST", "/crews", you, { name: CREW });
}
const members = new Set(crew.members.map((member) => member.handle));
const others = {};

for (const [persona, handle, alien] of [
  ["sam", "sam", { alien: "noodle", coat: "bubblegum", name: "Waffles" }],
  ["jo", "joey", { alien: "oneEye", coat: "mint", name: "Turnip" }],
]) {
  const token = await signIn(persona, handle, alien);
  const { id } = await call("GET", "/me", token);
  others[persona] = { id, token };
  if (crew.members.some((member) => member.id === id) || members.has(handle)) continue;
  const theirs = await call("GET", "/crews", token);
  await makeRoom(token, theirs.limits, !crew.pro && theirs.crews.some((item) => !item.pro));
  const invite = await call("POST", `/crews/${crew.id}/invites`, you, {});
  await call("POST", "/invites/redeem", token, { token: invite.token });
}

// jo is a friend, and sam has asked to be one.
const { id: yourId } = await call("GET", "/me", you);
const friends = await call("GET", "/friends", you);
const relation = (id) =>
  [...friends.people, ...friends.incoming, ...friends.outgoing].find((person) => person.id === id)?.relation ??
  "none";
const { jo, sam } = others;
if (relation(jo.id) !== "friend") {
  if (relation(jo.id) !== "incoming") await call("POST", "/friends", you, { userId: jo.id });
  await call("POST", "/friends", jo.token, { userId: yourId });
}
if (relation(sam.id) === "none") await call("POST", "/friends", sam.token, { userId: yourId });

const done = await call("GET", `/crews/${crew.id}`, you);
console.log(`${done.name}: ${done.members.map((member) => member.handle).join(", ")}`);
