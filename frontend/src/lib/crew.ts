/**
 * The cast of Rebel Run. All characters, names and lines are original.
 *
 * Story: the Dominion of Stillness rules the galaxy and jams every
 * transmission, so the Rebellion carries its messages on foot. You are its
 * newest courier. Each planet (training phase) has a rebel ally who coaches
 * you and a Dominion boss who guards the long runs.
 */
import type { Dashboard } from "./types";

export type Faction = "rebel" | "dominion" | "droid";

export interface PortraitLook {
  kind: "human" | "droid-orb" | "droid-hunter" | "machine";
  skin?: string;
  hair?: string;
  hairStyle?: "short" | "long" | "bun" | "bald" | "wild" | "crop";
  headgear?: "none" | "hood" | "horned" | "helmet" | "cap" | "fur" | "bandana" | "headset" | "tiara" | "spikes";
  beard?: string;
  scar?: boolean;
  visor?: string;
  eyes?: string;
  outfit: string;
  accent: string;
}

export interface Voice {
  pitch: number;
  rate: number;
  prefer: string[]; // voice-name or language hints, best first
}

export interface Character {
  code: string;
  name: string;
  role: string;
  faction: Faction;
  planet: string | null;
  bio: string;
  quote: string;
  look: PortraitLook;
  voice: Voice;
  arrive?: string;
  liberate?: string;
  start?: string[];
  km?: string[];
  target?: string[];
  intro?: string;
  taunts?: string[];
  defeat?: string[];
}

export const CREW: Record<string, Character> = {
  bx42: {
    code: "bx42", name: "BX-42", role: "Coaching droid", faction: "droid", planet: null,
    bio: "A spherical courier-escort droid with one big optic and an opinion about everything. Programmed to keep recruits alive, and far too fond of statistics.",
    quote: "Easy means easy. I am watching your pace.",
    look: { kind: "droid-orb", outfit: "#9aa4c4", accent: "#49e6ff" },
    voice: { pitch: 1.55, rate: 1.08, prefer: ["Samantha", "en-US"] },
    km: [
      "Distance logged. My sensors are impressed.",
      "Cadence nominal. Keep those steps short and light.",
      "Another kilometre. My optic is watering. Metaphorically.",
      "Reminder: easy means easy. I am watching your pace.",
      "Hydration check. Have you had water recently? I have not. I am a droid.",
    ],
  },
  vela: {
    code: "vela", name: "Commander Vela Tor", role: "Rebel commander", faction: "rebel", planet: "aurelia",
    bio: "Ran messages through three Dominion blockades before she ever wore a commander's stripes. She recruits every courier personally — and remembers each one.",
    quote: "Every kilometre you run is a message the Dominion can't stop.",
    look: { kind: "human", skin: "#6b4430", hair: "#141018", hairStyle: "crop", headgear: "headset", outfit: "#e9eef8", accent: "#ff8a3d" },
    voice: { pitch: 1.0, rate: 0.98, prefer: ["Karen", "Samantha", "en-AU", "en-US"] },
    arrive: "You made it to the capital, {name}. Race week. Rest, eat, sleep — your legs are ready, even if your nerves say otherwise. Regent Vane's Wall waits at kilometre thirty-two. We go through it together.",
    start: [
      "This is it, {name}. The whole Rebellion is listening. Start slow — the Wall is at kilometre thirty-two, not at the start line.",
    ],
    km: ["Steady, courier. Every kilometre is a message delivered.", "The Rebellion is with you. Keep your rhythm."],
    target: ["Message delivered. Forty-two kilometres, and they couldn't stop you."],
  },
  sabo: {
    code: "sabo", name: "Sabo Renn", role: "Retired courier", faction: "rebel", planet: "dunerra",
    bio: "Ran the desert routes for forty years and still walks the dunes every morning. Swears by walk breaks, strong tea and never sprinting in the heat.",
    quote: "Even I walk the steep dunes, kid. That's how I'm still here.",
    look: { kind: "human", skin: "#b9805a", hairStyle: "bald", beard: "#f2efe8", headgear: "hood", outfit: "#b08850", accent: "#f2b25c" },
    voice: { pitch: 0.72, rate: 0.88, prefer: ["Daniel", "Arthur", "en-GB"] },
    arrive: "So you're the new courier. Welcome to Dunerra. Out here we don't sprint — we run a little, walk a little, and we finish. Do that for a few weeks and Sandlord Grusk will never catch you.",
    liberate: "Grusk's patrols are fleeing the dunes and the outposts are free. Your legs remember now, kid. Kiri is waiting for you on Glacivar.",
    start: ["Steady now. Walk breaks are part of the plan, not a failure.", "Easy pace, kid. The dunes reward patience."],
    km: ["That's another one behind you. The sand's getting easier, isn't it?", "Good. Breathe through it. You're doing what forty years taught me."],
    target: ["Done. That's how a courier crosses the dunes."],
  },
  kiri: {
    code: "kiri", name: "Kiri Vos", role: "Ice scout", faction: "rebel", planet: "glacivar",
    bio: "Grew up on the frozen garrison world and learned to cross it unseen. Believes slow, boring kilometres are the Rebellion's secret weapon.",
    quote: "Slow is smooth. Smooth becomes unstoppable.",
    look: { kind: "human", skin: "#f1d3bd", hair: "#2c2f3a", hairStyle: "bun", headgear: "fur", outfit: "#5f9fc4", accent: "#8fdcff" },
    voice: { pitch: 1.18, rate: 1.0, prefer: ["Moira", "Tessa", "Karen", "en-IE", "en-AU"] },
    arrive: "Welcome to Glacivar. The cold punishes anyone who rushes, so we'll build your engine with easy kilometres — boring, steady, magical. Frost Marshal Ysolde thinks rebels are too impatient for this. Prove her wrong.",
    liberate: "The garrison has thawed — Ysolde has fled the ice! Your engine is built, courier. Ranger Tamsin will meet you on Verdalis.",
    start: ["Nice and easy. If you can't talk, you're going too fast.", "Cool head, warm legs. Let's go."],
    km: ["Steady as ice. Keep it right there.", "Another kilometre of engine built. I love boring runs."],
    target: ["Mission done. Told you slow kilometres were magic."],
  },
  tamsin: {
    code: "tamsin", name: "Ranger Tamsin Oak", role: "Forest ranger", faction: "rebel", planet: "verdalis",
    bio: "Knows every ridge on the forest moon and has outrun Warden-9 more times than she can count. Hills are her favourite classroom.",
    quote: "Hills are strength training in disguise.",
    look: { kind: "human", skin: "#8d5a3b", hair: "#1b120c", hairStyle: "long", headgear: "bandana", outfit: "#3f7d4a", accent: "#6be08a" },
    voice: { pitch: 1.05, rate: 1.04, prefer: ["Samantha", "Fiona", "en-US", "en-GB"] },
    arrive: "Verdalis — my forest. Warden-9 hunts the canopy, so we move with purpose now: longer runs, tempo efforts, a few hills. You're stronger than you think, courier.",
    liberate: "Warden-9 is scrap and the canopy is ours again! You run like a ranger now. Dax is waiting on Pyrrhos — bring water. Lots of water.",
    start: ["Light on your feet. Let the trail carry you.", "Today we get stronger. Shoulders down, arms relaxed."],
    km: ["That's how rangers move. Keep flowing.", "Beautiful rhythm. The whole forest is cheering."],
    target: ["Objective complete. The canopy is proud of you."],
  },
  dax: {
    code: "dax", name: "Dax Ember", role: "Defector pilot", faction: "rebel", planet: "pyrrhos",
    bio: "Flew for the Dominion until he saw what Vorrhal's foundries did to Pyrrhos. Now he guides rebels through the lava tunnels, cracking jokes the whole way.",
    quote: "Fuel early, fuel often, and never trust a quiet volcano.",
    look: { kind: "human", skin: "#e0ac87", hair: "#a3311a", hairStyle: "wild", headgear: "headset", scar: true, outfit: "#4b5268", accent: "#ff7a45" },
    voice: { pitch: 0.95, rate: 1.1, prefer: ["Alex", "Rishi", "Daniel", "en-IN", "en-US"] },
    arrive: "Welcome to the hottest place in the galaxy, courier. Vorrhal's foundries hide the longest runs of your campaign — thirty kilometres and up. Eat before, eat during, and sleep like it's your job.",
    liberate: "The foundries are dark — Vorrhal's fleet has scattered! You just survived the peak of your training. Go rest in the clouds; the Baroness will spoil you.",
    start: ["Fuel loaded? Good. Let's light this up — slowly.", "Patience first, fireworks later."],
    km: ["Ha! Vorrhal's sensors can't even track you.", "Another one down. Take a sip of water while you're at it."],
    target: ["Boom. Mission complete. Now refuel, hotshot."],
  },
  seraphine: {
    code: "seraphine", name: "Baroness Seraphine Aerin", role: "Cloud-city host", faction: "rebel", planet: "nimbara",
    bio: "Hides rebel couriers in her floating city above the storms. Insists on rest, good food and fresh legs before any great journey.",
    quote: "The work is done, darling. Now we let it become strength.",
    look: { kind: "human", skin: "#f5dccb", hair: "#cbb7ff", hairStyle: "long", headgear: "tiara", outfit: "#8f6ad0", accent: "#e7b8ff" },
    voice: { pitch: 1.12, rate: 0.93, prefer: ["Moira", "Serena", "Kate", "en-GB", "en-IE"] },
    arrive: "Welcome to Nimbara, darling. You've trained for months — now we taper. Shorter runs, plenty of sleep and absolutely no heroics. The Tempest Engine below feeds on doubt; a rested courier gives it nothing.",
    liberate: "The Tempest Engine has gone silent and the skies are clear. You're rested and ready. Commander Tor is waiting on Aurelia Prime.",
    start: ["Gently, darling. Today is about feeling fresh.", "Short and sweet. Save the fire for race day."],
    km: ["Exquisite. Effortless. Exactly right.", "Lovely. Don't you dare speed up."],
    target: ["Perfect. Now go and put your feet up."],
  },
  juno: {
    code: "juno", name: "Quartermaster Juno Pell", role: "Galley quartermaster", faction: "rebel", planet: null,
    bio: "Runs the galley of the courier fleet and has fed three generations of runners. Believes a courier who skips breakfast before a boss fight is a courier who walks home.",
    quote: "Fuel the hard days. Trim the easy ones.",
    look: { kind: "human", skin: "#a56b46", hair: "#2b1b12", hairStyle: "bun", headgear: "bandana", outfit: "#5d6b3c", accent: "#ffb547" },
    voice: { pitch: 1.08, rate: 1.0, prefer: ["Tessa", "Moira", "Karen", "en-ZA", "en-IE"] },
    km: ["Remember to drink, courier. The galley can't refill you mid-dune."],
    target: ["Done. Now come and eat something proper."],
  },
  brakka: {
    code: "brakka", name: "Forgemaster Brakka Vey", role: "Forgemaster of the Rebellion", faction: "rebel", planet: "forge",
    bio: "Hammered starship hulls in the asteroid foundries for thirty years before the Rebellion asked her to rebuild its pilots instead. No machines, no weights: just your own body, good form and showing up.",
    quote: "Clean reps. Every one of them counts.",
    look: { kind: "human", skin: "#8a5a3c", hair: "#d8d2c8", hairStyle: "crop", headgear: "bandana", scar: true, outfit: "#4a3b33", accent: "#ff9a52" },
    voice: { pitch: 0.82, rate: 0.96, prefer: ["Moira", "Karen", "Tessa", "en-GB", "en-IE"] },
    arrive: "Welcome to the Forge, {name}. Out here we rebuild pilots the old way: your own bodyweight, clean form and showing up. A few sessions a week, a trial every month, and you'll be a little stronger each time. Grab some floor.",
    start: ["Furnace is lit, {name}. Clean reps, steady breathing. Let's work."],
    target: ["Session done. That's another hammer blow on the hull."],
  },
  grusk: {
    code: "grusk", name: "Sandlord Grusk", role: "Dominion tax baron", faction: "dominion", planet: "dunerra",
    bio: "Rides a dune leviathan and taxes every drop of water on Dunerra. Can't stand anyone who moves faster than his beast.",
    quote: "Nobody crosses my dunes for free.",
    look: { kind: "human", skin: "#7d8f5a", headgear: "horned", eyes: "#ff5d4d", outfit: "#5a4632", accent: "#c9873a" },
    voice: { pitch: 0.5, rate: 0.85, prefer: ["Fred", "Ralph", "Daniel", "en-US"] },
    intro: "A recruit? On MY dunes? You'll be walking home before the first sandstorm.",
    taunts: ["My leviathan is getting closer, little courier!", "Halfway and already thirsty? Pay the water tax!", "Turn back. The dunes always win."],
    defeat: ["Curse these legs! The dunes... are yours.", "Impossible! My leviathan tired before you did!"],
  },
  ysolde: {
    code: "ysolde", name: "Frost Marshal Ysolde", role: "Garrison commander", faction: "dominion", planet: "glacivar",
    bio: "Commands Glacivar's ice fortress. Believes rebels are too impatient for long, slow work — and freezes those who rush.",
    quote: "Impatience is how rebels freeze.",
    look: { kind: "human", skin: "#e6edf5", headgear: "helmet", visor: "#8fdcff", outfit: "#dce8f5", accent: "#8fdcff" },
    voice: { pitch: 0.85, rate: 0.9, prefer: ["Karen", "Victoria", "en-AU"] },
    intro: "Another impatient rebel. Run too fast and the cold will take you.",
    taunts: ["Your pace is slipping, rebel. I can hear your breath freezing.", "Halfway across my ice. The worst is still ahead.", "Stop now. Stillness is so... comfortable."],
    defeat: ["You stayed patient. How irritating.", "The ice cracks. Glacivar is lost."],
  },
  warden9: {
    code: "warden9", name: "Warden-9", role: "Dominion hunter droid", faction: "dominion", planet: "verdalis",
    bio: "A tracking droid that stalks the forest moon on eight legs. It recalculates relentlessly but has never understood hills.",
    quote: "Target acquired. Target is... still running.",
    look: { kind: "droid-hunter", outfit: "#5b6070", accent: "#ff4d4d" },
    voice: { pitch: 0.35, rate: 1.12, prefer: ["Zarvox", "Trinoids", "Fred"] },
    intro: "Scanning. Rebel courier detected. Probability of escape: low.",
    taunts: ["Recalculating. Your heart rate is elevated.", "Fifty percent complete. Escape probability increasing. Unacceptable.", "Incline detected. Hills will slow you."],
    defeat: ["Error. Error. Target has escaped.", "Systems failing. The canopy... is yours."],
  },
  vorrhal: {
    code: "vorrhal", name: "Admiral Vorrhal", role: "Master of the foundries", faction: "dominion", planet: "pyrrhos",
    bio: "Commands the magma foundries that fuel the Dominion fleet. Treats heat as a weapon and endurance as weakness.",
    quote: "The fire takes everyone eventually.",
    look: { kind: "human", skin: "#c9a28a", hair: "#3a3a40", hairStyle: "short", headgear: "cap", scar: true, outfit: "#2a2c36", accent: "#ffb547" },
    voice: { pitch: 0.7, rate: 0.9, prefer: ["Daniel", "Arthur", "en-GB"] },
    intro: "Thirty kilometres through my foundries? The heat will melt that ambition.",
    taunts: ["Feel that heat? My foundries never tire.", "Halfway. Your fuel is running low, courier.", "The wall is coming. It always comes."],
    defeat: ["The fire... couldn't stop you.", "My foundries go dark. Well run, rebel."],
  },
  tempest: {
    code: "tempest", name: "The Tempest Engine", role: "Storm-fortress AI", faction: "dominion", planet: "nimbara",
    bio: "A Dominion weather machine churning storms beneath Nimbara. It feeds on the restless doubt couriers feel while tapering.",
    quote: "Restlessness detected. Storm intensifying.",
    look: { kind: "machine", outfit: "#3b2a5c", accent: "#b98bff" },
    voice: { pitch: 0.3, rate: 0.95, prefer: ["Trinoids", "Zarvox", "Fred"] },
    intro: "Taper detected. Your legs feel strange. Perhaps you should train harder. Perhaps you should doubt.",
    taunts: ["Phantom aches detected. Doubt is spreading.", "You feel slow. You feel sluggish. Run faster.", "The storm grows."],
    defeat: ["Signal lost. The courier is rested.", "Storm dissipating. Clear skies."],
  },
  vane: {
    code: "vane", name: "Regent Vane", role: "Regent of the Dominion of Stillness", faction: "dominion", planet: "aurelia",
    bio: "Rules the galaxy from Aurelia Prime by keeping everyone still. Built the Wall at kilometre 32 to break any courier who reaches it.",
    quote: "Everyone stops eventually. Everyone.",
    look: { kind: "human", skin: "#ded6e3", hair: "#c9c9d6", hairStyle: "short", headgear: "spikes", eyes: "#ffd95a", outfit: "#1e1630", accent: "#ffd95a" },
    voice: { pitch: 0.6, rate: 0.82, prefer: ["Daniel", "Oliver", "Arthur", "en-GB"] },
    intro: "So the little courier has come to my capital. My Wall waits at kilometre thirty-two. Everyone stops there.",
    taunts: ["Ten kilometres... how quaint.", "Halfway. Your legs are writing letters of complaint.", "The Wall, courier. Can you feel it?"],
    defeat: ["No... the Wall has fallen. The message is delivered.", "Impossible. The galaxy... moves again."],
  },
};

export const PLANET_CAST: Record<string, { ally: string; boss: string }> = {
  dunerra: { ally: "sabo", boss: "grusk" },
  glacivar: { ally: "kiri", boss: "ysolde" },
  verdalis: { ally: "tamsin", boss: "warden9" },
  pyrrhos: { ally: "dax", boss: "vorrhal" },
  nimbara: { ally: "seraphine", boss: "tempest" },
  aurelia: { ally: "vela", boss: "vane" },
};

export const PLANET_ORDER = ["dunerra", "glacivar", "verdalis", "pyrrhos", "nimbara", "aurelia"];

export function fill(text: string, name: string): string {
  return text.replaceAll("{name}", name.split(" ")[0]);
}

export function pick<T>(arr: T[] | undefined, seed: number): T | undefined {
  if (!arr || !arr.length) return undefined;
  return arr[Math.abs(seed) % arr.length];
}

/* ------------------------------------------------------------------ story transmissions */

export interface StoryEvent {
  code: string;
  speaker: Character;
  kicker: string;
  text: string;
  intercept?: { speaker: Character; text: string };
}

const INTRO_TEXT =
  "Welcome to the Rebel Run, {name}. The Dominion of Stillness jams every channel in the galaxy, so our messages travel the old way — on foot, carried by couriers like you. Your route ends on Aurelia Prime, on race day. Start slow. Stay consistent. And never let them make you stand still.";
const FINALE_TEXT =
  "Message delivered. Forty-two kilometres, and the Dominion couldn't stop you. The galaxy is moving again — and you, {name}, are a Legend of the Long Run.";

/** The next unseen story transmission for this pilot, if any. */
export function nextStoryEvent(d: Dashboard, seen: string[], name: string): StoryEvent | null {
  const has = (c: string) => seen.includes(c);
  const unlocked = new Set(d.game.unlocked_codes);
  if (!has("intro")) {
    return {
      code: "intro", speaker: CREW.vela, kicker: "Incoming transmission · Rebel Command", text: fill(INTRO_TEXT, name),
      intercept: { speaker: CREW.vane, text: CREW.vane.quote },
    };
  }
  if (unlocked.has("legend") && !has("finale")) {
    return { code: "finale", speaker: CREW.vela, kicker: "Priority transmission · Rebel Command", text: fill(FINALE_TEXT, name),
      intercept: { speaker: CREW.vane, text: pick(CREW.vane.defeat, 0)! } };
  }
  for (const planet of PLANET_ORDER.slice(0, 5)) {
    if (unlocked.has(`liberated_${planet}`) && !has(`liberate_${planet}`)) {
      const cast = PLANET_CAST[planet];
      const ally = CREW[cast.ally];
      return {
        code: `liberate_${planet}`, speaker: ally, kicker: "Planet liberated", text: fill(ally.liberate ?? "", name),
        intercept: { speaker: CREW[cast.boss], text: pick(CREW[cast.boss].defeat, 1)! },
      };
    }
  }
  const planet = d.plan?.planet.code;
  if (planet === "forge") {
    if (has("arrive_forge")) return null;
    return { code: "arrive_forge", speaker: CREW.brakka, kicker: "Incoming transmission · The Forge", text: fill(CREW.brakka.arrive ?? "", name) };
  }
  if (planet && PLANET_CAST[planet] && !has(`arrive_${planet}`)) {
    const cast = PLANET_CAST[planet];
    const ally = CREW[cast.ally];
    return {
      code: `arrive_${planet}`, speaker: ally, kicker: `Arriving on ${d.plan!.planet.name}`, text: fill(ally.arrive ?? "", name),
      intercept: { speaker: CREW[cast.boss], text: CREW[cast.boss].intro ?? CREW[cast.boss].quote },
    };
  }
  return null;
}

/** Characters the pilot has met, given which planets they've reached. */
export function metCharacters(reachedPlanets: Set<string>, seen: string[]): Set<string> {
  const met = new Set(["bx42", "vela", "vane", "juno"]);
  if (seen.includes("arrive_forge")) met.add("brakka");
  for (const [planet, cast] of Object.entries(PLANET_CAST)) {
    if (reachedPlanets.has(planet) || seen.includes(`arrive_${planet}`)) {
      met.add(cast.ally);
      met.add(cast.boss);
    }
  }
  return met;
}
