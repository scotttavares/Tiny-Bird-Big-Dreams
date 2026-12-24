(function (tvRoot) {
// A stand-in for the web page, so the game's script loads where there is no page (JavaScriptCore on the TV).
// Everything here is local to the wrapper build-tv.py puts round game-tv.js, so it never touches a real page either.
let tvNow = 0; // the only clock: the time given to tvFrame
const performance = {now: () => tvNow};
const console = {log() {}, info() {}, warn() {}, error() {}, debug() {}};
const setTimeout = () => 0, clearTimeout = () => {}, setInterval = () => 0, clearInterval = () => {}; // nothing fires by itself
const requestAnimationFrame = () => 0, cancelAnimationFrame = () => {}, queueMicrotask = () => {};
const localStorage = {getItem: () => null, setItem() {}, removeItem() {}, clear() {}, key: () => null, length: 0};
const sessionStorage = localStorage;
const navigator = {userAgent: "PaperWarsTV", language: "en", languages: ["en"], maxTouchPoints: 0, onLine: false};
const location = {search: "", hash: "", href: "tv:", hostname: "tv", host: "tv", protocol: "tv:", pathname: "/", origin: "tv:", reload() {}};
const matchMedia = () => ({matches: false, addEventListener() {}, removeEventListener() {}, addListener() {}, removeListener() {}});
const getComputedStyle = () => ({display: "none", getPropertyValue: () => ""});
const addEventListener = () => {}, removeEventListener = () => {}, dispatchEvent = () => true;
const innerWidth = 1920, innerHeight = 1080, devicePixelRatio = 1;
class URLSearchParams { get() { return null; } has() { return false; } getAll() { return []; } }

// A canvas nobody sees: the game's menus may draw on their own canvases while loading.
const tvIgnoredContext = () => new Proxy({canvas: {width: 0, height: 0}, globalAlpha: 1}, {
  get(t, k) { return k in t ? t[k] : typeof k !== "string" ? undefined : k === "measureText" ? () => ({width: 0}) : k.startsWith("create") ? () => ({addColorStop() {}}) : () => {}; },
});
// Any element of the page. It remembers what is set on it and does nothing else.
const TV_LISTS = /^(querySelectorAll|getElementsBy\w+|getAnimations|getClientRects)$/;
const TV_ELEMENTS = /^(querySelector|closest|cloneNode|appendChild|append|insertBefore)$/;
const TV_RELATIVES = /^(parentNode|parentElement|firstChild|firstElementChild|lastElementChild|nextElementSibling|previousElementSibling|content)$/;
const TV_ACTIONS = /^(addEventListener|removeEventListener|dispatchEvent|setAttribute|removeAttribute|toggleAttribute|remove|removeChild|focus|blur|click|prepend|replaceChildren|replaceWith|setPointerCapture|releasePointerCapture|insertAdjacentHTML|insertAdjacentElement|scrollIntoView|scrollTo|animate|showModal|close|play|pause|load)$/;
function tvElement() {
  const kept = {style: {setProperty() {}, removeProperty() {}}, dataset: {}, classList: {add() {}, remove() {}, toggle() {}, replace() {}, contains: () => true}, width: 0, height: 0,
    value: "", checked: false, textContent: "", innerHTML: "", children: [], childNodes: [], offsetWidth: 0, offsetHeight: 0, clientWidth: 0, clientHeight: 0, scrollTop: 0, scrollHeight: 0};
  let context = null;
  return new Proxy(kept, {
    get(t, k) {
      if (k in t) return t[k];
      if (typeof k !== "string") return undefined;
      if (k === "getContext") return () => context || (context = tvIgnoredContext());
      if (k === "getBoundingClientRect") return () => ({left: 0, top: 0, right: 0, bottom: 0, width: 0, height: 0, x: 0, y: 0});
      if (k === "getAttribute") return () => null;
      if (k === "hasAttribute" || k === "matches" || k === "contains") return () => false;
      if (TV_LISTS.test(k)) return () => [];
      if (TV_ELEMENTS.test(k)) return () => tvElement();
      if (TV_ACTIONS.test(k)) return () => {};
      if (TV_RELATIVES.test(k)) return t[k] = tvElement();
      return undefined;
    },
  });
}
const tvElements = {};
const document = {
  getElementById: id => tvElements[id] || (tvElements[id] = tvElement()),
  createElement: tvElement, createElementNS: tvElement, createTextNode: tvElement, createDocumentFragment: tvElement,
  querySelector: tvElement, querySelectorAll: () => [], getElementsByClassName: () => [],
  addEventListener() {}, removeEventListener() {}, body: tvElement(), documentElement: tvElement(), head: tvElement(), activeElement: null,
  hidden: false, visibilityState: "visible", title: "", fonts: {ready: Promise.resolve(), load: () => Promise.resolve([]), addEventListener() {}},
};
const window = {document, performance, console, setTimeout, clearTimeout, setInterval, clearInterval, requestAnimationFrame, cancelAnimationFrame, localStorage, sessionStorage, navigator,
  location, matchMedia, getComputedStyle, addEventListener, removeEventListener, dispatchEvent, innerWidth, innerHeight, devicePixelRatio, URLSearchParams};
window.window = window.self = window.parent = window.top = window;
const self = window;

// A canvas that records. Each frame becomes one flat list of numbers, so JavaScript and Swift talk once a frame.
// Buffer format: a command's code, then its arguments. Text and colours are indexes into `strings`.
const TV_CODE = {save: 1, restore: 2, beginPath: 3, closePath: 4, moveTo: 5, lineTo: 6, arc: 7, ellipse: 8, quadraticCurveTo: 9, bezierCurveTo: 10, rect: 11, roundRect: 12,
  fill: 13, stroke: 14, clip: 15, fillRect: 16, strokeRect: 17, clearRect: 18, fillText: 19, translate: 20, rotate: 21, scale: 22, setTransform: 23, setLineDash: 24,
  fillStyle: 25, strokeStyle: 26, lineWidth: 27, lineCap: 28, lineJoin: 29, globalAlpha: 30, font: 31, textAlign: 32};
const TV_FRESH = {fillStyle: "#000000", strokeStyle: "#000000", lineWidth: 1, lineCap: "butt", lineJoin: "miter", globalAlpha: 1, font: "10px sans-serif", textAlign: "start"};

class TvContext {
  constructor(canvas, measure) { this.canvas = canvas; this.measure = measure; this.buf = new Float64Array(16384); this.strings = []; this.index = new Map(); this.fresh(); }
  fresh() { this.n = 0; this.now = {...TV_FRESH}; this.stack = []; }
  room(count) { if (this.n + count > this.buf.length) { const old = this.buf; this.buf = new Float64Array(Math.max(old.length * 2, this.n + count)); this.buf.set(old); } }
  text(s) { let i = this.index.get(s); if (i === undefined) { i = this.strings.length; this.strings.push(s); this.index.set(s, i); } return i; }
  // A real canvas ignores a call with a number that isn't finite, so that call isn't recorded either.
  put(code, ...args) {
    for (let i = 0; i < args.length; i++) if (!Number.isFinite(args[i])) return;
    this.room(args.length + 1); this.buf[this.n++] = code; for (let i = 0; i < args.length; i++) this.buf[this.n++] = args[i];
  }
  save() { this.stack.push({...this.now}); this.put(TV_CODE.save); }
  restore() { if (this.stack.length) { this.now = this.stack.pop(); this.put(TV_CODE.restore); } }
  arc(x, y, r, a0, a1, ccw) { this.put(TV_CODE.arc, x, y, r, a0, a1, ccw ? 1 : 0); }
  ellipse(x, y, rx, ry, rot, a0, a1, ccw) { this.put(TV_CODE.ellipse, x, y, rx, ry, rot, a0, a1, ccw ? 1 : 0); }
  fillText(s, x, y) { this.put(TV_CODE.fillText, this.text(String(s)), x, y); }
  setLineDash(list) { this.put(TV_CODE.setLineDash, list.length, ...list); }
  measureText(s) { return {width: this.measure(String(s), this.now.font)}; }
}
for (const name of ["beginPath", "closePath", "moveTo", "lineTo", "quadraticCurveTo", "bezierCurveTo", "rect", "roundRect", "fill", "stroke", "clip", "fillRect", "strokeRect", "clearRect",
  "translate", "rotate", "scale", "setTransform"]) { const code = TV_CODE[name]; TvContext.prototype[name] = function (...a) { this.put(code, ...a); }; }
for (const name of ["fillStyle", "strokeStyle", "lineCap", "lineJoin", "font", "textAlign"]) Object.defineProperty(TvContext.prototype, name, {
  get() { return this.now[name]; }, set(v) { v = String(v); if (this.now[name] !== v) { this.now[name] = v; this.put(TV_CODE[name], this.text(v)); } } });
for (const [name, ok] of [["lineWidth", v => v > 0], ["globalAlpha", v => v >= 0 && v <= 1]]) Object.defineProperty(TvContext.prototype, name, {
  get() { return this.now[name]; }, set(v) { v = Number(v); if (Number.isFinite(v) && ok(v) && this.now[name] !== v) { this.now[name] = v; this.put(TV_CODE[name], v); } } });
// Anything the player can't draw stops here, by name, and never just goes missing from the picture.
const tvUnsupported = name => { throw Error(`canvas command not supported: ${name}`); };
for (const name of ["arcTo", "strokeText", "drawImage", "createLinearGradient", "createRadialGradient", "createConicGradient", "createPattern", "transform", "resetTransform", "getTransform",
  "getImageData", "putImageData", "createImageData", "getLineDash", "isPointInPath", "isPointInStroke", "reset"]) TvContext.prototype[name] = () => tvUnsupported(name);
for (const name of ["textBaseline", "direction", "filter", "shadowBlur", "shadowColor", "shadowOffsetX", "shadowOffsetY", "globalCompositeOperation", "lineDashOffset", "miterLimit",
  "imageSmoothingEnabled", "letterSpacing"]) Object.defineProperty(TvContext.prototype, name, { get: () => tvUnsupported(name), set: () => tvUnsupported(name) });

class TvCanvas {
  constructor(width, height, measure) { this.width = width; this.height = height; this.context = new TvContext(this, measure); }
  getContext() { return this.context; }
  // The frame so far, and a fresh start for the next one. `strings` only ever grows, so indexes stay good between frames.
  take() { const c = this.context, frame = {n: c.n, buf: c.buf, strings: c.strings}; c.fresh(); return frame; }
}


// Logical size of one Duo half in tent mode. y = distance from the crease (top edge).
// The page is always 360 wide. Its height starts at 480 (3:4) and grows to fill a tall phone screen when a match
// starts (user, 2026-11-03: "fill in the screen with the game"). The intro keeps its own 360 x 480 page (IH).
const W = 360, IH = 480, DOT_R = 4, NEAR = 18, MAX_UNITS = 5, MAX_REINFORCED = 7;
let H = IH;
const RED = "#c0392b";
// Soldier lines live in voice-lines.json; build-sounds.py inlines them here, plus their recorded voices.
const LINES = {/*LINES*/"ready": ["Ready for battle!", "Reporting for duty!", "Sir, yes sir!", "Locked and loaded!", "Born for this. Like, just now.", "Where do you want me, Sarge?", "Pencil sharp, spirit sharper!", "Is this the right page?", "Ready when you are!", "Hold the line! ...Which line? They're all lines.", "This spot looks safe. Probably.", "Fresh ink, fresh courage!", "I'll guard this margin with my life!", "Present and accounted for!", "Nobody fold the paper, okay?", "Let's draw some glory!", "Standing by!", "Do I get a helmet? No? Okay.", "Mom, I'm on the page!", "For the notebook!", "Private Pencil, ready to scribble!", "I was told there'd be snacks.", "Facing the right way? Good.", "Can I stand next to the cool guy?", "I've trained for this my whole three seconds.", "Somebody draw me a sandwich.", "Don't erase me, I'm new!", "Permission to look brave, Sarge?", "I can see my house from here! It's a doodle.", "Ink dry. Courage... mostly dry.", "Stand tall. Well, as tall as a stick can.", "I promise not to wander off the page.", "Is it too late to join the art club?", "Who's got my back? Anyone? Hello?", "Feeling pointy, Sarge!", "Another glorious day in the Corps!", "Another glorious day in the Notebook!", "I love the smell of pencil shavings in the morning!", "Oorah!", "Hooah!", "Oscar Mike!", "Roger that!", "Wilco!"], "fort": ["Fort's up! Nobody lean on it.", "Walls drawn, Sarge!", "Home sweet fort.", "Built to last. Three hits, anyway.", "Drawbridge? We forgot the drawbridge.", "Four walls and a dream!", "It's not much, but it's ink.", "Fort ready. Please knock first.", "Strongest fort on the whole page!", "Built it myself. Don't look too close.", "Hold the line!"], "death": ["Tell my mom... I coloured inside the lines.", "It's only a flesh scribble!", "I was two days from retirement!", "Go on without me... I'm just ink now.", "Avenge meeee... in pencil!", "I regret nothing. Except standing here.", "Medic! ...Does anyone have an eraser?", "Not like this... not in ballpoint!", "I see the light... oh, it's the margin.", "Remember me as I was: a stick.", "They got my torso! My only torso!", "Whatever you do... don't fold!", "Should've stayed a doodle in art class.", "This is fine. Totally fine.", "Ow. That's permanent ink.", "Tell the Sarge I'm taking a long nap.", "Who drew this war, anyway?!", "See you next round, soldier.", "Retreat! RETREAT! ...Too late.", "At least I died doing what I loved: standing still.", "Tell the eraser I forgive him.", "They spelled my name wrong on the memorial!", "Worth it. Probably. No.", "Write home for me... wait, we ARE the writing.", "I should have taken the eraser job.", "Tell my pencil case I loved it.", "Was it something I said?", "My whole life flashed before my eyes. It was short.", "I'm not dead, I'm just very, very flat.", "Bury me in the pencil case.", "Ouch. Right in the doodle.", "That was my favourite body!", "I knew I should have stood behind the fort.", "Goodbye, cruel notebook!", "Whoever drew me, I'm sorry.", "Tell the others... I was the handsome one.", "Next time, I'm hiding in the margin.", "Is that... red pen? That's never good.", "I didn't even finish my sandwich.", "Make sure my ink goes to a good home.", "Freedom isn't free... it costs one eraser."], "medic": ["Medic!!", "MEDIC!!", "Man down! Medic!", "Corpsman up!"], "group": ["Huddling was a bad idea, lads!", "Not the buddy system!", "We go down together, boys!", "Who said 'stand in a line'?!", "Group hug! Bad idea! Bad idea!", "Well, that's the whole squad.", "Should've spread out, fellas!", "Two for one! Lucky them!", "We were standing so nicely, too!", "Line up, they said. It'll be fun, they said."], "fart": ["I'm a nervous farter!", "Sorry! That one was scared out of me!", "That wasn't me. Okay, it was me.", "Too close! My tummy can't take it!", "Excuse me. Battle nerves.", "Did anyone else hear that? No? Good.", "That was a warning shot. From my pants.", "Sarge, I need a new uniform."], "taunt": ["Missed me! Missed me!", "My grandma aims better than that!", "Is that a pencil or a noodle?", "You call that a shot?", "Nice try, cadet!", "Come out, come out, wherever you are!", "Ready to surrender yet?", "My helmet is made of eraser!", "I've seen better aim at a water balloon fight!", "We're not over here. Definitely not over here.", "Over here! No, the other over here!", "Are you aiming with your elbow?", "I've had scarier paper cuts!", "Is your pencil even sharpened?", "Swing and a miss!", "Try closing your other eye!", "My fort laughs at you! Ha ha ha!", "You fight like a crayon!", "I could do this all day! I'm a drawing!", "Your aim is so bad, the paper's laughing!", "Yoo-hoo! Wrong side of the page!", "Boring! Shoot something already!", "You missed so wide, you hit the next notebook!", "Knock knock! Who's there? Not your shot!", "Is that all you've got? Seriously?", "I love the smell of napalm in the morning.", "What is your major malfunction, numbnuts?", "What is your major malfunction, doodle-brain?", "Your aim is FUBAR!", "Total SNAFU over there!"], "scratch": ["Just a scratch! I've got three more limbs!", "Ow! My good arm!", "It's fine! I wasn't using that leg!", "Ha! Missed the important bits!", "Ouch! I'll walk it off. Slowly.", "That's going to leave a smudge.", "Is my arm still on? Okay, good.", "Hey! I need that to salute!", "Tickles! Mostly hurts, but tickles!", "Somebody get me a bandage!", "Not the leg! I just drew that leg!", "Close one! Lucky I'm skinny!", "Charlie Mike! Continue mission!", "Embrace the suck!"], "poop": ["I'm so scared right now, I pooped my pants!"], "reinforce": ["Reinforcements!!", "Reinforcements incoming! Heads up!"], "intro": ["Paper Wars! Ten-hut!"], "bootcamp": ["Listen up, recruit! Tap your half of the paper to stamp five soldiers. Then your fort.", "Good. Your enemy can't see your army, and you can't see theirs. Today, you shoot first.", "Touch the paper where you want to shoot, and let go to fire. It goes through the fold and lands on the enemy's half.", "Remember: the enemy's half faces away from you, so everything lands flipped left to right.", "See that faint soldier? Your ink spotted an enemy. Aim for the head or the body!", "Arms and legs are just a scratch. Aim for the middle, recruit!", "Now try the machine gun! Tap Machine gun, touch one of your soldiers, drag where he should shoot, and let go to fire. Everything in the line gets hit, unless a rock stops it.", "Incoming! The enemy fires back. That blot shows where they hit your half.", "Soldier down! Outstanding, recruit!", "One more thing. Hit Taunt to yell across the fold. Once per turn. Use it wisely.", "Boot camp complete! You're ready for real battle, soldier.", "You lost, recruit. Drop and give me twenty! Then try again."], "idle": ["It's time for battle, soldier!", "No time to be chicken, recruit!", "Are you going to stare at that folder all day?", "Tap that folder, private! That's an order!", "The enemy isn't going to draw itself!", "I don't hear any tapping, soldier!", "Chop chop! The ink is drying!", "Move it, move it, move it!", "My grandma reports for duty faster than you!", "Did you fall asleep on the pencil sharpener?"], "drumstickStart": ["Operation Drumstick is a go! Nobody touches the stuffing!", "Eyes front, pilgrims! The gravy will not defend itself!", "Hay bales are cover, not a nap station!", "Quit staring at the pumpkin pie and pick a target!"], "drumstickTurkey": ["That turkey was a civilian, soldier!", "You roasted the bird? Well, somebody set the table!", "Hold your fire! That was tomorrow's sandwiches!", "Somebody is going to have to explain this to Grandma!"], "drumstickWin": ["Victory! And seconds for everybody!", "Mission accomplished. Pass the gravy.", "Unbutton those pants, troops. We earned that pie!", "Gobble gobble is not a battle cry, but it'll do!"], "drumstickReady": ["Reporting for dinner duty!", "I call the drumstick!", "Gobble gobble, sir!", "I'm stuffed, but I'm ready!", "Nobody touches my pie!", "Pilgrim hat secured, sir!", "Smells like victory. And gravy.", "I'm thankful for cover!", "Ready to carve 'em up!", "Is it time for pie yet, sir?"], "drumstickFort": ["Welcome to the log cabin!", "Home sweet harvest!", "Pie's in the oven, fort's on lockdown!", "Wipe your boots, it's Thanksgiving!"], "drumstickDeath": ["Save me... a drumstick...", "Tell Mom... I loved her stuffing...", "I never got... my leftovers...", "Is that cranberry sauce? Oh no. It's me.", "Gobble... gobble... goodbye.", "I should have... skipped seconds...", "Give my pie... to the dog...", "At least... I'm not the turkey..."], "drumstickTaunt": ["Gobble gobble, here comes trouble!", "You're going down like Grandpa after dinner!", "Hope you like your army well done!", "I've seen scarier pumpkins!", "You couldn't hit a turkey in a pie shop!", "We're gonna stuff you like a bird!", "Pass the gravy, and your surrender!", "Your aim is softer than mashed potatoes!"], "drumstickFart": ["Sorry, sir! Too much stuffing!", "That was the beans, not me!", "Blame the green bean casserole!", "Gobble... I mean, excuse me!"], "crowdWheel": ["Is that a pencil or a wet noodle?", "Bawk bawk! Somebody's a chicken!", "Wake up! Nap time is over!", "My goldfish aims better than that!", "Was that your cannon or your lunch?", "Wah wah waaah!", "Gobble gobble, you big turkey!", "Your army looks like crayon scribbles!", "My grandma shoots straighter than that!", "Boo! Who let YOU in the game?"], "namesakeDeath": ["Not me! I had a name tag!", "They got the one with the cool name!", "Tell the others... I was famous!", "My call sign dies with me!", "I was the brass! Who's in charge now?", "Put my name on a paper airplane, boys!"], "lastStand": ["Last man standing! Make every shot count, soldier!", "One left! Dig in and give 'em everything!", "They're down to one soldier! Finish the job!", "Just one left over there! Don't let him escape!"], "brass": ["You got the brass! Outstanding, soldier!", "Down goes the top brass! Promote that private!", "Brass down! That's a medal-worthy shot!", "The big shot just got cut down to size!"], "mistletoeStart": ["Operation Mistletoe is a go! Nobody touches the cookies!", "Eyes front, elves! Santa did not train you to miss!", "Snowmen are cover, not your new best friends!", "Quit staring at the presents and pick a target!", "It is cold, it is dark, and you will hit something!", "Hats on, soldiers! This is not a holiday party!"], "mistletoeReindeer": ["That reindeer is on the payroll, soldier!", "You lit up his nose! Now he'll never stop showing off!", "Hold your fire! That was the sleigh team!", "Leave the reindeer alone! They have deliveries tonight!", "Nice glow. Terrible shot."], "mistletoeConfetti": ["Confetti? I asked for a target, not a party!", "Congratulations, you shot a present. It was empty.", "Pretty. Useless. Next!", "Who ordered confetti? Nobody ordered confetti!", "That is going to take forever to sweep up!"], "mistletoeBonus": ["An extra shot! Do not waste Santa's gift!", "Special delivery! Fire again, soldier!", "Somebody's been good this year! Shoot!", "Free shot! Make it count!"], "mistletoeSnowman": ["You knocked his head off! He didn't even have a rifle!", "That snowman was holding the line!", "Snowman down! Snowman down!", "Aim for the enemy, not the decorations!", "Somebody find that snowman a new head!"], "mistletoeWin": ["Victory! Hot cocoa for everybody!", "Mission complete! Now go wrap your presents!", "Outstanding! Even the reindeer are impressed!", "That is how you win a snowball fight, soldiers!", "Merry Christmas, and well fought!"]};
// Full Arsenal: the same soldier lines in 5 extra voices (filled in by build-sounds.py).
const VOICE_ARSENAL = {/*VOICE_ARSENAL*/
  "Ready for battle!": "",
  "Reporting for duty!": "",
  "Sir, yes sir!": "",
  "Locked and loaded!": "",
  "Born for this. Like, just now.": "",
  "Where do you want me, Sarge?": "",
  "Pencil sharp, spirit sharper!": "",
  "Is this the right page?": "",
  "Ready when you are!": "",
  "Hold the line! ...Which line? They're all lines.": "",
  "This spot looks safe. Probably.": "",
  "Fresh ink, fresh courage!": "",
  "I'll guard this margin with my life!": "",
  "Present and accounted for!": "",
  "Nobody fold the paper, okay?": "",
  "Let's draw some glory!": "",
  "Standing by!": "",
  "Do I get a helmet? No? Okay.": "",
  "Mom, I'm on the page!": "",
  "For the notebook!": "",
  "Private Pencil, ready to scribble!": "",
  "I was told there'd be snacks.": "",
  "Facing the right way? Good.": "",
  "Can I stand next to the cool guy?": "",
  "I've trained for this my whole three seconds.": "",
  "Somebody draw me a sandwich.": "",
  "Don't erase me, I'm new!": "",
  "Permission to look brave, Sarge?": "",
  "I can see my house from here! It's a doodle.": "",
  "Ink dry. Courage... mostly dry.": "",
  "Stand tall. Well, as tall as a stick can.": "",
  "I promise not to wander off the page.": "",
  "Is it too late to join the art club?": "",
  "Who's got my back? Anyone? Hello?": "",
  "Feeling pointy, Sarge!": "",
  "Another glorious day in the Corps!": "",
  "Another glorious day in the Notebook!": "",
  "I love the smell of pencil shavings in the morning!": "",
  "Oorah!": "",
  "Hooah!": "",
  "Oscar Mike!": "",
  "Roger that!": "",
  "Wilco!": "",
  "Fort's up! Nobody lean on it.": "",
  "Walls drawn, Sarge!": "",
  "Home sweet fort.": "",
  "Built to last. Three hits, anyway.": "",
  "Drawbridge? We forgot the drawbridge.": "",
  "Four walls and a dream!": "",
  "It's not much, but it's ink.": "",
  "Fort ready. Please knock first.": "",
  "Strongest fort on the whole page!": "",
  "Built it myself. Don't look too close.": "",
  "Hold the line!": "",
  "Tell my mom... I coloured inside the lines.": "",
  "It's only a flesh scribble!": "",
  "I was two days from retirement!": "",
  "Go on without me... I'm just ink now.": "",
  "Avenge meeee... in pencil!": "",
  "I regret nothing. Except standing here.": "",
  "Medic! ...Does anyone have an eraser?": "",
  "Not like this... not in ballpoint!": "",
  "I see the light... oh, it's the margin.": "",
  "Remember me as I was: a stick.": "",
  "They got my torso! My only torso!": "",
  "Whatever you do... don't fold!": "",
  "Should've stayed a doodle in art class.": "",
  "This is fine. Totally fine.": "",
  "Ow. That's permanent ink.": "",
  "Tell the Sarge I'm taking a long nap.": "",
  "Who drew this war, anyway?!": "",
  "See you next round, soldier.": "",
  "Retreat! RETREAT! ...Too late.": "",
  "At least I died doing what I loved: standing still.": "",
  "Tell the eraser I forgive him.": "",
  "They spelled my name wrong on the memorial!": "",
  "Worth it. Probably. No.": "",
  "Write home for me... wait, we ARE the writing.": "",
  "I should have taken the eraser job.": "",
  "Tell my pencil case I loved it.": "",
  "Was it something I said?": "",
  "My whole life flashed before my eyes. It was short.": "",
  "I'm not dead, I'm just very, very flat.": "",
  "Bury me in the pencil case.": "",
  "Ouch. Right in the doodle.": "",
  "That was my favourite body!": "",
  "I knew I should have stood behind the fort.": "",
  "Goodbye, cruel notebook!": "",
  "Whoever drew me, I'm sorry.": "",
  "Tell the others... I was the handsome one.": "",
  "Next time, I'm hiding in the margin.": "",
  "Is that... red pen? That's never good.": "",
  "I didn't even finish my sandwich.": "",
  "Make sure my ink goes to a good home.": "",
  "Freedom isn't free... it costs one eraser.": "",
  "Medic!!": "",
  "MEDIC!!": "",
  "Man down! Medic!": "",
  "Corpsman up!": "",
  "Huddling was a bad idea, lads!": "",
  "Not the buddy system!": "",
  "We go down together, boys!": "",
  "Who said 'stand in a line'?!": "",
  "Group hug! Bad idea! Bad idea!": "",
  "Well, that's the whole squad.": "",
  "Should've spread out, fellas!": "",
  "Two for one! Lucky them!": "",
  "We were standing so nicely, too!": "",
  "Line up, they said. It'll be fun, they said.": "",
  "I'm a nervous farter!": "",
  "Sorry! That one was scared out of me!": "",
  "That wasn't me. Okay, it was me.": "",
  "Too close! My tummy can't take it!": "",
  "Excuse me. Battle nerves.": "",
  "Did anyone else hear that? No? Good.": "",
  "That was a warning shot. From my pants.": "",
  "Sarge, I need a new uniform.": "",
  "Missed me! Missed me!": "",
  "My grandma aims better than that!": "",
  "Is that a pencil or a noodle?": "",
  "You call that a shot?": "",
  "Nice try, cadet!": "",
  "Come out, come out, wherever you are!": "",
  "Ready to surrender yet?": "",
  "My helmet is made of eraser!": "",
  "I've seen better aim at a water balloon fight!": "",
  "We're not over here. Definitely not over here.": "",
  "Over here! No, the other over here!": "",
  "Are you aiming with your elbow?": "",
  "I've had scarier paper cuts!": "",
  "Is your pencil even sharpened?": "",
  "Swing and a miss!": "",
  "Try closing your other eye!": "",
  "My fort laughs at you! Ha ha ha!": "",
  "You fight like a crayon!": "",
  "I could do this all day! I'm a drawing!": "",
  "Your aim is so bad, the paper's laughing!": "",
  "Yoo-hoo! Wrong side of the page!": "",
  "Boring! Shoot something already!": "",
  "You missed so wide, you hit the next notebook!": "",
  "Knock knock! Who's there? Not your shot!": "",
  "Is that all you've got? Seriously?": "",
  "I love the smell of napalm in the morning.": "",
  "What is your major malfunction, numbnuts?": "",
  "What is your major malfunction, doodle-brain?": "",
  "Your aim is FUBAR!": "",
  "Total SNAFU over there!": "",
  "Just a scratch! I've got three more limbs!": "",
  "Ow! My good arm!": "",
  "It's fine! I wasn't using that leg!": "",
  "Ha! Missed the important bits!": "",
  "Ouch! I'll walk it off. Slowly.": "",
  "That's going to leave a smudge.": "",
  "Is my arm still on? Okay, good.": "",
  "Hey! I need that to salute!": "",
  "Tickles! Mostly hurts, but tickles!": "",
  "Somebody get me a bandage!": "",
  "Not the leg! I just drew that leg!": "",
  "Close one! Lucky I'm skinny!": "",
  "Charlie Mike! Continue mission!": "",
  "Embrace the suck!": "",
  "I'm so scared right now, I pooped my pants!": "",
  "Reinforcements!!": "",
  "Reinforcements incoming! Heads up!": "",
  "Reporting for dinner duty!": "",
  "I call the drumstick!": "",
  "Gobble gobble, sir!": "",
  "I'm stuffed, but I'm ready!": "",
  "Nobody touches my pie!": "",
  "Pilgrim hat secured, sir!": "",
  "Smells like victory. And gravy.": "",
  "I'm thankful for cover!": "",
  "Ready to carve 'em up!": "",
  "Is it time for pie yet, sir?": "",
  "Welcome to the log cabin!": "",
  "Home sweet harvest!": "",
  "Pie's in the oven, fort's on lockdown!": "",
  "Wipe your boots, it's Thanksgiving!": "",
  "Save me... a drumstick...": "",
  "Tell Mom... I loved her stuffing...": "",
  "I never got... my leftovers...": "",
  "Is that cranberry sauce? Oh no. It's me.": "",
  "Gobble... gobble... goodbye.": "",
  "I should have... skipped seconds...": "",
  "Give my pie... to the dog...": "",
  "At least... I'm not the turkey...": "",
  "Gobble gobble, here comes trouble!": "",
  "You're going down like Grandpa after dinner!": "",
  "Hope you like your army well done!": "",
  "I've seen scarier pumpkins!": "",
  "You couldn't hit a turkey in a pie shop!": "",
  "We're gonna stuff you like a bird!": "",
  "Pass the gravy, and your surrender!": "",
  "Your aim is softer than mashed potatoes!": "",
  "Sorry, sir! Too much stuffing!": "",
  "That was the beans, not me!": "",
  "Blame the green bean casserole!": "",
  "Gobble... I mean, excuse me!": "",
  "Is that a pencil or a wet noodle?": "",
  "Bawk bawk! Somebody's a chicken!": "",
  "Wake up! Nap time is over!": "",
  "My goldfish aims better than that!": "",
  "Was that your cannon or your lunch?": "",
  "Wah wah waaah!": "",
  "Gobble gobble, you big turkey!": "",
  "Your army looks like crayon scribbles!": "",
  "My grandma shoots straighter than that!": "",
  "Boo! Who let YOU in the game?": "",
  "Not me! I had a name tag!": "",
  "They got the one with the cool name!": "",
  "Tell the others... I was famous!": "",
  "My call sign dies with me!": "",
  "I was the brass! Who's in charge now?": "",
  "Put my name on a paper airplane, boys!": "",};
const VOICE_DATA = {/*VOICE_DATA*/
  "Ready for battle!": "",
  "Reporting for duty!": "",
  "Sir, yes sir!": "",
  "Locked and loaded!": "",
  "Born for this. Like, just now.": "",
  "Where do you want me, Sarge?": "",
  "Pencil sharp, spirit sharper!": "",
  "Is this the right page?": "",
  "Ready when you are!": "",
  "Hold the line! ...Which line? They're all lines.": "",
  "This spot looks safe. Probably.": "",
  "Fresh ink, fresh courage!": "",
  "I'll guard this margin with my life!": "",
  "Present and accounted for!": "",
  "Nobody fold the paper, okay?": "",
  "Let's draw some glory!": "",
  "Standing by!": "",
  "Do I get a helmet? No? Okay.": "",
  "Mom, I'm on the page!": "",
  "For the notebook!": "",
  "Fort's up! Nobody lean on it.": "",
  "Walls drawn, Sarge!": "",
  "Home sweet fort.": "",
  "Built to last. Three hits, anyway.": "",
  "Tell my mom... I coloured inside the lines.": "",
  "It's only a flesh scribble!": "",
  "I was two days from retirement!": "",
  "Go on without me... I'm just ink now.": "",
  "Avenge meeee... in pencil!": "",
  "I regret nothing. Except standing here.": "",
  "Medic! ...Does anyone have an eraser?": "",
  "Not like this... not in ballpoint!": "",
  "I see the light... oh, it's the margin.": "",
  "Remember me as I was: a stick.": "",
  "They got my torso! My only torso!": "",
  "Whatever you do... don't fold!": "",
  "Should've stayed a doodle in art class.": "",
  "This is fine. Totally fine.": "",
  "Ow. That's permanent ink.": "",
  "Tell the Sarge I'm taking a long nap.": "",
  "Who drew this war, anyway?!": "",
  "See you next round, soldier.": "",
  "Retreat! RETREAT! ...Too late.": "",
  "At least I died doing what I loved: standing still.": "",
  "Tell the eraser I forgive him.": "",
  "Worth it. Probably. No.": "",
  "Write home for me... wait, we ARE the writing.": "",
  "Huddling was a bad idea, lads!": "",
  "Not the buddy system!": "",
  "We go down together, boys!": "",
  "Who said 'stand in a line'?!": "",
  "I'm a nervous farter!": "",
  "Missed me! Missed me!": "",
  "My grandma aims better than that!": "",
  "Is that a pencil or a noodle?": "",
  "You call that a shot?": "",
  "Nice try, cadet!": "",
  "Come out, come out, wherever you are!": "",
  "Ready to surrender yet?": "",
  "My helmet is made of eraser!": "",
  "I've seen better aim at a water balloon fight!": "",
  "We're not over here. Definitely not over here.": "",
  "Listen up, recruit! Tap your half of the paper to stamp five soldiers. Then your fort.": "",
  "Good. Your enemy can't see your army, and you can't see theirs. Today, you shoot first.": "",
  "Remember: the enemy's half faces away from you, so everything lands flipped left to right.": "",
  "See that faint soldier? Your ink spotted an enemy. Aim for the head or the body!": "",
  "Arms and legs are just a scratch. Aim for the middle, recruit!": "",
  "Incoming! The enemy fires back. That blot shows where they hit your half.": "",
  "Soldier down! Outstanding, recruit!": "",
  "One more thing. Hit Taunt to yell across the fold. Once per turn. Use it wisely.": "",
  "Boot camp complete! You're ready for real battle, soldier.": "",
  "You lost, recruit. Drop and give me twenty! Then try again.": "",
  "Private Pencil, ready to scribble!": "",
  "I was told there'd be snacks.": "",
  "Facing the right way? Good.": "",
  "Can I stand next to the cool guy?": "",
  "I've trained for this my whole three seconds.": "",
  "Somebody draw me a sandwich.": "",
  "Don't erase me, I'm new!": "",
  "Permission to look brave, Sarge?": "",
  "I can see my house from here! It's a doodle.": "",
  "Ink dry. Courage... mostly dry.": "",
  "I promise not to wander off the page.": "",
  "Is it too late to join the art club?": "",
  "Who's got my back? Anyone? Hello?": "",
  "Feeling pointy, Sarge!": "",
  "Drawbridge? We forgot the drawbridge.": "",
  "Four walls and a dream!": "",
  "It's not much, but it's ink.": "",
  "Fort ready. Please knock first.": "",
  "Strongest fort on the whole page!": "",
  "Built it myself. Don't look too close.": "",
  "They spelled my name wrong on the memorial!": "",
  "I should have taken the eraser job.": "",
  "Tell my pencil case I loved it.": "",
  "Was it something I said?": "",
  "My whole life flashed before my eyes. It was short.": "",
  "I'm not dead, I'm just very, very flat.": "",
  "Bury me in the pencil case.": "",
  "Ouch. Right in the doodle.": "",
  "That was my favourite body!": "",
  "I knew I should have stood behind the fort.": "",
  "Goodbye, cruel notebook!": "",
  "Whoever drew me, I'm sorry.": "",
  "Tell the others... I was the handsome one.": "",
  "Next time, I'm hiding in the margin.": "",
  "Is that... red pen? That's never good.": "",
  "I didn't even finish my sandwich.": "",
  "Make sure my ink goes to a good home.": "",
  "Group hug! Bad idea! Bad idea!": "",
  "Well, that's the whole squad.": "",
  "Should've spread out, fellas!": "",
  "Two for one! Lucky them!": "",
  "We were standing so nicely, too!": "",
  "Line up, they said. It'll be fun, they said.": "",
  "Sorry! That one was scared out of me!": "",
  "That wasn't me. Okay, it was me.": "",
  "Too close! My tummy can't take it!": "",
  "Excuse me. Battle nerves.": "",
  "Did anyone else hear that? No? Good.": "",
  "That was a warning shot. From my pants.": "",
  "Sarge, I need a new uniform.": "",
  "Over here! No, the other over here!": "",
  "Are you aiming with your elbow?": "",
  "I've had scarier paper cuts!": "",
  "Is your pencil even sharpened?": "",
  "Swing and a miss!": "",
  "Try closing your other eye!": "",
  "My fort laughs at you! Ha ha ha!": "",
  "You fight like a crayon!": "",
  "I could do this all day! I'm a drawing!": "",
  "Your aim is so bad, the paper's laughing!": "",
  "Yoo-hoo! Wrong side of the page!": "",
  "Boring! Shoot something already!": "",
  "You missed so wide, you hit the next notebook!": "",
  "Knock knock! Who's there? Not your shot!": "",
  "Is that all you've got? Seriously?": "",
  "Just a scratch! I've got three more limbs!": "",
  "Ow! My good arm!": "",
  "It's fine! I wasn't using that leg!": "",
  "Ha! Missed the important bits!": "",
  "Ouch! I'll walk it off. Slowly.": "",
  "That's going to leave a smudge.": "",
  "Is my arm still on? Okay, good.": "",
  "Hey! I need that to salute!": "",
  "Tickles! Mostly hurts, but tickles!": "",
  "Somebody get me a bandage!": "",
  "Not the leg! I just drew that leg!": "",
  "Close one! Lucky I'm skinny!": "",
  "Stand tall. Well, as tall as a stick can.": "",
  "Another glorious day in the Corps!": "",
  "Another glorious day in the Notebook!": "",
  "I love the smell of pencil shavings in the morning!": "",
  "Freedom isn't free... it costs one eraser.": "",
  "I love the smell of napalm in the morning.": "",
  "What is your major malfunction, numbnuts?": "",
  "What is your major malfunction, doodle-brain?": "",
  "I'm so scared right now, I pooped my pants!": "",
  "Reinforcements!!": "",
  "Reinforcements incoming! Heads up!": "",
  "Paper Wars! Ten-hut!": "",
  "Oorah!": "",
  "Hooah!": "",
  "Oscar Mike!": "",
  "Roger that!": "",
  "Wilco!": "",
  "Hold the line!": "",
  "Medic!!": "",
  "MEDIC!!": "",
  "Man down! Medic!": "",
  "Corpsman up!": "",
  "Your aim is FUBAR!": "",
  "Total SNAFU over there!": "",
  "Charlie Mike! Continue mission!": "",
  "Embrace the suck!": "",
  "It's time for battle, soldier!": "",
  "No time to be chicken, recruit!": "",
  "Are you going to stare at that folder all day?": "",
  "Tap that folder, private! That's an order!": "",
  "The enemy isn't going to draw itself!": "",
  "I don't hear any tapping, soldier!": "",
  "Chop chop! The ink is drying!": "",
  "Move it, move it, move it!": "",
  "My grandma reports for duty faster than you!": "",
  "Did you fall asleep on the pencil sharpener?": "",
  "Touch the paper where you want to shoot, and let go to fire. It goes through the fold and lands on the enemy's half.": "",
  "Now try the machine gun! Tap Machine gun, touch one of your soldiers, drag where he should shoot, and let go to fire. Everything in the line gets hit, unless a rock stops it.": "",
  "Operation Drumstick is a go! Nobody touches the stuffing!": "",
  "Eyes front, pilgrims! The gravy will not defend itself!": "",
  "Hay bales are cover, not a nap station!": "",
  "Quit staring at the pumpkin pie and pick a target!": "",
  "That turkey was a civilian, soldier!": "",
  "You roasted the bird? Well, somebody set the table!": "",
  "Hold your fire! That was tomorrow's sandwiches!": "",
  "Somebody is going to have to explain this to Grandma!": "",
  "Victory! And seconds for everybody!": "",
  "Mission accomplished. Pass the gravy.": "",
  "Unbutton those pants, troops. We earned that pie!": "",
  "Gobble gobble is not a battle cry, but it'll do!": "",
  "Reporting for dinner duty!": "",
  "I call the drumstick!": "",
  "Gobble gobble, sir!": "",
  "I'm stuffed, but I'm ready!": "",
  "Nobody touches my pie!": "",
  "Pilgrim hat secured, sir!": "",
  "Smells like victory. And gravy.": "",
  "I'm thankful for cover!": "",
  "Ready to carve 'em up!": "",
  "Is it time for pie yet, sir?": "",
  "Welcome to the log cabin!": "",
  "Home sweet harvest!": "",
  "Pie's in the oven, fort's on lockdown!": "",
  "Wipe your boots, it's Thanksgiving!": "",
  "Save me... a drumstick...": "",
  "Tell Mom... I loved her stuffing...": "",
  "I never got... my leftovers...": "",
  "Is that cranberry sauce? Oh no. It's me.": "",
  "Gobble... gobble... goodbye.": "",
  "I should have... skipped seconds...": "",
  "Give my pie... to the dog...": "",
  "At least... I'm not the turkey...": "",
  "Gobble gobble, here comes trouble!": "",
  "You're going down like Grandpa after dinner!": "",
  "Hope you like your army well done!": "",
  "I've seen scarier pumpkins!": "",
  "You couldn't hit a turkey in a pie shop!": "",
  "We're gonna stuff you like a bird!": "",
  "Pass the gravy, and your surrender!": "",
  "Your aim is softer than mashed potatoes!": "",
  "Sorry, sir! Too much stuffing!": "",
  "That was the beans, not me!": "",
  "Blame the green bean casserole!": "",
  "Gobble... I mean, excuse me!": "",
  "Is that a pencil or a wet noodle?": "",
  "Bawk bawk! Somebody's a chicken!": "",
  "Wake up! Nap time is over!": "",
  "My goldfish aims better than that!": "",
  "Was that your cannon or your lunch?": "",
  "Wah wah waaah!": "",
  "Gobble gobble, you big turkey!": "",
  "Your army looks like crayon scribbles!": "",
  "Boo! Who let YOU in the game?": "",
  "Not me! I had a name tag!": "",
  "They got the one with the cool name!": "",
  "Tell the others... I was famous!": "",
  "My call sign dies with me!": "",
  "I was the brass! Who's in charge now?": "",
  "Put my name on a paper airplane, boys!": "",
  "Last man standing! Make every shot count, soldier!": "",
  "One left! Dig in and give 'em everything!": "",
  "They're down to one soldier! Finish the job!": "",
  "Just one left over there! Don't let him escape!": "",
  "You got the brass! Outstanding, soldier!": "",
  "Down goes the top brass! Promote that private!": "",
  "Brass down! That's a medal-worthy shot!": "",
  "The big shot just got cut down to size!": "",
  "My grandma shoots straighter than that!": "",
  "Operation Mistletoe is a go! Nobody touches the cookies!": "",
  "Eyes front, elves! Santa did not train you to miss!": "",
  "Snowmen are cover, not your new best friends!": "",
  "Quit staring at the presents and pick a target!": "",
  "It is cold, it is dark, and you will hit something!": "",
  "Hats on, soldiers! This is not a holiday party!": "",
  "That reindeer is on the payroll, soldier!": "",
  "You lit up his nose! Now he'll never stop showing off!": "",
  "Hold your fire! That was the sleigh team!": "",
  "Leave the reindeer alone! They have deliveries tonight!": "",
  "Nice glow. Terrible shot.": "",
  "Confetti? I asked for a target, not a party!": "",
  "Congratulations, you shot a present. It was empty.": "",
  "Pretty. Useless. Next!": "",
  "Who ordered confetti? Nobody ordered confetti!": "",
  "That is going to take forever to sweep up!": "",
  "An extra shot! Do not waste Santa's gift!": "",
  "Special delivery! Fire again, soldier!": "",
  "Somebody's been good this year! Shoot!": "",
  "Free shot! Make it count!": "",
  "You knocked his head off! He didn't even have a rifle!": "",
  "That snowman was holding the line!": "",
  "Snowman down! Snowman down!": "",
  "Aim for the enemy, not the decorations!": "",
  "Somebody find that snowman a new head!": "",
  "Victory! Hot cocoa for everybody!": "",
  "Mission complete! Now go wrap your presents!": "",
  "Outstanding! Even the reindeer are impressed!": "",
  "That is how you win a snowball fight, soldiers!": "",
  "Merry Christmas, and well fought!": "",};
// Pens on offer; the wheel allows any colour that still reads on paper.
const PENS = [["Ballpoint blue", "#1f4fa8"], ["Black", "#2a2a2a"], ["Green", "#1e7a46"], ["Purple", "#6a3fa0"], ["Red", "#b3261e"],
              ["Orange", "#c25a12"], ["Teal", "#127c87"], ["Pink", "#c2367a"], ["Brown", "#6b4a2b"], ["Pencil grey", "#5a5a5a"]];
let INK = ["#1f4fa8", "#1e7a46"]; // blue vs green by default (user, 2026-11-03)
// Each player's soldiers, fort and shots are drawn in the ink they pick; the pick is remembered (user, 2026-11-03).
try { const s = JSON.parse(localStorage.getItem("paperWarsInk")); if (Array.isArray(s) && s.length === 2 && s.every(h => /^#[0-9a-f]{6}$/i.test(h))) INK = s; } catch (e) {}
function saveInk() { try { localStorage.setItem("paperWarsInk", JSON.stringify(INK)); } catch (e) {} }
const $ = id => document.getElementById(id);
const cv = $("cv"), mainCtx = cv.getContext("2d");
let ctx = mainCtx; // swapped to a tent half's canvas while that half is drawn

let opts, players, phase, cur, first, pending, flick, lastResult, startedAt, shotType = "dot", dotAim = null;

// ---------- geometry ----------
const sc = () => opts.size / 46;
const soldierParts = (u) => {
  const s = sc(), {x, y} = u, a = u.pose ? [-9, 14, 9, 12] : [-9, 21, 9, 21];
  return {
    head: {x, y: y + 6 * s, r: 6 * s},
    torso: [x, y + 12 * s, x + .6 * s, y + 28 * s],
    limbs: [[x + a[0] * s, y + a[1] * s, x, y + 16 * s], [x, y + 16 * s, x + a[2] * s, y + a[3] * s],
            [x - 7 * s, y + 42 * s, x + .6 * s, y + 28 * s], [x + .6 * s, y + 28 * s, x + 7 * s, y + 42 * s]],
  };
};
const fortBox = f => { const s = sc(); return {x: f.x - 22 * s, y: f.y, w: 44 * s, h: 30 * s}; };
function segDist(px, py, [x1, y1, x2, y2]) {
  const dx = x2 - x1, dy = y2 - y1, t = Math.max(0, Math.min(1, ((px - x1) * dx + (py - y1) * dy) / (dx * dx + dy * dy || 1)));
  return Math.hypot(px - (x1 + t * dx), py - (y1 + t * dy));
}
function boxDist(px, py, b) {
  const dx = Math.max(b.x - px, 0, px - (b.x + b.w)), dy = Math.max(b.y - py, 0, py - (b.y + b.h));
  return Math.hypot(dx, dy);
}
// Head and torso knock a soldier out; arms and legs are "just a scratch".
function hitTest(def, x, y) {
  const s = sc(); let near = Infinity, nearIdx = null, scratch = false;
  for (const [i, u] of def.soldiers.entries()) {
    if (!u.alive) continue;
    const p = soldierParts(u);
    const dHead = Math.hypot(x - p.head.x, y - p.head.y) - p.head.r, dTorso = segDist(x, y, p.torso) - 2.5 * s;
    if (dHead <= DOT_R || dTorso <= DOT_R) return {type: "soldier", i};
    if (scratch === false && p.limbs.some(l => segDist(x, y, l) <= 1.5 * s + DOT_R)) scratch = i;
    if (Math.min(dHead, dTorso) < near) { near = Math.min(dHead, dTorso); nearIdx = i; }
  }
  const soldierNear = near;
  if (def.fort && def.fort.hp > 0) {
    const d = boxDist(x, y, fortBox(def.fort));
    if (d <= DOT_R) return {type: "fort"};
    near = Math.min(near, d);
  }
  // soldierNear: how close it came to a soldier (the fort doesn't count), so only a soldier it nearly hit gets nervous
  return scratch !== false ? {type: "scratch", i: scratch} : {type: "miss", near, nearIdx, soldierNear};
}
const mirror = (x, y) => ({x: W - x, y});

// ---------- drawing ----------
function rand(seed) { let t = seed; return () => (t = (t * 9301 + 49297) % 233280) / 233280; }
function paper(c, h = H) {
  c.fillStyle = "#fbf8ef"; c.fillRect(0, 0, W, h);
  c.strokeStyle = "#c9d8ea"; c.lineWidth = 1;
  for (let y = 36; y < h; y += 22) { c.beginPath(); c.moveTo(0, y); c.lineTo(W, y); c.stroke(); }
  c.strokeStyle = "#e7a3a3"; c.beginPath(); c.moveTo(34, 0); c.lineTo(34, h); c.stroke();
  // (no dashed fold line, user 2026-11-03; and no hinge bar above the page either: "weird grey line", user 2026-11-26)
}
function wobblyLine(c, x1, y1, x2, y2, r) {
  c.beginPath(); c.moveTo(x1 + (r() - .5), y1 + (r() - .5));
  c.quadraticCurveTo((x1 + x2) / 2 + (r() - .5) * 2, (y1 + y2) / 2 + (r() - .5) * 2, x2 + (r() - .5), y2 + (r() - .5)); c.stroke();
}
// army: whose soldier it is (0 = player 1 / you / seat 0, 1 = player 2 / the computer / seat 1). Left out, it goes by the ink.
function drawSoldier(c, u, ink, alpha = 1, army = null) {
  const p = soldierParts(u), r = rand(u.seed), s = sc();
  if (army !== 0 && army !== 1) army = ink === INK[1] && INK[0] !== INK[1] ? 1 : 0;
  const look = soldierCostume(u, army);
  c.save(); c.globalAlpha *= alpha; c.strokeStyle = ink; c.lineWidth = 2 * Math.max(.8, s); c.lineCap = "round"; // multiply, so ghosts stay faint
  if (drumstickOn() && drumstickSide(army) === "turkey") drawTurkeyTail(c, u, p, s, ink); // behind the body, so it goes first
  c.beginPath(); c.ellipse(p.head.x, p.head.y, p.head.r, p.head.r * (0.92 + r() * .16), r(), 0, 7); c.stroke();
  wobblyLine(c, ...p.torso, r); p.limbs.forEach(l => wobblyLine(c, ...l, r));
  drawWeapon(c, u, s);
  if (look === "helmet" || look === "beret") drawSoldierHat(c, look, p.head.x, p.head.y, p.head.r, ink); // a namesake's own hat
  else if (look === "pilgrim") drawPilgrimHat(c, p.head.x, p.head.y, p.head.r, ink, u.seed); // Operation Drumstick: the Pilgrims
  else if (look === "santa") drawSantaHat(c, p.head.x, p.head.y, p.head.r, ink, u.seed); // Operation Mistletoe: the Santas
  else if (look === "elf") drawElfHat(c, p.head.x, p.head.y, p.head.r, ink, u.seed); // ...and the Elves
  else if (look === "turkey") drawTurkeyHood(c, p.head.x, p.head.y, p.head.r, ink, u.seed, u.face || (u.x <= W / 2 ? 1 : -1)); // ...and the Turkey Troopers
  if (u.wading) { // river water up to the waist: a pale band with a pen wave on top hides the legs
    const wy = u.y + 31 * s, ww = 17 * s;
    c.fillStyle = "#dbeaf8"; c.globalAlpha = .92; c.beginPath(); c.ellipse(u.x, wy + 7 * s, ww, 9 * s, 0, 0, 7); c.fill(); c.globalAlpha = 1;
    c.strokeStyle = "#4f8fd1"; c.lineWidth = 1.4 * Math.max(.8, s); c.beginPath(); c.moveTo(u.x - ww, wy);
    for (let i = 1; i <= 4; i++) c.quadraticCurveTo(u.x - ww + (i - .5) * ww / 2, wy + (i % 2 ? -3 : 3) * s, u.x - ww + i * ww / 2, wy);
    c.stroke();
  }
  c.restore();
  if (!u.alive) { splat(c, u.x, u.y + 18 * s, s, u.seed); scribble(c, u.x, u.y + 20 * s, 14 * s, u.seed); }
  else if (u.namesake && alpha === 1) drawNamesakeStar(c, u, s); // only passed on a soldier drawn on its owner's own page
  if (u.name && alpha === 1) { c.save(); c.globalAlpha *= u.alive ? .75 : .45; label(c, u.name, u.x, u.y + 52 * s, 11 * Math.max(.85, s), ink); c.restore(); }
}
// Every soldier holds a pen-drawn WW2-era weapon (user, 2026-11-03), picked at random from its seed so it
// stays the same all match. Just a drawing: it is never part of the hit area. Faces the middle of the page.
const WEAPONS = ["rifle", "tommy", "bazooka", "grenade", "pistol", "mg", "rifle", "tommy"];
const weaponOf = u => u.weapon || (u.name === "Sgt. Tamland" ? "grenade" : WEAPONS[Math.abs(u.seed * 7 + 3) % WEAPONS.length]);
function drawWeapon(c, u, s) {
  const kind = weaponOf(u), face = u.face || (u.x <= W / 2 ? 1 : -1), r = rand(u.seed + 11);
  const ly = u.pose ? 14 : 21, ry = u.pose ? 12 : 21; // hand heights, as in soldierParts
  const j = () => (r() - .5) * .6, L = pts => { c.beginPath(); pts.forEach(([x, y], i) => c[i ? "lineTo" : "moveTo"](x + j(), y + j())); c.stroke(); };
  c.save(); c.translate(u.x, u.y); c.scale(s * face, s); c.lineWidth = 1.5; c.lineJoin = "round";
  if (kind === "bazooka") { // a tube on the shoulder
    c.save(); c.translate(-2, 9); c.rotate(-.12);
    L([[-15, -2], [22, -2]]); L([[-15, 2], [22, 2]]); L([[-15, -2.6], [-15, 2.6]]); L([[22, -3], [22, 3]]);
    L([[2, 2], [2, 6]]); L([[8, -2], [8, -5], [11, -5]]); c.restore();
  } else if (kind === "grenade") { // a pineapple grenade in the throwing hand
    const gx = 10, gy = ry - 5;
    c.beginPath(); c.ellipse(gx, gy, 3.2, 4, 0, 0, 7); c.stroke();
    L([[gx - 3, gy], [gx + 3, gy]]); L([[gx, gy - 4], [gx, gy + 4]]);
    L([[gx - 1.5, gy - 4], [gx - 1.5, gy - 6], [gx + 1.5, gy - 6], [gx + 4, gy - 2]]);
    c.beginPath(); c.arc(gx - 3, gy - 6.5, 1.4, 0, 7); c.stroke();
  } else { // guns held at the hands, tilted a little up
    c.save(); c.translate(9, ry); c.rotate(-.18 - (ly - ry) * .02);
    if (kind === "rifle") { // bolt-action rifle with a bayonet
      L([[-20, 1.5], [-14, -.5], [14, -.5]]); L([[-20, 1.5], [-20, 5], [-14, 2.5], [6, 1.2]]);
      L([[14, -.5], [19, -.5]]); c.lineWidth = 1; L([[18, .6], [25, .2]]); L([[-3, 1.8], [-2, 4], [0, 1.6]]);
    } else if (kind === "tommy") { // submachine gun with a drum magazine
      L([[-14, 0], [-14, 4], [-7, 1.5]]); L([[-14, 0], [-7, -1]]);
      L([[-7, -1.5], [7, -1.5], [7, 1.5], [-7, 1.5], [-7, -1.5]]); L([[7, -.5], [13, -.5]]);
      c.beginPath(); c.arc(-1, 4.8, 3.2, 0, 7); c.stroke(); L([[4, 1.5], [4.5, 6]]);
    } else if (kind === "mg") { // light machine gun on a bipod, box magazine on top
      L([[-18, 1], [-12, -1], [16, -1]]); L([[-18, 1], [-18, 4.5], [-12, 2], [4, 1.5]]);
      L([[-6, -1], [-6, -5], [-1, -5], [-1, -1]]); L([[13, -1], [10, 7]]); L([[13, -1], [17, 7]]);
    } else { // pistol
      L([[-1, -1.8], [8, -1.8], [8, .6], [-1, .6], [-1, -1.8]]); L([[0, .6], [-1.5, 5.5], [1.5, 5.5], [2.5, .6]]);
    }
    c.restore();
  }
  c.restore();
}
// Red-pen blood under a fallen soldier: a lumpy puddle, a few flicked drops and a drip.
function splat(c, x, y, s, seed) {
  const r = rand(seed + 3); c.save(); c.fillStyle = "#c0261b"; c.strokeStyle = "#c0261b"; c.globalAlpha = .8;
  c.beginPath();
  for (let i = 0; i <= 14; i++) { const a = i / 14 * 6.283, rr = (7 + r() * 6) * s; c[i ? "lineTo" : "moveTo"](x + Math.cos(a) * rr * 1.3, y + Math.sin(a) * rr * .9); }
  c.closePath(); c.fill();
  for (let i = 0; i < 6; i++) { const a = r() * 6.283, d = (16 + r() * 12) * s; c.beginPath(); c.arc(x + Math.cos(a) * d, y + Math.sin(a) * d * .8, (1 + r() * 2.2) * s, 0, 7); c.fill(); }
  c.lineWidth = 2.4 * s; c.lineCap = "round"; c.beginPath(); c.moveTo(x + 4 * s, y + 8 * s); c.lineTo(x + 5 * s, y + (16 + r() * 8) * s); c.stroke();
  c.restore();
}
// Short-lived doodle effects: blood drops on a soldier hit, shrapnel when the fort is hit.
// Each spark list is drawn on top of its canvas until the sparks fade.
function burst(list, kind, x, y, ink, ox = 0, oy = 0, slow = 1) {
  const n = kind === "blood" ? 12 : kind === "nick" ? 4 : kind === "confetti" ? 34 : 10, born = performance.now(), shard = kind === "shrapnel" || kind === "chips";
  if (kind === "chips") ink = "#6d6a62";
  if (kind === "confetti") { // bits of coloured paper, tossed up and fanning out
    const pal = ["#e3b341", "#b3261e", "#1f4fa8", "#1e7a46", "#f7dc8a", "#c25a12", "#6a3fa0"];
    for (let i = 0; i < n; i++) {
      const a = -Math.PI / 2 + (Math.random() - .5) * 2.4, sp = 2.4 + Math.random() * 3.2;
      list.push({kind: "confetti", color: pal[i % pal.length], x: x + ox, y: y + oy, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp, rot: Math.random() * 6, vr: (Math.random() - .5) * .6,
        size: 2.4 + Math.random() * 2.6, ink, born, slow, life: 1500 * slow});
    }
    return;
  }
  for (let i = 0; i < n; i++) {
    const a = -Math.PI / 2 + (Math.random() - .5) * (shard ? 2.6 : 3.4), sp = (shard ? 2.6 : 1.8) + Math.random() * 2.2;
    list.push({kind: shard ? "shrapnel" : kind, color: kind === "splash" ? "#4f8fd1" : "#c0261b", x: x + ox, y: y + oy, vx: Math.cos(a) * sp, vy: Math.sin(a) * sp, rot: Math.random() * 6, vr: (Math.random() - .5) * .5,
      size: shard ? 4 + Math.random() * 5 : 1.4 + Math.random() * 2.4, ink, born, slow, life: (shard ? 850 : 650) * slow});
  }
}
function drawSparks(c, list) {
  const now = performance.now();
  for (let i = list.length - 1; i >= 0; i--) if (now - list[i].born > list[i].life) list.splice(i, 1);
  for (const p of list) {
    const t = (now - p.born) / 16.7 / p.slow, x = p.x + p.vx * t, y = p.y + p.vy * t + (p.kind === "confetti" ? .035 : .06) * t * t, k = 1 - (now - p.born) / p.life;
    c.save(); c.globalAlpha = Math.min(1, k * 1.6); c.translate(x, y);
    if (p.kind === "shrapnel") { // a jagged little shard in pen
      c.rotate(p.rot + p.vr * t); c.strokeStyle = p.ink; c.lineWidth = 1.8; c.lineJoin = "round";
      c.beginPath(); c.moveTo(-p.size, 0); c.lineTo(0, -p.size * .6); c.lineTo(p.size, p.size * .2); c.lineTo(-p.size * .2, p.size * .5); c.closePath(); c.stroke();
    } else if (p.kind === "confetti") { // a flat scrap of coloured paper, tumbling
      c.rotate(p.rot + p.vr * t); c.fillStyle = p.color; c.globalAlpha = Math.min(1, k * 2); c.fillRect(-p.size, -p.size * .5, p.size * 2, p.size);
    } else { c.fillStyle = p.color; c.beginPath(); c.ellipse(0, 0, p.size, p.size * 1.3, Math.atan2(p.vy, p.vx), 0, 7); c.fill(); }
    c.restore();
  }
}
const sparks = [];
let sparking = false;
function spark(kind, x, y, ink) {
  burst(sparks, kind, x, y, ink);
  if (sparking) return; sparking = true;
  const loop = () => { render(); if (sparks.length) requestAnimationFrame(loop); else { sparking = false; render(); } };
  requestAnimationFrame(loop);
}
const sparkFor = (res, isWet) => res === "soldier" ? "blood" : res === "fort" ? "shrapnel" : res === "scratch" ? "nick"
  : res === "rock" || res === "slide" ? "chips" : isWet ? "splash" : null;
// A crayon pilgrim hat (capotain) with a buckle, sitting on a soldier's head. Tilt comes from the soldier's seed.
// The small gold star over a namesake: you see it on your own army, never on the sighting of the enemy's.
function drawNamesakeStar(c, u, s) {
  const x = u.x, y = u.y - 13 * s, R = 5 * s, r = 2.2 * s;
  c.save(); c.lineJoin = "round"; c.fillStyle = "#e3b341"; c.strokeStyle = "#8a6a1b"; c.lineWidth = Math.max(.8, s);
  c.beginPath(); for (let i = 0; i < 10; i++) { const a = -Math.PI / 2 + i * Math.PI / 5, d = i % 2 ? r : R; c[i ? "lineTo" : "moveTo"](x + Math.cos(a) * d, y + Math.sin(a) * d); }
  c.closePath(); c.fill(); c.stroke(); c.restore();
}
// A soldier's own hat (cosmetic): an army helmet or a beret.
function drawSoldierHat(c, kind, hx, hy, hr, ink) {
  c.save(); c.lineJoin = c.lineCap = "round"; c.lineWidth = Math.max(1, hr * .22); c.strokeStyle = ink;
  if (kind === "helmet") {
    c.fillStyle = "#8f9d6a"; c.beginPath(); c.arc(hx, hy - hr * .1, hr * 1.2, Math.PI, 0); c.closePath(); c.fill(); c.stroke();
    c.beginPath(); c.moveTo(hx - hr * 1.5, hy - hr * .1); c.lineTo(hx + hr * 1.5, hy - hr * .1); c.stroke();
  } else {
    c.fillStyle = "#a3282a"; c.beginPath(); c.ellipse(hx + hr * .25, hy - hr * .85, hr * 1.3, hr * .55, -.18, 0, 7); c.fill(); c.stroke();
    c.beginPath(); c.moveTo(hx + hr * .25, hy - hr * 1.4); c.lineTo(hx + hr * .25, hy - hr * 1.75); c.stroke();
  }
  c.restore();
}
function drawPilgrimHat(c, hx, hy, hr, ink, seed = 1) {
  const tilt = (rand(seed + 5)() - .5) * .3, top = hy - hr * .55;
  c.save(); c.translate(hx, top); c.rotate(tilt); c.lineJoin = "round"; c.lineCap = "round";
  c.fillStyle = "#2b2a27"; c.strokeStyle = "#1b1b1b"; c.lineWidth = 1;
  c.beginPath(); c.ellipse(0, 0, hr * 1.55, hr * .32, 0, 0, 7); c.fill(); // the brim
  c.beginPath(); c.moveTo(-hr * .95, 0); c.lineTo(-hr * .7, -hr * 1.6); c.lineTo(hr * .7, -hr * 1.6); c.lineTo(hr * .95, 0); c.closePath(); c.fill(); // the crown
  c.fillStyle = "#6d6a62"; c.fillRect(-hr * .9, -hr * .55, hr * 1.8, hr * .32); // band
  c.strokeStyle = "#e3b341"; c.lineWidth = Math.max(1, hr * .14); c.strokeRect(-hr * .22, -hr * .6, hr * .44, hr * .42); // buckle
  c.restore();
}
// Operation Drumstick (1.2): Pilgrims vs Turkey Troopers. Army 0 (player 1, you vs the computer, seat 0 online) are the
// Pilgrims, army 1 (player 2, the computer, seat 1) the Turkey Troopers. It goes by seat, never by "me", so both phones
// draw each army the same way. Only in Drumstick; the intro and the menus have no costumes.
const DRUMSTICK_SIDES = {pilgrim: "Pilgrims", turkey: "Turkey Troopers"};
const drumstickOn = () => !!(opts && opts.campaign === "drumstick");
const walkersOn = () => !!(opts && (opts.campaign === "drumstick" || opts.campaign === "mistletoe")); // turkeys, or Mistletoe's reindeer
const drumstickSide = army => army === 1 ? "turkey" : "pilgrim";
// Operation Mistletoe: Santas (army 0: player 1, you vs the computer, the host) vs Elves (army 1), by seat like Drumstick.
const MISTLETOE_SIDES = {santa: "Santas", elf: "Elves"};
const sidesOn = () => drumstickOn() || mistletoeOn(); // the campaigns whose armies have names
function holidaySide(army) { return drumstickOn() ? drumstickSide(army) : mistletoeOn() ? (army === 1 ? "elf" : "santa") : null; }
const sideName = army => mistletoeOn() ? MISTLETOE_SIDES[holidaySide(army)] : DRUMSTICK_SIDES[drumstickSide(army)];
const winnerName = army => holidaySide(army) === "turkey" ? "Turkeys" : sideName(army); // end titles: "Pilgrims win!" / "Turkeys win!" / "Santas win!" / "Elves win!"
// What a soldier wears on his head: in Mistletoe everyone wears the Christmas hat, namesakes too (user TestFlight
// feedback 2026-12-14); otherwise a namesake's own helmet or beret wins, then the campaign side's costume.
function soldierCostume(u, army) {
  if (mistletoeOn()) return holidaySide(army);
  if (u.hat === "helmet" || u.hat === "beret") return u.hat;
  return holidaySide(army);
}
// A crayon Santa hat: a red cap flopping to one side, a white fur band and a white bobble on the end.
function drawSantaHat(c, hx, hy, hr, ink, seed = 1) {
  const tilt = (rand(seed + 5)() - .5) * .3, flop = rand(seed + 11)() < .5 ? -1 : 1;
  c.save(); c.translate(hx, hy - hr * .55); c.rotate(tilt); c.lineJoin = c.lineCap = "round";
  c.fillStyle = "#d63a32"; c.strokeStyle = "#8e1f1a"; c.lineWidth = Math.max(1, hr * .14);
  c.beginPath(); c.moveTo(-hr * 1.05, 0); c.quadraticCurveTo(-hr * .4, -hr * 2.1, flop * hr * 1.5, -hr * 1.1); c.quadraticCurveTo(hr * .3, -hr * .9, hr * 1.05, 0); c.closePath(); c.fill(); c.stroke();
  c.fillStyle = "#fbfaf4"; c.strokeStyle = "#c9c4b6"; c.lineWidth = Math.max(.8, hr * .1);
  c.beginPath(); c.ellipse(0, 0, hr * 1.22, hr * .34, 0, 0, 7); c.fill(); c.stroke(); // the fur band
  c.beginPath(); c.arc(flop * hr * 1.5, -hr * 1.1, hr * .36, 0, 7); c.fill(); c.stroke(); // the bobble
  c.restore();
}
// A crayon elf hat: a tall green point that curls over, a red-and-white band and a little gold bell.
function drawElfHat(c, hx, hy, hr, ink, seed = 1) {
  const tilt = (rand(seed + 5)() - .5) * .3, curl = rand(seed + 11)() < .5 ? -1 : 1;
  c.save(); c.translate(hx, hy - hr * .55); c.rotate(tilt); c.lineJoin = c.lineCap = "round";
  c.fillStyle = "#2f8a3c"; c.strokeStyle = "#1b5424"; c.lineWidth = Math.max(1, hr * .14);
  c.beginPath(); c.moveTo(-hr * 1.0, 0); c.quadraticCurveTo(-hr * .2, -hr * 2.6, curl * hr * 1.35, -hr * 2.2); c.quadraticCurveTo(hr * .2, -hr * 1.4, hr * 1.0, 0); c.closePath(); c.fill(); c.stroke();
  c.fillStyle = "#d63a32"; c.fillRect(-hr * 1.1, -hr * .3, hr * 2.2, hr * .34); // the band
  c.fillStyle = "#fbfaf4"; for (let i = 0; i < 4; i++) c.fillRect(-hr * 1.1 + i * hr * .58, -hr * .3, hr * .28, hr * .34);
  c.fillStyle = "#e3b341"; c.strokeStyle = "#9c7a1e"; c.lineWidth = Math.max(.7, hr * .08);
  c.beginPath(); c.arc(curl * hr * 1.35, -hr * 2.2, hr * .26, 0, 7); c.fill(); c.stroke(); // the bell
  c.restore();
}
// A Turkey Trooper's crayon turkey-head hood: a round brown cap with eyes, a little orange beak at the front and a red
// wattle dangling under it. (No feathers on the head.) Tilt comes from the soldier's seed, like the pilgrim hat.
function drawTurkeyHood(c, hx, hy, hr, ink, seed = 1, face = 1) {
  const tilt = (rand(seed + 5)() - .5) * .3;
  c.save(); c.translate(hx, hy); c.rotate(tilt); c.scale(face < 0 ? -1 : 1, 1); c.lineJoin = "round"; c.lineCap = "round";
  c.fillStyle = "#8a5a2b"; c.strokeStyle = "#4a2f16"; c.lineWidth = Math.max(1, hr * .16);
  c.beginPath(); c.arc(0, -hr * .05, hr * 1.18, Math.PI * 1.02, Math.PI * 1.98); c.closePath(); c.fill(); c.stroke(); // the cap
  c.fillStyle = "#a8743d"; c.fillRect(-hr * 1.12, -hr * .2, hr * 2.24, hr * .26); // the rim
  c.fillStyle = "#fffef8"; c.beginPath(); c.arc(hr * .42, -hr * .62, hr * .26, 0, 7); c.fill(); // an eye
  c.fillStyle = "#1b1b1b"; c.beginPath(); c.arc(hr * .5, -hr * .6, hr * .12, 0, 7); c.fill();
  c.fillStyle = "#e88a1f"; c.strokeStyle = "#a35a10"; c.lineWidth = Math.max(.8, hr * .1); // the beak, at the front
  c.beginPath(); c.moveTo(hr * .95, -hr * .5); c.lineTo(hr * 1.75, -hr * .22); c.lineTo(hr * .98, -hr * .02); c.closePath(); c.fill(); c.stroke();
  c.fillStyle = "#c62828"; c.strokeStyle = "#8e1c1c"; // the red wattle, dangling under the beak
  c.beginPath(); c.moveTo(hr * 1.02, -hr * .08); c.quadraticCurveTo(hr * 1.42, hr * .35, hr * 1.12, hr * .78);
  c.quadraticCurveTo(hr * .84, hr * .5, hr * 1.02, -hr * .08); c.closePath(); c.fill(); c.stroke();
  c.restore();
}
// ...and his small fanned turkey tail, low behind the hips (brown, orange and tan), facing away from where he faces.
function drawTurkeyTail(c, u, p, s, ink) {
  const face = u.face || (u.x <= W / 2 ? 1 : -1), hx = p.torso[2] - face * 1.5 * s, hy = p.torso[3] - 1 * s, wob = rand(u.seed + 9);
  const cols = ["#8a5a2b", "#e88a1f", "#d9b47a", "#e88a1f", "#8a5a2b"];
  c.save(); c.lineJoin = "round"; c.strokeStyle = "#4a2f16"; c.lineWidth = Math.max(.6, .7 * s);
  cols.forEach((col, i) => {
    const a = -Math.PI / 2 - face * (.45 + i * .26) + (wob() - .5) * .08, L = (9 + (i % 2 ? 0 : 1.5)) * s;
    c.save(); c.translate(hx, hy); c.rotate(a); c.fillStyle = col;
    c.beginPath(); c.ellipse(L / 2, 0, L / 2, 2.1 * s, 0, 0, 7); c.fill(); c.stroke(); c.restore();
  });
  c.fillStyle = "#6b4321"; c.beginPath(); c.arc(hx, hy, 2.2 * s, 0, 7); c.fill();
  c.restore();
}
// Operation Drumstick's fort: a log cabin the same size as the regular fort, so the hit rules don't change.
function drawLogCabin(c, b, ink, s) {
  const roof = b.h * .42, wallTop = b.y + roof * .55;
  c.save(); c.lineJoin = c.lineCap = "round";
  c.fillStyle = "#c98a4b"; c.fillRect(b.x + 1, wallTop, b.w - 2, b.y + b.h - wallTop); // log walls
  c.strokeStyle = "#7a4a1d"; c.lineWidth = 1.2;
  for (let y = wallTop + 4 * s; y < b.y + b.h - 1; y += 4.5 * s) { c.beginPath(); c.moveTo(b.x + 1, y); c.lineTo(b.x + b.w - 1, y); c.stroke(); }
  c.fillStyle = "#5b3a1a"; c.fillRect(b.x + b.w / 2 - 4 * s, b.y + b.h - 11 * s, 8 * s, 11 * s); // door
  c.fillStyle = "#8a5a2b"; c.fillRect(b.x + b.w * .72, b.y - 2 * s, 5 * s, roof * .8); // chimney
  c.strokeStyle = ink; c.lineWidth = 2;
  c.beginPath(); c.moveTo(b.x - 3 * s, wallTop + 1); c.lineTo(b.x + b.w / 2, b.y); c.lineTo(b.x + b.w + 3 * s, wallTop + 1); c.stroke(); // roof
  c.strokeRect(b.x + 1, wallTop, b.w - 2, b.y + b.h - wallTop); // walls, in the owner's ink
  c.restore();
}
// Operation Mistletoe's fort: a gingerbread house with an iced roof edge and gumdrops (same box as every fort).
function drawGingerbread(c, b, ink, s) {
  const roof = b.h * .42, wallTop = b.y + roof * .55;
  c.save(); c.lineJoin = c.lineCap = "round";
  c.fillStyle = "#b8743a"; c.fillRect(b.x + 1, wallTop, b.w - 2, b.y + b.h - wallTop); // gingerbread walls
  c.fillStyle = "#b8743a"; c.beginPath(); c.moveTo(b.x - 3 * s, wallTop + 1); c.lineTo(b.x + b.w / 2, b.y); c.lineTo(b.x + b.w + 3 * s, wallTop + 1); c.closePath(); c.fill();
  c.strokeStyle = "#fbfaf4"; c.lineWidth = 3 * Math.max(.8, s); // icing along the roof, in little scallops
  c.beginPath(); c.moveTo(b.x - 3 * s, wallTop + 1); c.lineTo(b.x + b.w / 2, b.y); c.lineTo(b.x + b.w + 3 * s, wallTop + 1); c.stroke();
  c.lineWidth = 1.6; for (let i = 0; i < 6; i++) { const x = b.x + 2 + (b.w - 4) * (i + .5) / 6; c.beginPath(); c.arc(x, wallTop + 1, 2.4 * s, 0, Math.PI); c.stroke(); }
  c.fillStyle = "#fbfaf4"; c.fillRect(b.x + b.w * .2, wallTop + 6 * s, 7 * s, 6 * s); c.fillRect(b.x + b.w * .8 - 7 * s, wallTop + 6 * s, 7 * s, 6 * s); // iced windows
  c.fillStyle = "#6d3f1c"; c.fillRect(b.x + b.w / 2 - 4 * s, b.y + b.h - 11 * s, 8 * s, 11 * s); // door
  ["#d63a32", "#2f8a3c", "#e3b341", "#c2185b"].forEach((col, i) => { c.fillStyle = col; c.beginPath(); c.arc(b.x + b.w * (.25 + i * .17), b.y + roof * (.62 - Math.abs(i - 1.5) * .1) + 4 * s, 2.2 * s, 0, 7); c.fill(); }); // gumdrops
  c.strokeStyle = ink; c.lineWidth = 2; c.strokeRect(b.x + 1, wallTop, b.w - 2, b.y + b.h - wallTop); // walls, in the owner's ink
  c.restore();
}
function drawFort(c, f, ink) {
  const b = fortBox(f), s = sc(), m = 7 * s;
  c.save(); c.strokeStyle = ink; c.lineWidth = 2; c.globalAlpha *= f.hp > 0 ? 1 : .45;
  if (opts && opts.campaign === "drumstick") drawLogCabin(c, b, ink, s);
  else if (opts && opts.campaign === "mistletoe") drawGingerbread(c, b, ink, s);
  else {
    c.beginPath(); c.moveTo(b.x, b.y + b.h); c.lineTo(b.x, b.y);
    for (let i = 0; i < 3; i++) { const x = b.x + i * (b.w / 3); c.lineTo(x + m, b.y); c.lineTo(x + m, b.y + m); c.lineTo(x + b.w / 3, b.y + m); c.lineTo(x + b.w / 3, b.y); }
    c.lineTo(b.x + b.w, b.y + b.h); c.closePath(); c.stroke();
  }
  c.strokeStyle = RED; c.lineWidth = 1.6;
  for (let i = 0; i < 3 - f.hp; i++) { const x = b.x + 9 * s + i * 12 * s; c.beginPath(); c.moveTo(x, b.y + m); c.lineTo(x + 4 * s, b.y + m + 7 * s); c.lineTo(x, b.y + b.h - 3); c.stroke(); }
  c.fillStyle = f.hp > 0 ? "#e0559a" : "#6d6a62"; c.font = `${13 * Math.max(.8, s)}px "Patrick Hand"`; c.textAlign = "center"; // pink hearts
  c.fillText(f.hp > 0 ? `${"♥".repeat(f.hp)}` : "rubble", b.x + b.w / 2, b.y + b.h + 14 * s);
  c.restore();
  if (f.hp <= 0) { // rubble gets scribbled out with a red pen; it draws itself in after the fort falls (user, 2026-11-03)
    const k = f.scribbleAt ? Math.max(0, Math.min(1, (performance.now() - f.scribbleAt) / 900)) : 1, r = rand(Math.round(f.x * 7 + f.y)), n = 9;
    const pts = []; for (let i = 0; i <= n; i++) pts.push([b.x - 5 + (b.w + 10) * i / n + (r() - .5) * 3, i % 2 ? b.y + b.h + 3 - r() * 4 : b.y - 3 + r() * 4]);
    const upto = k * n;
    c.save(); c.strokeStyle = RED; c.lineWidth = 2.6; c.lineCap = "round"; c.lineJoin = "round"; c.globalAlpha *= .85;
    c.beginPath(); c.moveTo(...pts[0]);
    for (let i = 1; i <= Math.ceil(upto); i++) { const f2 = Math.min(1, upto - (i - 1)), [x1, y1] = pts[i - 1], [x2, y2] = pts[i]; c.lineTo(x1 + (x2 - x1) * f2, y1 + (y2 - y1) * f2); }
    c.stroke(); c.restore();
  }
}
// Keeps the page redrawing for a moment while something animates (a fort being scribbled out).
let animUntil = 0;
function animateFor(ms) {
  const running = performance.now() < animUntil; animUntil = Math.max(animUntil, performance.now() + ms);
  if (running) return;
  const loop = () => { render(); if (performance.now() < animUntil) requestAnimationFrame(loop); };
  requestAnimationFrame(loop);
}
function scribble(c, x, y, r, seed) {
  const rr = rand(seed + 7); c.save(); c.strokeStyle = RED; c.lineWidth = 3; c.lineCap = "round";
  c.beginPath(); c.moveTo(x - r, y - r); c.lineTo(x + r + rr() * 2, y + r); c.moveTo(x + r, y - r); c.lineTo(x - r, y + r + rr() * 2); c.stroke(); c.restore();
}
function blot(c, x, y, ink, seed) {
  const r = rand(seed); c.save(); c.fillStyle = ink;
  c.beginPath(); c.arc(x, y, DOT_R + .5, 0, 7); c.fill();
  c.globalAlpha = .35; for (let i = 0; i < 4; i++) { c.beginPath(); c.arc(x + (r() - .5) * 9, y + (r() - .5) * 7, 1 + r() * 2.5, 0, 7); c.fill(); }
  c.restore();
}
function marker(c, sh) { // the shooter's own map: ring = miss, X = hit, slash = scratch
  c.save(); c.strokeStyle = RED; c.globalAlpha = .75; c.lineWidth = 1.8;
  if (sh.res === "soldier" || sh.res === "fort") { c.beginPath(); c.moveTo(sh.x - 6, sh.y - 6); c.lineTo(sh.x + 6, sh.y + 6); c.moveTo(sh.x + 6, sh.y - 6); c.lineTo(sh.x - 6, sh.y + 6); c.stroke(); }
  else if (sh.res !== "off") { c.beginPath(); c.arc(sh.x, sh.y, 6, 0, 7); c.stroke(); if (sh.res === "scratch") { c.beginPath(); c.moveTo(sh.x - 4, sh.y + 4); c.lineTo(sh.x + 4, sh.y - 4); c.stroke(); } }
  c.restore();
}
function label(c, text, x, y, size, color, font = "Patrick Hand") {
  c.save(); c.fillStyle = color; c.font = `${font === "Caveat" ? "700 " : ""}${size}px "${font}"`; c.textAlign = "center"; c.fillText(text, x, y); c.restore();
}
// ---------- death moments ----------
// Our own last words, parodying war-movie and comedy clichés (real film quotes are copyrighted).
// Picks a line from a group without repeats until the whole group has been used.
const bags = {};
function bagPick(group, rand = Math.random) { // rand: a shot's own luck (see resolveIncoming); Math.random otherwise
  if (!bags[group] || !bags[group].length) bags[group] = [...LINES[group]].sort(() => rand() - .5);
  return bags[group].pop();
}
const LAST_WORDS = LINES.death;
const GROUP_WORDS = LINES.group;
const BUGLE_CAPTIONS = ["*sad bugle plays*", "*a lone bugle weeps*", "*bugle: wah wah waaah*"];
const TAPS_CAPTIONS = ["*a lone bugle plays Taps*", "*Taps echoes across the notebook*", "*Day is done...*"];
let wordBag = [];
function deathMoment(kills, rand = Math.random) {
  if (rand() < .35) { // the bugle: half the time the comic "wah wah", half the time Taps
    const taps = rand() < .5, list = taps ? TAPS_CAPTIONS : BUGLE_CAPTIONS;
    return {bugle: true, taps, text: list[Math.floor(rand() * list.length)]};
  }
  if (kills > 1) return {text: GROUP_WORDS[Math.floor(rand() * GROUP_WORDS.length)]};
  const holiday = holidayLine("death", rand); if (holiday) return {text: holiday}; // Operation Drumstick last words
  if (!wordBag.length) wordBag = [...LAST_WORDS].sort(() => rand() - .5); // no repeats until all are used
  return {text: wordBag.pop()};
}
// A hand-drawn speech bubble pointing at (x, y).
function bubble(c, text, x, y, ink, below = false) {
  c.save(); c.font = '17px "Patrick Hand"';
  const words = text.split(" "), lines = []; let line = "";
  for (const w of words) { const t = line ? line + " " + w : w; if (c.measureText(t).width > 170 && line) { lines.push(line); line = w; } else line = t; }
  lines.push(line);
  const w = Math.max(...lines.map(l => c.measureText(l).width)) + 20, h = lines.length * 19 + 12;
  const bx = clamp(x - w / 2, 6, W - w - 6), above = !below && y - h - 22 > 8 || y + 42 + h > H - 4, by = above ? y - h - 18 : y + 42;
  c.fillStyle = "#fffef8"; c.strokeStyle = ink; c.lineWidth = 1.8;
  c.beginPath(); c.roundRect(bx, by, w, h, 10); c.fill(); c.stroke();
  const tx = clamp(x, bx + 14, bx + w - 14);
  c.beginPath(); c.moveTo(tx - 7, above ? by + h : by); c.lineTo(x, above ? y - 6 : y + 34); c.lineTo(tx + 7, above ? by + h : by);
  c.fillStyle = "#fffef8"; c.fill(); c.stroke();
  c.fillStyle = ink; c.textAlign = "center";
  lines.forEach((l, i) => c.fillText(l, bx + w / 2, by + 21 + i * 19));
  c.restore();
}

// One player's half: own army, enemy blots received, and (optionally) own shot map.
function drawHalf(c, pi, {map = true, highlightLast = false} = {}) {
  const p = players[pi], foe = players[1 - pi];
  paper(c); holidayPage(c); drawTerrain(c, p.terrain);
  if (opts && opts.campaign === "drumstick") turkeys.forEach(tk => { if (tk.cooked) { const q = onPage(pi, tk.cooked); drawRoast(c, q.x, q.y); } });
  drawPresentsLeft(c, pi); // Mistletoe: landed and popped presents
  if (p.fort) drawFort(c, p.fort, INK[pi]);
  p.soldiers.forEach(u => drawSoldier(c, u, INK[pi], 1, pi));
  p.incoming.forEach((b, i) => {
    if (b.res === "off") return;
    if (b.path) strokePath(c, b.path, INK[1 - pi], .85);
    blot(c, b.x, b.y, INK[1 - pi], i * 31 + 5);
  });
  if (highlightLast && p.incoming.length) {
    const b = p.incoming[p.incoming.length - 1];
    if (b.res !== "off") { c.save(); c.strokeStyle = RED; c.setLineDash([4, 4]); c.lineWidth = 2; c.beginPath(); c.arc(b.x, b.y, 16, 0, 7); c.stroke(); c.restore(); }
    if (b.death && b.who != null) { const u = p.soldiers[b.who]; bubble(c, b.death.text, u.x, u.y, INK[pi]); }
    if (b.medic && performance.now() >= b.medic.at && p.soldiers[b.medic.i]) { const u = p.soldiers[b.medic.i]; bubble(c, b.medic.text, u.x, u.y, INK[pi]); }
  }
  if (map && foe) {
    // Enemy units spotted by ink bleed, drawn where you'd aim: mirrored onto your half.
    c.save(); c.globalAlpha = .3;
    if (p.fortKnown && foe.fort) drawFort(c, {...foe.fort, x: W - foe.fort.x}, INK[1 - pi]);
    p.known.forEach(i => { const u = foe.soldiers[i]; drawSoldier(c, {...u, x: W - u.x, namesake: false}, INK[1 - pi], 1, 1 - pi); }); // the enemy's look
    c.restore();
    if (opts.reveal) p.shots.forEach(sh => { if (sh.res === "off") return; c.save(); c.fillStyle = RED; c.globalAlpha = .04; c.beginPath(); c.arc(sh.x, sh.y, opts.reveal * (sh.wet ? WET_BLEED : 1), 0, 7); c.fill(); c.restore(); });
    p.shots.forEach(sh => { if (sh.fling) strokePath(c, sh.path, RED, .25); marker(c, sh); });
  }
  if (snowingOn()) drawSnow(c, opts.snowSeed, performance.now());
}

// ---------- canvas sizing & input ----------
function fit() {
  const top = document.querySelector(".top"), header = top && getComputedStyle(top).display !== "none" ? top.offsetHeight : 0;
  const maxW = pageMaxW(), maxH = window.innerHeight - header - 230 - safeExtra();
  const w = Math.max(220, Math.min(maxW, maxH * W / H)), dpr = window.devicePixelRatio || 1;
  cv.style.width = w + "px"; cv.style.height = w * H / W + "px";
  cv.width = W * dpr; cv.height = H * dpr; ctx.setTransform(cv.width / W, 0, 0, cv.height / H, 0, 0);
  render();
}
function pt(e) { const r = cv.getBoundingClientRect(); return {x: (e.clientX - r.left) * W / r.width, y: (e.clientY - r.top) * H / r.height}; }
const inPaper = (x, y) => x >= 0 && x <= W && y >= 0 && y <= H;

let tapsIgnoredUntil = 0; // set when a file flips open, so a double-tap can't pick a card underneath
const drags = {}; // pointerId -> the unit being dragged during setup (two players can drag at once in tent mode)
cv.addEventListener("pointerdown", e => !tentOn() && pointerDown(e, cv, viewSeat(), pt(e)));
cv.addEventListener("pointermove", e => !tentOn() && pointerMove(e, viewSeat(), pt(e)));
cv.addEventListener("pointerup", e => !tentOn() && pointerUp(e, viewSeat()));
function pointerDown(e, el, who, {x, y}) {
  if (performance.now() < tapsIgnoredUntil) return;
  if (phase === "result" && (vsCpu() || onlineOn())) return next(); // against the computer, a tap skips ahead
  const p = players && players[who];
  if (phase === "rps") { const i = rpsCardAt(x, y); if (i !== -1) rpsPick(i, who); return; }
  if (phase === "setup") {
    if (twoAtOnce() && p.setupReady) return;
    const idx = unitAt(p, x, y);
    if (idx === -1) placeUnit(p, x, y); else drags[e.pointerId] = {p, idx};
    try { el.setPointerCapture(e.pointerId); } catch (err) {}
  } else if (who !== cur) { // tent mode: it's the other player's turn
  } else if (phase === "aim" && airdrop) { // wait for the reinforcement to land
  } else if (phase === "aim" && shotType === "dot") {
    // (user, 2026-11-05: "instead of a fire button, select dot then touch the screen to fire on that spot")
    // Touch shows the dot, sliding moves it, letting go fires. With Fold, the dot waits for the phone to close.
    pending = {x: clamp(x, 2, W - 2), y: clamp(y, 2, H - 2)}; sound("click"); render(); updateUI();
    if (opts.fireBy === "tap") { dotAim = {id: e.pointerId, who}; try { el.setPointerCapture(e.pointerId); } catch (err) {} }
  } else if (phase === "aim" && shotType === "fling" && !pending && !flick) {
    const u = p.soldiers.find(u => u.alive && Math.hypot(x - u.x, y - (u.y + 20 * sc())) < 24 * sc() + 8);
    if (u) { flick = {sx: u.x, sy: u.y + 20 * sc(), dx: 0, dy: 0, aiming: true}; try { el.setPointerCapture(e.pointerId); } catch (err) {} render(); }
  }
}
function pointerMove(e, who, {x, y}) {
  const d = drags[e.pointerId];
  if (dotAim && dotAim.id === e.pointerId && pending && !pending.fling && phase === "aim") { pending.x = clamp(x, 2, W - 2); pending.y = clamp(y, 2, H - 2); render(); }
  if (phase === "setup" && d) { moveUnit(d.p, d.idx, x, y); render(); }
  if (flick && flick.aiming && who === cur) {
    flick.dx = x - flick.sx; flick.dy = y - flick.sy; render(); // aim: the way you drag
  }
}
function pointerUp(e, who) {
  delete drags[e.pointerId];
  if (dotAim && dotAim.id === e.pointerId) { dotAim = null; if (who === cur && pending && !pending.fling) fire(); return; }
  if (flick && flick.aiming && who === cur) {
    flick.aiming = false;
    if (Math.hypot(flick.dx, flick.dy) < 12) { flick = null; render(); return; }
    runBurst();
  }
}
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));

// ---------- setup ----------
function unitAt(p, x, y) {
  const s = sc();
  const i = p.soldiers.findIndex(u => Math.abs(x - u.x) < 14 * s && y > u.y - 4 && y < u.y + 44 * s);
  if (i !== -1) return i;
  if (p.fort && boxDist(x, y, fortBox(p.fort)) < 6) return 99;
  return -1;
}
function legalPos(x, y, isFort, p) {
  const s = sc(), at = (x, y) => isFort ? {x: clamp(x, 24 * s, W - 24 * s), y: clamp(y - 15 * s, 8, H - 50 * s)}
                                        : {x: clamp(x, 12 * s, W - 12 * s), y: clamp(y - 20 * s, 8, H - 46 * s)};
  const pos = at(x, y), done = c => isFort || !p || !p.terrain ? c : {...c, wading: wadingAt(p.terrain, c)};
  if (!p || !p.terrain || clearOfTerrain(p.terrain, pos, isFort)) return done(pos);
  // tapped on a rock, a mountain or a lake: step out to the nearest open ground (or river, for a soldier)
  for (let r = 8; r < 280; r += 8) for (let k = 0; k < 16; k++) {
    const c = at(x + Math.cos(k * .3927) * r, y + Math.sin(k * .3927) * r);
    if (clearOfTerrain(p.terrain, c, isFort)) return done(c);
  }
  return done(pos);
}
// What a soldier says when you stamp them onto the page (our own lines).
const READY_WORDS = LINES.ready;
// Operation Drumstick (1.1): about half of what soldiers say is a Thanksgiving line (drumstickReady, drumstickFort, ...).
// 1.2: army (0 Pilgrims, 1 Turkey Troopers), when known, keeps the side-only lines with their side.
const SIDE_LINES = {"Pilgrim hat secured, sir!": 0, "Gobble gobble, sir!": 1};
function holidayLine(group, rand = Math.random, army = null) {
  const g = "drumstick" + group[0].toUpperCase() + group.slice(1);
  if (!(opts && opts.campaign === "drumstick" && (LINES[g] || []).length && rand() < .5)) return null;
  if (army !== 0 && army !== 1) return bagPick(g, rand);
  const key = g + ":" + army;
  if (!bags[key] || !bags[key].length) { // the Pilgrims never say their hat line for the turkeys; the turkeys gobble twice as often
    const l = LINES[g].filter(t => !(t in SIDE_LINES) || SIDE_LINES[t] === army || t === "Gobble gobble, sir!");
    bags[key] = [...l, ...l.filter(t => SIDE_LINES[t] === army && army === 1)].sort(() => rand() - .5);
  }
  return bags[key].pop();
}
function soldierLine(kind, rand = Math.random, army = null) {
  const h = holidayLine(kind, rand, army); if (h) return h;
  if (kind === "ready") { if (!readyBag.length) readyBag = [...READY_WORDS].sort(() => rand() - .5); return readyBag.pop(); }
  if (kind === "fort") return FORT_WORDS[Math.floor(rand() * FORT_WORDS.length)];
  if (kind === "taunt") { if (!tauntBag.length) tauntBag = [...LINES.taunt].sort(() => rand() - .5); return tauntBag.pop(); }
  return bagPick(kind, rand);
}
const FORT_WORDS = LINES.fort;
let readyBag = [], setupTalk = null;
function say(who, text, kind = "chatter") {
  const ms = Math.max(1800, text.length * 75);
  setupTalk = {who, text, until: Date.now() + ms}; speak(text, 150, kind);
  setTimeout(() => (phase === "setup" || phase === "aim") && render(), ms + 50);
}
function placeUnit(p, x, y) {
  if (p.soldiers.length < MAX_UNITS) {
    const pos = legalPos(x, y, false, p);
    p.soldiers.push({...pos, alive: true, pose: p.soldiers.length % 2, seed: Math.floor(Math.random() * 99999), name: soldierName(p), ...namesakeFor(p)});
    say(p.soldiers.length - 1, soldierLine("ready", Math.random, players.indexOf(p))); setupTalk.p = p;
    sound("click");
  } else if (opts.fort && !p.fort) {
    p.fort = {...legalPos(x, y, true, p), hp: 3}; sound("click");
    say("fort", soldierLine("fort", Math.random, players.indexOf(p))); setupTalk.p = p;
  }
  render(); updateUI();
}
function moveUnit(p, i, x, y) {
  if (i === 99) Object.assign(p.fort, legalPos(x, y, true, p));
  else Object.assign(p.soldiers[i], legalPos(x, y, false, p));
}
const setupDone = p => p.soldiers.length === MAX_UNITS && (!opts.fort || p.fort);

// ---------- machine gun ----------
// Replaces the fling (user, 2026-11-03): pick one of your living soldiers and drag the way he should shoot.
// The burst is a straight dashed pen line from him to the edge of the paper; a rock or mountain stops the bullets.
// Everything along the line is hit once, like the fling was. (The bursts still use the old fling names inside:
// opts.flings, flingsLeft, shot.fling and the "flick" aiming state.)
function gunPath(sx, sy, dx, dy, T) {
  const d = Math.hypot(dx, dy) || 1, ux = dx / d, uy = dy / d, path = [[sx, sy]];
  let x = sx, y = sy;
  for (;;) {
    const nx = x + ux * 3, ny = y + uy * 3;
    if (!inPaper(nx, ny) || solid(terrainAt(T, nx, ny))) break;
    x = nx; y = ny; path.push([x, y]);
  }
  return path;
}
function runBurst() { // draws the dashed line out from the soldier, then fires (Tap) or waits for the fold
  const path = gunPath(flick.sx, flick.sy, flick.dx, flick.dy, players[cur].terrain);
  let n = 1; flick.running = true; sound("click");
  const step = () => {
    n = Math.min(path.length, n + 8); flick.path = path.slice(0, n); render();
    if (n < path.length) return requestAnimationFrame(step);
    flick.running = false;
    const [x, y] = path[path.length - 1];
    pending = {x, y, path, fling: true}; flick = null; render(); updateUI();
    if (opts.fireBy === "tap") fire(); // let go to fire (user, 2026-11-05)
  };
  requestAnimationFrame(step);
}

// ---------- reinforcements: the airdrop ----------
// (user, 2026-11-03) "Reinforcements!!", a folded paper plane swoops across the top of the page and drops the new soldier
// on a paper-cutout parachute; he drifts down and lands somewhere random but safe. All pencil and paper cutouts.
let airdrop = null, waterEgg = null;
// ---------- Operation Drumstick: turkeys (1.1) ----------
// One or two crayon turkeys waddle across the page now and then. They live in Player 1's page coordinates; Player 2's
// page shows the mirror image, so the shooter sees them where a dot would land on them. A single dot that lands on one
// roasts it (the shot is wasted); machine-gun bursts pass straight through. Roasts stay on the page until the match ends.
let turkeys = [], turkeyTimer = null, nextTurkeyAt = 0;
const TURKEY_R = 13, TURKEY_MAX = 2, TURKEY_PHASES = ["aim", "fold", "cpu", "result"]; // when turkeys are on the page
const onPage = (pi, q) => pi === 1 ? {x: W - q.x, y: q.y} : q;
function turkeyPos(tk, now = performance.now()) { return tk.cooked || {x: tk.x0 + tk.dir * tk.speed * (now - tk.t0) / 1000, y: tk.y}; }
function turkeyAt(pi, x, y, now = performance.now(), list = turkeys) {
  return list.find(tk => { if (tk.cooked) return false; const q = onPage(pi, turkeyPos(tk, now)); return Math.hypot(q.x - x, q.y - y) < TURKEY_R; }) || null;
}
// A dot that lands close to a turkey (but misses it) sends it running, gobbling all the way.
// turkeyScares only works out which turkeys bolt and how fast (part of a shot's outcome); applyTurkeyScares makes them run.
function turkeyScares(pi, x, y, now = performance.now(), rand = Math.random, list = turkeys) {
  const out = [];
  list.forEach((tk, i) => { if (tk.cooked || tk.speed >= 50) return; const q = onPage(pi, turkeyPos(tk, now));
    if (Math.hypot(q.x - x, q.y - y) < 45) out.push({i, x0: turkeyPos(tk, now).x, t0: now, speed: 60 + rand() * (80 - 60)}); });
  return out;
}
function applyTurkeyScares(scares, list = turkeys) {
  (scares || []).forEach(c => { const tk = list[c.i]; if (!tk) return; tk.x0 = c.x0; tk.t0 = c.t0; tk.speed = c.speed; tk.panic = true; sound(walkerSound()); });
}
const walkerSound = () => mistletoeOn() ? "jingle" : "gobble";
// Mistletoe: a reindeer whose nose got lit prances off the page and is gone after LIT_MS (turkeys stay as roasts).
const LIT_MS = 1500, litGone = (tk, now = performance.now()) => tk.cooked && tk.litAt != null && now - tk.litAt > LIT_MS;
function clearTurkeys() { turkeys = []; nextTurkeyAt = 0; if (turkeyTimer) { clearInterval(turkeyTimer); turkeyTimer = null; } }
function stopTurkeys() { if (turkeyTimer) { clearInterval(turkeyTimer); turkeyTimer = null; } turkeys = turkeys.filter(t => t.cooked); }
function startTurkeys() {
  clearTurkeys();
  if (!opts || (!walkersOn() && !snowingOn())) return; // walkers, or Mistletoe's falling snow, keep the page moving
  turkeyTimer = setInterval(() => { tickTurkeys(); if (TURKEY_PHASES.includes(phase) && (snowingOn() || turkeys.some(t => !t.cooked || (t.litAt != null && !litGone(t))) || presentsMoving())) animateFor(400); }, 200);
}
function tickTurkeys(now = performance.now()) {
  if (!opts || !walkersOn() || opts.online) return; // online: planned per turn from the seed (onlineTurkeys)
  turkeys = turkeys.filter(tk => { if (tk.cooked) return !litGone(tk, now); const q = turkeyPos(tk, now); return q.x > -40 && q.x < W + 40; });
  if (phase !== "aim") return;
  if (!nextTurkeyAt) nextTurkeyAt = now + between(3000, 7000);
  if (now < nextTurkeyAt || turkeys.filter(t => !t.cooked).length >= TURKEY_MAX) return;
  nextTurkeyAt = now + between(9000, 16000);
  const T = (players && players[0] && players[0].terrain) || [];
  let y = between(70, H - 70);
  for (let k = 0; k < 20 && T.some(f => { const q = footprint(f) || {y: -999, r: 0}; return Math.abs(q.y - y) < q.r + 16; }); k++) y = between(70, H - 70);
  const dir = Math.random() < .5 ? 1 : -1;
  turkeys.push({id: now, y, dir, speed: between(18, 28), x0: dir === 1 ? -30 : W + 30, t0: now, cooked: null});
  if (Math.abs(now - performance.now()) < 1000 && Math.random() < .6) sound(walkerSound());
}
// A crayon turkey, side on, walking: fan tail, round body, red wattle, scissor legs.
function drawTurkey(c, x, y, dir, now = performance.now()) {
  if (mistletoeOn()) return drawReindeer(c, x, y, dir, now);
  const step = Math.sin(now / 110) * 3;
  c.save(); c.translate(x, y); c.scale(dir, 1); c.lineCap = c.lineJoin = "round";
  ["#b8452a", "#e3a12f", "#d9622b", "#7a4a1d", "#e3a12f"].forEach((col, i) => { // the tail fan
    const a = -2.5 + i * .34; c.fillStyle = col; c.beginPath(); c.ellipse(-6 + Math.cos(a) * 9, -4 + Math.sin(a) * 9, 4.5, 9, a + Math.PI / 2, 0, 7); c.fill(); });
  c.strokeStyle = "#e3a12f"; c.lineWidth = 1.6; // legs
  c.beginPath(); c.moveTo(-1, 6); c.lineTo(-3 + step, 13); c.moveTo(3, 6); c.lineTo(5 - step, 13); c.stroke();
  c.fillStyle = "#7a4a1d"; c.strokeStyle = "#4a2c10"; c.lineWidth = 1.4;
  c.beginPath(); c.ellipse(0, 0, 9, 7.5, 0, 0, 7); c.fill(); c.stroke(); // body
  c.beginPath(); c.moveTo(5, -4); c.quadraticCurveTo(10, -9, 9, -13); c.lineWidth = 3; c.strokeStyle = "#7a4a1d"; c.stroke(); // neck
  c.fillStyle = "#cfa77a"; c.beginPath(); c.arc(9.5, -14, 3.2, 0, 7); c.fill(); // head
  c.fillStyle = "#e3a12f"; c.beginPath(); c.moveTo(12.5, -14.5); c.lineTo(15.5, -13.5); c.lineTo(12.5, -12.5); c.fill(); // beak
  c.fillStyle = "#c62828"; c.beginPath(); c.ellipse(12.2, -10.8, 1.3, 2.6, 0, 0, 7); c.fill(); // wattle
  c.fillStyle = "#1b1b1b"; c.beginPath(); c.arc(10, -14.8, .8, 0, 7); c.fill(); // eye
  c.restore();
}
// Dinner's served: a roast turkey on a platter, steaming.
function drawRoast(c, x, y) {
  const t = performance.now();
  c.save(); c.lineCap = c.lineJoin = "round";
  c.fillStyle = "#eef2f6"; c.strokeStyle = "#8a96a6"; c.lineWidth = 1.3;
  c.beginPath(); c.ellipse(x, y + 6, 18, 6.5, 0, 0, 7); c.fill(); c.stroke(); // platter
  c.fillStyle = "#c8792c"; c.strokeStyle = "#7a4317"; c.lineWidth = 1.5;
  c.beginPath(); c.ellipse(x, y, 11, 7.5, 0, 0, 7); c.fill(); c.stroke(); // the roast
  [-1, 1].forEach(s => { // drumsticks with paper frills
    c.fillStyle = "#c8792c"; c.strokeStyle = "#7a4317"; c.lineWidth = 1.5;
    c.beginPath(); c.ellipse(x + s * 10, y - 3, 4, 3, s * .6, 0, 7); c.fill(); c.stroke();
    c.beginPath(); c.moveTo(x + s * 12, y - 5); c.lineTo(x + s * 15, y - 8); c.stroke();
    c.fillStyle = "#ffffff"; c.strokeStyle = "#8a96a6"; c.lineWidth = .8; c.beginPath(); c.arc(x + s * 15.5, y - 8.5, 1.8, 0, 7); c.fill(); c.stroke();
  });
  c.fillStyle = "#e9a45a"; c.globalAlpha = .7; c.beginPath(); c.ellipse(x - 3, y - 2.5, 4, 2, -.3, 0, 7); c.fill(); c.globalAlpha = 1; // shine
  c.strokeStyle = "#9aa4b2"; c.lineWidth = 1.1; c.globalAlpha = .7; // steam
  for (let i = -1; i <= 1; i++) { const sx = x + i * 5, w = Math.sin(t / 300 + i) * 1.5; c.beginPath(); c.moveTo(sx, y - 9); c.quadraticCurveTo(sx + 3 + w, y - 13, sx + w, y - 17); c.quadraticCurveTo(sx - 3 + w, y - 20, sx + w, y - 24); c.stroke(); }
  c.restore();
}
// Walking turkeys go on the live page; roasts are drawn by drawHalf so they also show on the end-of-war pages.
// Mistletoe's lit reindeer prance off here too, for LIT_MS, and are then gone.
function drawTurkeys(c, pi) {
  if (!opts || !walkersOn() || !TURKEY_PHASES.includes(phase)) return;
  const now = performance.now();
  turkeys.forEach(tk => {
    const d = pi === 1 ? -tk.dir : tk.dir;
    if (tk.cooked) { if (mistletoeOn() && tk.litAt != null && !litGone(tk, now)) { const q = onPage(pi, tk.cooked), e = (now - tk.litAt) / 1000;
      drawLitReindeer(c, q.x + d * e * 260, q.y - Math.abs(Math.sin(e * 9)) * 14, d, now); } return; }
    const q = onPage(pi, turkeyPos(tk, now)); drawTurkey(c, q.x, q.y, d, now); });
}
// Operation Mistletoe: a crayon reindeer, side on, trotting: brown body, branching antlers, little white tail.
function drawReindeer(c, x, y, dir, now = performance.now(), lit = false) {
  const step = Math.sin(now / 95) * 3.2;
  c.save(); c.translate(x, y); c.scale(dir, 1); c.lineCap = c.lineJoin = "round";
  c.strokeStyle = "#5a3a1c"; c.lineWidth = 1.8; // legs, trotting
  c.beginPath(); c.moveTo(-6, 4); c.lineTo(-8 + step, 13); c.moveTo(-3, 4); c.lineTo(-1 - step, 13);
  c.moveTo(5, 4); c.lineTo(3 - step, 13); c.moveTo(8, 4); c.lineTo(10 + step, 13); c.stroke();
  c.fillStyle = "#9a6232"; c.strokeStyle = "#5a3a1c"; c.lineWidth = 1.4;
  c.beginPath(); c.ellipse(0, 0, 11, 6.5, 0, 0, 7); c.fill(); c.stroke(); // body
  c.fillStyle = "#f4efe4"; c.beginPath(); c.arc(-11, -2, 2.4, 0, 7); c.fill(); // tail
  c.beginPath(); c.moveTo(8, -3); c.lineTo(12, -10); c.lineWidth = 4.2; c.strokeStyle = "#9a6232"; c.stroke(); // neck
  c.fillStyle = "#9a6232"; c.strokeStyle = "#5a3a1c"; c.lineWidth = 1.2;
  c.beginPath(); c.ellipse(15, -12, 5, 3.4, .25, 0, 7); c.fill(); c.stroke(); // head
  c.strokeStyle = "#6b4a24"; c.lineWidth = 1.5; // antlers
  c.beginPath(); c.moveTo(12, -15); c.lineTo(9, -24); c.moveTo(10.5, -20); c.lineTo(6, -22); c.moveTo(9.7, -22.5); c.lineTo(11.5, -27);
  c.moveTo(14, -15); c.lineTo(15, -25); c.moveTo(14.6, -21); c.lineTo(18.5, -24); c.stroke();
  c.fillStyle = "#1b1b1b"; c.beginPath(); c.arc(15.5, -13.3, .8, 0, 7); c.fill(); // eye
  if (lit) { c.fillStyle = "rgba(230,40,40,.28)"; c.beginPath(); c.arc(20, -11.5, 7, 0, 7); c.fill(); } // the glow
  c.fillStyle = lit ? "#e52b2b" : "#3a2414"; c.beginPath(); c.arc(20, -11.5, lit ? 2.6 : 1.6, 0, 7); c.fill(); // nose
  c.restore();
}
// Nose lit, off it prances.
function drawLitReindeer(c, x, y, dir, now = performance.now()) { drawReindeer(c, x, y, dir, now, true); }
// ---------- Operation Mistletoe: Christmas Drop presents ----------
// Once or twice a match a present drifts down by parachute during someone's turn, on the page they're shooting at
// (shown mirrored on their own page, like the reindeer). A dot that hits it in the air pops it: confetti most of the
// time, sometimes an extra shot. Bursts pass through. When the turn ends, an unpopped present has landed and is just
// decoration. The plan comes from a seed (online: the match seed), so both phones agree.
let presents = [], presentPlan = [], presentCarry = [], lastPresentTurn = 0;
const PRESENT_R = 15, PRESENT_FALL = 6000, POP_MS = 1400;
const presentsOn = () => mistletoeOn();
function planPresents(seed) {
  const r = mulberry32((seed ^ 0x9e57) | 0), entry = n => ({n, x: 40 + r() * (W - 80), yf: .35 + r() * .45,
    delayMs: 1500 + r() * 2500, fallMs: PRESENT_FALL, gift: (r(), "bonus")}); // every present holds an extra shot (user 2026-12-14); the draw keeps the plan's sequence
  const n1 = 2 + Math.floor(r() * 11), out = [entry(n1)];
  if (r() < .5) { let n2 = 2 + Math.floor(r() * 11); for (let k = 0; (n2 === n1 || (n2 - n1) % 2 === 0) && k < 50; k++) n2 = 2 + Math.floor(r() * 11);
    if ((n2 - n1) % 2 === 0) n2 = n1 < 12 ? n1 + 1 : n1 - 1; out.push(entry(n2)); } // two presents: turns of different shooters
  return out.sort((a, b) => a.n - b.n);
}
// Shot n's turn begins (both phones online). A planned present waits for an eligible shooter: never the computer, and
// never someone who already had one, so the two go to different players and a present's extra shot can't find another.
function startPresentForTurn(n) {
  if (!presentsOn() || n === lastPresentTurn) return;
  lastPresentTurn = n;
  presentCarry.push(...presentPlan.filter(e => e.n === n));
  if (!presentCarry.length || players[cur].cpu || presents.some(p => p.shooter === cur)) return;
  const e = presentCarry.shift(), base = onlineOn() ? onl.turnStart : performance.now();
  presents.push({n, page: 1 - cur, shooter: cur, x: e.x, y: e.yf * H, t0: base + e.delayMs, fallMs: e.fallMs, gift: e.gift, state: "falling"});
}
function presentPos(p, now = performance.now()) {
  if (p.state === "popped" && p.at) return {x: p.at.x, y: p.at.y};
  if (p.state === "landed") return {x: p.x, y: p.y};
  const k = Math.max(0, Math.min(1, (now - p.t0) / p.fallMs));
  return {x: p.x + Math.sin(k * 9) * 10 * (1 - k), y: -20 + (p.y + 20) * k};
}
function presentAt(page, x, y, now = performance.now(), list = presents) {
  return list.find(p => { if (p.state !== "falling" || p.page !== page || now < p.t0 || now >= p.t0 + p.fallMs) return false;
    const q = onPage(page, presentPos(p, now)); return Math.hypot(q.x - x, q.y - y) < PRESENT_R; }) || null;
}
const landPresents = () => presents.forEach(p => { if (p.state === "falling") p.state = "landed"; });
const presentBonusOn = () => !!(lastResult && lastResult.type === "present" && lastResult.gift === "bonus");
const presentsMoving = (now = performance.now()) => presents.some(p => (p.state === "falling" && now < p.t0 + p.fallMs + 200) || (p.state === "popped" && now - (p.poppedAt || 0) < POP_MS));
// A crayon gift box: red paper, green ribbon both ways, a bow on top.
function drawGift(c, x, y, k = 1) {
  c.save(); c.translate(x, y); c.scale(k, k); c.lineJoin = "round";
  c.fillStyle = "#d63a32"; c.strokeStyle = "#7d1e18"; c.lineWidth = 1.3; c.fillRect(-8, -7, 16, 14); c.strokeRect(-8, -7, 16, 14);
  c.fillStyle = "#2f8a3c"; c.fillRect(-1.6, -7, 3.2, 14); c.fillRect(-8, -1.6, 16, 3.2);
  c.strokeStyle = "#2f8a3c"; c.lineWidth = 2; c.beginPath(); c.ellipse(-3.2, -9, 3.2, 2, -.4, 0, 7); c.ellipse(3.2, -9, 3.2, 2, .4, 0, 7); c.stroke();
  c.restore();
}
// Falling: a paper parachute with pencil strings, swinging a little.
function drawFallingPresent(c, x, y, now = performance.now()) {
  const sw = Math.sin(now / 420) * .12;
  c.save(); c.translate(x, y); c.rotate(sw); c.lineCap = "round";
  c.strokeStyle = "#555"; c.lineWidth = .9; c.beginPath(); c.moveTo(-7, -9); c.lineTo(-15, -26); c.moveTo(7, -9); c.lineTo(15, -26); c.moveTo(0, -11); c.lineTo(0, -28); c.stroke();
  c.fillStyle = "#f4efe4"; c.strokeStyle = "#3a3a3a"; c.lineWidth = 1.3;
  c.beginPath(); c.moveTo(-18, -25); c.quadraticCurveTo(0, -48, 18, -25); c.quadraticCurveTo(9, -29, 0, -25); c.quadraticCurveTo(-9, -29, -18, -25); c.fill(); c.stroke();
  drawGift(c, 0, 0); c.restore();
}
const CONFETTI = ["#d63a32", "#2f8a3c", "#e3a12f", "#2b6cb0", "#c2185b"];
// Popped: the lid off and a scatter of crayon confetti (a burst for a moment, then it settles round the box).
function drawPoppedPresent(c, x, y, gift, since = 1e9) {
  const k = Math.min(1, since / 500), r = rand(Math.round(x * 7 + y * 13));
  c.save(); c.lineCap = "round";
  for (let i = 0; i < 16; i++) { const a = r() * 7, d = (8 + r() * 20) * k, col = CONFETTI[i % 5];
    c.strokeStyle = col; c.lineWidth = 2.2; const px = x + Math.cos(a) * d, py = y + Math.sin(a) * d * .8 - (since < 700 ? 6 * (1 - k) : 0);
    c.beginPath(); c.moveTo(px, py); c.lineTo(px + Math.cos(a * 3) * 2.5, py + Math.sin(a * 3) * 2.5); c.stroke(); }
  c.fillStyle = "#d63a32"; c.strokeStyle = "#7d1e18"; c.lineWidth = 1.2; c.fillRect(x - 7, y - 3, 14, 10); c.strokeRect(x - 7, y - 3, 14, 10); // the open box
  c.fillStyle = "#2f8a3c"; c.fillRect(x - 1.4, y - 3, 2.8, 10);
  c.save(); c.translate(x + 9, y - 9); c.rotate(.6); c.fillStyle = "#d63a32"; c.fillRect(-7, -2, 14, 4); c.strokeRect(-7, -2, 14, 4); c.restore(); // the lid, knocked off
  if (gift === "bonus") { c.fillStyle = "#2b2b2b"; c.font = "bold 9px 'Patrick Hand', cursive"; c.textAlign = "center"; c.fillText("+1", x, y - 6); }
  c.restore();
}
// Live page: falling presents (in battle phases). Landed and popped ones are drawn by drawHalf so they stay.
function drawPresents(c, pi) {
  if (!presentsOn() || !presents.length || !TURKEY_PHASES.includes(phase)) return;
  const now = performance.now();
  presents.forEach(p => { if (p.state !== "falling" || now < p.t0) return;
    if (now >= p.t0 + p.fallMs) { p.state = "landed"; return; }
    const q = onPage(pi, presentPos(p, now)); drawFallingPresent(c, q.x, q.y, now); });
}
function drawPresentsLeft(c, pi) {
  if (!presentsOn()) return;
  const now = performance.now();
  presents.forEach(p => { const q = onPage(pi, presentPos(p, now));
    if (p.state === "landed") drawGift(c, q.x, q.y, .75);
    else if (p.state === "popped") drawPoppedPresent(c, q.x, q.y, p.gift, now - (p.poppedAt || 0)); });
}
// The water easter egg, drawn in pen like everything else. All in a few seconds, then it's gone.
function drawWaterEgg(c, e) {
  const t = performance.now() - e.t0;
  if (t > 3500 || e.id !== matchId) { if (t > 3500) waterEgg = null; return; }
  const {x, y} = e, ink = "#24324f";
  c.save(); c.lineCap = "round"; c.lineJoin = "round";
  const ripple = (k) => { c.save(); c.strokeStyle = "#4f8fd1"; c.globalAlpha = Math.max(0, 1 - k); c.lineWidth = 1.4;
    c.beginPath(); c.ellipse(x, y + 4, 10 + 22 * k, 3 + 6 * k, 0, 0, 7); c.stroke(); c.restore(); };
  ripple((t % 1200) / 1200);
  if (e.kind === "narwhal") { // a grumpy narwhal surfaces, complains, and sinks back down
    const up = t < 500 ? t / 500 : t > 3000 ? Math.max(0, 1 - (t - 3000) / 500) : 1, by = y + 6 - 18 * up;
    c.save(); c.translate(x, y + 6); c.scale(1.5, 1.5); c.translate(-x, -(y + 6)); // a good-sized narwhal
    c.beginPath(); c.rect(x - 60, by - 40, 120, (y + 6) - (by - 40)); c.clip(); // only the part above the water shows
    c.fillStyle = "#cfd8e6"; c.strokeStyle = ink; c.lineWidth = 1.8;
    c.beginPath(); c.ellipse(x, by, 20, 11, -.12, 0, 7); c.fill(); c.stroke();
    c.fillStyle = "#e4eaf3"; c.beginPath(); c.ellipse(x - 2, by + 4, 12, 5, -.12, 0, 7); c.fill(); // pale belly
    c.lineWidth = 1.4; c.beginPath(); c.moveTo(x - 17, by - 4); c.lineTo(x - 40, by - 17); c.stroke(); // the tusk, with its twist
    for (let i = 1; i < 5; i++) { const px = x - 17 - i * 4.6, py = by - 4 - i * 2.6; c.beginPath(); c.moveTo(px - 1.5, py + 2.2); c.lineTo(px + 1.5, py - 2.2); c.stroke(); }
    c.fillStyle = ink; c.beginPath(); c.arc(x - 9, by - 3, 1.6, 0, 7); c.fill(); // a cross little eye
    c.beginPath(); c.moveTo(x - 13, by - 7); c.lineTo(x - 6, by - 6); c.stroke(); // grumpy brow
    c.beginPath(); c.moveTo(x + 4, by + 2); c.quadraticCurveTo(x + 10, by + 9, x + 2, by + 9); c.stroke(); // flipper
    c.restore();
    c.strokeStyle = "#4f8fd1"; c.lineWidth = 1.6; c.beginPath(); c.moveTo(x - 26, y + 6); // the waterline
    for (let i = 1; i <= 6; i++) c.quadraticCurveTo(x - 26 + (i - .5) * 52 / 6, y + 6 + (i % 2 ? -2.5 : 2.5), x - 26 + i * 52 / 6, y + 6); c.stroke();
    if (t > 450 && t < 3000) bubble(c, "Hey! Who did that? That's not nice!", x, y + 6 - (y + 6 - (by - 14)) * 1.5, ink);
  } else if (e.kind === "jump") { // a fish leaps out in an arc and dives back in
    const k = Math.min(1, t / 1300), fx = x - 30 + 60 * k, fy = y - Math.sin(k * Math.PI) * 60, ang = Math.cos(k * Math.PI) * -.9;
    if (t < 1400) {
      c.save(); c.translate(fx, fy); c.rotate(ang); c.scale(1.5, 1.5);
      c.fillStyle = "#f2b45a"; c.strokeStyle = ink; c.lineWidth = 1.6;
      c.beginPath(); c.ellipse(0, 0, 11, 5.5, 0, 0, 7); c.fill(); c.stroke();
      c.beginPath(); c.moveTo(-10, 0); c.lineTo(-17, -6); c.lineTo(-17, 6); c.closePath(); c.fill(); c.stroke(); // tail
      c.fillStyle = ink; c.beginPath(); c.arc(6, -1.5, 1.2, 0, 7); c.fill();
      c.restore();
    }
    if (t > 1250 && t < 2200) { const d = (t - 1250) / 950; c.strokeStyle = "#4f8fd1"; c.globalAlpha = 1 - d; c.lineWidth = 1.3;
      for (const sx of [-1, 1]) { c.beginPath(); c.arc(x + 24 + sx * (5 + d * 10), y - d * 10, 1.8, 0, 7); c.stroke(); } c.globalAlpha = 1; }
    if (t > 600 && t < 2600) label(c, "splish!", x, y + 26, 18, "#4f8fd1", "Caveat");
  } else { // a stunned fish floats up belly first, x'd out eye and all (it'll be fine; cartoon fish always are)
    const up = Math.min(1, t / 700), bob = Math.sin(t / 260) * 1.5, fy = y + 2 + (1 - up) * 10 + bob, fade = t > 2900 ? Math.max(0, 1 - (t - 2900) / 600) : 1;
    c.globalAlpha = fade; c.save(); c.translate(x, fy); c.scale(1.5, -1.5); // upside down
    c.fillStyle = "#f6efe0"; c.strokeStyle = ink; c.lineWidth = 1.6;
    c.beginPath(); c.ellipse(0, 0, 12, 6, 0, 0, 7); c.fill(); c.stroke();
    c.beginPath(); c.moveTo(-11, 0); c.lineTo(-18, -6); c.lineTo(-18, 6); c.closePath(); c.fill(); c.stroke();
    c.restore();
    c.strokeStyle = ink; c.lineWidth = 1.8; const ex = x + 9, ey = fy - 1.5; // the X eye
    c.beginPath(); c.moveTo(ex - 2.5, ey - 2.5); c.lineTo(ex + 2.5, ey + 2.5); c.moveTo(ex + 2.5, ey - 2.5); c.lineTo(ex - 2.5, ey + 2.5); c.stroke();
    if (t > 900 && t < 3000) label(c, "blub...", x + 4, fy - 14, 17, "#4f8fd1", "Caveat");
  }
  c.restore();
}
function startAirdrop(p, done) {
  const pos = cpuSpot(p, false), now = performance.now(), fly = 1900;
  const tDrop = fly * (pos.x + 50) / (W + 100);
  airdrop = {p, pos, t0: now, fly, tDrop, tLand: tDrop + 1800, tEnd: tDrop + 2250, id: matchId, done,
    seed: Math.floor(Math.random() * 99999), pose: p.soldiers.length % 2};
  speak(bagPick("reinforce"), 100, "event"); sound("plane"); updateUI();
  const loop = () => {
    if (!airdrop || airdrop.id !== matchId) { airdrop = null; return; }
    render();
    if (performance.now() - airdrop.t0 < airdrop.tEnd) return requestAnimationFrame(loop);
    const a = airdrop; airdrop = null;
    p.soldiers.push({...a.pos, alive: true, pose: a.pose, seed: a.seed, name: soldierName(p)});
    replay.events.push({who: players.indexOf(p), reinforce: clone(p.soldiers[p.soldiers.length - 1])});
    p.reinforce--; sound("click");
    say(p.soldiers.length - 1, soldierLine("ready", Math.random, players.indexOf(p))); // a ready line, if nobody else is talking
    if (p.reinforce > 0) return startAirdrop(p, done);
    render(); updateUI(); done && done();
  };
  requestAnimationFrame(loop);
}
const PENCIL = "#55524b", CUTOUT_SHADOW = "rgba(60, 48, 28, .18)";
// A folded paper dart, seen from above: pale paper, pencil outline, a shaded fold underneath, floating over the page.
function drawPaperPlane(c, x, y, s, tilt) {
  const body = () => { c.beginPath(); c.moveTo(s, 0); c.lineTo(-s, -.62 * s); c.lineTo(-.42 * s, 0); c.lineTo(-s, .5 * s); c.closePath(); };
  c.save(); c.translate(x, y); c.rotate(tilt);
  c.save(); c.translate(6, 11); body(); c.fillStyle = CUTOUT_SHADOW; c.fill(); c.restore(); // shadow on the page below
  body(); c.fillStyle = "#fffdf7"; c.fill();
  c.beginPath(); c.moveTo(s, 0); c.lineTo(-.42 * s, 0); c.lineTo(-s, .5 * s); c.closePath(); c.fillStyle = "#e6dfcc"; c.fill(); // the folded underside
  body(); c.strokeStyle = PENCIL; c.lineWidth = 1.7; c.lineJoin = "round"; c.stroke();
  c.beginPath(); c.moveTo(s, 0); c.lineTo(-.42 * s, 0); c.moveTo(.8 * s, -.05 * s); c.lineTo(-.82 * s, -.36 * s); c.lineWidth = 1; c.stroke(); // fold lines
  c.restore();
  c.save(); c.strokeStyle = PENCIL; c.globalAlpha = .55; c.lineWidth = 1.4; c.lineCap = "round"; c.setLineDash([5, 5]); // speed lines
  for (const [dy, len] of [[-6, 34], [4, 46], [13, 26]]) { c.beginPath(); c.moveTo(x - s - 8, y + dy); c.lineTo(x - s - 8 - len, y + dy); c.stroke(); }
  c.restore();
}
// A paper-cutout parachute: striped canopy with a scalloped hem, pencil strings, a shadow. fold 1 = open, 0 = crumpled.
function drawParachute(c, x, y, s, fold, ink) {
  const R = 30 * s, cy = y - 32 * s, h = 23 * s * fold, hem = cy + 2 * s * fold;
  const canopy = () => {
    c.beginPath(); c.moveTo(x - R, hem); c.bezierCurveTo(x - R, hem - h * 1.3, x + R, hem - h * 1.3, x + R, hem);
    for (let k = 3; k >= 0; k--) { const x1 = x - R + k * R / 2; c.quadraticCurveTo(x1 + R / 4, hem + 5 * s * fold, x1, hem); }
    c.closePath();
  };
  c.save(); c.globalAlpha = Math.max(0, Math.min(1, fold * 1.4));
  c.save(); c.translate(5, 8); canopy(); c.fillStyle = CUTOUT_SHADOW; c.fill(); c.restore();
  canopy(); c.fillStyle = "#f4ecd6"; c.fill();
  c.save(); canopy(); c.clip(); c.fillStyle = "#e2d3ad"; // panels
  for (let k = 0; k < 4; k += 2) { c.beginPath(); c.moveTo(x, hem - h * 1.1); c.lineTo(x - R + k * R / 2, hem + 6); c.lineTo(x - R + (k + 1) * R / 2, hem + 6); c.closePath(); c.fill(); }
  c.restore();
  canopy(); c.strokeStyle = PENCIL; c.lineWidth = 1.6; c.stroke();
  c.strokeStyle = PENCIL; c.lineWidth = 1; c.globalAlpha *= .8; // strings to his shoulders
  for (const k of [0, 1, 3, 4]) { c.beginPath(); c.moveTo(x - R + k * R / 2, hem); c.lineTo(x + (k < 2 ? -2 : 2) * s, y + 13 * s); c.stroke(); }
  c.restore();
}
function drawAirdrop(c, a) {
  const t = performance.now() - a.t0, s = sc();
  if (t < 1700 && !a.noStamp) { // a red rubber stamp thumps onto the page, then fades
    const fade = t > 1200 ? 1 - (t - 1200) / 500 : 1; // scrawled in red pen, then it fades
    c.save(); c.globalAlpha = fade; c.translate(W / 2, H * .55); c.rotate(-.1);
    c.font = '700 38px "Caveat"'; const tw = c.measureText("Reinforcements!").width;
    penBox(c, -tw / 2 - 14, -30, tw + 28, 44, RED, 33, Math.min(1, t / 300));
    c.beginPath(); c.rect(-tw / 2 - 4, -40, (tw + 8) * Math.min(1, Math.max(0, (t - 150) / 450)), 70); c.clip();
    label(c, "Reinforcements!", 0, 5, 38, RED, "Caveat"); c.restore();
  }
  if (t < a.fly) { // the plane crosses the page near the fold, bobbing a little
    const px = -50 + (W + 100) * t / a.fly, py = 46 + Math.sin(t / 260) * 6;
    drawPaperPlane(c, px, py, 32, Math.cos(t / 260) * .08);
  }
  if (t < a.tDrop) return;
  const u = {...a.pos, alive: true, pose: a.pose, seed: a.seed, name: ""};
  const k = Math.min(1, (t - a.tDrop) / (a.tLand - a.tDrop)), ease = 1 - (1 - k) * (1 - k) * .35 - .65 * (1 - k);
  const startY = 40, y = startY + (a.pos.y - startY) * Math.max(0, ease), sway = Math.sin((t - a.tDrop) / 300) * (1 - k) * .16;
  const landed = t >= a.tLand, fold = landed ? Math.max(0, 1 - (t - a.tLand) / 350) : 1;
  c.save(); c.translate(a.pos.x, y); c.rotate(sway); c.translate(-a.pos.x, -y);
  if (!landed) { c.save(); c.globalAlpha = .45; c.fillStyle = CUTOUT_SHADOW; c.beginPath(); c.ellipse(a.pos.x + 4, a.pos.y + 44 * s, 10 * s * k, 3 * s * k, 0, 0, 7); c.fill(); c.restore(); }
  // The intro's airdrop has no battle behind it: before the first battle `players` doesn't exist yet (user, 2026-11-23:
  // "the intro freezes ... when the paper plane gets half way", this threw and stopped the intro's animation).
  const army = a.p && players ? players.indexOf(a.p) : -1;
  const ink = a.ink || INK[army];
  drawParachute(c, a.pos.x, y, s, fold, ink);
  drawSoldier(c, {...u, y}, ink, 1, army >= 0 ? army : null);
  c.restore();
  if (landed) { // a little pencil dust puff where he touches down
    const d = (t - a.tLand) / 450; c.save(); c.globalAlpha = Math.max(0, 1 - d); c.strokeStyle = PENCIL; c.lineWidth = 1.2;
    for (const side of [-1, 1]) for (let j = 0; j < 3; j++) { c.beginPath(); c.arc(a.pos.x + side * (10 + j * 6 + d * 12) * s, a.pos.y + 42 * s - j * 3, 2 + j, 0, 7); c.stroke(); }
    c.restore();
  }
}

// ---------- tent mode (iPhone Duo) ----------
// When the Duo stands as a tent (the app tells us through window.paperWarsNative; ?tent forces it for testing),
// a match between two people splits the screen: the near half is Player 1's page, the far half, upside down,
// is Player 2's. Each only ever sees their own army. Setup and Rock, Paper, Scissors happen at the same time.
const TENT = [0, 1].map(i => ({cv: $("tcv" + i), ctx: $("tcv" + i).getContext("2d"), st: $("tstatus" + i), bn: $("tbanner" + i), hn: $("thint" + i), bar: $("tbar" + i), half: $("half" + i)}));
const tentWanted = () => !!(window.paperWarsNative && window.paperWarsNative.posture === "tent") || /[?&]tent\b/.test(location.search);
const tentOn = () => !!(opts && opts.tent && players);
// Two-phone play (1.2): `onl` holds the online match on this phone (see "the online match" near the end).
let onl = null, MATCH_RECONNECT_MS = 60000, ONLINE_HIDE_MS = 45000, ONLINE_REVEAL_WAIT_MS = 8000;
// The silence watchdog: a phone waiting on its opponent that hears NOTHING from them for this long starts the reconnect
// wait (a one-sided drop: GameKit may never say "left"). Each seated phone sends a tiny keepalive every ONLINE_PING_MS, so a
// slow but connected opponent never trips it. (lets, so the tests can shorten them)
let ONLINE_SILENCE_MS = 45000, ONLINE_PING_MS = 10000;
const ONLINE_SILENCE_MARGIN_MS = 15000; // on top of a soft clock the other phone keeps (the turn timer, hiding)
function onlineOn() { return !!(onl && opts && opts.online && players); }
function viewSeat() { return onlineOn() ? onl.seat : cur; } // whose page this screen shows
function twoAtOnce() { return tentOn() || onlineOn(); } // both players hide and pick at once, each on their own page
// This phone owner's seat (player 0 on one device; the online seat in a two-phone match).
function meIdx() { return opts && opts.online && Number.isInteger(opts.online.seat) ? opts.online.seat : 0; }
// Soldiers still standing. The other phone's army (online) is only known by the count its phone reports.
function soldiersLeft(p) { return p.remote ? p.aliveCount : p.soldiers.filter(u => u.alive).length; }
function fitTent() {
  if (!tentOn()) return;
  const dpr = window.devicePixelRatio || 1;
  TENT.forEach(h => {
    const avH = h.half.clientHeight - h.bn.parentNode.offsetHeight - h.bar.offsetHeight - 24, avW = h.half.clientWidth - 16;
    const w = Math.max(150, Math.min(avW, avH * W / H));
    h.cv.style.width = w + "px"; h.cv.style.height = w * H / W + "px";
    h.cv.width = W * dpr; h.cv.height = H * dpr; h.ctx.setTransform(h.cv.width / W, 0, 0, h.cv.height / H, 0, 0);
  });
  render();
}
TENT.forEach((h, who) => {
  const at = e => { // the far half is turned upside down, so its taps are too
    const r = h.cv.getBoundingClientRect(), x = (e.clientX - r.left) * W / r.width, y = (e.clientY - r.top) * H / r.height;
    return who === 1 ? {x: W - x, y: H - y} : {x, y};
  };
  h.cv.addEventListener("pointerdown", e => tentOn() && pointerDown(e, h.cv, who, at(e)));
  h.cv.addEventListener("pointermove", e => tentOn() && pointerMove(e, who, at(e)));
  h.cv.addEventListener("pointerup", e => tentOn() && pointerUp(e, who));
});
window.addEventListener("resize", fitTent);
// What the player being shot at reads on their half.
// What happened to your page on the enemy's last turn, in a few words (pass-and-play "Incoming: ...").
function incomingText(inc, p) {
  return inc.res === "soldier" ? (inc.kills > 1 ? `a machine-gun burst took out ${inc.kills} soldiers` : `you lost ${p.soldiers[inc.who] ? p.soldiers[inc.who].name : "a soldier"}`)
    : inc.res === "fort" ? "your fort was hit" : inc.res === "scratch" ? "a scratch" : inc.res === "off" ? (inc.timeout ? "they ran out of time" : "their shot went off the paper")
    : inc.res === "rock" ? (inc.crop === "hay" ? "it thumped into a hay bale" : inc.crop === "pumpkin" ? "it splattered a pumpkin" : "it pinged off a boulder")
    : inc.res === "present" ? "they popped a present" : inc.res === "turkey" ? (mistletoeOn() ? "they lit up a reindeer's nose" : "they roasted a turkey") : inc.res === "slide" ? "a rockslide, but it missed everyone"
    : inc.death ? (inc.death.poop ? "a close miss (one of yours pooped their pants)" : "a close miss (one of yours got nervous)") : "a miss";
}
function defenderText(res, me) {
  if (!res) return "";
  const p = players[me], foe = players[1 - me], who = i => p.soldiers[i] ? p.soldiers[i].name : "A soldier";
  switch (res.type) {
    case "soldier": return res.namesake ? `Incoming! ${foe.name} took out ${res.namesakeName} himself!` : res.kills > 1 ? `Incoming! You lost ${res.kills} soldiers.` : `Incoming! ${who(res.i)} is down!`;
    case "fort": return p.fort && p.fort.hp > 0 ? `Your fort was hit! ${p.fort.hp} hit${p.fort.hp > 1 ? "s" : ""} left.` : "Your fort is rubble!";
    case "scratch": return "Just a scratch! Your soldier is still standing.";
    case "off": return res.timeout ? `${foe.name} ran out of time.` : `${foe.name}'s shot went off the paper.`;
    case "rock": return res.crop === "snowman" ? (res.head ? "Poof! Your snowman lost his head." : "Thud! Your snowman took the hit.") : res.crop === "tree" ? "Fwump! Your Christmas tree took the hit." : res.crop === "hay" ? "Thwump! Your hay bale took the hit." : res.crop === "pumpkin" ? "Splat! Your pumpkin took the hit." : res.mountain ? "Thud! Your mountain took the hit." : "Ping! Your boulder took the hit.";
    case "slide": return "Rockslide! ...but nobody was standing below the mountain.";
    case "turkey": return mistletoeOn() ? "Jingle?! A reindeer on your page got its nose lit up." : "Gobble?! A turkey just got roasted on your page.";
    case "present": return res.gift === "bonus" ? "Pop! They opened a present with an extra shot inside." : "Pop! They popped a present. Confetti!";
    default: return res.fart ? `They missed... ${res.fart.poop ? `*squelch* ${who(res.i)} pooped their pants.` : `*pfffrt* ${who(res.i)} got nervous.`}` : "They missed!";
  }
}

// ---------- turn timer ----------
// Optional seconds per shot (user, 2026-11-03). People only; the computer and Boot Camp are never timed.
// When it runs out: a placed dot or lined-up burst fires by itself, otherwise the shot is wasted (counts as a miss).
let turnTimer = null, turnEnds = 0, lastTick = 0;
function startTurnTimer() {
  clearInterval(turnTimer); turnEnds = 0;
  if (!opts.timer || players[cur].cpu || (onlineOn() && cur !== onl.seat)) return; // online: only the shooter's phone keeps the clock
  const id = matchId, who = cur, shots = players[cur].shots.length;
  turnEnds = performance.now() + opts.timer * 1000; lastTick = 0;
  turnTimer = setInterval(() => {
    if (id !== matchId || phase !== "aim" || cur !== who || players[who].shots.length !== shots) { clearInterval(turnTimer); turnEnds = 0; return; }
    const ms = turnEnds - performance.now(), left = Math.ceil(ms / 1000);
    if (left <= 3 && left > 0 && left !== lastTick) { lastTick = left; sound("click"); } // tick, tick, tick
    render();
    if (ms > 0 || flick) return; // a burst being aimed or drawn gets to finish first
    clearInterval(turnTimer); turnEnds = 0;
    if (!pending) pending = {x: 0, y: 0, off: true, timeout: true};
    fire();
  }, 200);
}

// ---------- turn flow ----------
// How tall the page can be on this screen: the room left under the status line and above the buttons, as a
// multiple of the width, never shorter than 3:4 and never taller than 2:1. The same for both players all match.
// Extra room the notch / Dynamic Island and home bar take beyond the normal 12px page margins.
function safeExtra() { const b = getComputedStyle(document.body); return Math.max(0, parseFloat(b.paddingTop) - 12) + Math.max(0, parseFloat(b.paddingBottom) - 12); }
// How wide the battle page may be: phones keep the 1.0 size; iPads and other wide screens get a much bigger page (1.1).
const pageMaxW = () => innerWidth >= 700 ? Math.min(innerWidth - 80, 820) : Math.min(innerWidth - 50, 420);
function pageHeight() {
  const top = document.querySelector(".top"), header = top && getComputedStyle(top).display !== "none" ? top.offsetHeight : 0;
  const room = innerHeight - header - 230 - safeExtra(), w = Math.max(220, pageMaxW());
  return Math.round(Math.max(IH, Math.min(W * 2, W * room / w)));
}
function newMatch(preset) {
  opts = preset ? {...preset} : {
    fireBy: document.querySelector("input[name=fireBy]:checked").value, flings: +$("optFlings").value, fort: $("optFort").checked,
    fortWin: $("optFortWin").checked && $("optFort").checked, brassBonus: $("optBrassBonus").checked, near: $("optNear").checked, size: +$("optSize").value,
    reveal: +$("optReveal").value, reinforce: +$("optReinforce").value, timer: +$("optTimer").value, hitAgain: +$("optHitAgain").value,
    foe: document.querySelector("input[name=foe]:checked").value, level: document.querySelector("input[name=level]:checked").value, bootcamp: false, map: $("optMap").value,
    campaign: currentCampaign(),
  };
  if (!CAMPAIGNS[opts.campaign] || opts.bootcamp) opts.campaign = "regular"; // a preset without one (Boot Camp, old tests) is the regular war
  // Tent mode: two people, phone standing as a tent. Both set up and pick at once; no hand-off screens.
  opts.tent = opts.foe === "human" && !opts.bootcamp && !opts.online && tentWanted();
  if (!opts.online) onlineClear(); // a match on this phone ends any online one
  if (opts.tent) opts.fireBy = "tap";
  H = opts.tent || opts.online ? IH : pageHeight(); RP_H = H + RP_TOP + 12; // online: one page size on every phone
  if (!fullArsenal() && !opts.bootcamp && !opts.online) { if (ARSENAL.maps.includes(opts.map)) opts.map = "random"; if (ARSENAL.levels.includes(opts.level)) opts.level = "sergeant"; opts.reinforce = 0; opts.fortWin = false; }
  if (opts.campaign === "drumstick") opts.map = "harvest"; // Drumstick has its own battlefield
  else if (opts.campaign === "mistletoe") { const ids = campaignMapIds("mistletoe"); if (!ids.includes(opts.map)) opts.map = ids[Math.floor(Math.random() * ids.length)]; }
  else if (MAPS[opts.map] && MAPS[opts.map].campaign) opts.map = "random";
  if (opts.campaign === "mistletoe" && opts.online && onl) opts.snowSeed = (onl.seed ^ 0x51a0) >>> 0; // the same snow on both phones
  if (opts.campaign === "mistletoe" && !Number.isInteger(opts.snowSeed)) opts.snowSeed = Math.floor(Math.random() * 1e9); // the blizzard's flakes
  if (opts.campaign === "mistletoe") opts.presentSeed = opts.online && onl ? onl.seed : Math.floor(Math.random() * 1e9); // the Christmas Drop
  if (!MAPS[opts.map]) { const ids = (fullArsenal() ? Object.keys(MAPS).filter(k => k !== "plain") : Object.keys(MAPS).filter(k => !ARSENAL.maps.includes(k))).filter(k => !MAPS[k].campaign); opts.map = ids[Math.floor(Math.random() * ids.length)]; }
  coachSeen.clear(); coachQ.length = 0; $("coach").classList.add("hidden"); // shown with its first line
  shootHint = firstMatchHint(); // Boot Camp, and your first ever match, say how to shoot
  players = [0, 1].map(i => ({name: i && opts.foe === "cpu" ? "Computer" : `Player ${i + 1}`, cpu: i === 1 && opts.foe === "cpu",
    soldiers: [], fort: null, shots: [], incoming: [], known: new Set(), fortKnown: false, flingsLeft: opts.flings, missStreak: 0, reinforce: 0}));
  const cs = callsign(); // every game has a namesake per side (see "call signs")
  players[0].namesake = {name: callsignText(cs), ...cs.soldier};
  players[1].namesake = {name: opts.foe === "cpu" ? pickOf(ROBOT_CALLSIGNS) : guestCallsignText()};
  pending = flick = dotAim = lastResult = null; inRow = 1; presentExtra = false; startedAt = Date.now(); replayRun++; matchId++;
  if (opts.online) onlinePlayers(); // call signs, namesakes, and the other phone's army as a stand-in
  players[0].terrain = opts.online ? seeded(mulberry32((onl.seed ^ 0x2545f491) | 0), () => generateMap(opts.map)) : generateMap(opts.map);
  players[1].terrain = mirrorMap(players[0].terrain);
  videoReady = null; // a new battle needs a new video
  presents = []; presentCarry = []; lastPresentTurn = 0; presentPlan = opts.campaign === "mistletoe" ? planPresents(opts.presentSeed) : [];
  startTurkeys(); // Operation Drumstick only
  if (opts.campaign === "drumstick") { const id = matchId; setTimeout(() => id === matchId && speak(bagPick("drumstickStart"), 0, "coach"), 1400); }
  if (opts.campaign === "mistletoe") { const id = matchId; setTimeout(() => id === matchId && speak(bagPick("mistletoeStart"), 0, "coach"), 1400); }
  replay = {names: players.map(p => p.name), armies: null, events: [], winner: null, terrain: players.map(p => p.terrain), map: opts.map};
  $("menu").classList.add("hidden"); $("over").classList.add("hidden"); $("game").classList.remove("hidden");
  cur = 0;
  $("tent").classList.toggle("hidden", !opts.tent);
  if (opts.tent) $("game").classList.add("hidden");
  if (vsCpu()) { go("setup"); coach("setup", 400); } else if (opts.online) onlineSetup(); else if (opts.tent) go("setup"); else showCover("Player 1", "Hide your army. Player 2: divert your eyes, soldier!", () => go("setup"));
  fit(); if (opts.tent) requestAnimationFrame(fitTent);
}
// 1.1 (user, 2026-11-06): "Touch where to shoot, let go to fire" only in Boot Camp and the first match you ever play.
const FIRST_MATCH_KEY = "paperWarsPlayedMatch";
let shootHint = false;
function firstMatchHint() {
  if (opts.bootcamp) return true;
  try {
    if (localStorage.getItem(FIRST_MATCH_KEY) === "1") return false;
    localStorage.setItem(FIRST_MATCH_KEY, "1");
  } catch (e) { return false; }
  const r = loadRecord(); return !(r.wins + r.losses); // someone who played 1.0 already knows
}
// Whose turn it is, for the stamp above the page (battle only; setup and Rock, Paper, Scissors have their own words).
function turnBannerText() {
  if (!players || !["aim", "fold", "cpu", "result"].includes(phase)) return "";
  if (onlineOn()) {
    if (cur === onl.seat) return "YOUR TURN";
    const n = String(players[cur].name || "").toUpperCase();
    return n && n.length <= 20 ? `${n}'S TURN` : "THEIR TURN";
  }
  if (vsCpu()) return cur === 0 ? "YOUR TURN" : "COMPUTER'S TURN";
  if (sidesOn()) return `${sideName(cur).toUpperCase()}' TURN`; // Operation Drumstick: PILGRIMS' TURN, TURKEY TROOPERS' TURN
  return `PLAYER ${cur + 1}'S TURN`;
}
// Operation Drumstick, vs the computer and online: the stamp says YOUR TURN; whose side is shooting goes under it.
const turnSideText = () => sidesOn() && players && (vsCpu() || onlineOn()) && ["aim", "fold", "cpu", "result"].includes(phase) ? sideName(cur) : "";
// How to shoot, in a few words (shown under the stamp while the hint is on).
function shootHintText(me) {
  if (!shootHint || phase !== "aim" || me !== cur || !players[cur] || players[cur].cpu || airdrop) return "";
  if (pending) return opts.fireBy === "tap" ? "" : "Close the phone to fire";
  if (shotType === "dot") return opts.fireBy === "tap" ? "Touch where to shoot, let go to fire" : "Tap to place your dot";
  return "Touch one of your soldiers, drag where he should shoot" + (opts.fireBy === "tap" ? ", let go to fire" : "");
}
function go(ph) {
  phase = ph; hideCover();
  if (ph === "aim") {
    if (players[cur].reinforce > 0 && !players[cur].cpu) startAirdrop(players[cur], startTurnTimer); // the clock starts once he lands
    else startTurnTimer();
    const own = players[cur].fort;
    if (own && own.hp <= 0 && !own.ownerSaw && !players[cur].cpu && !players[cur].remote) { own.ownerSaw = true; own.scribbleAt = performance.now() + 400; animateFor(1500); setTimeout(() => sound("pencil"), 400); }
    shotType = "dot"; players[cur].taunted = false; players[cur].tauntOut = null;
    startPresentForTurn(players[0].shots.length + players[1].shots.length + 1); // Mistletoe: maybe a present this turn
    const b = players[cur].incoming[players[cur].incoming.length - 1], k = b && !players[cur].remote && sparkFor(b.res, b.wet);
    if (k) setTimeout(() => spark(k, b.x, b.y, INK[cur]), 250); // replay the hit you took
    const me = players[cur], seen = [...me.known].some(i => players[1 - cur].soldiers[i].alive);
    if (me.shots.length === 0) coach("aim");
    if (seen) coach("ghost");
    if (me.shots.length >= 1) coach("mirror");
    if (me.shots.length >= 2 && seen && me.flingsLeft === opts.flings) coach("fling");
    if (me.shots.length >= 3) coach("taunt");
  }
  render(); updateUI();
  if (ph === "aim" && onlineOn() && onl.queuedShot) setTimeout(onlineQueued, 0); // a shot that came while this phone was busy
}
function setShotType(t) { if (flick || (pending && pending.fling)) return; shotType = t; pending = null; render(); updateUI(); }
function showCover(title, text, onTap) {
  phase = "cover"; $("coverTitle").textContent = title; $("coverText").textContent = text;
  $("coverHint").textContent = vsCpu() ? "Tap to open the file" : "Tap when you're the only one looking";
  // every file gets its own number, date and stamp angle (the dates are real WW1/WW2 milestones)
  const days = ["11 NOV 1918", "6 JUN 1944", "8 MAY 1945", "28 JUN 1919", "15 AUG 1945", "1 SEP 1939"];
  $("fileNo").textContent = `PW-${Math.floor(Math.random() * 9000) + 1000}`;
  $("fileDate").textContent = days[Math.floor(Math.random() * days.length)];
  const c = $("cover"); c.style.setProperty("--tilt", `${-12 + Math.random() * 7}deg`);
  c.classList.remove("hidden", "opening");
  c.onclick = () => { // the file flips open
    c.onclick = null; c.classList.add("opening"); sound("click");
    tapsIgnoredUntil = performance.now() + 320 + 250;
    setTimeout(onTap, 320);
  };
  updateUI();
}
function hideCover() { $("cover").classList.add("hidden"); $("cover").classList.remove("opening"); }
function ready(who) {
  setupTalk = null; // don't carry a speech bubble onto the other player's page
  if (tentOn()) { // both armies are hidden at once; carry on when both are ready
    players[who].setupReady = true; sound("click");
    if (!players.every(q => q.setupReady)) { render(); updateUI(); return; }
  } else if (cur === 0) {
    if (vsCpu()) cpuSetup(players[1]);
    else { cur = 1; showCover("Player 2", "Hide your army. Player 1: divert your eyes, soldier!", () => go("setup")); return; }
  }
  replay.armies = players.map(p => clone({soldiers: p.soldiers, fort: p.fort}));
  if (opts.bootcamp) { first = cur = 0; coach("hidden"); go("aim"); return; } // no Rock, Paper, Scissors in training
  if (rematchFirst !== null) { // the loser of the last battle opens the rematch
    first = cur = rematchFirst; sound("drum");
    if (tentOn()) return startBattle();
    const why = !vsCpu() ? `${players[cur].name}, you lost the last battle, so you shoot first. Pass the phone.`
      : cur ? "The computer lost the last battle, so it shoots first." : "You lost the last battle, so you shoot first.";
    showCover(Math.random() < .5 ? "Loser goes first!" : "Winner goes last!", why, startBattle);
    return;
  }
  startRps();
}
const startBattle = () => players[cur].cpu ? cpuTurn() : go("aim");

// ---------- Rock, Paper, Scissors for the first shot ----------
// On a Duo both players pick at once on their own screen; here they pick in turn behind the cover.
const RPS = ["Rock", "Paper", "Scissors"];
const beats = (a, b) => (a - b + 3) % 3 === 1; // Paper beats Rock, Scissors beats Paper, Rock beats Scissors
let rps = null, rematchFirst = null;
function startRps() {
  rps = {picks: [null, null]}; cur = 0;
  if (vsCpu() || tentOn()) return go("rps");
  showCover("Player 1", "Rock, Paper, Scissors for the first shot. Pick in secret. Player 2: divert your eyes, soldier!", () => go("rps"));
}
function rpsPick(i, who = cur) {
  if (onlineOn()) return onlineRpsPick(i);
  if (tentOn()) { // both pick at once on their own half
    if (rps.picks[who] != null) return;
    rps.picks[who] = i; sound("click");
    if (rps.picks.some(v => v == null)) { render(); updateUI(); return; }
    phase = "rpsReveal"; sound("drum"); render(); updateUI(); rpsAuto(); return;
  }
  rps.picks[cur] = i; sound("click");
  if (cur === 0) {
    if (vsCpu()) rps.picks[1] = Math.floor(Math.random() * 3);
    else { cur = 1; showCover("Player 2", "Your pick. Player 1: divert your eyes, soldier!", () => go("rps")); return; }
  }
  phase = "rpsReveal"; sound("drum"); render(); updateUI(); rpsAuto();
}
// 1.1 (user, 2026-11-06: "cant it be automatic and just go to battle", "too many button clicks"): after the reveal the HQ
// stamp comes by itself, then the battle; a tie goes straight back to picking. A tap anywhere skips ahead (not online, where
// both phones keep the same clock: see onlineRpsCheck).
const RPS_ORDERS_MS = 2000, RPS_BATTLE_MS = 4000, RPS_TIE_MS = 1800;
let rpsTimer = null, rpsShownAt = 0;
function rpsAuto() {
  clearTimeout(rpsTimer); rpsShownAt = performance.now();
  if (onlineOn()) return;
  const r = rps, id = matchId, live = () => rps === r && matchId === id && phase === "rpsReveal";
  if (rpsResult() === null) rpsTimer = setTimeout(() => live() && startRps(), RPS_TIE_MS);
  else if (!rps.orders) rpsTimer = setTimeout(() => { if (live()) { openOrders(); rpsAuto(); } }, RPS_ORDERS_MS);
  else rpsTimer = setTimeout(() => live() && rpsToBattle(), RPS_BATTLE_MS);
}
function rpsToBattle() {
  clearTimeout(rpsTimer);
  const f = rps.orders.first; first = cur = f;
  if (vsCpu() || tentOn()) return startBattle();
  showCover(sidesOn() ? `The ${sideName(f)} shoot first` : `${players[f].name} shoots first`, rps.orders.text + " Pass the phone.", () => go("aim"));
}
function rpsSkip() {
  if (phase !== "rpsReveal" || onlineOn() || performance.now() - rpsShownAt < 400) return; // not the tap that picked
  if (rpsResult() === null) { clearTimeout(rpsTimer); return startRps(); }
  if (!rps.orders) { openOrders(); return rpsAuto(); }
  rpsToBattle();
}
document.addEventListener("pointerdown", e => { if (phase === "rpsReveal" && !(e.target.closest && e.target.closest("button, a, input, label"))) rpsSkip(); });
// After the winner is known, HQ sends random orders, so winning doesn't promise the first shot.
const ORDERS = [["Winner goes first!", true], ["Winner goes last!", false], ["Loser goes first!", false]];
function openOrders() {
  if (onlineOn() && rps.orders) return;
  const luck = onlineOn() ? mulberry32(onl.seed + 7919 * rps.round)() : Math.random(); // online: the same orders on both phones
  const w = rpsResult(), [text, winnerFirst] = ORDERS[Math.floor(luck * ORDERS.length)];
  rps.orders = {text, first: winnerFirst ? w : 1 - w}; sound("drum"); render(); updateUI();
}
function rpsResult() {
  const [a, b] = rps.picks;
  return a === b ? null : beats(a, b) ? 0 : 1;
}
function drawRps(c, kind, x, y, s, ink) {
  c.save(); c.strokeStyle = ink; c.fillStyle = ink; c.lineWidth = 2.4; c.lineCap = "round"; c.lineJoin = "round";
  const r = rand(kind * 17 + 3);
  if (kind === 0) { // rock: a lumpy outline with hatching
    c.beginPath();
    for (let i = 0; i <= 12; i++) { const a = i / 12 * 6.283, rr = s * (.85 + r() * .25); c[i ? "lineTo" : "moveTo"](x + Math.cos(a) * rr * 1.2, y + Math.sin(a) * rr * .85); }
    c.closePath(); c.stroke(); c.save(); c.clip(); c.lineWidth = 1; c.globalAlpha = .5;
    for (let k = -2 * s; k < 2 * s; k += 7) { c.beginPath(); c.moveTo(x + k, y - s); c.lineTo(x + k + s, y + s); c.stroke(); }
    c.restore();
  } else if (kind === 1) { // paper: a lined sheet with a folded corner
    const w = s * 1.6, h = s * 2;
    c.beginPath(); c.moveTo(x - w / 2, y - h / 2); c.lineTo(x + w / 2 - 12, y - h / 2); c.lineTo(x + w / 2, y - h / 2 + 12); c.lineTo(x + w / 2, y + h / 2); c.lineTo(x - w / 2, y + h / 2); c.closePath(); c.stroke();
    c.beginPath(); c.moveTo(x + w / 2 - 12, y - h / 2); c.lineTo(x + w / 2 - 12, y - h / 2 + 12); c.lineTo(x + w / 2, y - h / 2 + 12); c.stroke();
    c.lineWidth = 1; for (let k = 1; k < 6; k++) { c.beginPath(); c.moveTo(x - w / 2 + 6, y - h / 2 + k * h / 6); c.lineTo(x + w / 2 - 6, y - h / 2 + k * h / 6); c.stroke(); }
  } else { // scissors: two finger loops and crossed blades
    c.beginPath(); c.arc(x - s * .55, y + s * .6, s * .32, 0, 7); c.stroke();
    c.beginPath(); c.arc(x + s * .55, y + s * .6, s * .32, 0, 7); c.stroke();
    c.beginPath(); c.moveTo(x - s * .35, y + s * .35); c.lineTo(x + s * .5, y - s * 1.1); c.lineTo(x + s * .25, y - s * .9); c.closePath(); c.stroke();
    c.beginPath(); c.moveTo(x + s * .35, y + s * .35); c.lineTo(x - s * .5, y - s * 1.1); c.lineTo(x - s * .25, y - s * .9); c.closePath(); c.stroke();
    c.beginPath(); c.arc(x, y - s * .05, 2.5, 0, 7); c.fill();
  }
  c.restore();
}
const rpsCardAt = (x, y) => x > 40 && x < W - 40 && y > 66 && y < 66 + 3 * 132 ? Math.floor((y - 66) / 132) : -1;
// Two ways to fire, set per match: touch the paper and let go (default, quick), or close the phone (the fold).
function fire() {
  if (phase !== "aim" || !pending) return;
  pending.at = pending.at || performance.now(); // turkeys are judged where they were when you fired
  phase = "fold"; updateUI(); // ignore a second fire while the shot is on its way
  if (opts.fireBy === "tap" || players[cur].cpu) {
    sound(pending.fling ? "gun" : "thump"); navigator.vibrate && navigator.vibrate(pending.fling ? [20, 30, 20, 30, 20] : 30);
    (tentOn() ? TENT[cur].cv : cv).animate([{filter: "brightness(1.6)"}, {filter: "none"}], {duration: 250});
    const id = matchId; setTimeout(() => id === matchId && resolveShot(), 380); // a late shot never lands in a newer match
    return;
  }
  const fx = $("foldFx"); fx.classList.remove("hidden");
  fx.innerHTML = fx.innerHTML; // restart the CSS animation
  const gun = pending.fling; setTimeout(() => { sound(gun ? "gun" : "thump"); navigator.vibrate && navigator.vibrate(40); }, 520);
  const id = matchId; setTimeout(() => { fx.classList.add("hidden"); if (id === matchId) resolveShot(); }, 1100);
}
let matchId = 0;
// ---------- a shot, in two halves ----------
// Two-phone play (1.2): each phone holds only its own army, so the phone being shot at works out what the shot hit and
// sends back only the outcome. resolveIncoming is that half: it reads the defender's army, the shot and ctx (never the
// shooter's army), changes nothing, and takes all of its luck from ctx.rand, so its answer can be sent as it is.
// applyOutcome is the other half: the shooter's view, the defender (when it's on this phone), the replay, and the show.
// On one device resolveShot does both, back to back, with Math.random as the luck, exactly as before.
// shot = {x, y, fling, path, off, timeout, at}; ctx = {terrain, campaign, turkeys, near, reveal, rand, page}
// (terrain: the defender's; page: the defender's page index, for the turkeys; near: the "whoosh, close!" hint option).
// The outcome itself still holds defender-only detail (exact distances, who nearly got hit, the defender's own page):
// a phone sends only wireOutcome(o), never o.
function mulberry32(a) { return () => { a |= 0; a = a + 0x6D2B79F5 | 0; let t = Math.imul(a ^ a >>> 15, 1 | a);
  t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const shotRand = (matchSeed, shotIndex) => mulberry32(matchSeed + shotIndex); // a two-phone shot's luck: both phones agree on it
function resolveIncoming(def, shot, ctx) {
  const s = shot, rand = ctx.rand || Math.random, T = ctx.terrain, page = ctx.page != null ? ctx.page : players.indexOf(def);
  let res, incoming, killed = [], fortHitAny = false, turkey = -1, scares = [];
  const spotted = []; let spottedFort = false;
  if (s.off) { res = {type: "off", timeout: !!s.timeout}; incoming = {x: 0, y: 0, res: "off", timeout: !!s.timeout}; }
  else {
    const t = mirror(s.x, s.y);
    if (s.fling) {
      // The whole skid line presses through the fold: everything it crosses is hit once.
      const kills = new Set(); let fortHit = false;
      for (let i = 1; i < s.path.length; i++) {
        const [x1, y1] = s.path[i - 1], [x2, y2] = s.path[i], n = Math.ceil(Math.hypot(x2 - x1, y2 - y1) / 2);
        for (let k = 0; k <= n; k++) {
          const m = mirror(x1 + (x2 - x1) * k / n, y1 + (y2 - y1) * k / n), r = hitTest(def, m.x, m.y);
          if (r.type === "soldier") kills.add(r.i); else if (r.type === "fort") fortHit = true;
        }
      }
      killed = [...kills]; fortHitAny = fortHit;
      res = kills.size ? {type: "soldier", kills: kills.size, fortHit} : fortHit ? {type: "fort"} : hitTest(def, t.x, t.y);
      if (res.type === "soldier" && !kills.size) res.type = "miss"; // the end dot can't hit what the line missed
      res.fling = true;
      if (kills.size) res.i = [...kills][0];
    } else {
      const firedAt = s.at || performance.now(), pr = ctx.presents && presentAt(page, t.x, t.y, firedAt, ctx.presents); // a present in the air comes first
      const drum = ctx.campaign === "drumstick" || ctx.campaign === "mistletoe", tk = !pr && drum && turkeyAt(page, t.x, t.y, firedAt, ctx.turkeys || []);
      const f = tk || pr ? null : terrainAt(T, t.x, t.y);
      // Boulders and mountains stop the shot, and whoever hides behind them is safe. (Mountains used to start a
      // rockslide that buried soldiers below them; user, 2026-11-05: "the shrapnel killed 2 soldiers hiding behind it.
      // that should not happen". Cover is cover.)
      if (!tk && !pr && drum) scares = turkeyScares(page, t.x, t.y, ctx.now != null ? ctx.now : performance.now(), rand, ctx.turkeys || []); // a near miss sends a turkey running
      if (pr) res = {type: "present", gift: pr.gift, present: ctx.presents.indexOf(pr), at: {...presentPos(pr, firedAt)}}; // popped! the shot is used up
      else if (tk) { turkey = ctx.turkeys.indexOf(tk); res = {type: "turkey", turkey: {...turkeyPos(tk, firedAt)}}; } // roasted! the shot is wasted
      else if (solid(f)) {
        res = crop(f) ? {type: "rock", crop: f.kind} : {type: "rock", mountain: f.kind === "mountain"};
        if (f.kind === "snowman" && !f.headless) { res.head = true; res.piece = T.indexOf(f); } // Operation Mistletoe: off with his head (once)
      }
      else {
        res = hitTest(def, t.x, t.y);
        if (wet(f) && res.type !== "soldier" && res.type !== "fort") { // splash: soldiers on the shore get soaked
          const i = def.soldiers.findIndex(u => { if (!u.alive) return false; const q = soldierParts(u);
            return Math.hypot(t.x - q.head.x, t.y - q.head.y) - q.head.r <= SPLASH || segDist(t.x, t.y, q.torso) <= SPLASH; });
          if (i >= 0) res = {type: "soldier", i, splash: true};
          else if (def.fort && def.fort.hp > 0 && boxDist(t.x, t.y, fortBox(def.fort)) <= SPLASH) res = {type: "fort", splash: true};
        }
        if (wet(f)) res.wet = true;
        if (res.type === "soldier") killed = [res.i];
        if (res.type === "fort") fortHitAny = true;
      }
    }
    // Ink bleed: the blot shows the shooter anything close to it. Ink spreads further in water, but never through stone.
    const bleed = ctx.reveal * (res.wet ? WET_BLEED : 1);
    def.soldiers.forEach((u, i) => { const ty = u.y + 20 * sc();
      if (Math.hypot(t.x - u.x, t.y - ty) < bleed && !sightBlocked(T, t.x, t.y, u.x, ty)) spotted.push(i); });
    if (def.fort && boxDist(t.x, t.y, fortBox(def.fort)) < bleed && !sightBlocked(T, t.x, t.y, def.fort.x, def.fort.y + 15 * sc())) spottedFort = true;
    res.spotted = 0; // how many of these are new to the shooter: applyOutcome fills it in (only the shooter knows what it has seen)
    if (res.type === "soldier") res.death = deathMoment(res.kills || 1, rand);
    // A namesake falls: the shooter is told (only when one actually went down), with the call sign it earned.
    const nsu = res.type === "soldier" && killed.map(i => def.soldiers[i]).find(u => u && u.namesake);
    if (nsu) { res.namesake = true; res.namesakeName = nsu.name; }
    // Sometimes the nearest buddy yells for a medic (user, 2026-11-03).
    if (res.type === "soldier" && rand() < .45) {
      const hit = def.soldiers[res.i], buddies = def.soldiers.map((u, i) => ({u, i})).filter(({u, i}) => u.alive && !killed.includes(i))
        .sort((a, b) => Math.hypot(a.u.x - hit.x, a.u.y - hit.y) - Math.hypot(b.u.x - hit.x, b.u.y - hit.y));
      if (buddies.length) res.medic = {i: buddies[0].i, text: bagPick("medic", rand)};
    }
    // A close call scares the nearest soldier into a nervous fart (most of the time).
    // the General's troops are disciplined: they never flinch, so no nervous fart gives them away
    const steady = def.cpu && (RANKS[opts.level] || {}).smart;
    if (!steady && res.type === "miss" && res.nearIdx != null && res.soldierNear < NEAR * 1.6 && rand() < .6) {
      const poop = res.soldierNear < NEAR * .8 && rand() < .4; // a really close call can be worse than a fart
      res.fart = {text: poop ? bagPick("poop", rand) : soldierLine("fart", rand), poop}; res.i = res.nearIdx;
    }
    // A scratched soldier complains about it.
    if (res.type === "scratch" && res.i != null && rand() < .85) res.ouch = {text: bagPick("scratch", rand)};
    incoming = {...t, res: res.type, crop: res.crop, spotted: res.spotted, kills: res.kills, death: res.death || res.fart || res.ouch, who: res.i, wet: !!res.wet, medic: res.medic ? {...res.medic, at: performance.now() + 2200} : null,
      path: s.fling ? s.path.map(([x, y]) => [W - x, y]) : null};
  }
  // What the defender reports about itself after the shot, so the shooter's phone can decide reinforcements and the end.
  const fortHp = def.fort ? def.fort.hp - (fortHitAny ? 1 : 0) : null, alive = def.soldiers.filter((u, i) => u.alive && !killed.includes(i)).length;
  // "Whoosh, close!" or a nervous fart: someone is near. Decided here so the exact distances never leave this phone.
  const close = res.type === "miss" && (!!res.fart || (ctx.near && res.near < NEAR));
  // What the ink bleed showed: enough to draw each ghost on the shooter's map (no names, no namesake look).
  const spottedUnits = spotted.map(i => { const u = def.soldiers[i];
    return {i, x: u.x, y: u.y, pose: u.pose, seed: u.seed, weapon: weaponOf(u), wading: !!u.wading}; });
  const spottedFortAt = spottedFort ? {x: def.fort.x, y: def.fort.y} : null;
  // The soldiers this shot took out: the shooter draws each where he fell (and learns his name, as on one phone).
  const killedUnits = killed.map(i => { const u = def.soldiers[i];
    return {i, x: u.x, y: u.y, pose: u.pose, seed: u.seed, weapon: weaponOf(u), name: u.name, ...(u.namesake ? {namesake: true} : {})}; });
  return {shot: s, res, killed, fortHit: fortHitAny, spotted, spottedFort, spottedUnits, killedUnits, spottedFortAt, incoming, turkey, scares, fortHp, alive, close,
    room: !!(def.fort && fortHp > 0) && alive + def.reinforce < MAX_REINFORCED, // a reinforcement still fits
    gone: !alive && (!opts.fortWin || !def.fort || fortHp <= 0)};
}
// The part of an outcome the defender's phone may send: what the shooter is allowed to learn, and nothing else.
// Exact distances (near, soldierNear, nearIdx), which unhurt soldier farted, got scratched or yelled for a medic, and the
// defender's own page (incoming) stay on the defender's phone. Hit soldiers' indices and ink-bleed sightings go.
function wireOutcome(o) {
  const r = o.res, res = {type: r.type};
  for (const k of ["timeout", "kills", "fortHit", "fling", "splash", "wet", "crop", "mountain", "turkey", "head", "piece", "present", "gift", "at"]) if (r[k] !== undefined) res[k] = r[k];
  if (r.type === "soldier" && r.i != null) res.i = r.i; // the soldier who went down
  if (r.namesake) { res.namesake = true; res.namesakeName = r.namesakeName; } // announced when hit, never before (set only for a kill)
  if (r.death) res.death = {...r.death};
  if (r.medic) res.medic = {text: r.medic.text};
  if (r.fart) res.fart = {text: r.fart.text, poop: !!r.fart.poop};
  if (r.ouch) res.ouch = {text: r.ouch.text};
  const s = o.shot, shot = {x: s.x, y: s.y, fling: !!s.fling, path: s.path || null, off: !!s.off, timeout: !!s.timeout};
  if (s.at != null) shot.at = s.at;
  return {shot, res, killed: [...o.killed], fortHit: !!o.fortHit, spotted: [...o.spotted], spottedFort: !!o.spottedFort,
    spottedUnits: o.spottedUnits.map(u => ({...u})), killedUnits: (o.killedUnits || []).map(u => ({...u})), spottedFortAt: o.spottedFortAt && {...o.spottedFortAt},
    turkey: o.turkey, scares: o.scares.map(c => ({...c})), fortHp: o.fortHp, alive: o.alive, room: !!o.room, gone: !!o.gone, close: !!o.close};
}
// The rest of a shot: def is null when the defender is on the other phone.
function applyOutcome(shooter, def, o) {
  const s = o.shot, res = o.res, killed = o.killed, fortHitAny = o.fortHit;
  if (s.fling && !s.off) shooter.flingsLeft--;
  if (def) { killed.forEach(i => def.soldiers[i].alive = false); if (fortHitAny) def.fort.hp--; }
  if (o.turkey >= 0 && turkeys[o.turkey]) { turkeys[o.turkey].cooked = {...res.turkey}; if (mistletoeOn()) turkeys[o.turkey].litAt = performance.now(); }
  if (res.type === "present" && res.gift === "bonus" && onlineOn()) onl.bonusMax++; // its extra shot skips a hand-off: allow exactly one more
  if (res.type === "present" && presents[res.present]) { const p = presents[res.present]; p.state = "popped"; p.at = {...res.at}; p.poppedAt = performance.now(); animateFor(POP_MS);
    if (!shooter.cpu && !shooter.remote) setTimeout(() => spark("confetti", s.x, s.y), 40); }
  if (res.head) { const dt = players[1 - players.indexOf(shooter)].terrain; if (dt && dt[res.piece]) dt[res.piece].headless = true; } // still cover, just headless
  applyTurkeyScares(o.scares);
  if (!s.off) {
    const before = shooter.known.size + shooter.fortKnown;
    o.spotted.forEach(i => shooter.known.add(i)); if (o.spottedFort) shooter.fortKnown = true;
    res.spotted = shooter.known.size + shooter.fortKnown - before; if (o.incoming) o.incoming.spotted = res.spotted;
  }
  if (def) def.incoming.push(o.incoming);
  shooter.shots.push({x: s.x, y: s.y, res: res.type, path: s.path, fling: !!s.fling, wet: !!res.wet,
    close: o.close}); // "whoosh, close!" or a nervous fart: someone is near
  // Reinforcements: a run of misses earns the enemy a new soldier, while their fort still stands (user, 2026-11-03: until it's rubble).
  if (res.type === "soldier" || res.type === "fort") shooter.missStreak = 0;
  else if (++shooter.missStreak >= opts.reinforce && opts.reinforce && o.room && !(opts.reinforceMax && (shooter.gave | 0) >= opts.reinforceMax)) {
    if (def) def.reinforce++; shooter.missStreak = 0; res.reinforced = true;
    if (opts.reinforceMax) shooter.gave = (shooter.gave | 0) + 1; // online: at most one reinforcement per player
  }
  if (fortHitAny && def && def.fort && def.fort.hp <= 0) { // the fort is rubble: scribble it out
    def.fort.scribbleAt = performance.now() + 250; if (shooter.cpu) def.fort.ownerSaw = true; // you watched the computer do it
    animateFor(1300); setTimeout(() => sound("pencil"), 250);
  }
  replay.events.push(clone({who: cur, shot: {x: s.x, y: s.y, off: !!s.off, timeout: !!s.timeout, fling: !!s.fling, path: s.path || null}, res, killed, fortHit: fortHitAny, fortHp: o.fortHp}));
  lastResult = res; pending = null;
  // Water easter egg (user, 2026-11-05): a dot that splashes into a lake or river and hits nobody sometimes disturbs
  // the locals: a grumpy narwhal, a leaping fish, or a stunned fish floating belly up. Shown where you can see it:
  // on your own page when you fired, on your page where it landed when the computer fired. (Just for show: its luck
  // stays Math.random.)
  if (res.wet && res.type === "miss" && !s.fling && Math.random() < .4) {
    const mine = !shooter.cpu && !shooter.remote, at = mine ? {x: s.x, y: s.y} : mirror(s.x, s.y);
    waterEgg = {page: mine ? cur : 1 - cur, x: at.x, y: at.y, kind: ["narwhal", "jump", "float"][Math.floor(Math.random() * 3)], t0: performance.now(), id: matchId};
    animateFor(3600);
  }
  terrainSound(res);
  if (res.type === "turkey" && drumstickOn()) speak(bagPick("drumstickTurkey"), 1300); // the drill sergeant is not impressed
  if (mistletoeOn()) { const g = res.type === "turkey" ? "mistletoeReindeer" : res.type === "present" ? (res.gift === "bonus" ? "mistletoeBonus" : "mistletoeConfetti") : res.head ? "mistletoeSnowman" : null;
    if (g && (LINES[g] || []).length) speak(bagPick(g), 1300); } // ...nor at Christmas
  if (opts.bootcamp) {
    if (shooter.cpu) coach("incoming", 600);
    else if (res.type === "soldier") coach("kill", res.death ? 2600 : 900);
    else if (res.type === "scratch") coach("scratch", 600);
  }
  const k = sparkFor(res.type, res.wet);
  if (k) { // blood or shrapnel where it landed: on your own shot map, or on your army when the computer fired
    const b = o.incoming;
    const v = res.fling && res.i != null && def && def.soldiers[res.i]; // a fling bleeds where it hit, not where the skid stopped
    const mine = v ? {x: W - v.x, y: v.y + 20 * sc()} : s, theirs = v ? {x: v.x, y: v.y + 20 * sc()} : b;
    setTimeout(() => shooter.cpu || shooter.remote ? spark(k, theirs.x, theirs.y, INK[0]) : spark(k, mine.x, mine.y, INK[1 - cur]), 60);
    if (res.namesake && !shooter.cpu && !shooter.remote) setTimeout(() => spark("confetti", mine.x, mine.y), 140); // a namesake went down: confetti for the shooter
  }
  if (res.death && res.death.bugle) setTimeout(() => sound(res.death.taps ? "taps" : "lament"), 700);
  if (res.fart) { setTimeout(() => sound(res.fart.poop ? "squelch" : "fart"), 450); speak(res.fart.text, 1150); }
  if (res.ouch) speak(res.ouch.text, 700);
  const nsLine = res.namesake && Math.random() < .7 ? bagPick("namesakeDeath") : null; // a namesake falling gets his own cry, mixed with the usual last words
  if (nsLine) speak(nsLine, 900);
  else if (res.death && !res.death.bugle) speak(res.death.text, 900);
  if (res.namesake && !shooter.cpu && !shooter.remote) speak(bagPick("brass"), 2600, "coach"); // the sergeant cheers the shooter on (with the confetti)
  if (res.medic) { speak(res.medic.text, 2300); setTimeout(render, 2250); }
  phase = "result"; render(); updateUI();
  // Pass-and-play: cover this army by itself if nobody presses Pass.
  // Against the computer there's nothing to hide, so play just moves on once the result has been seen and heard
  // (user, 2026-11-03: no "Your turn" / "Computer's turn" buttons). A tap on the page skips ahead.
  const id = matchId, shots = shooter.shots.length, talk = res.death || res.fart || res.ouch, gone = def ? armyGone(def) : o.gone;
  const wait = (res.medic && !gone ? 1200 : 0) + (twoAtOnce() ? (gone ? 3200 : talk ? 4200 : 3000) : !vsCpu() && bonusTurnOn() ? 8000 : gone ? 3200 : talk ? 3400 : 2000); // pass-and-play hands off by itself, like vs the computer
  setTimeout(() => { if (id === matchId && phase === "result" && players[cur] === shooter && shooter.shots.length === shots) next(); }, wait);
}
function resolveShot() {
  if (!pending) return;
  if (onlineOn()) { if (cur === onl.seat) onlineShoot(); return; } // the other phone works it out
  const shooter = players[cur], def = players[1 - cur], s = pending;
  if (opts.bootcamp && !shooter.cpu && !shooter.shots.length && !s.fling && !s.off) bootcampSpot(def, mirror(s.x, s.y));
  applyOutcome(shooter, def, resolveIncoming(def, s,
    {terrain: def.terrain, campaign: opts.campaign, turkeys, presents, near: opts.near, reveal: opts.reveal, rand: Math.random, page: 1 - cur}));
}
const armyGone = p => p.remote ? !!p.gone : p.soldiers.every(u => !u.alive) && (!opts.fortWin || !p.fort || p.fort.hp <= 0);
function shotText(res, who) {
  const def = players[1 - who];
  switch (res.type) {
    case "soldier": {
      const left = soldiersLeft(def);
      if (res.namesake) return `${vsCpu() ? "You" : players[who].name} took out ${res.namesakeName} himself${res.kills > 1 ? ` and ${res.kills - 1} more` : ""}! ${left} left.`;
      if (res.slide) return `Rockslide! ${res.kills > 1 ? res.kills + " soldiers" : def.soldiers[res.i].name} buried${res.fortHit ? " and the fort cracked" : ""}. ${left} left.`;
      if (res.splash) return `Splash! ${def.soldiers[res.i].name} got soaked and is out. ${left} left.`;
      if (res.fling) return `Rat-a-tat-tat! ${res.kills > 1 ? res.kills + " soldiers" : def.soldiers[res.i].name} down${res.fortHit ? " and the fort cracked" : ""}. ${left} left.`;
      return `${def.soldiers[res.i].name} is down! ${left} left.`;
    }
    case "fort": return def.fort.hp > 0 ? `Fort cracked. ${def.fort.hp} hit${def.fort.hp > 1 ? "s" : ""} left.` : "Fort destroyed!";
    case "scratch": return "Just a scratch. Arms and legs don't count.";
    case "off": return res.timeout ? "Time's up, soldier! Shot wasted." : "Off the paper. Shot wasted.";
    case "rock": return res.crop === "snowman" ? (res.head ? "Poof! Knocked a snowman's head clean off." : "Thud! Right into a snowman.") : res.crop === "tree" ? "Fwump! Snow dropped off a Christmas tree." : res.crop === "hay" ? "Thwump! Right into a hay bale." : res.crop === "pumpkin" ? "Splat! Pumpkin's done for." : res.mountain ? "Thud! That one hit a mountain." : "Ping! That one hit a boulder.";
    case "slide": return "Rockslide! ...but nobody was standing below the mountain.";
    case "present": return res.gift === "bonus" ? "Pop! There's an extra shot inside. Fire again!" : "Pop! Confetti everywhere. Merry Christmas!";
    case "turkey": return mistletoeOn() ? (players[who].cpu ? "The computer spooked a reindeer. Shot wasted." : vsCpu() ? "Jingle?! You lit up a reindeer's nose. Shot wasted." : `Jingle?! ${players[who].name} lit up a reindeer's nose. Shot wasted.`)
      : players[who].cpu ? "The computer roasted a turkey. Dinner's served." : vsCpu() ? "Gobble?! You roasted a turkey. Shot wasted." : `Gobble?! ${players[who].name} roasted a turkey. Shot wasted.`;
    default: return res.fart ? (res.fart.poop ? "Miss... *squelch* Someone just pooped their pants!" : "Miss... *pfffrt* Did someone just fart?") : (opts.near && res.near < NEAR) || res.whoosh ? "Miss... whoosh, close!" : "Miss.";
  }
}
// "Bonus turn for the brass" (More orders, off unless chosen): whoever takes out a namesake fires again.
const brassBonusOn = () => !!(opts.brassBonus && lastResult && lastResult.namesake);
// "Hit, fire again" (More orders, user 2026-11-13): taking out a soldier, with a dot or a machine-gun burst, earns
// another shot. Fort hits don't. opts.hitAgain is how many shots in a row one player may take (3), 99 for no limit, 0 off.
let inRow = 1; // shots the current shooter has taken in a row
const hitAgainOn = () => !!(opts.hitAgain && lastResult && lastResult.type === "soldier" && inRow < opts.hitAgain);
let presentExtra = false; // this shot is a present's extra shot: it never chains into another bonus (spec)
const bonusTurnOn = () => !presentExtra && (brassBonusOn() || hitAgainOn());
function next() {
  landPresents(); // the turn is over: a present still in the air has landed
  if (armyGone(players[1 - cur])) return gameOver(cur);
  if (presentBonusOn()) { presentExtra = true; lastResult = null; return onlineOn() ? onlineBeginTurn() : players[cur].cpu ? cpuTurn() : go("aim"); } // a present's extra shot: inRow stays
  const extraDone = presentExtra; presentExtra = false;
  if (!extraDone && bonusTurnOn()) { inRow++; lastResult = null; return onlineOn() ? onlineBeginTurn() : players[cur].cpu ? cpuTurn() : go("aim"); } // same shooter again: no hand-off
  const prev = cur; cur = 1 - cur; inRow = 1;
  if (onlineOn()) { onl.handoffs++; return onlineBeginTurn(); }
  if (tentOn()) return go("aim");
  if (vsCpu()) return players[cur].cpu ? cpuTurn() : go("aim");
  showCover(sidesOn() ? sideName(cur) : players[cur].name, `${sidesOn() ? players[cur].name + ", your turn" : "Your turn"}. ${players[prev].name}: divert your eyes, soldier!`, () => go("aim"));
}
function gameOver(winner, forfeit = false) {
  const pages = snapPages(); setTimeout(() => crumpleAway(pages), 0);
  phase = "over"; rematchFirst = 1 - winner; replay.winner = winner; stopTurkeys(); landPresents();
  if (opts.campaign === "drumstick" && !players[winner].cpu) speak(bagPick("drumstickWin"), 2600);
  if (opts.campaign === "mistletoe" && !players[winner].cpu && (LINES.mistletoeWin || []).length) speak(bagPick("mistletoeWin"), 2600);
  coachQ.length = 0; coach(winner === 0 ? "win" : "lose", 1600); // drop tips still waiting
  $("game").classList.add("hidden"); $("tent").classList.add("hidden"); $("over").classList.remove("hidden");
  $("overTitle").textContent = sidesOn() ? `${winnerName(winner)} win` + (forfeit ? " by forfeit!" : "!") // Operation Drumstick: Pilgrims win!
    : onlineOn() ? (winner === onl.seat ? "You win" : `${players[winner].name} wins`) + (forfeit ? " by forfeit!" : "!")
    : vsCpu() ? (winner ? "The computer wins!" : "You win!") : `${players[winner].name} wins!`; setTimeout(() => sound("victory"), 900);
  [0, 1].forEach(i => { const c = $("cap" + i); c.textContent = `${players[i].name} (${inkName(INK[i])})` + (sidesOn() ? ` · ${sideName(i)}` : ""); c.style.color = INK[i]; });
  $("replayView").classList.add("hidden"); $("videoNote").classList.add("hidden"); replayButtons(false);
  const why = forfeit && onlineOn() ? onl.forfeitWhy : null, foeName = onlineOn() ? players[onl.them].name : "";
  $("overWhy").textContent = why === "awol" ? `${foeName} went AWOL and left the battle.`
    : why === "lost" ? `${foeName} lost the connection and didn't come back in time.`
    : why === "me" ? "Your phone lost the connection and didn't get back in time." : "";
  $("overWhy").classList.toggle("hidden", !why);
  $("rematchBtn").textContent = onlineOn() ? "Back to the lobby" : "Rematch"; $("menuBtn").textContent = onlineOn() ? "Leave the battle" : "Change settings";
  if (onlineOn()) return onlineOver(winner, forfeit); // medals, the record and the Big Reveal wait for the other phone's army
  gameOverTail(winner);
}
// The rest of the end: medals, the service record (not for a forfeit), both pages and the numbers.
function gameOverTail(winner, record = true) {
  showMedals(); $("rivalNote").textContent = "";
  if (record) recordMatch(winner, awards());
  else { $("recordNote").textContent = "A battle won or lost by forfeit doesn't go on the service record."; $("careerNews").classList.add("hidden"); }
  [0, 1].forEach(i => {
    const c = $("ov" + i), dpr = window.devicePixelRatio || 1;
    c.width = W * dpr; c.height = H * dpr; const x = c.getContext("2d"); x.setTransform(dpr, 0, 0, dpr, 0, 0);
    drawHalf(x, i, {map: false});
  });
  const st = players.map(p => {
    const n = p.shots.length, h = p.shots.filter(s => s.res === "soldier" || s.res === "fort").length;
    return `${p.name}: ${h} of ${n} ${n === 1 ? "shot" : "shots"} hit (${n ? Math.round(100 * h / n) : 0}%)`;
  });
  const mins = ((Date.now() - startedAt) / 60000).toFixed(1);
  $("stats").textContent = `${st.join(" · ")} · ${MAPS[opts.map].name} · ${mins < 1 ? "under a minute" : Math.round(mins) + (Math.round(mins) === 1 ? " minute" : " minutes")}`; // plain words only: the settings are in More orders
  console.log("[paperwar] match", {opts, stats: st, minutes: +mins});
}

// ---------- computer opponent ----------
// Plays by the same rules as a person: it only knows what its own shots and ink bleed have shown it.
const vsCpu = () => !!(players && players[1].cpu);
const RANKS = {
  recruit:  {jitter: 24, ghosts: .5, hunt: false, fling: "random"},
  sergeant: {jitter: 10, ghosts: 1, hunt: true, fling: "pairs"},
  // The General (user, 2026-11-05: "pretty hard, will take very precise strategy to win"). Still fair: it only knows
  // what a person in its seat would. It aims tightly, follows up close calls and nervous farts, probes behind cover
  // (ink can't bleed through stone), and hides its own army behind cover, spread so one burst can't line them up.
  general:  {jitter: 2, ghosts: 1, hunt: true, fling: "lines", smart: true},
};
const wobble = () => (Math.random() + Math.random() + Math.random() - 1.5) * 1.15; // a rough bell curve, about -1.7 to 1.7
const clone = o => JSON.parse(JSON.stringify(o));
// A random legal spot, spread out from its other units.
function cpuSpot(p, isFort) {
  let best, bestD = -1;
  for (let k = 0; k < 40; k++) {
    const c = legalPos(20 + Math.random() * (W - 40), 40 + Math.random() * (H - 70), isFort, p);
    const d = Math.min(Infinity, ...p.soldiers.map(u => Math.hypot(u.x - c.x, u.y - c.y)), p.fort ? Math.hypot(p.fort.x - c.x, p.fort.y - c.y) : Infinity);
    if (d > 70) return c;
    if (d > bestD) { best = c; bestD = d; }
  }
  return best;
}
const cpuSoldier = p => ({...cpuSpot(p, false), alive: true, pose: p.soldiers.length % 2, seed: Math.floor(Math.random() * 99999), name: soldierName(p), ...namesakeFor(p)});
function cpuSetup(p) {
  p.soldiers = []; p.fort = null;
  if ((RANKS[opts.level] || {}).smart) return generalSetup(p);
  for (let i = 0; i < MAX_UNITS; i++) p.soldiers.push(cpuSoldier(p));
  if (opts.fort) p.fort = {...cpuSpot(p, true), hp: 3};
}
// The General hides like a veteran: behind stone where ink can't find them, far apart, never three in a line.
function generalSetup(p) {
  const T = p.terrain || [], s = sc();
  const cover = c => { // how many directions stone shields this spot from ink (a few probes around it)
    let n = 0; for (let k = 0; k < 8; k++) { const a = k * .785, x = c.x + Math.cos(a) * 55, y = c.y + 20 * s + Math.sin(a) * 55;
      if (sightBlocked(T, x, y, c.x, c.y + 20 * s)) n++; } return n; };
  const lined = (pts, c) => pts.some((a, i) => pts.some((b, j) => j > i && segDist(c.x, c.y, [a.x, a.y, b.x, b.y]) < 14 * s));
  const place = (isFort, minGap) => {
    let best = null, bestScore = -Infinity;
    for (let k = 0; k < 120; k++) {
      const c = legalPos(20 + Math.random() * (W - 40), 40 + Math.random() * (H - 70), isFort, p);
      const others = [...p.soldiers, ...(p.fort ? [p.fort] : [])];
      const gap = Math.min(Infinity, ...others.map(u => Math.hypot(u.x - c.x, u.y - c.y)));
      if (gap < minGap) continue;
      const edge = Math.min(c.x, W - c.x, c.y, H - c.y); // corners and edges are where search shots reach least
      const score = cover(c) * 3 + Math.min(gap, 200) / 30 + (edge < 45 ? 2.5 : 0) - (lined(p.soldiers, c) ? 6 : 0) + Math.random();
      if (score > bestScore) { best = c; bestScore = score; }
    }
    return best || cpuSpot(p, isFort);
  };
  for (let i = 0; i < MAX_UNITS; i++) p.soldiers.push({...place(false, 90 * s), alive: true, pose: i % 2, seed: Math.floor(Math.random() * 99999), name: soldierName(p), ...namesakeFor(p)});
  if (opts.fort) p.fort = {...place(true, 50 * s), hp: 3};
}
// Where to put a dot on its own half to hit the middle of an enemy soldier (shots land mirrored).
const torsoAim = u => ({x: W - u.x, y: u.y + 20 * sc()});
// Somewhere far from its earlier shots, so it sweeps the page instead of guessing.
function huntSpot(me, smart = false) {
  let best, bestD = -1;
  const shots = me.shots.filter(s => s.res !== "off");
  for (let k = 0; k < (smart ? 80 : 30); k++) {
    const c = {x: 15 + Math.random() * (W - 30), y: 20 + Math.random() * (H - 50)}, f = terrainAt(me.terrain, c.x, c.y);
    if (f?.kind === "rock" || (smart && (solid(f) || f?.kind === "lake"))) continue; // nobody stands on stone or in a lake
    // a shot's ink can't reach past stone, so a spot behind cover counts as unexplored (the General looks there)
    const d = Math.min(Infinity, ...shots.map(s => Math.hypot(s.x - c.x, s.y - c.y) * (smart && sightBlocked(me.terrain, s.x, s.y, c.x, c.y) ? 2.2 : 1)));
    if (d > bestD) { best = c; bestD = d; }
  }
  return best;
}
// The General follows up a close call: a ring around the shot that heard "whoosh" or a fart, away from its other shots.
function closeCallSpot(me) {
  const shots = me.shots.filter(s => s.res !== "off"), recent = [...shots].reverse().slice(0, 6).find(s => s.close &&
    shots.filter(o => o !== s && Math.hypot(o.x - s.x, o.y - s.y) < NEAR * 2.2).length < 3);
  if (!recent) return null;
  let best = null, bestD = -1;
  for (let k = 0; k < 24; k++) {
    const a = k / 24 * 6.283, r = NEAR * (.9 + Math.random() * .7), c = {x: clamp(recent.x + Math.cos(a) * r, 4, W - 4), y: clamp(recent.y + Math.sin(a) * r, 4, H - 4)};
    if (solid(terrainAt(me.terrain, c.x, c.y))) continue;
    const d = Math.min(Infinity, ...shots.map(o => Math.hypot(o.x - c.x, o.y - c.y)));
    if (d > bestD) { best = c; bestD = d; }
  }
  return best;
}
// A machine-gun burst from one of its soldiers, aimed through a known target to the edge of the paper.
function cpuFling(me, targets, rank, foeLeft) {
  const launchers = me.soldiers.filter(u => u.alive).map(u => ({x: u.x, y: u.y + 20 * sc()}));
  if (!launchers.length) return null;
  let pool = targets;
  if (rank.fling === "random") {
    if (Math.random() > .12) return null;
    if (!pool.length) pool = [{x: 20 + Math.random() * (W - 40), y: 20 + Math.random() * (H - 40)}];
  } else if (pool.length < 2 && !(pool.length && foeLeft <= 2 && Math.random() < .5)) return null;
  // Score each burst: how many known targets its line (stopped by rocks) passes through.
  const plans = [];
  for (const S of launchers) for (const T of pool) {
    if (Math.hypot(T.x - S.x, T.y - S.y) < 20) continue;
    const path = gunPath(S.x, S.y, T.x - S.x, T.y - S.y, me.terrain);
    const onLine = o => path.some((pt, i) => i && segDist(o.x, o.y, [...path[i - 1], ...pt]) < 10);
    const score = pool.filter(onLine).length;
    if (score) plans.push({path, score});
  }
  if (!plans.length) return null;
  plans.sort((a, b) => b.score - a.score);
  const plan = rank.fling === "lines" ? plans[0] : plans[Math.floor(Math.random() * plans.length)];
  if (rank.fling === "lines" && plan.score < 2 && foeLeft > 2) return null;
  const [x, y] = plan.path[plan.path.length - 1];
  return {x, y, path: plan.path, fling: true};
}
// The General's search burst: when it knows nothing, it sweeps a machine-gun line through the widest stretch of the
// page its shots haven't explored yet (a burst hits everything it crosses, seen or not).
function sweepFling(me) {
  const shots = me.shots.filter(s => s.res !== "off");
  if (shots.length < 3) return null;
  const bleed = opts.reveal || 60, launchers = me.soldiers.filter(u => u.alive).map(u => ({x: u.x, y: u.y + 20 * sc()}));
  let best = null;
  for (const S of launchers) for (let k = 0; k < 24; k++) {
    const a = k / 24 * 6.283, path = gunPath(S.x, S.y, Math.cos(a) * 100, Math.sin(a) * 100, me.terrain);
    let score = 0;
    for (let i = 3; i < path.length; i += 3) { const [x, y] = path[i]; // unexplored length, ignoring the stretch next to its own soldier
      const d = Math.min(Infinity, ...shots.map(o => Math.hypot(o.x - x, o.y - y))); if (d > bleed * .9) score += Math.min(d, bleed * 2); }
    if (!best || score > best.score) best = {path, score};
  }
  if (!best || best.score < bleed * 8) return null; // not worth a burst
  const [x, y] = best.path[best.path.length - 1];
  return {x, y, path: best.path, fling: true};
}
function cpuAim(me, foe) {
  const rank = RANKS[opts.level] || RANKS.sergeant;
  const targets = [...me.known].map(i => foe.soldiers[i]).filter(u => u.alive).map(torsoAim);
  const fortT = me.fortKnown && foe.fort && foe.fort.hp > 0 ? {x: W - foe.fort.x, y: foe.fort.y + 15 * sc()} : null;
  const fl = me.flingsLeft > 0 && !opts.bootcamp && (cpuFling(me, targets, rank, foe.soldiers.filter(u => u.alive).length)
    || (rank.smart && !targets.length && sweepFling(me)));
  if (fl) return fl;
  let t = Math.random() < rank.ghosts && (targets[Math.floor(Math.random() * targets.length)] || fortT);
  if (t) t = {x: t.x + wobble() * rank.jitter, y: t.y + wobble() * rank.jitter};
  else t = (rank.smart && closeCallSpot(me)) || (rank.hunt ? huntSpot(me, rank.smart) : {x: 20 + Math.random() * (W - 40), y: 20 + Math.random() * (H - 40)});
  t = {x: clamp(t.x, 2, W - 2), y: clamp(t.y, 2, H - 2)};
  if (solid(terrainAt(me.terrain, t.x, t.y)) && rank.hunt) return huntSpot(me, rank.smart); // it can see the rocks and mountains too
  return t;
}
function cpuTurn() {
  const me = players[1]; cur = 1; pending = null; me.tauntOut = null;
  startPresentForTurn(players[0].shots.length + players[1].shots.length + 1); // (it waits for your turn)
  if (Math.random() < .3) taunt(me, true); // sometimes it trash-talks first
  phase = "cpu"; render(); updateUI();
  if (me.reinforce > 0) { speak(bagPick("reinforce"), 100, "event"); sound("plane"); } // you hear its plane; the drop stays hidden
  while (me.reinforce > 0) { // its reinforcements go somewhere random
    me.soldiers.push(cpuSoldier(me)); me.reinforce--;
    replay.events.push({who: 1, reinforce: clone(me.soldiers[me.soldiers.length - 1])});
  }
  setTimeout(() => {
    if (phase !== "cpu") return;
    pending = cpuAim(me, players[0]); phase = "aim"; fire();
  }, 900 + Math.random() * 900);
}
// What you're told after the computer fires, from your side of the paper.
function cpuShotText(res) {
  const me = players[0], left = me.soldiers.filter(u => u.alive).length;
  let t;
  switch (res.type) {
    case "rock": t = res.crop === "hay" ? "The computer's shot thumped into a hay bale." : res.crop === "pumpkin" ? "The computer splattered a pumpkin." : res.mountain ? "The computer's shot thudded into a mountain." : "The computer's shot pinged off a boulder."; break;
    case "turkey": t = mistletoeOn() ? "The computer spooked a reindeer. Shot wasted." : "The computer roasted a turkey. Dinner's served."; break;
    case "slide": t = "The computer started a rockslide, but nobody was below it."; break;
    case "soldier": t = res.namesake ? `The computer took out ${res.namesakeName} himself${res.kills > 1 ? ` and ${res.kills - 1} more` : ""}! ${left} left.` : res.slide ? `Rockslide! The computer buried ${res.kills > 1 ? res.kills + " of your soldiers" : me.soldiers[res.i].name}. ${left} left.`
      : res.splash ? `Splash! The computer soaked ${me.soldiers[res.i].name}. ${left} left.` : (res.fling ? `Rat-a-tat-tat! The computer's machine gun got ${res.kills > 1 ? res.kills + " of your soldiers" : me.soldiers[res.i].name} down.` : `The computer got ${me.soldiers[res.i].name}!`) + ` ${left} left.`; break;
    case "fort": t = me.fort.hp > 0 ? `The computer cracked your fort. ${me.fort.hp} left.` : "The computer destroyed your fort!"; break;
    case "scratch": t = `The computer scratched ${res.i != null ? me.soldiers[res.i].name : "one of your soldiers"}. Arms and legs don't count.`; break;
    case "off": t = "The computer's shot went off the paper!"; break;
    default: t = res.fart ? (res.fart.poop ? `The computer missed... *squelch* ${me.soldiers[res.i].name} pooped their pants.` : `The computer missed... *pfffrt* ${me.soldiers[res.i].name} got nervous.`) : opts.near && res.near < NEAR ? "The computer missed. Whoosh, close!" : "The computer missed.";
  }
  if (res.spotted) t += " It spotted some of your army.";
  if (res.reinforced) t += ` That's ${opts.reinforce} misses in a row: you get reinforcements!`;
  return t;
}

// ---------- replay ----------
// Every match is logged (both armies and each shot), so it can be watched back with both halves side by side
// and saved as a video, sound and voices included, to share for laughs.
let replay = {names: [], armies: null, events: [], winner: null}, replayRun = 0;
const RP_TOP = 66, RP_GAP = 24;
let RP_W = W * 2 + RP_GAP, RP_H = H + RP_TOP + 12;
// Portrait screens (phones) get a one-page replay that cuts between the two sides; wide screens see both side by side.
let rpSingle = false, rpFocus = 0, rpCut = {at: 0};
function replayLayout() {
  rpSingle = innerHeight > innerWidth;
  RP_W = rpSingle ? W + 24 : W * 2 + RP_GAP; RP_H = H + RP_TOP + 12; rpFocus = 0;
  const rp = $("rp"), room = innerHeight - 130 - safeExtra(), k = Math.min((innerWidth - 20) / RP_W, room / RP_H);
  rp.style.width = RP_W * k + "px"; rp.style.height = RP_H * k + "px";
}
const halfX = i => rpSingle ? 12 : i * (W + RP_GAP);
function fitText(c, text, x, y, size, color, font, maxW) { // a caption that shrinks to fit the width
  c.save(); c.fillStyle = color; c.textAlign = "center";
  do { c.font = `${font === "Caveat" ? "700 " : ""}${size}px "${font}"`; } while (c.measureText(text).width > maxW && --size > 12);
  c.fillText(text, x, y); c.restore();
}
const sleep = ms => new Promise(r => setTimeout(r, ms));
function replayText(ev, def, N) {
  const {res} = ev, a = N[ev.who], more = res.reinforced ? ` Too many misses: reinforcements for ${N[1 - ev.who]}!` : "";
  switch (res.type) {
    case "rock": return res.crop === "snowman" ? (res.head ? "Poof! A snowman loses his head." : "Thud! A snowman takes the hit.") : res.crop === "tree" ? "Fwump! A Christmas tree takes the hit." : res.crop === "hay" ? "Thwump! A hay bale takes the hit." : res.crop === "pumpkin" ? "Splat! A pumpkin takes the hit." : res.mountain ? "Thud! A mountain takes the hit." : "Ping! A boulder takes the hit.";
    case "turkey": return `Gobble?! ${a} roasts a turkey.${more}`;
    case "slide": return `${a} starts a rockslide... nobody's home.`;
    case "soldier": return res.slide ? `${a} starts a rockslide: ${res.kills > 1 ? res.kills + " soldiers" : def.soldiers[res.i].name} buried!`
      : res.splash ? `Splash! ${a} soaks ${def.soldiers[res.i].name}!` : res.fling ? `${a}'s machine gun takes out ${res.kills > 1 ? res.kills + " soldiers" : def.soldiers[res.i].name}!` : `${a} hits ${def.soldiers[res.i].name}!`;
    case "fort": return `${a} ${def.fort && def.fort.hp > 0 ? "cracks" : "destroys"} the fort!`;
    case "scratch": return "Just a scratch!" + more;
    default: return (res.fart ? `Miss... ${res.fart.poop ? "*squelch*" : "*pfffrt*"} (${def.soldiers[res.i].name})` : res.near < NEAR ? "Whoosh, so close!" : "Miss.") + more;
  }
}
function drawReplay(c, st, fx, fxSparks) {
  c.setTransform(2, 0, 0, 2, 0, 0);
  c.fillStyle = "#1b1b1b"; c.fillRect(0, 0, RP_W, RP_H);
  label(c, "PAPER WARS · REPLAY", RP_W / 2, 22, 14, "#aaa395");
  fitText(c, fx.caption || "", RP_W / 2, 52, 28, "#fbf8ef", "Caveat", RP_W - 16);
  const f = fx.cam ? fx.cam.def : fx.land ? fx.land.def : fx.aim ? fx.aim.who : fx.say ? fx.say.half : fx.focus;
  if (f != null && f !== rpFocus) { rpFocus = f; rpCut = {at: performance.now(), dir: f ? 1 : -1}; }
  [0, 1].forEach(i => {
    const p = st[i];
    if (rpSingle && i !== rpFocus) return;
    c.save(); c.translate(halfX(i), RP_TOP);
    if (rpSingle) { const e = Math.min(1, (performance.now() - rpCut.at) / 260); c.translate((1 - e) * 40 * (rpCut.dir || 1), 0); c.globalAlpha = .25 + .75 * e; } // a quick slide as the camera cuts
    c.beginPath(); c.roundRect(0, 0, W, H, 14); c.clip();
    if (fx.cam && fx.cam.def === i) { // kill cam: ease in on the final blow
      c.fillStyle = "#fbf8ef"; c.fillRect(0, 0, W, H); // paper under the zoom, so no edge shows
      const e = Math.min(1, (performance.now() - fx.cam.at) / 900), k = 1 + 1.4 * e; // ease the hit toward the middle as it zooms
      c.translate(fx.cam.x + (W / 2 - fx.cam.x) * e, fx.cam.y + (H / 2 - fx.cam.y) * e); c.scale(k, k); c.translate(-fx.cam.x, -fx.cam.y);
    }
    paper(c); holidayPage(c); drawTerrain(c, replay.terrain && replay.terrain[i], new Set((st.heads || [[], []])[i]));
    if (snowingOn()) drawSnow(c, opts.snowSeed, performance.now());
    (st.roasts || []).forEach(q => { const r = onPage(i, q); drawRoast(c, r.x, r.y); });
    (st.gifts || []).forEach(g => { const r = onPage(i, g); drawPoppedPresent(c, r.x, r.y, g.gift); });
    if (p.fort) drawFort(c, p.fort, INK[i]);
    p.soldiers.forEach(u => drawSoldier(c, u, INK[i], 1, i));
    p.incoming.forEach((b, k) => { if (b.path) strokePath(c, b.path, INK[1 - i], .85); blot(c, b.x, b.y, INK[1 - i], k * 31 + 5); });
    label(c, replay.names[i], W / 2, H - 12, 20, INK[i]);
    const ring = (x, y) => { c.save(); c.strokeStyle = RED; c.setLineDash([4, 4]); c.lineWidth = 2; c.beginPath(); c.arc(x, y, 16, 0, 7); c.stroke(); c.restore(); };
    if (fx.aim && fx.aim.who === i && !fx.aim.shot.off) { // the shooter's dot (or skid) on their own half
      if (fx.aim.shot.path) strokePath(c, fx.aim.shot.path, INK[i], .9);
      blot(c, fx.aim.shot.x, fx.aim.shot.y, INK[i], 3); ring(fx.aim.shot.x, fx.aim.shot.y);
    }
    if (fx.say && fx.say.half === i && p.soldiers[fx.say.idx]) bubble(c, fx.say.text, p.soldiers[fx.say.idx].x, p.soldiers[fx.say.idx].y, INK[i]);
    if (fx.land && fx.land.def === i) { // where it came through the fold
      const L = fx.land, hit = L.res === "soldier" || L.res === "fort";
      ring(L.x, L.y);
      if (L.talk && L.who != null && p.soldiers[L.who]) bubble(c, L.talk.text, p.soldiers[L.who].x, p.soldiers[L.who].y, INK[i]);
      label(c, resLabel(L.res), clamp(L.x, 50, W - 50), clamp(L.y + 40, 40, H - 30), hit ? 40 : 30, hit ? RED : "#6d6a62", "Caveat");
    }
    if (fx.medic && fx.medic.def === i && p.soldiers[fx.medic.i]) bubble(c, fx.medic.text, p.soldiers[fx.medic.i].x, p.soldiers[fx.medic.i].y, INK[i]);
    if (fx.cam && fx.cam.def === i) drawSparks(c, fx.cam.sparks); // slow-motion sparks ride the zoom
    c.restore();
  });
  drawSparks(c, fxSparks);
  if (fx.medals) drawMedalBoard(c, fx.medals, fx.at);
}
async function playReplay(highlights = false) {
  if (!replay.armies) return;
  const run = ++replayRun, rp = $("rp"), c = rp.getContext("2d"), N = replay.names, fxSparks = [];
  replayLayout(); rp.width = RP_W * 2; rp.height = RP_H * 2;
  const st = replay.armies.map(a => ({...clone(a), incoming: []}));
  let fx = {caption: `${N[0]} vs ${N[1]}${highlights ? " · highlights" : ""}`};
  const keep = highlights ? pickHighlights() : new Set(replay.events), lastShot = [...replay.events].reverse().find(e => e.shot);
  const live = () => run === replayRun;
  rpDrawNow = () => live() && drawReplay(c, st, fx, fxSparks); // the video maker draws frames itself
  const loop = () => { if (!live()) return; drawReplay(c, st, fx, fxSparks); requestAnimationFrame(loop); };
  loop();
  sound("drum"); await sleep(highlights ? 1300 : 1800);
  for (const ev of replay.events) {
    if (!live()) return;
    if (!keep.has(ev)) { applyEvent(st, ev); continue; } // highlights skip the dull bits but keep the battlefield right
    if (ev.taunt) {
      fx = {caption: `${N[ev.who]}: "${ev.taunt}"`, say: {half: ev.who, idx: ev.idx, text: ev.taunt}};
      const len = await speak(ev.taunt, 100); await sleep(Math.max(1800, len * 1000 + 500)); continue;
    }
    if (ev.reinforce) {
      st[ev.who].soldiers.push(clone(ev.reinforce)); fx = {caption: `Reinforcements for ${N[ev.who]}!`, focus: ev.who}; sound("click");
      await sleep(1000); continue;
    }
    const {who, shot, res} = ev, def = st[1 - who];
    fx = {caption: `${N[who]} ${shot.fling ? "opens fire with the machine gun!" : "fires..."}`, aim: {who, shot}}; sound(shot.fling ? "gun" : "thump");
    await sleep(shot.fling ? 1000 : 650);
    if (!live()) return;
    if (shot.off) { fx = {caption: shot.timeout ? `${N[who]} ran out of time!` : `${N[who]}'s shot went off the paper!`}; sound("miss"); await sleep(1000); continue; }
    const t = mirror(shot.x, shot.y), cam = ev === lastShot;
    applyEvent(st, ev);
    const talk = res.death || res.fart || res.ouch, k = sparkFor(res.type, res.wet);
    const v = shot.fling && res.i != null && def.soldiers[res.i], L = v ? {x: v.x, y: v.y + 20 * sc()} : t; // a fling lands its HIT! on the soldier
    fx = {caption: (cam ? "KILL CAM! " : "") + replayText(ev, def, N), land: {def: 1 - who, x: L.x, y: L.y, res: res.type, talk, who: res.i},
          cam: cam ? {def: 1 - who, x: L.x, y: L.y, at: performance.now(), sparks: []} : null};
    if (k && cam) burst(fx.cam.sparks, k, L.x, L.y, INK[1 - who], 0, 0, 3);
    else if (k) burst(fxSparks, k, L.x, L.y, INK[1 - who], halfX(1 - who), RP_TOP);
    terrainSound(res);
    if (res.death && res.death.bugle) setTimeout(() => live() && sound(res.death.taps ? "taps" : "lament"), 700);
    if (res.fart) { setTimeout(() => live() && sound(res.fart.poop ? "squelch" : "fart"), 450); speak(res.fart.text, 1150); }
    if (res.ouch) speak(res.ouch.text, 700);
    if (res.death && !res.death.bugle) speak(res.death.text, 900);
    if (res.medic) { speak(res.medic.text, 2300); setTimeout(() => live() && (fx.medic = {...res.medic, def: 1 - who}), 2250); }
    await sleep((res.medic ? 1200 : 0) + (cam ? 3600 : talk ? 3000 : res.type === "miss" || res.type === "scratch" ? 1000 : 1600));
  }
  if (!live()) return;
  fx = {caption: sidesOn() ? `${winnerName(replay.winner)} win!` : replay.names[replay.winner] === "Computer" ? "The computer wins!" : `${N[replay.winner]} wins!`}; sound("victory");
  await sleep(2600);
  if (!live()) return;
  const medals = awards();
  medals.forEach(m => trophyImage(m.title, INK[m.who])); // load the trophy pictures before the board shows
  if (medals.length) { fx = {caption: "Medal ceremony", medals, at: performance.now()}; sound("drum"); await sleep(1200 + medals.length * 900); }
  return live();
}
// ---------- replay videos (user, 2026-11-05: "just save, don't make me sit through the battle... save where I want") ----------
// The video is made without playing it: the replay runs on a pretend clock, each frame is drawn and encoded (WebCodecs),
// and its sound is mixed offline, so a minute of battle takes a few seconds. Then the player picks where it goes:
// in the app, the iOS share sheet (Save Video, Save to Files, Messages...); in a browser, a save dialog or the share sheet.
// Browsers without WebCodecs fall back to recording it in real time.
let rpDrawNow = null, videoReady = null;
const VIDEO_FPS = 30;
const macrotask = () => new Promise(r => { const ch = new MessageChannel(); ch.port1.onmessage = () => r(); ch.port2.postMessage(0); });
// Runs the replay on a pretend clock: setTimeout, performance.now and requestAnimationFrame all follow it while it plays.
// onFrame(ms) is called for every video frame in order; without it the run only measures how long the replay is.
async function replayOnClock(highlights, onFrame) {
  const real = {now: performance.now, st: window.setTimeout, ct: window.clearTimeout, raf: window.requestAnimationFrame};
  const timers = new Map(); let T = 0, seq = 0, frame = 0, done = false, ok = false, failed = null;
  performance.now = () => T;
  window.setTimeout = (fn, ms = 0, ...a) => { const id = 2e9 + ++seq; timers.set(id, {at: T + Math.max(0, +ms || 0), fn, a, id}); return id; };
  window.clearTimeout = id => { if (!timers.delete(id)) real.ct.call(window, id); };
  window.requestAnimationFrame = () => 0;
  const framesUpTo = async ms => { if (onFrame) for (; frame * 1000 / VIDEO_FPS <= ms; frame++) { T = frame * 1000 / VIDEO_FPS; await onFrame(T); } };
  try {
    playReplay(highlights).then(r => { ok = r !== false; done = true; }, e => { failed = e; done = true; });
    for (let idle = 0; !done;) {
      await macrotask(); // let the replay take its next step
      if (!timers.size) { if (++idle > 3000) throw new Error("replay stalled"); continue; } // waiting on real work, like a voice line loading
      idle = 0;
      const next = [...timers.values()].sort((a, b) => a.at - b.at || a.id - b.id)[0];
      await framesUpTo(next.at);
      T = next.at; timers.delete(next.id);
      try { typeof next.fn === "function" && next.fn(...next.a); } catch (e) { console.warn(e); }
    }
    if (failed) throw failed;
    await framesUpTo(T + 700); // hold the medal board a moment
    return {ok, ms: T + 700};
  } finally {
    Object.assign(window, {setTimeout: real.st, clearTimeout: real.ct, requestAnimationFrame: real.raf}); performance.now = real.now;
  }
}
// Swaps the game's sound onto an offline mixer for the length of fn, so every effect and voice lands on the video's clock.
async function withOfflineSound(seconds, clock, fn) {
  const saved = {ac, bus, sfxBus, talking};
  const off = new OfflineAudioContext(2, Math.max(1, Math.ceil(48000 * seconds)), 48000);
  Object.defineProperty(off, "currentTime", {get: () => clock() / 1000});
  off.resume = () => Promise.resolve();
  ac = off; bus = sfxBus = talking = null;
  try { await fn(); } finally { ({ac, bus, sfxBus, talking} = saved); }
  return off;
}
async function pickCodecs(width, height) {
  if (!window.VideoEncoder || !window.AudioEncoder || !window.OfflineAudioContext || !window.Mp4Muxer) return null;
  let video = null, audio = null;
  for (const codec of ["avc1.640034", "avc1.4d0034", "avc1.42e034", "avc1.640028"]) {
    const cfg = {codec, width, height, bitrate: 5e6, framerate: VIDEO_FPS, avc: {format: "avc"}};
    try { if ((await VideoEncoder.isConfigSupported(cfg)).supported) { video = cfg; break; } } catch (e) {}
  }
  for (const [codec, mux] of [["mp4a.40.2", "aac"], ["opus", "opus"]]) {
    const cfg = {codec, sampleRate: 48000, numberOfChannels: 2, bitrate: 160000};
    try { if ((await AudioEncoder.isConfigSupported(cfg)).supported) { audio = {cfg, mux}; break; } } catch (e) {}
  }
  return video && audio ? {video, audio} : null;
}
async function makeReplayVideo(highlights, progress) {
  replayLayout(); const width = RP_W * 2, height = RP_H * 2, codecs = await pickCodecs(width, height);
  if (!codecs) return null;
  ac = ac || new (window.AudioContext || window.webkitAudioContext)(); await loadSfx();
  awards().forEach(m => trophyImage(m.title, INK[m.who])); // the medal pictures load before the board is drawn
  // 1. a quick dry run to learn how long the video is (and load any voice lines it needs)
  let frames = 0, length = 0; const clock = () => performance.now();
  await withOfflineSound(1, clock, async () => { length = (await replayOnClock(highlights)).ms; });
  // 2. the real run: draw and encode every frame, mixing the sound alongside
  const target = new Mp4Muxer.ArrayBufferTarget();
  const muxer = new Mp4Muxer.Muxer({target, fastStart: "in-memory", firstTimestampBehavior: "offset",
    video: {codec: "avc", width, height, frameRate: VIDEO_FPS},
    audio: {codec: codecs.audio.mux, numberOfChannels: 2, sampleRate: 48000}});
  let broken = null;
  const venc = new VideoEncoder({output: (chunk, meta) => muxer.addVideoChunk(chunk, meta), error: e => broken = e});
  venc.configure(codecs.video);
  const total = Math.ceil(length / 1000 * VIDEO_FPS) + 1, rp = $("rp");
  let result = null;
  const off = await withOfflineSound(length / 1000 + 1, clock, async () => {
    result = await replayOnClock(highlights, async ms => {
      if (broken) throw broken;
      rpDrawNow && rpDrawNow();
      const vf = new VideoFrame(rp, {timestamp: Math.round(ms * 1000), duration: Math.round(1e6 / VIDEO_FPS)});
      venc.encode(vf, {keyFrame: frames % (VIDEO_FPS * 2) === 0}); vf.close(); frames++;
      while (venc.encodeQueueSize > 4) await macrotask();
      if (frames % 10 === 0) { progress(Math.min(.95, frames / total)); await macrotask(); }
    });
  });
  await venc.flush(); venc.close();
  if (broken) throw broken;
  if (!result.ok) return false;
  // the sound: mix it offline, then encode it in short slices
  const mixed = await off.startRendering(), aenc = new AudioEncoder({output: (chunk, meta) => muxer.addAudioChunk(chunk, meta), error: e => broken = e});
  aenc.configure(codecs.audio.cfg);
  const L = mixed.getChannelData(0), R = mixed.getChannelData(1), SLICE = 4800, end = Math.min(mixed.length, Math.ceil(48000 * result.ms / 1000));
  for (let at = 0; at < end; at += SLICE) {
    const n = Math.min(SLICE, end - at), data = new Float32Array(n * 2);
    data.set(L.subarray(at, at + n), 0); data.set(R.subarray(at, at + n), n);
    const ad = new AudioData({format: "f32-planar", sampleRate: 48000, numberOfFrames: n, numberOfChannels: 2, timestamp: Math.round(at / 48 * 1000), data});
    aenc.encode(ad); ad.close();
    while (aenc.encodeQueueSize > 8) await macrotask();
  }
  await aenc.flush(); aenc.close();
  if (broken) throw broken;
  muxer.finalize(); progress(1);
  return new File([target.buffer], `paper-wars-${highlights ? "highlights" : "replay"}.mp4`, {type: "video/mp4"});
}
// Hands the finished video to the player: the app's share sheet, a save dialog, the browser's share sheet, or a download.
// Returns false when it needs a fresh tap first (browsers only open those sheets right after one).
async function offerVideo(file) {
  const note = $("videoNote"), mb = `${(file.size / 1048576).toFixed(1)} MB`;
  const nativeVideo = window.paperWarsNative && window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.paperWars;
  if (nativeVideo) {
    const bytes = new Uint8Array(await file.arrayBuffer()); let bin = "";
    for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
    window.paperWarsVideo = {done: saved => { note.textContent = saved ? `Video saved (${mb}).` : `Video ready (${mb}). Tap Save video to choose where it goes.`; }};
    nativeVideo.postMessage({video: btoa(bin), name: file.name});
    note.textContent = `Video ready (${mb}). Choose where to save it.`; return true;
  }
  try {
    if (window.showSaveFilePicker) { // desktop Chrome and Edge: pick the folder and the name
      const h = await showSaveFilePicker({suggestedName: file.name, types: [{description: "MP4 video", accept: {"video/mp4": [".mp4"]}}]});
      const w = await h.createWritable(); await w.write(file); await w.close();
      note.textContent = `Video saved (${mb}).`; return true;
    }
    if (navigator.canShare && navigator.canShare({files: [file]})) { // phones: Save Video, Save to Files, Messages...
      await navigator.share({files: [file], title: "Paper Wars replay", text: "Watch this battle 😂"});
      note.textContent = `Video saved (${mb}).`; return true;
    }
  } catch (e) {
    if (e.name === "AbortError") { note.textContent = `Video ready (${mb}). Tap Save video to choose where it goes.`; return true; }
    if (e.name === "NotAllowedError" || e.name === "SecurityError") return false; // needs a fresh tap
  }
  const a = document.createElement("a"); a.href = URL.createObjectURL(file); a.download = file.name; a.click();
  note.textContent = `Video saved to your downloads (${mb}).`; return true;
}
async function saveReplayVideo(highlights = false) {
  const note = $("videoNote"); note.classList.remove("hidden");
  if (videoReady && videoReady.highlights === highlights) { await offerVideo(videoReady.file); return; } // already made: just save it again
  replayButtons(true);
  note.textContent = "Making your video...";
  let file = null;
  try { file = await makeReplayVideo(highlights, p => note.textContent = `Making your video... ${Math.round(p * 100)}%`); }
  catch (e) { console.warn("fast video failed, recording in real time instead", e); file = null; ++replayRun; }
  finally { replayButtons(false); }
  if (file === false) { note.textContent = "Video stopped."; return; }
  if (!file) return recordReplayVideo(highlights);
  videoReady = {file, highlights};
  if (!(await offerVideo(file))) note.textContent = `Video ready (${(file.size / 1048576).toFixed(1)} MB). Tap Save video to choose where it goes.`;
}
// The old way, for browsers without WebCodecs: records the replay canvas and its sound while it plays.
async function recordReplayVideo(highlights = false) {
  const note = $("videoNote"), rp = $("rp");
  if (!window.MediaRecorder || !rp.captureStream) { note.textContent = "This browser can't record video. Try Chrome or Safari."; note.classList.remove("hidden"); return; }
  ac = ac || new (window.AudioContext || window.webkitAudioContext)(); await loadSfx(); ac.state === "suspended" && ac.resume();
  replayLayout(); rp.width = RP_W * 2; rp.height = RP_H * 2;
  const stream = rp.captureStream(30), tap = ac.createMediaStreamDestination();
  out().connect(tap); tap.stream.getAudioTracks().forEach(t => stream.addTrack(t));
  const type = ["video/mp4;codecs=avc1,mp4a.40.2", "video/mp4", "video/webm;codecs=vp9,opus", "video/webm"].find(t => MediaRecorder.isTypeSupported(t));
  const rec = new MediaRecorder(stream, type ? {mimeType: type} : undefined), chunks = [];
  rec.ondataavailable = e => e.data.size && chunks.push(e.data);
  const stopped = new Promise(r => rec.onstop = r);
  replayButtons(true);
  note.textContent = highlights ? "Recording the highlights (about half a minute)..." : "Recording the replay (it plays in real time)..."; note.classList.remove("hidden");
  rec.start(500);
  const finished = await playReplay(highlights);
  rec.stop(); await stopped; out().disconnect(tap);
  replayButtons(false);
  if (!finished) { note.textContent = "Recording stopped."; return; }
  const mime = rec.mimeType || type || "video/webm", ext = mime.includes("mp4") ? "mp4" : "webm";
  const file = new File([new Blob(chunks, {type: mime})], `paper-wars-${highlights ? "highlights" : "replay"}.${ext}`, {type: mime});
  videoReady = {file, highlights};
  if (!(await offerVideo(file))) note.textContent = `Video ready (${(file.size / 1048576).toFixed(1)} MB). Tap Save video to choose where it goes.`;
}

// ---------- soldier names ----------
// Every soldier gets a silly name, unique across both armies. It shows under them, in hit messages, replays and medals.
const SOLDIER_NAMES = ["Pvt. Pickles", "Sgt. Snickerdoodle", "Cpl. Crayon", "Pvt. Wobbles", "Lt. Eraser", "Pvt. Doodlebug", "Sgt. Smudge",
  "Cpl. Noodle", "Pvt. Biscuit", "Maj. Mayhem", "Pvt. Pudding", "Sgt. Scribbles", "Cpl. Crumbs", "Pvt. Waffles", "Lt. Lefty",
  "Pvt. Tater Tot", "Pvt. Penne", "Cpl. Kazoo", "Pvt. Gumdrop", "Sgt. Sprinkles", "Pvt. Bumble", "Cpl. Puddles", "Pvt. Zigzag",
  "Sgt. Meatball", "Pvt. Nugget", "Cpl. Custard", "Pvt. Hiccup", "Lt. Lollipop", "Pvt. Sneezy McGee", "Sgt. Spaghetti",
  "Pvt. Butterfingers", "Cpl. Cupcake", "Pvt. Toast", "Maj. Muffin", "Pvt. Pebbles", "Sgt. Stinky",
  "Sgt. Tamland"]; // a nod for the grown-ups (user, 2026-11-04); he always carries a grenade. Name only: no lines or look borrowed.
function soldierName(p) {
  const taken = new Set([...players[0].soldiers, ...players[1].soldiers, ...p.soldiers].map(u => u.name)), free = SOLDIER_NAMES.filter(n => !taken.has(n));
  return free[Math.floor(Math.random() * free.length)] || "Pvt. Nobody";
}

// ---------- call signs ----------
// A call sign is a rank plus two silly words ("Sgt. Soggy Pancake"), rolled with a die: no typing, no names stored
// anywhere but on the player's own phone (kept under a paperWars key, so the iPhone app mirrors it to their iCloud).
// Every game has one namesake soldier per side: the player's own (designed on the call sign screen), a random guest
// for pass-and-play player 2, or a robot for the computer. Two lists of single words, hand-checked: original,
// family-friendly, nothing real, and no pairing that turns rude.
const CALLSIGN_WORDS = {
  a: (
    "Soggy Nervous Crispy Wobbly Grumpy Sleepy Fuzzy Dizzy Bouncy Squeaky Sneaky Jolly Cranky Giddy Crunchy Sparkly Bashful Clumsy Fluffy Gloomy " +
    "Hasty Jumpy Mighty Noisy Peppy Quirky Rowdy Sassy Tiny Unlucky Vague Wacky Yodeling Zesty Brave Cheesy Daring Eager Fancy Gentle Happy Icy " +
    "Jazzy Kooky Lazy Merry Nifty Odd Plucky Quiet Silly Tippy Upbeat Velvet Wheezy Yawning Zippy Breezy Chilly Dapper Epic Frosty Goofy Inky " +
    "Jittery Keen Lofty Muddy Polite Rambling Salty Toasty Vivid Wonky Zany Amber Bubbly Chatty Dusty Elastic Frilly Hiccuping Impish Kindly " +
    "Mellow Napping Peachy Quaking Shiny Unready Vain Wavy Yappy Baffled Cuddly Dazzling Feisty Grand Hopeful Jaunty Loopy Nosy Quizzical " +
    "Rumpled Unsure Zigzag Alert Cozy Dreamy Excited Fidgety Grinning Humming Inventive Jovial Marching Obedient Proud Quivering Ragged Snoring " +
    "Tardy Vigilant Wistful Yelling Zealous Adorable Beaming Earnest Flappy Glittery Huffy Ironic Jokey Knitted Lucky Murky Nimble Orderly Perky " +
    "Rattling Scruffy Twirly Waddling Youthful Bold Cheery Eerie Frizzy Gleeful Hushed Jangly Luminous Mushroomy Nonstop Oaty Quacky Slippery " +
    "Thrifty Whistling Yeasty Zoomy Antsy Cunning Doodled Fierce Gruff Honest Mossy Noble Quilted Restless Stuffy Unruly Varnished Zapping " +
    "Bonkers Dainty Eggy Frazzled Gawky Kettled Misty Outspoken Speedy Roaring Twitchy Wobbling Zingy Sunny Rainy Windy Snowy Cloudy Starry " +
    "Hearty Plaid Dotted Striped Spotted Rosy Minty Sugary Maple Cosmic Jazzed Hopping Skipping Tumbling Gliding Sailing Singing Dancing Painted " +
    "Folded Stamped Inked Taped Gallant Heroic Sturdy Spry Swift Snappy Brisk Chipper Cheerful Clever Curious Humble Lively Radiant Snazzy " +
    "Sprightly Tidy Zestful Dandy Gleaming"
  ).split(" "),
  b: (
    "Pancake Noodle Crumbs Waffle Pickle Muffin Pudding Dumpling Pretzel Burrito Cupcake Doughnut Crouton Casserole Gravy Turnip Radish Parsnip " +
    "Raisin Pumpkin Jellybean Gumdrop Cookie Brownie Biscotti Crepe Bagel Pierogi Ravioli Lasagna Omelet Mustard Walrus Badger Hamster Otter " +
    "Penguin Ferret Llama Alpaca Moose Pelican Platypus Narwhal Wombat Possum Hedgehog Porcupine Armadillo Chipmunk Squirrel Goose Duckling " +
    "Turkey Chicken Pigeon Seagull Toucan Flamingo Ostrich Lobster Oyster Sardine Herring Minnow Tadpole Newt Gecko Iguana Tortoise Snail Beetle " +
    "Cricket Ladybug Moth Firefly Bumblebee Teapot Kettle Spatula Whisk Ladle Colander Thimble Button Zipper Bucket Mop Broom Sponge Pillow " +
    "Blanket Slipper Sock Mitten Umbrella Kazoo Banjo Tuba Bugle Whistle Triangle Maraca Ukulele Cowbell Doorknob Teacup Saucer Lantern Compass " +
    "Anchor Helmet Canteen Foxhole Bunker Parade Salute Drumstick Rucksack Cadet Doodle Scribble Squiggle Wiggle Blob Splat Doohickey Kerfuffle " +
    "Rigmarole Flapjack Yam Beet Kale Leek Cabbage Rutabaga Artichoke Zucchini Olive Pepper Celery Pea Bean Lentil Pineapple Papaya Mango Kiwi " +
    "Apricot Cherry Lemon Lime Melon Quince Guava Sundae Smoothie Trifle Fritter Strudel Scone Bannock Tamale Empanada Kebab Falafel Hummus " +
    "Porridge Oatmeal Toastie Sandwich Sprout Turnover Dingo Yak Zebra Bison Gopher Koala Lemur Marmot Okapi Puffin Quail Raccoon Sloth Tapir " +
    "Vole Gibbon Hare Ibis Lark Mink Owl Panda Rhino Stoat Tuna Viper Wren Yeti Zebu Gazebo Pogo Pylon Rocket Trinket Bauble Pebble Cobweb " +
    "Dandelion Thistle Clover Pinecone Mushroom Toadstool Crayon Eraser Sharpener Stapler Paperclip Scissors Ruler Marker Pencil Notebook " +
    "Saltine Wafer Marble Pinwheel Kite Balloon Biplane Cannon Tent Canoe Windmill Ferry Sailboat Teaspoon Mug Napkin Coaster Hammock Kayak " +
    "Quilt Teddy Puppet Yoyo Whirligig Pennant Banner Drumroll Fanfare Medal Ribbon Epaulet Haversack Sparrow Robin Finch Heron Cormorant " +
    "Dolphin Seahorse Starfish"
  ).split(" "),
};
const RANK_ABBR = ["Pvt.", "PFC", "Cpl.", "Sgt.", "SSgt.", "SFC", "MSgt.", "SgtMaj.", "2Lt.", "1Lt.", "Capt.", "Maj.", "LtCol.", "Col.",
  "BrigGen.", "MajGen.", "LtGen.", "Gen.", "GenA."]; // one per CAREER_RANKS entry, in the same order
const ROBOT_CALLSIGNS = ["Gen. Beep Boop", "Col. Clank", "Maj. Whirr Whirr", "Capt. Tinkerbolt", "Lt. Sparkplug", "Sgt. Rusty Gears",
  "Gen. Bleep Bloop", "Col. Cogsworth Clunk", "Maj. Buzz Fizz", "Capt. Ratchet Rattle", "Sgt. Zap Zap", "Gen. Whiz Bang"];
const CALLSIGN_KEY = "paperWarsCallsign", CALLSIGN_WEAPONS = [...new Set(WEAPONS)], CALLSIGN_HATS = ["none", "helmet", "beret"];
let callsignMem = null; // in case storage is unavailable, the sign still holds for this session
const pickOf = list => list[Math.floor(Math.random() * list.length)];
function rollWord(list, not) { let w; do w = pickOf(list); while (w === not && list.length > 1); return w; }
function newPid() {
  try { return [...crypto.getRandomValues(new Uint8Array(8))].map(b => b.toString(16).padStart(2, "0")).join(""); }
  catch (e) { let s = ""; for (let i = 0; i < 16; i++) s += Math.floor(Math.random() * 16).toString(16); return s; }
}
function saveCallsign(cs) { callsignMem = cs; try { localStorage.setItem(CALLSIGN_KEY, JSON.stringify(cs)); } catch (e) {} }
// {pid, words:[a, b], num, soldier:{weapon, pose, hat}}: made on first use, then always the same one (until the player rolls it).
function callsign() {
  let cs = null;
  try { cs = JSON.parse(localStorage.getItem(CALLSIGN_KEY)); } catch (e) {}
  const word = w => typeof w === "string" && w.length > 0 && w.length < 30;
  if (!(cs && typeof cs === "object" && /^[0-9a-f]{16}$/.test(cs.pid) && Array.isArray(cs.words) && cs.words.length === 2 && cs.words.every(word))) {
    cs = callsignMem || {pid: newPid(), words: [pickOf(CALLSIGN_WORDS.a), pickOf(CALLSIGN_WORDS.b)], num: 1000 + Math.floor(Math.random() * 9000),
      soldier: {weapon: pickOf(CALLSIGN_WEAPONS), pose: Math.floor(Math.random() * 2), hat: "none"}};
    if (!callsignMem) saveCallsign(cs);
  }
  const s = cs.soldier && typeof cs.soldier === "object" ? cs.soldier : {};
  cs.soldier = {weapon: CALLSIGN_WEAPONS.includes(s.weapon) ? s.weapon : "rifle", pose: s.pose === 1 ? 1 : 0, hat: CALLSIGN_HATS.includes(s.hat) ? s.hat : "none"};
  cs.num = /^\d{4}$/.test(String(cs.num)) ? +cs.num : 1000 + Math.floor(Math.random() * 9000);
  return cs;
}
// "Sgt. Soggy Pancake": the rank is the player's real career rank unless one is given (an index into CAREER_RANKS).
const callsignText = (cs, rank) => `${RANK_ABBR[rank == null ? rankOf(loadRecord().points) : rank]} ${cs.words[0]} ${cs.words[1]}`;
const guestCallsignText = () => `${pickOf(["Pvt.", "Pvt.", "PFC", "Cpl.", "Sgt."])} ${pickOf(CALLSIGN_WORDS.a)} ${pickOf(CALLSIGN_WORDS.b)}`;
// The first soldier a player places is their namesake: it takes the call sign as its name and, for the phone's owner, the
// look they designed. The others keep their random names. (Empty once the army has its namesake.)
function namesakeFor(p) {
  if (!p.namesake || p.soldiers.some(u => u.namesake)) return {};
  return {...p.namesake, namesake: true};
}
// The call sign screen: roll the die, tap a word to change just that one, and design your soldier.
function drawCallsignPreview() {
  const cv = $("csPreview"), c = cv.getContext("2d"), s = callsign().soldier;
  c.setTransform(1, 0, 0, 1, 0, 0); c.fillStyle = "#fbf8ef"; c.fillRect(0, 0, cv.width, cv.height);
  c.setTransform(4.8, 0, 0, 4.8, 0, 0);
  withStdSize(() => drawSoldier(c, {x: 41.7, y: 16, pose: s.pose, seed: 7, alive: true, name: "", weapon: s.weapon, hat: s.hat, namesake: true, face: 1}, INK[0]));
}
function renderCallsign() {
  const cs = callsign();
  $("csRank").textContent = RANK_ABBR[rankOf(loadRecord().points)];
  $("csWordA").textContent = cs.words[0]; $("csWordB").textContent = cs.words[1]; $("csNum").textContent = "#" + cs.num;
  document.querySelectorAll("#callsign [data-weapon]").forEach(b => b.classList.toggle("on", b.dataset.weapon === cs.soldier.weapon));
  document.querySelectorAll("#callsign [data-pose]").forEach(b => b.classList.toggle("on", +b.dataset.pose === cs.soldier.pose));
  document.querySelectorAll("#callsign [data-hat]").forEach(b => b.classList.toggle("on", b.dataset.hat === cs.soldier.hat));
  drawCallsignPreview();
}
function showCallsign() { renderCallsign(); $("callsign").classList.remove("hidden"); }
const WEAPON_LABELS = {rifle: "Rifle", tommy: "Tommy gun", bazooka: "Bazooka", grenade: "Grenade", pistol: "Pistol", mg: "Machine gun"};
$("csWeapons").innerHTML = CALLSIGN_WEAPONS.map(w => `<button type="button" data-weapon="${w}">${WEAPON_LABELS[w] || w}</button>`).join("");
$("callsignBtn").onclick = showCallsign;
$("csBack").onclick = () => $("callsign").classList.add("hidden");
$("csDie").onclick = () => { const cs = callsign(); cs.words = [rollWord(CALLSIGN_WORDS.a, cs.words[0]), rollWord(CALLSIGN_WORDS.b, cs.words[1])]; saveCallsign(cs); sound("click"); renderCallsign(); };
$("csWordA").onclick = () => { const cs = callsign(); cs.words[0] = rollWord(CALLSIGN_WORDS.a, cs.words[0]); saveCallsign(cs); sound("click"); renderCallsign(); };
$("csWordB").onclick = () => { const cs = callsign(); cs.words[1] = rollWord(CALLSIGN_WORDS.b, cs.words[1]); saveCallsign(cs); sound("click"); renderCallsign(); };
$("callsign").addEventListener("click", e => {
  const b = e.target.closest("[data-weapon],[data-pose],[data-hat]"); if (!b) return;
  const cs = callsign();
  if (b.dataset.weapon) cs.soldier.weapon = b.dataset.weapon; else if (b.dataset.pose) cs.soldier.pose = +b.dataset.pose; else cs.soldier.hat = b.dataset.hat;
  saveCallsign(cs); sound("click"); renderCallsign();
});

// ---------- taunts ----------
// Once per turn a player can make one of their soldiers yell across the fold. On a Duo the other player hears it.
let tauntBag = [];
function taunt(p, quiet = false) {
  const alive = p.soldiers.map((u, i) => u.alive ? i : -1).filter(i => i >= 0);
  if (p.taunted || !alive.length) return;
  const text = soldierLine("taunt", Math.random, players.indexOf(p)), idx = alive[Math.floor(Math.random() * alive.length)];
  p.taunted = true; p.tauntOut = text;
  if (onlineOn() && p === players[onl.seat]) net.send({t: "taunt", say: text}, "all"); // heard on the other phone
  replay.events.push({who: players.indexOf(p), taunt: text, idx});
  if (quiet) { speak(text, 200); return; } // the computer: you hear it, but its soldiers stay hidden
  say(idx, text, "event"); render(); updateUI();
}

// ---------- Boot Camp ----------
// One guided match against a Recruit computer. The drill sergeant speaks each tip once, when it's needed.
const BOOTCAMP = {map: "plain", fireBy: "tap", flings: 2, fort: true, fortWin: false, near: true, size: 46, reveal: 80, reinforce: 0, foe: "cpu", level: "recruit", bootcamp: true};
const COACH_KEYS = ["setup", "hidden", "aim", "mirror", "ghost", "scratch", "fling", "incoming", "kill", "taunt", "win", "lose"];
const coachSeen = new Set(), coachQ = [];
let coachBusy = false;
function coach(key, delay = 0) {
  if (!opts || !opts.bootcamp || coachSeen.has(key)) return;
  coachSeen.add(key);
  setTimeout(() => { coachQ.push(LINES.bootcamp[COACH_KEYS.indexOf(key)]); pumpCoach(); }, delay);
}
async function pumpCoach() {
  if (coachBusy || !coachQ.length) return;
  coachBusy = true;
  const text = coachQ.shift();
  $("coachText").textContent = text; $("coach").classList.remove("hidden");
  const secs = await speak(text, 0, "coach");
  setTimeout(() => { coachBusy = false; pumpCoach(); }, Math.max(text.length * 55, secs * 1000 + 500));
}
// Training wheels: the recruit's first dot always spots an enemy (moved close, never hit), so the ghost lesson happens.
function bootcampSpot(def, t) {
  const i = def.soldiers.findIndex(u => u.alive);
  if (i < 0 || !opts.reveal) return;
  const a = Math.random() * 6.283, pos = legalPos(clamp(t.x + Math.cos(a) * 50, 30, W - 30), clamp(t.y + Math.sin(a) * 50, 50, H - 40), false, def);
  Object.assign(def.soldiers[i], pos); Object.assign(replay.armies[1].soldiers[i], pos);
}

// ---------- replay helpers ----------
// Applies one logged event to a replay battlefield without any show.
function applyEvent(st, ev) {
  if (ev.reinforce) return st[ev.who].soldiers.push(clone(ev.reinforce));
  if (!ev.shot || ev.shot.off) return;
  if (ev.res && ev.res.turkey && !mistletoeOn()) (st.roasts = st.roasts || []).push(ev.res.turkey); // shows on both halves from this shot on
  if (ev.res && ev.res.type === "present" && ev.res.at) (st.gifts = st.gifts || []).push({...ev.res.at, gift: ev.res.gift}); // popped from this shot on
  if (ev.res && ev.res.head) (st.heads = st.heads || [[], []])[1 - ev.who].push(ev.res.piece); // headless from this shot on
  const def = st[1 - ev.who], t = mirror(ev.shot.x, ev.shot.y);
  ev.killed.forEach(i => def.soldiers[i].alive = false);
  if (ev.fortHit && def.fort) { def.fort.hp--; if (def.fort.hp <= 0) def.fort.scribbleAt = performance.now() + 200; }
  def.incoming.push({x: t.x, y: t.y, path: ev.shot.fling ? ev.shot.path.map(([x, y]) => [W - x, y]) : null});
}
// The funny bits, cut to about 25 seconds: hits, farts, machine-gun bursts, a couple of taunts and always the final blow.
function pickHighlights() {
  const ev = replay.events, last = [...ev].reverse().find(e => e.shot);
  const juicy = e => e.taunt || (e.shot && (e.res.type === "soldier" || e.res.type === "fort" || e.res.fart || e.shot.fling));
  let taunts = 0, keep = ev.filter(e => e === last || (juicy(e) && (!e.taunt || ++taunts <= 2)));
  const cost = e => e.taunt ? 2200 : 650 + (e.res.death || e.res.fart || e.res.ouch ? 3000 : 1600);
  const funny = e => e === last || e.taunt || e.res.fart || e.res.kills > 1 || (e.res.death && !e.res.death.bugle);
  while (keep.reduce((a, e) => a + cost(e), 0) > 24000 && keep.length > 1) {
    const i = keep.findIndex(e => !funny(e));
    keep.splice(i >= 0 ? i : keep.findIndex(e => e !== last), 1);
  }
  return new Set(keep);
}

// ---------- medal ceremony ----------
// Silly awards from the match log, the funniest first, five at most.
function awards() {
  if (replay.winner == null || !replay.armies) return [];
  const ev = replay.events.filter(e => e.shot), N = replay.names, A = [];
  const armyName = (w, i) => (replay.armies[w].soldiers[i] || players[w].soldiers[i] || {}).name || "A soldier";
  const nameOf = (w, i) => i == null ? N[w] : (players[w].soldiers[i] || {}).name || armyName(w, i);
  const by = w => ev.filter(e => e.who === w), hits = w => by(w).filter(e => e.res.type === "soldier" || e.res.type === "fort").length;
  // Took Out the Brass: a namesake went down to your shot (the first one in the war)
  const brass = ev.find(e => e.res.namesake);
  if (brass) A.push({title: "Took Out the Brass", who: brass.who, name: N[brass.who], why: `took out ${brass.res.namesakeName || "the enemy's namesake"} himself`});
  // Code Brown: a soldier so scared they pooped their pants (user, 2026-11-03)
  const poo = ev.find(e => e.res.fart && e.res.fart.poop);
  if (poo) A.push({title: "Code Brown", who: 1 - poo.who, name: nameOf(1 - poo.who, poo.res.i), why: "pooped their pants in battle"});
  // Nervous Farter of the Day: the soldier who farted most
  const farts = {};
  ev.forEach(e => { if (e.res.fart && !e.res.fart.poop) { const k = `${1 - e.who}:${e.res.i}`; farts[k] = (farts[k] || 0) + 1; } });
  const fk = Object.keys(farts).sort((a, b) => farts[b] - farts[a])[0];
  if (fk && farts[fk] > 1) { const [w, i] = fk.split(":").map(Number); A.push({title: "Nervous Farter of the Day", who: w, name: nameOf(w, i), why: farts[fk] > 1 ? `${farts[fk]} nervous farts` : "one very nervous fart"}); }
  // Operation Drumstick medals (1.1): roasting a turkey (once a war), and winning with a single soldier left
  const drum = opts && opts.campaign === "drumstick";
  const roast = drum && ev.find(e => e.res.type === "turkey");
  if (roast) A.push({title: "Turkey Down", who: roast.who, name: N[roast.who], why: "roasted a turkey"});
  const mist = opts && opts.campaign === "mistletoe"; // Operation Mistletoe's three, each once, to whoever did it first
  const nose = mist && ev.find(e => e.res.type === "turkey"), drop = mist && ev.find(e => e.res.type === "present"), frosty = mist && ev.find(e => e.res.head);
  if (nose) A.push({title: "Rudolph", who: nose.who, name: N[nose.who], why: "lit up a reindeer's nose"});
  if (drop) A.push({title: "Special Delivery", who: drop.who, name: N[drop.who], why: "popped a Christmas Drop present"});
  if (frosty) A.push({title: "Frosty Down", who: frosty.who, name: N[frosty.who], why: "knocked a snowman's head off"});
  const left = players[replay.winner].soldiers.filter(u => u.alive);
  if (left.length === 1) A.push(drum ? {title: "Wishbone", who: replay.winner, name: left[0].name, why: "won with one soldier left"}
    : {title: "Last Soldier Standing", who: replay.winner, name: left[0].name, why: "won the war alone"});
  const slideEv = ev.filter(e => e.res.slide && e.killed.length).sort((a, b) => b.killed.length - a.killed.length)[0];
  if (slideEv) A.push({title: "Avalanche!", who: slideEv.who, name: N[slideEv.who], why: `buried ${slideEv.killed.length > 1 ? slideEv.killed.length + " soldiers" : armyName(1 - slideEv.who, slideEv.killed[0])} in a rockslide`});
  const splashEv = ev.find(e => e.res.splash && e.killed.length);
  if (splashEv) A.push({title: "Cannonball!", who: splashEv.who, name: N[splashEv.who], why: `soaked ${armyName(1 - splashEv.who, splashEv.killed[0])}`});
  const pings = [0, 1].map(w => by(w).filter(e => e.res.type === "rock").length), pw = pings[0] >= pings[1] ? 0 : 1;
  if (pings[pw] >= 4) A.push({title: "Rock Collector", who: pw, name: N[pw], why: `${pings[pw]} shots into rocks and mountains`});
  const multi = ev.filter(e => e.res.kills > 2 && !e.res.slide).sort((a, b) => b.res.kills - a.res.kills)[0];
  if (multi) A.push({title: "Mowed 'Em Down", who: multi.who, name: N[multi.who], why: `${multi.res.kills} soldiers with one burst`});
  // Couldn't Hit a Barn: longest run of misses
  const streak = [0, 1].map(w => { let best = 0, run = 0; by(w).forEach(e => { run = e.res.type === "soldier" || e.res.type === "fort" ? 0 : run + 1; best = Math.max(best, run); }); return best; });
  const bw = streak[0] >= streak[1] ? 0 : 1;
  if (streak[bw] >= 8) A.push({title: "Couldn't Hit a Barn", who: bw, name: N[bw], why: `${streak[bw]} misses in a row`});
  // Spray and Pray: a machine-gun burst that hit nothing at all
  const spray = ev.find(e => e.shot.fling && !e.killed.length && !e.fortHit);
  if (spray) A.push({title: "Spray and Pray", who: spray.who, name: N[spray.who], why: "a whole burst, not one hit"});
  const close = ev.filter(e => e.res.type === "miss" && e.res.nearIdx != null && e.res.near < NEAR * .35).sort((a, b) => a.res.near - b.res.near)[0];
  if (close) A.push({title: "Closest Call", who: 1 - close.who, name: nameOf(1 - close.who, close.res.nearIdx), why: "a shot missed by a hair"});
  const wreck = ev.find(e => e.fortHit && e.fortHp === 0);
  if (wreck) A.push({title: "Fort Wrecker", who: wreck.who, name: N[wreck.who], why: "knocked the fort to rubble"});
  const acc = [0, 1].map(w => by(w).length ? hits(w) / by(w).length : 0), sw = acc[0] === acc[1] ? replay.winner : acc[0] > acc[1] ? 0 : 1;
  if (hits(sw) >= 5 && acc[sw] >= .8) A.push({title: "Sharpshooter", who: sw, name: N[sw], why: `${Math.round(acc[sw] * 100)}% of shots hit`});
  // (First Blood is retired: somebody always got it. User, 2026-11-04: medals should make sense and not come every game.)
  const scr = [0, 1].map(w => ev.filter(e => e.who !== w && e.res.type === "scratch").length), sk = scr[0] >= scr[1] ? 0 : 1;
  if (scr[sk] >= 3) A.push({title: "Band-Aid Brigade", who: sk, name: N[sk], why: `${scr[sk]} scratches, still fighting`});
  return A.slice(0, 3); // the rarest few, in the order above
}
// A hand-drawn gold trophy for each award (user, 2026-11-03: "nervous farter gets a golden butt"), outlined in the winner's ink.
// Each is drawn in a 48x48 box; the same SVG is used on the medal cards and, as an image, on the replay video's medal board.
const GOLD = "#e3b341", SHINE = "#f7dc8a";
const TROPHIES = {
  "Took Out the Brass": ink => `
    <rect x="10" y="40" width="28" height="5" rx="2.5" fill="${GOLD}"/>
    <path d="M18 38 L22 28 M30 38 L26 28" stroke="#b3261e" stroke-width="5" stroke-linecap="butt"/>
    <path d="M18 38 L22 28 M30 38 L26 28" stroke="${ink}" stroke-width="1.2"/>
    <circle cx="24" cy="19" r="12.5" fill="${GOLD}"/>
    <path d="M24 9 L27 16.4 L35 17 L28.9 22.2 L30.8 30 L24 25.8 L17.2 30 L19.1 22.2 L13 17 L21 16.4 Z" fill="${SHINE}" stroke-width="1.4"/>
    <path d="M13 10 C15 7 18 6 20 6" stroke="${SHINE}" stroke-width="2"/>`,
  "Turkey Down": ink => `
    <rect x="10" y="38" width="28" height="6" rx="3" fill="${GOLD}"/>
    <path d="M22 37 L22 30" stroke="${ink}" stroke-width="2"/>
    <ellipse cx="25" cy="18" rx="10" ry="12" transform="rotate(35 25 18)" fill="${GOLD}" stroke="${ink}" stroke-width="1.6"/>
    <path d="M18 27 L13 33" stroke="${ink}" stroke-width="3" stroke-linecap="round"/>
    <circle cx="11.5" cy="34.5" r="3" fill="#fff" stroke="${ink}" stroke-width="1.2"/>
    <ellipse cx="22" cy="14" rx="3" ry="5" transform="rotate(35 22 14)" fill="${SHINE}"/>`,
  "Rudolph": ink => `
    <rect x="10" y="38" width="28" height="6" rx="3" fill="${GOLD}"/>
    <path d="M17 14 L12 4 M13.5 8 L9 7 M31 14 L36 4 M34.5 8 L39 7" stroke="${ink}" stroke-width="1.8" stroke-linecap="round"/>
    <ellipse cx="24" cy="23" rx="10" ry="12" fill="${GOLD}" stroke="${ink}" stroke-width="1.6"/>
    <circle cx="20" cy="19" r="1.4" fill="${ink}"/><circle cx="28" cy="19" r="1.4" fill="${ink}"/>
    <circle cx="24" cy="31" r="4.2" fill="#e52b2b" stroke="${ink}" stroke-width="1.2"/>
    <circle cx="22.6" cy="29.6" r="1.2" fill="#fff"/>`,
  "Special Delivery": ink => `
    <path d="M10 17 Q24 2 38 17" fill="${SHINE}" stroke="${ink}" stroke-width="1.4"/>
    <path d="M12 17 L18 26 M36 17 L30 26 M24 9 L24 26" stroke="${ink}" stroke-width="1"/>
    <rect x="15" y="26" width="18" height="16" fill="${GOLD}" stroke="${ink}" stroke-width="1.6"/>
    <path d="M24 26 V42 M15 33 H33" stroke="#2f8a3c" stroke-width="3"/>`,
  "Frosty Down": ink => `
    <rect x="10" y="38" width="28" height="6" rx="3" fill="${GOLD}"/>
    <circle cx="22" cy="28" r="9" fill="${SHINE}" stroke="${ink}" stroke-width="1.6"/>
    <path d="M20 22 L20 34 M13 26 L8 22 M31 26 L36 22" stroke="${ink}" stroke-width="1.4" stroke-linecap="round"/>
    <circle cx="34" cy="10" r="6" fill="${GOLD}" stroke="${ink}" stroke-width="1.4"/>
    <path d="M36 11 L41 12" stroke="#e88a1f" stroke-width="2" stroke-linecap="round"/>
    <path d="M27 17 L30 14 M24 15 L26 11" stroke="${ink}" stroke-width="1" stroke-dasharray="1.5 2"/>`,
  "Wishbone": ink => `
    <rect x="10" y="38" width="28" height="6" rx="3" fill="${GOLD}"/>
    <path d="M24 34 L24 26 M24 26 Q16 18 13 6 M24 26 Q32 18 35 6" stroke="${GOLD}" stroke-width="5" fill="none" stroke-linecap="round"/>
    <path d="M24 34 L24 26 M24 26 Q16 18 13 6 M24 26 Q32 18 35 6" stroke="${ink}" stroke-width="1.2" fill="none" stroke-linecap="round"/>
    <circle cx="13" cy="6" r="2.6" fill="${SHINE}" stroke="${ink}" stroke-width="1"/>
    <circle cx="35" cy="6" r="2.6" fill="${SHINE}" stroke="${ink}" stroke-width="1"/>`,
  "Code Brown": ink => `
    <rect x="6" y="33" width="36" height="11" rx="5.5" fill="${GOLD}"/>
    <rect x="10" y="24" width="28" height="11" rx="5.5" fill="${GOLD}"/>
    <rect x="15" y="16" width="18" height="10" rx="5" fill="${GOLD}"/>
    <path d="M21 16.5 C20 11 26 9.5 27.5 4 C31 9 30 14.5 26 16.5 Z" fill="${GOLD}"/>
    <path d="M12 36.5 H20 M14 27.5 H19 M19 19 H23" stroke="${SHINE}" stroke-width="1.6"/>
    <circle cx="19" cy="28.5" r="3.2" fill="#fff" stroke-width="1.4"/><circle cx="29" cy="28.5" r="3.2" fill="#fff" stroke-width="1.4"/>
    <circle cx="19.6" cy="29" r="1.3" fill="${ink}" stroke="none"/><circle cx="29.6" cy="29" r="1.3" fill="${ink}" stroke="none"/>
    <path d="M17 37.5 Q24 42.5 31 37.5" stroke-width="1.6"/>`,
  "Nervous Farter of the Day": ink => `
    <path d="M17 41 L19 35 H29 L31 41 Z" fill="${GOLD}"/><rect x="13" y="41" width="22" height="5" rx="1" fill="${GOLD}"/>
    <path d="M24 13 C20 7 6 8 6 20 C6 29 12 33 17 33 C20.5 33 23 31 24 28.5 C25 31 27.5 33 31 33 C36 33 42 29 42 20 C42 8 28 7 24 13 Z" fill="${GOLD}"/>
    <path d="M24 14 C23.6 19 23.6 24 24 28.5"/>
    <path d="M11 30 q3.5 2.2 7 1.2 M30 31.2 q3.5 1 7 -1.2" stroke-width="1.4"/>
    <path d="M10 16 C11 13 13 12 15 12 M28 13 C30 12 32 12 34 13.5" stroke="${SHINE}" stroke-width="2.2"/>
    <circle cx="25.6" cy="31.6" r="1.6" fill="#cfe3a8" stroke-width="1.1"/>
    <circle cx="29.6" cy="34" r="2.4" fill="#cfe3a8" stroke-width="1.2"/>
    <path d="M33 38 C31.4 35.6 33.6 33.2 36 34.2 C37 31.8 41.4 32 41.8 34.8 C44.4 35 44.6 39 42 39.4 C41.4 41.8 37.4 42 36.6 40.2 C34.6 41.2 32.2 39.8 33 38 Z" fill="#cfe3a8" stroke-width="1.4"/>`,
  "Last Soldier Standing": ink => `
    <rect x="12" y="32" width="24" height="12" rx="1.5" fill="${GOLD}"/><path d="M16 36 h16" stroke="${SHINE}" stroke-width="2"/>
    <text x="24" y="43" font-size="7" text-anchor="middle" fill="${ink}" stroke="none" font-family="Caveat" font-weight="700">No. 1</text>
    <circle cx="24" cy="9" r="4" fill="${GOLD}"/><path d="M24 13 V24 M24 16 L18 12 M24 16 L30 11 M24 24 L20 31 M24 24 L28 31"/>`,
  "Mowed 'Em Down": ink => `
    <rect x="8" y="18" width="20" height="10" rx="2" fill="${GOLD}"/><rect x="27" y="20" width="18" height="4" rx="1" fill="${GOLD}"/>
    <path d="M12 28 L9 38 L15 38 L18 28" fill="${GOLD}"/><path d="M11 22 H24" stroke="${SHINE}" stroke-width="2"/>
    <path d="M18 28 C20 34 22 38 26 40" stroke-dasharray="2 2"/><path d="M38 14 l3 -3 M42 17 l4 -1 M38 28 l3 3" stroke-width="1.4"/>`,
  "Spray and Pray": ink => `
    <g transform="rotate(-28 20 30)"><rect x="4" y="24" width="18" height="9" rx="2" fill="${GOLD}"/><rect x="21" y="26" width="15" height="4" rx="1" fill="${GOLD}"/>
    <path d="M8 33 L5 42 L11 42 L14 33" fill="${GOLD}"/><path d="M7 27.5 H19" stroke="${SHINE}" stroke-width="1.8"/></g>
    <path d="M36 9 l3 -3 M40 16 l5 -1 M34 4 l0 -2 M42 24 l4 2" stroke-width="1.5" stroke-dasharray="2 1.5"/>
    <text x="27" y="8" font-size="9" fill="${ink}" stroke="none" font-family="Caveat" font-weight="700">?</text>
    <text x="42" y="34" font-size="9" fill="${ink}" stroke="none" font-family="Caveat" font-weight="700">?</text>`,
  "Couldn't Hit a Barn": ink => `
    <path d="M7 22 L24 8 L41 22 L41 43 L7 43 Z" fill="${GOLD}"/><path d="M11 22 L24 12" stroke="${SHINE}" stroke-width="2"/>
    <rect x="18" y="29" width="12" height="14" fill="${SHINE}"/><path d="M18 29 L30 43 M30 29 L18 43"/>
    <rect x="21" y="17" width="6" height="5" fill="none"/>`,
  "Closest Call": ink => `
    <circle cx="22" cy="26" r="17" fill="${GOLD}"/><circle cx="22" cy="26" r="11" fill="${SHINE}"/><circle cx="22" cy="26" r="5" fill="${GOLD}"/>
    <circle cx="42" cy="9" r="2.6" fill="${ink}"/><path d="M38 6 l-3 -2 M39 11 l-3.5 1" stroke-width="1.3"/>`,
  "Sharpshooter": ink => `
    <circle cx="24" cy="24" r="17" fill="${GOLD}"/><circle cx="24" cy="24" r="11" fill="${SHINE}"/><circle cx="24" cy="24" r="5" fill="${GOLD}"/>
    <circle cx="24" cy="24" r="2" fill="${ink}"/><path d="M24 2 V10 M24 38 V46 M2 24 H10 M38 24 H46"/>`,
  "Fort Wrecker": ink => `
    <path d="M7 44 L7 18 L12 18 L12 14 L17 14 L17 18 L22 18 L22 14 L25 14 L29 22 L33 16 L37 20 L41 18 L41 44 Z" fill="${GOLD}"/>
    <path d="M26 14 L23 25 L28 31 L24 44"/><path d="M11 24 V38" stroke="${SHINE}" stroke-width="2.2"/>
    <path d="M36 8 l3 -3 M42 11 l3 -1 M31 6 l1 -3" stroke-width="1.5"/>`,
  "First Blood": ink => `
    <path d="M24 5 C30 16 38 23 38 31 C38 39 31 44 24 44 C17 44 10 39 10 31 C10 23 18 16 24 5 Z" fill="${GOLD}"/>
    <path d="M16 31 C16 26 19 22 21 19" stroke="${SHINE}" stroke-width="2.6"/>`,
  "Band-Aid Brigade": ink => `
    <g transform="rotate(-35 24 24)"><rect x="4" y="16" width="40" height="16" rx="8" fill="${GOLD}"/><rect x="17" y="17.5" width="14" height="13" rx="2" fill="${SHINE}"/>
    <circle cx="10" cy="22" r=".9" fill="${ink}"/><circle cx="10" cy="26" r=".9" fill="${ink}"/><circle cx="38" cy="22" r=".9" fill="${ink}"/><circle cx="38" cy="26" r=".9" fill="${ink}"/></g>`,
  "Avalanche!": ink => `
    <path d="M4 42 L20 10 L36 42 Z" fill="${GOLD}"/><path d="M14 22 L18 26 L22 21 L26 26" fill="none"/><path d="M12 36 L20 16" stroke="${SHINE}" stroke-width="2"/>
    <circle cx="36" cy="30" r="3.5" fill="${GOLD}"/><circle cx="42" cy="38" r="3" fill="${GOLD}"/><circle cx="31" cy="40" r="2.4" fill="${GOLD}"/>`,
  "Cannonball!": ink => `
    <path d="M6 40 C10 30 12 22 14 28 C16 18 19 12 21 24 C23 10 27 10 28 24 C30 14 33 18 34 28 C36 22 38 30 42 40 Z" fill="${GOLD}"/>
    <path d="M4 42 H44"/><circle cx="24" cy="8" r="4.5" fill="${ink}"/><circle cx="12" cy="18" r="1.6" fill="none"/><circle cx="38" cy="16" r="1.8" fill="none"/>`,
  "Full Arsenal": ink => `
    <circle cx="24" cy="26" r="17" fill="${GOLD}"/><circle cx="24" cy="26" r="12" fill="none" stroke="${SHINE}" stroke-width="2"/>
    <path d="M14 36 L34 12 M14 12 L34 36" stroke-width="3.4"/><path d="M14 36 L34 12 M14 12 L34 36" stroke="${SHINE}" stroke-width="1.4"/>
    <path d="M24 3 l2 4 4.4 .6 -3.2 3 .8 4.4 -4 -2.1 -4 2.1 .8 -4.4 -3.2 -3 4.4 -.6Z" fill="${GOLD}" stroke-width="1.2"/>`,
  "One-Man Army": ink => `
    <path d="M17 41 L19 35 H29 L31 41 Z" fill="${GOLD}"/><rect x="13" y="41" width="22" height="5" rx="1" fill="${GOLD}"/>
    <circle cx="24" cy="9" r="4.5" fill="${GOLD}"/><path d="M24 14 V26 M15 19 H33 M24 26 L18 34 M24 26 L30 34"/><path d="M33 19 L42 14" stroke-width="2.6"/>
    <path d="M8 6 l1.4 2.8 3 .4 -2.2 2.1 .5 3 -2.7 -1.4 -2.7 1.4 .5 -3 -2.2 -2.1 3 -.4Z" fill="${GOLD}" stroke-width="1"/>`,
  "Rock Collector": ink => `
    <path d="M8 34 C5 26 10 16 18 13 C26 9 36 12 40 20 C44 28 41 38 32 40 C24 43 12 42 8 34 Z" fill="${GOLD}"/>
    <path d="M28 30 L22 36 M33 28 L27 34 M37 26 L32 31" stroke-width="1.4"/><path d="M14 22 C16 18 20 16 23 16" stroke="${SHINE}" stroke-width="2.2"/>`,
};
const trophySvg = (title, ink, size = 46) => `<svg width="${size}" height="${size}" viewBox="0 0 48 48" aria-hidden="true" xmlns="http://www.w3.org/2000/svg"
  fill="none" stroke="${ink}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${(TROPHIES[title] || (() => `
  <path d="M15 2 L21 20 M33 2 L27 20" stroke-width="5"/><circle cx="24" cy="31" r="13" fill="${GOLD}"/>`))(ink)}</svg>`;
// The same trophies as images for the canvas medal board (loaded once per award and ink).
const trophyImages = {};
function trophyImage(title, ink) {
  const key = title + ink;
  if (!trophyImages[key]) { const img = new Image(); img.src = "data:image/svg+xml;charset=utf-8," + encodeURIComponent(trophySvg(title, ink, 96)); trophyImages[key] = img; }
  return trophyImages[key];
}
function showMedals() {
  const box = $("medals"), list = awards(); box.innerHTML = "";
  list.forEach((m, k) => {
    const d = document.createElement("div"); d.className = "medal"; d.style.animationDelay = `${1.6 + k * .7}s`;
    d.innerHTML = `${trophySvg(m.title, INK[m.who], 52)}<b>${m.title}</b><span style="color:${INK[m.who]}">${m.name}</span><small>${m.why}</small>`;
    box.appendChild(d); setTimeout(() => phase === "over" && sound("click"), 1600 + k * 700);
  });
  if (!list.length) box.innerHTML = `<p class="stats">No medals this time. Try harder, soldiers.</p>`;
}
// The same medals as a board at the end of a replay video.
function drawMedalBoard(c, medals, at) {
  const bw = Math.min(520, RP_W - 20), bh = 70 + medals.length * 62, bx = (RP_W - bw) / 2, by = RP_TOP + (H - bh) / 2;
  c.save(); c.fillStyle = "#fffdf7f2"; c.strokeStyle = "#2b2a27"; c.lineWidth = 2;
  c.beginPath(); c.roundRect(bx, by, bw, bh, 16); c.fill(); c.stroke(); c.restore();
  label(c, "Medal ceremony", RP_W / 2, by + 44, 36, "#2b2a27", "Caveat");
  medals.forEach((m, k) => {
    const y = by + 92 + k * 62, ink = INK[m.who];
    if (k * 900 > performance.now() - at) return; // one medal at a time
    const img = trophyImage(m.title, ink);
    if (img.complete && img.naturalWidth) c.drawImage(img, bx + 22, y - 30, 48, 48);
    else { c.save(); c.fillStyle = GOLD; c.strokeStyle = ink; c.lineWidth = 2; c.beginPath(); c.arc(bx + 46, y - 6, 14, 0, 7); c.fill(); c.stroke(); c.restore(); }
    c.save(); c.textAlign = "left"; c.fillStyle = "#2b2a27"; c.font = '700 26px "Caveat"'; c.fillText(m.title, bx + 74, y - 6);
    let fs = 17; const line = `${m.name}: ${m.why}`;
    do { c.font = `${fs}px "Patrick Hand"`; } while (c.measureText(line).width > bw - 84 && --fs > 11);
    c.fillStyle = ink; c.fillText(line, bx + 74, y + 16); c.restore();
  });
}
function replayButtons(busy) { ["rvPlay", "rvSave"].forEach(id => $(id).disabled = busy); document.querySelectorAll("input[name=rvMode]").forEach(r => r.disabled = busy); }


// ---------- paper transitions (user, 2026-11-04: "I like the intro rip... add other effects like page crumple, apply to
// when game ends etc.") ----------
// Crumple: a canvas page is cut into a mesh of triangles that collapse into a creased ball (each facet catches the light
// differently), then the ball is tossed off screen. The next screen is already showing underneath.
// Page turn: a page (a copy of the screen being left) lifts from its right edge and flips over like a notebook page.
const reduceMotion = () => matchMedia && matchMedia("(prefers-reduced-motion: reduce)").matches;
function crinkleSound(len = .9) {
  if (!ac || ac.state !== "running") return; const t = ac.currentTime;
  for (let i = 0; i < 26; i++) noiseBurst(t + Math.random() * len, .02 + Math.random() * .05, "bandpass", 1800 + Math.random() * 4500, .06 + Math.random() * .14, 2.5);
  noiseBurst(t, len, "highpass", 3500, .05, .7);
}
function whooshSound() { if (ac && ac.state === "running") noiseBurst(ac.currentTime, .45, "bandpass", 700, .18, .8, 2400); }
function texTri(c, img, s, d) { // draw the triangle s (in image pixels) of img onto the triangle d
  const [[x0, y0], [x1, y1], [x2, y2]] = s, [[u0, v0], [u1, v1], [u2, v2]] = d;
  const den = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0); if (!den) return;
  const a = ((u1 - u0) * (y2 - y0) - (u2 - u0) * (y1 - y0)) / den, b = ((u2 - u0) * (x1 - x0) - (u1 - u0) * (x2 - x0)) / den;
  const cc = ((v1 - v0) * (y2 - y0) - (v2 - v0) * (y1 - y0)) / den, dd = ((v2 - v0) * (x1 - x0) - (v1 - v0) * (x2 - x0)) / den;
  c.save(); c.beginPath(); c.moveTo(u0, v0); c.lineTo(u1, v1); c.lineTo(u2, v2); c.closePath(); c.clip();
  c.transform(a, cc, b, dd, u0 - a * x0 - b * y0, v0 - cc * x0 - dd * y0); c.drawImage(img, 0, 0); c.restore();
}
function crumpleAway(pages) { // pages: [{canvas, rect, flip}] snapshotted before the screen changed
  // A more realistic crumple (user, 2026-11-04): the sheet stays in one piece. It buckles into soft wrinkles, then folds
  // in on itself toward a lumpy ball while it twists a little, the creases catch the light, and wherever a facet folds
  // over you see the plain back of the paper. Then the ball is tossed away.
  if (reduceMotion() || !pages.length) return;
  const dpr = devicePixelRatio || 1, ov = document.createElement("canvas"), c = ov.getContext("2d");
  ov.className = "fxLayer"; ov.width = innerWidth * dpr; ov.height = innerHeight * dpr; document.body.appendChild(ov);
  const C = 12, R = 16;
  const sheets = pages.map(({canvas, rect, flip}, n) => {
    const img = document.createElement("canvas"), sc = Math.min(1, 700 / canvas.width); // a smaller copy draws faster
    img.width = canvas.width * sc; img.height = canvas.height * sc;
    const g = img.getContext("2d"); if (flip) { g.translate(img.width, img.height); g.rotate(Math.PI); } g.drawImage(canvas, 0, 0, img.width, img.height);
    const sx = img.width / rect.width, sy = img.height / rect.height, cx = rect.left + rect.width / 2, cy = rect.top + rect.height / 2;
    const ball = Math.min(rect.width, rect.height) * .2, half = Math.hypot(rect.width, rect.height) / 2;
    // smooth random fields (a coarse grid, blended) so neighbouring points move together and the sheet never tears
    const field = (cols, rows) => { const f = Array.from({length: (rows + 1) * (cols + 1)}, () => [Math.random() * 2 - 1, Math.random() * 2 - 1]);
      return (u, v) => { const x = u * cols, y = v * rows, i = Math.min(cols - 1, x | 0), j = Math.min(rows - 1, y | 0), fx = x - i, fy = y - j;
        const at = (a, b) => f[b * (cols + 1) + a], s = t => t * t * (3 - 2 * t), ax = s(fx), ay = s(fy);
        return [0, 1].map(k => (at(i, j)[k] * (1 - ax) + at(i + 1, j)[k] * ax) * (1 - ay) + (at(i, j + 1)[k] * (1 - ax) + at(i + 1, j + 1)[k] * ax) * ay); }; };
    const big = field(3, 4), mid = field(6, 8);
    const pts = [];
    for (let r = 0; r <= R; r++) for (let q = 0; q <= C; q++) {
      const inner = q > 0 && q < C && r > 0 && r < R, u = (q + (inner ? (Math.random() - .5) * .7 : 0)) / C, v = (r + (inner ? (Math.random() - .5) * .7 : 0)) / R;
      const x = rect.left + u * rect.width, y = rect.top + v * rect.height, dx = x - cx, dy = y - cy, d = Math.hypot(dx, dy) || 1;
      const [b1, b2] = big(u, v), [m1, m2] = mid(u, v);
      // where this point ends up on the ball: pulled toward the middle, the outside bunching up at the lumpy rim
      const rr = ball * Math.tanh(d / half * 1.8) * (.86 + .18 * b1), ang = Math.atan2(dy, dx) + b2 * .45;
      pts.push({x, y, src: [(x - rect.left) * sx, (y - rect.top) * sy], tx: cx + Math.cos(ang) * rr, ty: cy + Math.sin(ang) * rr,
        wx: (b1 * .6 + m1 * .4), wy: (b2 * .6 + m2 * .4), lag: d / half * .22});
    }
    const tris = [];
    for (let r = 0; r < R; r++) for (let q = 0; q < C; q++) {
      const i = r * (C + 1) + q, j = i + 1, k = i + C + 1, l = k + 1, gl = Math.random() * .3;
      tris.push([i, j, k, gl], [j, l, k, gl * .5]);
    }
    const folds = [];
    for (let f = 0; f < 7; f++) {
      const kind = f % 3, line = [];
      if (kind === 0) { const r = 2 + Math.floor(Math.random() * (R - 3)); for (let q = 0; q <= C; q++) line.push(r * (C + 1) + q); }
      else if (kind === 1) { const q = 2 + Math.floor(Math.random() * (C - 3)); for (let r = 0; r <= R; r++) line.push(r * (C + 1) + q); }
      else { let q = Math.floor(Math.random() * C), r = 0; const dq = Math.random() < .5 ? 1 : -1; while (q >= 0 && q <= C && r <= R) { line.push(r * (C + 1) + q); q += dq; r++; } }
      folds.push({line, at: .12 + f * .07});
    }
    return {img, pts, tris, folds, cx, cy, ball, cell: rect.width / C, twist: (Math.random() < .5 ? -1 : 1) * (.35 + Math.random() * .25),
      toss: {dx: (n ? -1 : 1) * innerWidth * (.55 + Math.random() * .2) * (Math.random() < .5 ? 1 : -1), up: 140 + Math.random() * 80, spin: (Math.random() - .5) * 9}};
  });
  crinkleSound(1.1); setTimeout(whooshSound, 1150);
  const t0 = performance.now(), CRUMPLE = 1150, SQUEEZE = 140, TOSS = 650, light = [-.6, -.8];
  const frame = () => {
    const el = performance.now() - t0; c.setTransform(dpr, 0, 0, dpr, 0, 0); c.clearRect(0, 0, innerWidth, innerHeight);
    for (const sh of sheets) {
      const t = Math.min(1, el / CRUMPLE), sq = Math.min(1, Math.max(0, (el - CRUMPLE) / SQUEEZE)), u = Math.max(0, (el - CRUMPLE - SQUEEZE) / TOSS);
      c.save();
      // the hands twist it as they crush it; a last squeeze; then the toss
      const twist = sh.twist * (t * t), squish = 1 - .08 * Math.sin(sq * Math.PI);
      c.translate(sh.cx, sh.cy); c.rotate(twist); c.scale(squish, 1 / squish);
      if (u > 0) { c.rotate(-twist); c.translate(sh.toss.dx * u, -sh.toss.up * Math.sin(u * Math.PI) + u * u * innerHeight * .9); c.rotate(twist + sh.toss.spin * u); c.scale(1 - .3 * u, 1 - .3 * u); }
      c.translate(-sh.cx, -sh.cy);
      const pos = sh.pts.map(p => {
        const k = Math.min(1, Math.max(0, (t - p.lag) / (1 - p.lag)));
        const buckle = Math.sin(Math.min(1, k * 1.6) * Math.PI) * sh.cell * .9 * (1 - k * .5); // early soft wrinkles
        const e = k < .5 ? 4 * k ** 3 : 1 - (-2 * k + 2) ** 3 / 2;                           // then it folds in
        const lump = sh.ball * .16 * k;                                                         // a lumpy, crinkled ball
        return [p.x + (p.tx - p.x) * e + p.wx * (buckle + lump), p.y + (p.ty - p.y) * e + p.wy * (buckle + lump)];
      });
      // draw the facets, the ones folded toward you on top; flipped facets show the back of the paper
      const flipped = ([a, b, d]) => (pos[b][0] - pos[a][0]) * (pos[d][1] - pos[a][1]) - (pos[d][0] - pos[a][0]) * (pos[b][1] - pos[a][1]) < 0;
      const order = sh.tris.map((tr, i) => [i, tr[3] - (flipped(tr) ? 1 : 0)]).sort((a, b) => a[1] - b[1]); // backs underneath
      for (const [i] of order) {
        const [a, b, d] = sh.tris[i], A = pos[a], B = pos[b], D = pos[d];
        const area = (B[0] - A[0]) * (D[1] - A[1]) - (D[0] - A[0]) * (B[1] - A[1]);
        c.beginPath(); c.moveTo(A[0], A[1]); c.lineTo(B[0], B[1]); c.lineTo(D[0], D[1]); c.closePath();
        if (area < 0) { c.fillStyle = "#e9e2cf"; c.fill(); } // the back of the sheet
        else texTri(c, sh.img, [sh.pts[a].src, sh.pts[b].src, sh.pts[d].src], [A, B, D]);
        // light: a facet faces the lamp or away from it by the slope of the wrinkle under it; crushed facets sit in shadow
        const P = sh.pts, slope = ((P[b].wx - P[a].wx) + (P[d].wx - P[a].wx)) * light[0] + ((P[b].wy - P[a].wy) + (P[d].wy - P[a].wy)) * light[1];
        const crushed = Math.max(0, 1 - Math.abs(area) / (sh.cell * sh.cell * .45)), facet = slope * 1.6 + ((P[a].wx * 7 + P[b].wy * 5) % 1) * .12;
        const dark = Math.max(0, facet * .6 + crushed * .5) * Math.min(1, t * 1.6), bright = Math.max(0, -facet * .55) * Math.min(1, t * 1.6);
        if (dark > .01) { c.fillStyle = `rgba(48,36,22,${Math.min(.55, dark)})`; c.fill(); }
        if (bright > .01) { c.fillStyle = `rgba(255,253,246,${Math.min(.4, bright)})`; c.fill(); }
      }
      for (const fd of sh.folds) { // crease lines that appear one by one as the sheet is crushed
        const k = Math.min(1, Math.max(0, (t - fd.at) / .25)); if (!k) continue;
        c.beginPath(); fd.line.forEach((pi, j) => j ? c.lineTo(...pos[pi]) : c.moveTo(...pos[pi]));
        c.strokeStyle = `rgba(70,55,35,${.28 * k})`; c.lineWidth = 1; c.stroke();
        c.translate(.8, .8); c.strokeStyle = `rgba(255,255,250,${.35 * k})`; c.stroke(); c.translate(-.8, -.8); // its lit edge
      }
      if (t > .55) { // a soft shadow around the ball's rim as it closes up
        const k = (t - .55) / .45, gr = c.createRadialGradient(sh.cx, sh.cy, sh.ball * .3, sh.cx, sh.cy, sh.ball * 1.35);
        gr.addColorStop(0, "rgba(0,0,0,0)"); gr.addColorStop(1, `rgba(30,22,12,${.35 * k})`);
        c.globalCompositeOperation = "source-atop"; c.fillStyle = gr; c.fillRect(sh.cx - sh.ball * 2, sh.cy - sh.ball * 2, sh.ball * 4, sh.ball * 4); c.globalCompositeOperation = "source-over";
      }
      c.restore();
    }
    if (el < CRUMPLE + SQUEEZE + TOSS) requestAnimationFrame(frame); else ov.remove();
  };
  requestAnimationFrame(frame);
}
const snapPages = () => tentOn() ? [{canvas: $("tcv0"), flip: false}, {canvas: $("tcv1"), flip: true}].map(p => ({...p, rect: p.canvas.getBoundingClientRect()}))
  : [{canvas: cv, rect: cv.getBoundingClientRect(), flip: false}];
function pageTurn(el) { // flip a copy of el away like a notebook page; call it just before el is hidden
  if (reduceMotion() || !el || el.classList.contains("hidden")) return;
  const r = el.getBoundingClientRect(); if (!r.width) return;
  const copy = el.cloneNode(true); copy.removeAttribute("id"); copy.querySelectorAll("[id]").forEach(n => n.removeAttribute("id"));
  copy.querySelectorAll("input, select, button").forEach(n => { n.removeAttribute("name"); }); // a copied radio would steal the real one's choice
  const from = el.querySelectorAll("canvas"), to = copy.querySelectorAll("canvas");
  to.forEach((cnv, i) => { try { cnv.getContext("2d").drawImage(from[i], 0, 0); } catch (e) {} });
  const wrap = document.createElement("div"); wrap.className = "fxTurn";
  Object.assign(copy.style, {position: "fixed", left: r.left + "px", top: r.top + "px", width: r.width + "px", height: r.height + "px", margin: 0, overflow: "hidden", transformOrigin: "0 50%"});
  wrap.appendChild(copy); document.body.appendChild(wrap);
  if (ac && ac.state === "running") { const t = ac.currentTime; noiseBurst(t, .35, "bandpass", 1600, .14, .9, 600); noiseBurst(t + .28, .12, "lowpass", 900, .1, .7); }
  const shade = document.createElement("div"); shade.className = "fxTurnShade"; copy.appendChild(shade);
  copy.animate([{transform: "perspective(1400px) rotateY(0deg)"}, {transform: "perspective(1400px) rotateY(-28deg)", offset: .25}, {transform: "perspective(1400px) rotateY(-112deg)"}],
    {duration: 720, easing: "cubic-bezier(.45,.05,.55,.95)", fill: "forwards"}).onfinish = () => wrap.remove();
  shade.animate([{opacity: 0}, {opacity: .55}], {duration: 720, fill: "forwards"});
}


// ---------- career: rank, ribbons and skill badges (user, 2026-11-04; ships with Full Arsenal) ----------
// Player 1's career builds over every match: service points promote them from Private to General of the Army, each
// medal type adds a ribbon to their rack, and skill badges come in Basic / Senior / Master. All are our own pen-drawn
// designs (generic chevrons, bars, leaves, eagle and stars; no official insignia or real ribbon patterns).
// Service points per rank (doubled 2026-11-04 so a first win doesn't always mean a promotion).
const CAREER_RANKS = [
  // (user, 2026-11-05: "service points and medals and skill badges get harder ... not all in like a week". A win is
  // about 250 points, so General of the Army is about 1,000 wins; the first stripe still comes in a battle or two.)
  ["Private", 0, "e", 0, 0], ["Private First Class", 300, "e", 1, 1], ["Corporal", 1000, "e", 2, 0], ["Sergeant", 2500, "e", 3, 0],
  ["Staff Sergeant", 4500, "e", 3, 1], ["Sergeant First Class", 7500, "e", 3, 2], ["Master Sergeant", 11500, "e", 3, 3],
  ["Sergeant Major", 16500, "e", 3, 3, 1], ["Second Lieutenant", 23000, "bar", 1, "gold"], ["First Lieutenant", 31000, "bar", 1, "silver"],
  ["Captain", 41000, "bar", 2, "silver"], ["Major", 54000, "leaf", "gold"], ["Lieutenant Colonel", 70000, "leaf", "silver"],
  ["Colonel", 90000, "eagle"], ["Brigadier General", 115000, "stars", 1], ["Major General", 145000, "stars", 2],
  ["Lieutenant General", 180000, "stars", 3], ["General", 215000, "stars", 4], ["General of the Army", 250000, "stars", 5],
];
const rankOf = pts => { let k = 0; CAREER_RANKS.forEach((r, i) => { if (pts >= r[1]) k = i; }); return k; };
// Skill badges: [id, name, stat, tiers (counts for Basic/Senior/Master, or one count), what earns it, Full Arsenal only?]
const BADGES = [
  ["marksman", "Marksman", "hits", [25, 250, 1000], "hits on the enemy", false],
  ["infantry", "Infantry", "wins", [5, 50, 250], "battles won", false],
  ["parachutist", "Parachutist", "drops", [5, 50, 200], "reinforcements dropped in for you", false],
  ["gunner", "Machine Gunner", "mgKills", [10, 75, 300], "soldiers taken out with a burst", false],
  ["demolition", "Demolitions", "forts", [5, 40, 150], "enemy forts turned to rubble", false],
  ["medic", "Combat Medic", "scratches", [5, 40, 150], "soldiers who shook off a scratch", false],
  ["drill", "Drill Sergeant", "bootcamp", [1], "Boot Camp finished", false],
  ["pathfinder", "Pathfinder", "mapsWon", [5], "a win on every battlefield", true],
  ["diver", "Diver", "wetWins", [1, 10, 30], "wins with a soldier wading in the river", true],
  ["ranger", "Ranger", "generalWins", [1, 10, 30], "wins against the General", true],
  ["onemanarmy", "One-Man Army", "flawless", [1, 10, 30], "wins without losing a single soldier", true],
  ["brass", "Brass Hunter", "brassKills", [5, 25, 100], "took out the enemy's namesake", false],
];
const TIER = ["Basic", "Senior", "Master"];
const badgeTier = (b, st) => b[3].filter(n => (st[b[2]] | 0) >= n).length; // 0 = not yet
const INK_PEN = "#24324f", GOLDC = "#d9a43b", SILVERC = "#b9c0c8", BRONZEC = "#c08a4e";
function insigniaSvg(k, size = 56) {
  const r = CAREER_RANKS[k], kind = r[2], g = [];
  const chevron = (y, w = 30) => `<path d="M${28 - w / 2} ${y + 9} L28 ${y} L${28 + w / 2} ${y + 9}" fill="none" stroke="${INK_PEN}" stroke-width="4.2" stroke-linejoin="round"/><path d="M${28 - w / 2} ${y + 9} L28 ${y} L${28 + w / 2} ${y + 9}" fill="none" stroke="${GOLDC}" stroke-width="2"/>`;
  const rocker = y => `<path d="M13 ${y} Q28 ${y + 9} 43 ${y}" fill="none" stroke="${INK_PEN}" stroke-width="4.2"/><path d="M13 ${y} Q28 ${y + 9} 43 ${y}" fill="none" stroke="${GOLDC}" stroke-width="2"/>`;
  const star = (cx, cy, rr, fill) => { let d = ""; for (let i = 0; i < 10; i++) { const a = i * Math.PI / 5 - Math.PI / 2, q = i % 2 ? rr * .42 : rr; d += (i ? "L" : "M") + (cx + Math.cos(a) * q).toFixed(1) + " " + (cy + Math.sin(a) * q).toFixed(1); } return `<path d="${d}Z" fill="${fill}" stroke="${INK_PEN}" stroke-width="1.3" stroke-linejoin="round"/>`; };
  if (kind === "e") {
    if (!r[3]) g.push(`<circle cx="28" cy="28" r="14" fill="none" stroke="${INK_PEN}" stroke-width="2" stroke-dasharray="3 3"/>`);
    for (let i = 0; i < r[3]; i++) g.push(chevron(10 + i * 8));
    for (let i = 0; i < (r[4] || 0); i++) g.push(rocker(36 + i * 6));
    if (r[5]) g.push(star(28, 33, 5, GOLDC));
  } else if (kind === "bar") {
    for (let i = 0; i < r[3]; i++) g.push(`<rect x="${r[3] > 1 ? 14 + i * 16 : 22}" y="12" width="12" height="32" rx="2" fill="${r[4] === "gold" ? GOLDC : SILVERC}" stroke="${INK_PEN}" stroke-width="1.6"/>`);
  } else if (kind === "leaf") {
    g.push(`<path d="M28 8 C40 14 44 30 28 48 C12 30 16 14 28 8Z" fill="${r[3] === "gold" ? GOLDC : SILVERC}" stroke="${INK_PEN}" stroke-width="1.6"/><path d="M28 12 V46 M28 22 L20 18 M28 22 L36 18 M28 32 L19 28 M28 32 L37 28" stroke="${INK_PEN}" stroke-width="1.1" fill="none"/>`);
  } else if (kind === "eagle") {
    g.push(`<path d="M28 18 C22 12 10 12 4 18 C12 18 16 22 18 26 C14 26 10 30 9 34 C15 31 20 31 24 33 L22 44 L28 40 L34 44 L32 33 C36 31 41 31 47 34 C46 30 42 26 38 26 C40 22 44 18 52 18 C46 12 34 12 28 18Z" fill="${SILVERC}" stroke="${INK_PEN}" stroke-width="1.5" stroke-linejoin="round"/><circle cx="28" cy="16" r="3.2" fill="${SILVERC}" stroke="${INK_PEN}" stroke-width="1.3"/>`);
  } else {
    const n = r[3], rr = n > 3 ? 7 : 9, gap = n > 3 ? 10.5 : 14;
    for (let i = 0; i < n; i++) g.push(star(28 + (i - (n - 1) / 2) * gap, 28 + (n === 5 ? (i % 2 ? 6 : -4) : 0), rr, SILVERC));
  }
  return `<svg width="${size}" height="${size}" viewBox="0 0 56 56" aria-hidden="true">${g.join("")}</svg>`;
}
function badgeSvg(id, tier, size = 54) {
  const metal = [SILVERC, SILVERC, SILVERC, GOLDC][tier] || SILVERC, k = INK_PEN, sw = `stroke="${k}" stroke-width="1.6" stroke-linejoin="round" stroke-linecap="round"`;
  const art = {
    marksman: `<path d="M8 38 L48 18 M8 18 L48 38" ${sw} stroke-width="4.5"/><path d="M8 38 L48 18 M8 18 L48 38" stroke="${metal}" stroke-width="2.2"/><circle cx="28" cy="28" r="7" fill="${metal}" ${sw}/><circle cx="28" cy="28" r="2.4" fill="${k}"/>`,
    infantry: `<rect x="6" y="22" width="44" height="12" rx="2" fill="#2f5aa8" ${sw}/><path d="M10 28 H46" stroke="${metal}" stroke-width="3"/><path d="M40 26 L48 28 L40 30" fill="${metal}" ${sw}/>`,
    parachutist: `<path d="M16 20 C16 10 40 10 40 20 Z" fill="${metal}" ${sw}/><path d="M16 20 L28 34 L40 20 M24 20 L28 34 L32 20" fill="none" ${sw}/><path d="M28 34 C18 34 8 30 4 24 C10 36 20 40 28 38 C36 40 46 36 52 24 C48 30 38 34 28 34Z" fill="${metal}" ${sw}/>`,
    gunner: `<rect x="8" y="22" width="26" height="8" rx="2" fill="${metal}" ${sw}/><path d="M34 26 H50 M14 30 L10 40 M26 30 L30 40" ${sw} stroke-width="2.6"/><path d="M18 22 V16 H26 V22" fill="${metal}" ${sw}/>`,
    demolition: `<circle cx="28" cy="32" r="13" fill="${metal}" ${sw}/><path d="M28 19 C30 12 36 10 40 12" fill="none" ${sw}/><path d="M40 12 l3 -4 M42 14 l5 -1 M39 10 l0 -5" stroke="#d94a2b" stroke-width="2" stroke-linecap="round"/><path d="M21 28 C22 24 25 22 28 22" stroke="#fff" stroke-width="2" fill="none" opacity=".7"/>`,
    medic: `<g transform="rotate(-35 28 28)"><rect x="6" y="20" width="44" height="16" rx="8" fill="${metal}" ${sw}/><rect x="20" y="22" width="16" height="12" rx="2" fill="#f4ece0" ${sw}/><circle cx="12" cy="26" r=".9" fill="${k}"/><circle cx="12" cy="30" r=".9" fill="${k}"/><circle cx="44" cy="26" r=".9" fill="${k}"/><circle cx="44" cy="30" r=".9" fill="${k}"/></g>`,
    drill: `<ellipse cx="28" cy="36" rx="24" ry="7" fill="${metal}" ${sw}/><path d="M16 34 C16 18 20 12 28 12 C36 12 40 18 40 34 Z" fill="${metal}" ${sw}/><path d="M22 14 L28 22 L34 14" fill="none" ${sw}/><path d="M16 31 H40" stroke="#7a4b23" stroke-width="2.4"/>`,
    pathfinder: `<circle cx="28" cy="28" r="18" fill="${metal}" ${sw}/><path d="M28 14 L32 28 L28 42 L24 28 Z" fill="#d94a2b" ${sw}/><path d="M28 28 L24 28 L28 42 Z" fill="${k}"/><circle cx="28" cy="28" r="2" fill="#fff"/>`,
    diver: `<circle cx="28" cy="26" r="16" fill="${metal}" ${sw}/><circle cx="28" cy="26" r="8" fill="#9ccbe8" ${sw}/><circle cx="14" cy="26" r="3.5" fill="${metal}" ${sw}/><circle cx="42" cy="26" r="3.5" fill="${metal}" ${sw}/><path d="M14 44 Q20 40 26 44 T38 44 T50 44" fill="none" stroke="#4f8fd1" stroke-width="2"/>`,
    ranger: `<path d="M6 30 C14 20 42 20 50 30 L46 38 C40 32 16 32 10 38 Z" fill="#2b2a27" ${sw}/><text x="28" y="33" font-size="8.5" text-anchor="middle" fill="${GOLDC}" font-family="Stardos Stencil, monospace" font-weight="700" transform="rotate(0)">RANGER</text>`,
    brass: `<path d="M8 36 C8 24 16 16 28 16 C40 16 48 24 48 36 Z" fill="${metal}" ${sw}/><rect x="6" y="34" width="44" height="7" rx="3.5" fill="#2b2a27" ${sw}/><path d="M12 30 H44" stroke="${GOLDC}" stroke-width="3"/><path d="M28 18 L29.8 22.6 L34.6 23 L30.9 26 L32 30.6 L28 28.2 L24 30.6 L25.1 26 L21.4 23 L26.2 22.6 Z" fill="${GOLDC}" ${sw} stroke-width="1"/>`,
    onemanarmy: `<circle cx="28" cy="28" r="20" fill="${GOLDC}" ${sw}/><circle cx="28" cy="18" r="4" fill="none" ${sw}/><path d="M28 22 V34 M20 27 L36 27 M28 34 L22 43 M28 34 L34 43" fill="none" ${sw} stroke-width="2"/><path d="M36 27 L46 23" ${sw} stroke-width="2.4"/>`,
  }[id] || "";
  // Senior: a star above. Master: a star in a wreath (the real badges' idea, drawn our own way).
  const extra = tier >= 2 ? `<path d="M28 1 l1.8 3.6 4 .6 -2.9 2.8 .7 4 -3.6 -1.9 -3.6 1.9 .7 -4 -2.9 -2.8 4 -.6Z" fill="${GOLDC}" stroke="${k}" stroke-width=".8"/>` : "";
  const wreath = tier >= 3 ? `<path d="M10 46 C4 38 4 26 8 18 M46 46 C52 38 52 26 48 18" fill="none" stroke="#5d7a3a" stroke-width="2.4"/><path d="M8 40 l-4 -1 M7 32 l-4 -1 M8 24 l-4 -2 M48 40 l4 -1 M49 32 l4 -1 M48 24 l4 -2" stroke="#5d7a3a" stroke-width="2.2" stroke-linecap="round"/>` : "";
  return `<svg width="${size}" height="${size}" viewBox="0 -2 56 60" aria-hidden="true">${wreath}${art}${extra}</svg>`;
}
// One ribbon per medal type, in our own colour stripes; repeats add a bronze star, five repeats a silver one.
function ribbonSvg(title, n) {
  let h = 0; for (const ch of title) h = (h * 31 + ch.charCodeAt(0)) >>> 0;
  const pal = ["#b3261e", "#1f4fa8", "#e3b341", "#1e7a46", "#6a3fa0", "#fbf8ef", "#c25a12", "#127c87", "#2b2a27"];
  const a = pal[h % 9], b = pal[(h >> 4) % 9 === h % 9 ? (h + 3) % 9 : (h >> 4) % 9], c = pal[(h >> 8) % 9];
  const stripes = [a, b, c, b, a].map((col, i) => `<rect x="${[0, 7, 14, 30, 37][i]}" y="0" width="${[7, 7, 16, 7, 7][i]}" height="12" fill="${col}"/>`).join("");
  const extra = n - 1, silver = Math.floor(extra / 5), bronze = extra % 5, stars = [];
  for (let i = 0; i < silver + bronze && i < 4; i++) stars.push(`<path transform="translate(${22 + (i - (Math.min(4, silver + bronze) - 1) / 2) * 7} 6) scale(.55)" d="M0 -5 l1.5 3 3.3 .5 -2.4 2.3 .6 3.3 -3 -1.6 -3 1.6 .6 -3.3 -2.4 -2.3 3.3 -.5Z" fill="${i < silver ? SILVERC : BRONZEC}" stroke="#2b2a27" stroke-width=".8"/>`);
  return `<svg width="44" height="12" viewBox="0 0 44 12" aria-hidden="true"><title>${title}${n > 1 ? " \u00d7" + n : ""}</title>${stripes}${stars.join("")}<rect x=".5" y=".5" width="43" height="11" fill="none" stroke="#2b2a27" stroke-width="1"/></svg>`;
}
// What a finished match adds to Player 1's career.
function careerFromMatch(winner) {
  const me = meIdx(), ev = replay.events, mine = ev.filter(e => e.shot && e.who === me), theirs = ev.filter(e => e.shot && e.who === 1 - me);
  const c = {
    hits: mine.filter(e => e.res.type === "soldier" || e.res.type === "fort").length,
    mgKills: mine.filter(e => e.shot.fling).reduce((a, e) => a + (e.killed ? e.killed.length : 0), 0),
    forts: mine.filter(e => e.fortHit && e.fortHp === 0).length,
    scratches: theirs.filter(e => e.res.type === "scratch").length,
    drops: ev.filter(e => e.reinforce && e.who === me).length,
    brassKills: vsCpu() || opts.online ? mine.filter(e => e.res.namesake).length : 0, // a friend sitting next to you doesn't count: only the computer or an online foe
  };
  const won = winner === me;
  c.points = (won ? 120 : 30) + c.hits * 12 + c.forts * 60 + c.mgKills * 10 + (opts.level === "general" && vsCpu() ? 40 : 0);
  return {c, won, flawless: won && players[me].soldiers.every(u => u.alive), map: opts.map, wet: won && players[me].soldiers.some(u => u.alive && u.wading), // Diver: one of yours held the river (no one can stand in a lake)
    beatGeneral: won && vsCpu() && opts.level === "general", bootcamp: !!opts.bootcamp};
}
function careerStats(r) { const st = {...(r.stats || {})}; st.wins = r.wins | 0; st.mapsWon = Object.keys(r.mapsWon || {}).length; return st; }
// Badge ids and tiers newly reached between two stat snapshots.
function newBadges(before, after) {
  return BADGES.filter(b => !b[5] || fullArsenal()).map(b => [b, badgeTier(b, before), badgeTier(b, after)]).filter(([, a, z]) => z > a);
}

// ---------- service record ----------
// Player 1 is this phone's owner. Their wins and every medal they earn are kept under a paperWars key, which the
// iPhone app mirrors to the player's own iCloud (user, 2026-11-03: "the winner gets their awards as part of their account").
const RECORD_KEY = "paperWarsRecord";
// Medals that can't be won any more stay in the cabinet only for players who already earned them (rockslides were removed 2026-11-05).
const RETIRED_MEDALS = ["Avalanche!"];
function loadRecord() {
  const obj = v => v && typeof v === "object" ? v : {};
  try { const r = JSON.parse(localStorage.getItem(RECORD_KEY)); if (r && typeof r === "object") return {wins: r.wins | 0, losses: r.losses | 0, medals: obj(r.medals), stats: obj(r.stats), points: r.points | 0, mapsWon: obj(r.mapsWon)}; } catch (e) {}
  return {wins: 0, losses: 0, medals: {}, stats: {}, points: 0, mapsWon: {}};
}
function saveRecord(r) { try { localStorage.setItem(RECORD_KEY, JSON.stringify(r)); } catch (e) {} }
const medalTotal = r => Object.values(r.medals).reduce((a, b) => a + (b | 0), 0);
function recordMatch(winner, medals) {
  const me = meIdx(), r = loadRecord(), mine = medals.filter(m => m.who === me), before = careerStats(r), rankBefore = rankOf(r.points);
  if (winner === me) r.wins++; else r.losses++;
  mine.forEach(m => r.medals[m.title] = (r.medals[m.title] | 0) + 1);
  // career: stats, service points, maps won, special feats
  const m = careerFromMatch(winner), st = r.stats;
  ["hits", "mgKills", "forts", "scratches", "drops", "brassKills"].forEach(k => st[k] = (st[k] | 0) + m.c[k]);
  if (m.won && MAPS[m.map] && !MAPS[m.map].campaign) r.mapsWon[m.map] = 1; // holiday maps don't count toward Pathfinder
  if (m.wet) st.wetWins = (st.wetWins | 0) + 1;
  if (m.beatGeneral) st.generalWins = (st.generalWins | 0) + 1;
  if (m.bootcamp) st.bootcamp = 1;
  if (m.flawless && fullArsenal()) { st.flawless = (st.flawless | 0) + 1; r.medals["One-Man Army"] = (r.medals["One-Man Army"] | 0) + 1; }
  const earned = newBadges(before, careerStats(r));
  r.points += m.c.points + earned.reduce((a, [, x, z]) => a + (z - x) * 50, 0);
  saveRecord(r); updateCabCount();
  showCareerNews(rankBefore, rankOf(r.points), earned, m.c.points);
  const you = vsCpu() || onlineOn() ? "your" : `${players[0].name}'s`;
  const got = [winner === me ? "a victory" : "", mine.length ? `${mine.length} medal${mine.length > 1 ? "s" : ""}` : ""].filter(Boolean).join(" and ");
  $("recordNote").innerHTML = (got ? `<b>${got[0].toUpperCase() + got.slice(1)}</b> added to ${you} service record. ` : "") +
    `Record: ${r.wins} win${r.wins === 1 ? "" : "s"}, ${r.losses} loss${r.losses === 1 ? "" : "es"}, ${medalTotal(r)} medal${medalTotal(r) === 1 ? "" : "s"}.`;
}
// ---------- rivalry record (1.2) ----------
// Online matches only. Kept per opponent call-sign pid (a rerolled call sign is still the same rival): {tag, wins, losses,
// poops, roasts, last}. Poops and roasts are lifetime fun counts of what happened in your battles with them. A paperWars
// key, so the iPhone app mirrors it to iCloud. Forfeits never count.
const RIVALS_KEY = "paperWarsRivals", RIVALS_KEEP = 50, RIVALS_SHOWN = 10;
function loadRivals() {
  let o = null; try { o = JSON.parse(localStorage.getItem(RIVALS_KEY)); } catch (e) {}
  const out = {};
  if (o && typeof o === "object") Object.keys(o).forEach(k => { const v = o[k]; if (!v || typeof v !== "object") return;
    out[k] = {tag: String(v.tag || "A friend").slice(0, 60), wins: v.wins | 0, losses: v.losses | 0, poops: v.poops | 0, roasts: v.roasts | 0, last: +v.last || 0}; });
  return out;
}
function recordRival(pid, tag, won, poops, roasts) {
  const all = loadRivals(), e = all[pid] || {tag: "", wins: 0, losses: 0, poops: 0, roasts: 0, last: 0};
  e.tag = String(tag || e.tag || "A friend").slice(0, 60);
  if (won) e.wins++; else e.losses++;
  e.poops += poops | 0; e.roasts += roasts | 0; e.last = Date.now(); all[pid] = e;
  const keep = Object.keys(all).sort((a, b) => all[b].last - all[a].last).slice(0, RIVALS_KEEP), out = {};
  keep.forEach(k => out[k] = all[k]);
  try { localStorage.setItem(RIVALS_KEY, JSON.stringify(out)); } catch (err) {}
  return e;
}
const rivalLine = pid => { const e = loadRivals()[pid]; return e ? `You vs ${e.tag}: ${e.wins}\u2013${e.losses}` : ""; };
function rivalCounts(events) { // what happened in a battle: soldiers who pooped (either side), turkeys roasted
  const ev = (events || []).filter(e => e && e.shot && e.res);
  return {poops: ev.filter(e => e.res.fart && e.res.fart.poop).length, roasts: ev.filter(e => e.res.type === "turkey").length};
}
function renderRivals() {
  const all = loadRivals(), ids = Object.keys(all).sort((a, b) => all[b].last - all[a].last).slice(0, RIVALS_SHOWN), box = $("cabRivals");
  box.innerHTML = ""; $("cabRivalsBox").classList.toggle("hidden", !ids.length);
  ids.forEach(id => { const e = all[id], d = document.createElement("div"), b = document.createElement("b"), w = document.createElement("span"), n = document.createElement("small");
    d.className = "rivalRow"; b.textContent = e.tag; w.textContent = `${e.wins}\u2013${e.losses}`;
    n.textContent = `${e.poops} Code Brown${e.poops === 1 ? "" : "s"} \u00b7 ${e.roasts} turkey roast${e.roasts === 1 ? "" : "s"}`;
    d.append(b, w, n); box.appendChild(d); });
}
function showCareerNews(r0, r1, earned, pts) {
  const box = $("careerNews"); box.innerHTML = ""; box.classList.toggle("hidden", r1 === r0 && !earned.length);
  if (r1 > r0) {
    const d = document.createElement("div"); d.className = "promo";
    d.innerHTML = `${insigniaSvg(r1, 64)}<div><small>PROMOTED</small><b>${CAREER_RANKS[r1][0]}</b></div>`; box.appendChild(d);
    setTimeout(() => phase === "over" && sound("victory"), 2400);
  }
  earned.forEach(([b, , z], i) => {
    const d = document.createElement("div"); d.className = "badgeNew"; d.style.animationDelay = `${2.6 + i * .5}s`;
    d.innerHTML = `${badgeSvg(b[0], z, 46)}<span><small>${b[3].length > 1 ? TIER[z - 1] + " " : ""}SKILL BADGE</small><b>${b[1]}</b></span>`; box.appendChild(d);
  });
}
function updateCabCount() { const n = medalTotal(loadRecord()); $("cabCount").textContent = n ? `(${n})` : ""; }
function showCabinet() {
  const r = loadRecord(), grid = $("cabGrid"); grid.innerHTML = "";
  const k = rankOf(r.points), next = CAREER_RANKS[k + 1], st = careerStats(r);
  $("cabRank").innerHTML = `${insigniaSvg(k, 72)}<div><b>${CAREER_RANKS[k][0]}</b><small>${r.points} service points${next ? ` &middot; ${next[1] - r.points} to ${next[0]}` : " &middot; the top of the army"}</small>
    ${next ? `<span class="bar"><i style="width:${Math.round((r.points - CAREER_RANKS[k][1]) / (next[1] - CAREER_RANKS[k][1]) * 100)}%"></i></span>` : ""}</div>`;
  const rib = Object.entries(r.medals).filter(([, n]) => n > 0);
  $("cabRibbons").innerHTML = rib.length ? rib.map(([t, n]) => ribbonSvg(t, n)).join("") : `<small class="empty">Win medals to earn ribbons.</small>`;
  $("cabBadges").innerHTML = BADGES.map(b => {
    const z = badgeTier(b, st), lockedPack = b[5] && !fullArsenal(), next = b[3][z];
    return `<div class="cab${z ? "" : " locked"}">${badgeSvg(b[0], Math.max(1, z), 50)}<b>${b[1]}</b><small>${[z ? (b[3].length > 1 ? TIER[z - 1] : "Earned") : lockedPack ? "Full Arsenal" : "", next ? `${st[b[2]] | 0}/${next} ${b[4]}` : ""].filter(Boolean).join(" &middot; ")}</small></div>`;
  }).join("");
  $("cabStats").textContent = `${r.wins} win${r.wins === 1 ? "" : "s"} · ${r.losses} loss${r.losses === 1 ? "" : "es"} · ${medalTotal(r)} medal${medalTotal(r) === 1 ? "" : "s"}`;
  Object.keys(TROPHIES).filter(t => !RETIRED_MEDALS.includes(t) || r.medals[t] | 0).sort((a, b) => (r.medals[b] | 0 ? 1 : 0) - (r.medals[a] | 0 ? 1 : 0)).forEach(t => {
    const n = r.medals[t] | 0, d = document.createElement("div"); d.className = "cab" + (n ? "" : " locked");
    d.innerHTML = `${trophySvg(t, INK[0], 50)}<b>${n ? t : "???"}</b>${n > 1 ? `<span class="n">&times;${n}</span>` : ""}`;
    grid.appendChild(d);
  });
  renderRivals();
  $("cabinet").classList.remove("hidden");
}

// ---------- maps ----------
// A map is drawn on Player 1's half; Player 2's half is its mirror image. So a rock you see on your own half
// sits exactly where your shots land on theirs, and the terrain is fair for both sides.
//   Boulders block a shot ("ping!") and hide soldiers behind them from ink bleed.
//   Mountains block a shot like a boulder and hide soldiers behind them (no rockslides since 2026-11-05).
//   Water splashes onto the shore, so a dot in water hits soldiers standing close to it, and its ink spreads further.
const SLIDE = 64, SPLASH = 18, WET_BLEED = 1.5;
const rock = (x, y, r) => ({kind: "rock", x, y, r});
const mountain = (x, y, w, h) => ({kind: "mountain", x, y, w, h}); // y is the base; the peak points at the crease
// Each map is named after a real WW1 or WW2 battle whose ground it looks like (user, 2026-11-03). What each map is made of. The pieces are scattered at random every match (user, 2026-11-03), never touching.
const MAPS = {
  plain:    {name: "No Man's Land", spec: []},
  boulders: {name: "Monte Cassino", spec: ["rock", "rock", "rock", "rock", "rock", "rock", "rock"]},
  pass:     {name: "Kasserine Pass", spec: ["mountain", "mountain", "rock", "rock", "rock"]},
  river:    {name: "The Somme", spec: ["river", "mountain", "rock", "rock", "rock"]},
  lake:     {name: "Masurian Lakes", spec: ["lake", "mountain", "rock", "rock", "rock"]},
  // Operation Drumstick (1.1): hay bales and pumpkins are cover, exactly like boulders.
  harvest:  {name: "Harvest Field", campaign: "drumstick", spec: ["hay", "hay", "hay", "pumpkin", "pumpkin", "pumpkin"]},
  // Operation Mistletoe (1.2): three snow maps; "Surprise me" picks one of them.
  // Snowmen and Christmas trees are cover, exactly like boulders; a dot knocks a snowman's head off (once).
  bastogne: {name: "Bastogne", campaign: "mistletoe", spec: ["tree", "tree", "tree", "snowman", "snowman", "snowman"]},
  frozen:   {name: "Frozen Lake", campaign: "mistletoe", ice: true, spec: ["lake", "tree", "tree", "snowman", "snowman"]},
  blizzard: {name: "Ardennes Blizzard", campaign: "mistletoe", snowing: true, spec: ["tree", "tree", "snowman", "snowman", "snowman", "tree"]},
};
const mistletoeOn = () => !!(opts && opts.campaign === "mistletoe");
const snowingOn = () => mistletoeOn() && !!(MAPS[opts.map] || {}).snowing; // Ardennes Blizzard: snow falls all match (just for show)
const campaignMapIds = id => Object.keys(MAPS).filter(k => MAPS[k].campaign === id); // a holiday campaign's own maps
const crop = f => !!f && (f.kind === "hay" || f.kind === "pumpkin" || f.kind === "snowman" || f.kind === "tree"); // holiday cover: same rules as boulders
// Each piece as a circle that must stay clear of the others. A mountain's circle covers its rockslide zone too.
function footprint(f) {
  if (f.kind === "rock" || crop(f)) return {x: f.x, y: f.y, r: f.r};
  if (f.kind === "lake") return {x: f.x, y: f.y, r: Math.max(f.rx, f.ry)};
  if (f.kind === "mountain") return {x: f.x, y: f.y - f.h / 2 + SLIDE / 2, r: Math.max(f.w / 2, (f.h + SLIDE) / 2)};
}
function overlaps(a, b, gap = 14) {
  if (a.kind === "river" || b.kind === "river") {
    const river = a.kind === "river" ? a : b, other = footprint(a.kind === "river" ? b : a);
    return river.pts.some((p, i) => i && segDist(other.x, other.y, [...river.pts[i - 1], ...p]) < other.r + river.w / 2 + gap);
  }
  const fa = footprint(a), fb = footprint(b);
  return Math.hypot(fa.x - fb.x, fa.y - fb.y) < fa.r + fb.r + gap;
}
const between = (a, b) => a + Math.random() * (b - a);
function makePiece(kind) {
  if (kind === "rock") { const r = between(13, 22); return rock(between(r + 8, W - r - 8), between(50, H - 40), r); }
  if (kind === "snowman" || kind === "tree") { const r = kind === "snowman" ? between(14, 19) : between(15, 21); return {kind, x: between(r + 8, W - r - 8), y: between(50, H - 40), r}; }
  if (kind === "hay" || kind === "pumpkin") { const r = kind === "hay" ? between(16, 22) : between(12, 17); return {kind, x: between(r + 8, W - r - 8), y: between(50, H - 40), r}; }
  if (kind === "mountain") { const w = between(90, 125), h = between(60, 92); return mountain(between(w / 2 + 6, W - w / 2 - 6), between(h + 45, H - SLIDE), w, h); }
  if (kind === "lake") { const rx = between(55, 75), ry = between(38, 48); return {kind: "lake", x: between(rx + 12, W - rx - 12), y: between(ry + 60, H - ry - 40), rx, ry}; }
  if (kind === "river") { const y0 = between(170, 320); return {kind: "river", w: 30, pts: [0, 72, 144, 216, 288, 360].map(x => [x, y0 + between(-24, 24)])}; }
}
// A fresh layout for Player 1's half; Player 2 gets its mirror image.
function generateMap(id) {
  const out = [];
  for (const kind of MAPS[id].spec) {
    for (let tries = 0; tries < 300; tries++) {
      const f = makePiece(kind);
      if (!out.some(o => overlaps(f, o))) { out.push(f); break; }
    }
  }
  return out;
}
const mirrorMap = feats => feats.map(f => f.kind === "river" ? {...f, pts: f.pts.map(([x, y]) => [W - x, y])} : {...f, x: W - f.x});
function terrainAt(T, x, y) {
  for (const f of T || []) {
    if ((f.kind === "rock" || crop(f)) && Math.hypot(x - f.x, y - f.y) < f.r) return f;
    if (f.kind === "mountain" && y <= f.y && y >= f.y - f.h && Math.abs(x - f.x) <= f.w / 2 * (y - (f.y - f.h)) / f.h) return f;
    if (f.kind === "lake" && ((x - f.x) / f.rx) ** 2 + ((y - f.y) / f.ry) ** 2 < 1) return f;
    if (f.kind === "river" && f.pts.some((p, i) => i && segDist(x, y, [...f.pts[i - 1], ...p]) < f.w / 2)) return f;
  }
  return null;
}
const solid = f => !!f && (f.kind === "rock" || f.kind === "mountain" || crop(f));
const wet = f => !!f && (f.kind === "lake" || f.kind === "river");
// Ink can't seep through stone: a rock or mountain between the blot and a soldier keeps them hidden.
function sightBlocked(T, x1, y1, x2, y2) {
  const start = terrainAt(T, x1, y1), n = Math.ceil(Math.hypot(x2 - x1, y2 - y1) / 4);
  for (let k = 1; k < n; k++) { const f = terrainAt(T, x1 + (x2 - x1) * k / n, y1 + (y2 - y1) * k / n); if (solid(f) && f !== start) return true; }
  return false;
}
// Nothing stands on rocks or mountains or in a lake. Soldiers may wade into a river (user, 2026-11-04); forts may not.
// (Next edition: boats for lakes and oceans, and tanks that fire over mountains and boulders.)
function clearOfTerrain(T, pos, isFort) {
  const s = sc(), pts = isFort
    ? [[pos.x - 22 * s, pos.y], [pos.x + 22 * s, pos.y], [pos.x, pos.y + 15 * s], [pos.x - 22 * s, pos.y + 30 * s], [pos.x + 22 * s, pos.y + 30 * s]]
    : [[pos.x, pos.y + 6 * s], [pos.x, pos.y + 20 * s], [pos.x, pos.y + 40 * s], [pos.x - 8 * s, pos.y + 16 * s], [pos.x + 8 * s, pos.y + 16 * s]];
  return pts.every(([x, y]) => { const f = terrainAt(T, x, y); return !f || (!isFort && f.kind === "river"); });
}
// A soldier whose feet are in a river is drawn wading, waist-deep.
const wadingAt = (T, pos) => { const s = sc(), f = terrainAt(T, pos.x, pos.y + 34 * s); return !!f && f.kind === "river"; };
// Below a mountain: who a rockslide buries.
const inSlide = (f, x, y) => Math.abs(x - f.x) < f.w / 2 && y > f.y - 6 && y < f.y + SLIDE;

// heads: in a replay, which snowmen (by index) have lost their head by this shot; live play reads each snowman's flag.
// ice: Frozen Lake draws its lake as ice (the rules are a lake's).
function drawTerrain(c, T, heads = null, ice = null) {
  const pencil = "#5f5b52", iced = ice != null ? ice : !!(mistletoeOn() && (MAPS[opts.map] || {}).ice);
  const waterInk = iced ? "#8fb8d9" : "#4f8fd1", waterFill = iced ? "#eef6fc" : "#dbeaf8";
  if ((T || []).some(f => f.kind === "hay" || f.kind === "pumpkin")) drawLeaves(c, T);
  (T || []).forEach((f, idx) => {
    const r = rand(Math.round(f.kind === "river" ? f.pts[0][1] : f.x * 3 + f.y) + 11);
    c.save(); c.lineJoin = "round"; c.lineCap = "round";
    if (f.kind === "lake") {
      c.beginPath();
      for (let i = 0; i <= 22; i++) { const a = i / 22 * 6.283, k = .94 + r() * .08; c[i ? "lineTo" : "moveTo"](f.x + Math.cos(a) * f.rx * k, f.y + Math.sin(a) * f.ry * k); }
      c.closePath(); c.fillStyle = waterFill; c.fill(); c.strokeStyle = waterInk; c.lineWidth = 2; c.stroke();
      if (iced) { c.strokeStyle = waterInk; c.lineWidth = 1.1; c.globalAlpha = .8; // crayon cracks in the ice
        for (let i = 0; i < 4; i++) { let x = f.x + (r() - .5) * f.rx, y = f.y + (r() - .5) * f.ry * .8; c.beginPath(); c.moveTo(x, y);
          for (let k = 0; k < 3; k++) { x += (r() - .5) * 22; y += (r() - .5) * 12; c.lineTo(x, y); } c.stroke(); } }
      else for (let i = 0; i < 4; i++) wave(c, f.x + (r() - .5) * f.rx, f.y + (r() - .5) * f.ry * .9, waterInk);
    } else if (f.kind === "snowman") {
      drawSnowman(c, f, heads ? heads.has(idx) : !!f.headless);
    } else if (f.kind === "tree") {
      drawXmasTree(c, f, r);
    } else if (f.kind === "river") {
      const line = () => { c.beginPath(); f.pts.forEach(([x, y], i) => i ? c.lineTo(x, y) : c.moveTo(x, y)); };
      line(); c.strokeStyle = waterInk; c.lineWidth = f.w + 3; c.stroke();
      line(); c.strokeStyle = waterFill; c.lineWidth = f.w - 1; c.stroke();
      f.pts.forEach((p, i) => { if (i) wave(c, (p[0] + f.pts[i - 1][0]) / 2, (p[1] + f.pts[i - 1][1]) / 2, waterInk); });
    } else if (f.kind === "pumpkin") {
      drawPumpkin(c, f.x, f.y, f.r * .9);
    } else if (f.kind === "hay") { // a round hay bale, side on, with its spiral and loose straws
      c.fillStyle = "#f1d77a"; c.strokeStyle = "#a88a2c"; c.lineWidth = 1.8;
      c.beginPath(); c.ellipse(f.x, f.y, f.r, f.r * .85, 0, 0, 7); c.fill(); c.stroke();
      c.lineWidth = 1.1; c.beginPath();
      for (let a = 0; a < 14; a += .35) { const k = a / 14; c.lineTo(f.x + Math.cos(a) * f.r * k, f.y + Math.sin(a) * f.r * .85 * k); } c.stroke();
      for (let i = 0; i < 5; i++) { const a = r() * 6.283, x = f.x + Math.cos(a) * f.r, y = f.y + Math.sin(a) * f.r * .85; c.beginPath(); c.moveTo(x, y); c.lineTo(x + Math.cos(a) * 5, y + Math.sin(a) * 4 - 1); c.stroke(); }
    } else if (f.kind === "rock") {
      c.beginPath();
      for (let i = 0; i <= 10; i++) { const a = i / 10 * 6.283, k = .82 + r() * .26; c[i ? "lineTo" : "moveTo"](f.x + Math.cos(a) * f.r * k, f.y + Math.sin(a) * f.r * k * .85); }
      c.closePath(); c.fillStyle = "#e6e0d0"; c.fill(); c.strokeStyle = pencil; c.lineWidth = 2; c.stroke();
      c.lineWidth = 1; c.globalAlpha = .6;
      for (let i = 0; i < 3; i++) { const x = f.x + f.r * (.05 + i * .2); c.beginPath(); c.moveTo(x, f.y + f.r * .15); c.lineTo(x - f.r * .25, f.y + f.r * .55); c.stroke(); }
    } else if (f.kind === "mountain") {
      const L = [f.x - f.w / 2, f.y], P = [f.x + (r() - .5) * 8, f.y - f.h], R = [f.x + f.w / 2, f.y];
      c.beginPath(); c.moveTo(...L); c.quadraticCurveTo((L[0] + P[0]) / 2 - 4, (L[1] + P[1]) / 2, ...P); c.quadraticCurveTo((R[0] + P[0]) / 2 + 4, (R[1] + P[1]) / 2, ...R); c.closePath();
      c.fillStyle = "#ebe5d6"; c.fill(); c.strokeStyle = pencil; c.lineWidth = 2.2; c.stroke();
      // snowcap zigzag and shading on the far side
      const sy = f.y - f.h * .68, half = f.w / 2 * .32;
      c.lineWidth = 1.6; c.beginPath(); c.moveTo(P[0] - half, sy);
      for (let i = 1; i <= 4; i++) c.lineTo(P[0] - half + i * half / 2, sy + (i % 2 ? 7 : 0));
      c.stroke(); c.lineWidth = 1; c.globalAlpha = .5;
      for (let i = 1; i < 5; i++) { const x = f.x + i * f.w / 12; c.beginPath(); c.moveTo(x, f.y - 3); c.lineTo(x + 6, f.y - f.h * (.55 - i * .1)); c.stroke(); }
    }
    c.restore();
  });
}
// ---------- Operation Mistletoe drawings (1.2) ----------
// A crayon snowman: three snowballs, coal eyes and buttons, a carrot nose, stick arms. Headless: the top ball is gone
// and lies in a little heap beside him.
function drawSnowman(c, f, headless) {
  const R = f.r, x = f.x, y = f.y, ink = "#7d8794";
  const ball = (bx, by, br) => { c.beginPath(); c.arc(bx, by, br, 0, 7); c.fillStyle = "#ffffff"; c.fill(); c.strokeStyle = ink; c.lineWidth = 1.6; c.stroke(); };
  c.save(); c.lineCap = "round";
  c.strokeStyle = "#7a5230"; c.lineWidth = 1.5; // stick arms
  c.beginPath(); c.moveTo(x - R * .4, y - R * .2); c.lineTo(x - R * 1.05, y - R * .55); c.moveTo(x + R * .4, y - R * .2); c.lineTo(x + R * 1.05, y - R * .6); c.stroke();
  ball(x, y + R * .38, R * .62); ball(x, y - R * .22, R * .44);
  c.fillStyle = "#2b2a27"; [-.32, -.12].forEach(k => { c.beginPath(); c.arc(x, y + R * k, 1.4, 0, 7); c.fill(); }); // buttons
  if (!headless) {
    ball(x, y - R * .78, R * .32);
    c.fillStyle = "#2b2a27"; [-1, 1].forEach(s => { c.beginPath(); c.arc(x + s * R * .12, y - R * .84, 1.2, 0, 7); c.fill(); });
    c.fillStyle = "#e8792b"; c.beginPath(); c.moveTo(x, y - R * .78); c.lineTo(x + R * .42, y - R * .72); c.lineTo(x, y - R * .68); c.closePath(); c.fill();
  } else { // the head, knocked off and lying in the snow
    c.fillStyle = "#ffffff"; c.strokeStyle = ink; c.lineWidth = 1.2;
    c.beginPath(); c.ellipse(x + R * .95, y + R * .78, R * .34, R * .2, 0, 0, 7); c.fill(); c.stroke();
    c.fillStyle = "#e8792b"; c.beginPath(); c.moveTo(x + R * 1.2, y + R * .72); c.lineTo(x + R * 1.55, y + R * .66); c.lineTo(x + R * 1.22, y + R * .82); c.closePath(); c.fill();
  }
  c.restore();
}
// A crayon Christmas tree: three tiers, a trunk, a yellow star, a few ornaments and snow on the branches.
function drawXmasTree(c, f, r) {
  const R = f.r, x = f.x, y = f.y;
  c.save(); c.lineJoin = "round";
  c.fillStyle = "#8a5a33"; c.fillRect(x - R * .12, y + R * .55, R * .24, R * .35);
  [[.95, .55], [.75, .05], [.52, -.45]].forEach(([w, top]) => {
    c.beginPath(); c.moveTo(x - R * w, y + R * (top + .4)); c.lineTo(x, y + R * (top - .55)); c.lineTo(x + R * w, y + R * (top + .4)); c.closePath();
    c.fillStyle = "#8fc78a"; c.fill(); c.strokeStyle = "#2f6b3a"; c.lineWidth = 1.6; c.stroke();
    c.strokeStyle = "#ffffff"; c.lineWidth = 2; c.beginPath(); c.moveTo(x - R * w * .7, y + R * (top + .3)); c.lineTo(x - R * w * .2, y + R * (top + .22)); c.stroke();
  });
  ["#d64541", "#3b6fd4", "#e3a12f", "#d64541"].forEach((col, i) => { c.fillStyle = col; c.beginPath(); c.arc(x + (r() - .5) * R * 1.1, y + R * (.5 - i * .3), 1.8, 0, 7); c.fill(); });
  c.fillStyle = "#f2c230"; c.strokeStyle = "#b8901c"; c.lineWidth = 1; c.beginPath(); // the star
  for (let i = 0; i < 10; i++) { const a = -Math.PI / 2 + i * Math.PI / 5, k = i % 2 ? R * .12 : R * .26; c.lineTo(x + Math.cos(a) * k, y - R * 1.05 + Math.sin(a) * k); }
  c.closePath(); c.fill(); c.stroke();
  c.restore();
}
// Mistletoe pages: snow drifts along the bottom and a string of crayon Christmas lights along the top.
function holidayPage(c, h = H) {
  if (!mistletoeOn()) return;
  const r = rand(31);
  c.save(); c.fillStyle = "#ffffff"; c.strokeStyle = "#c8d6e5"; c.lineWidth = 1.4;
  c.beginPath(); c.moveTo(0, h); for (let x = 0; x <= W; x += 30) c.quadraticCurveTo(x + 15, h - 14 - r() * 10, x + 30, h - 4 - r() * 4); c.lineTo(W, h); c.closePath(); c.fill(); c.stroke();
  c.strokeStyle = "#3d3b36"; c.lineWidth = 1.1; c.beginPath(); c.moveTo(0, 8); for (let x = 0; x <= W; x += 24) c.quadraticCurveTo(x + 12, 18, x + 24, 8); c.stroke();
  const cols = ["#d64541", "#2f8f4e", "#e3a12f", "#3b6fd4"];
  for (let i = 0, x = 12; x < W; i++, x += 24) { c.fillStyle = cols[i % 4]; c.beginPath(); c.ellipse(x, 17, 3, 4.5, 0, 0, 7); c.fill(); }
  c.restore();
}
// Ardennes Blizzard: about 60 flakes drifting down. A pure function of the match's seed and the time, so live play,
// the replay and the saved video all draw the same snow, and it changes nothing about the battle.
function drawSnow(c, seed, tMs, h = H) {
  c.save(); c.fillStyle = "#ffffff"; c.strokeStyle = "#9fb3c8"; c.lineWidth = .7;
  for (let i = 0; i < 60; i++) {
    const r = mulberry32((seed | 0) + i * 977), x0 = r() * W, y0 = r() * h, v = 16 + r() * 22, sz = 1.4 + r() * 1.8, t = tMs / 1000;
    const y = (y0 + t * v) % (h + 20) - 10, x = (x0 + Math.sin(t * .8 + i) * 9 + W) % W;
    c.beginPath(); c.arc(x, y, sz, 0, 7); c.fill(); c.stroke();
  }
  c.restore();
}
function wave(c, x, y, ink) {
  c.save(); c.strokeStyle = ink; c.lineWidth = 1.3; c.globalAlpha = .7;
  c.beginPath(); c.moveTo(x - 7, y); c.quadraticCurveTo(x - 3.5, y - 4, x, y); c.quadraticCurveTo(x + 3.5, y + 4, x + 7, y); c.stroke(); c.restore();
}
const resLabel = res => ({soldier: "HIT!", fort: "HIT!", scratch: "scratch", rock: "ping!", slide: "rumble...", turkey: mistletoeOn() ? "jingle?!" : "gobble?!", present: "pop!"})[res] || "miss";

function terrainSound(res) {
  if (res.slide || res.type === "slide") sound("rockslide");
  else if (res.type === "soldier" || res.type === "fort") sound("hit");
  else if (res.type === "rock") sound(res.head ? "poof" : res.crop === "snowman" || res.crop === "tree" ? "miss" : "ping"); // snow goes poof, not ping
  else if (res.type === "turkey") sound(mistletoeOn() ? "boing" : "roast");
  else if (res.type === "present") sound("pop");
  else sound("miss");
  if (res.wet) sound("splash");
}
// ---------- render & UI ----------
function render() {
  if (!players) return;
  if (tentOn()) { [0, 1].forEach(i => { ctx = TENT[i].ctx; renderView(i); }); ctx = mainCtx; return; }
  renderView(viewSeat());
}
// Draws what player pi sees. Without tent mode that's always the player whose turn it is.
function renderView(pi) {
  const p = players[pi];
  if (phase === "rps" && twoAtOnce() && rps.picks[pi] != null) { // picked; the other side is still choosing
    paper(ctx); label(ctx, "Picked!", W / 2, 120, 40, INK[pi], "Caveat");
    drawRps(ctx, rps.picks[pi], W / 2, 240, 42, INK[pi]); label(ctx, "Waiting for the other side...", W / 2, 360, 22, "#6d6a62");
  } else if (phase === "rps") {
    paper(ctx);
    label(ctx, "Pick in secret", W / 2, 46, 30, INK[pi], "Caveat");
    RPS.forEach((name, i) => {
      const y = 66 + i * 132;
      ctx.save(); ctx.strokeStyle = "#b9b2a0"; ctx.setLineDash([5, 4]); ctx.lineWidth = 1.5; ctx.strokeRect(44, y + 6, W - 88, 120); ctx.restore();
      drawRps(ctx, i, 130, y + 66, 32, INK[pi]);
      label(ctx, name, 240, y + 74, 30, INK[pi], "Caveat");
    });
  } else if (phase === "rpsReveal") {
    paper(ctx);
    const w = rpsResult();
    [0, 1].forEach(i => {
      const y = i ? 330 : 120;
      drawRps(ctx, rps.picks[i], 120, y, 42, INK[i]);
      label(ctx, players[i].name, 250, y - 8, 22, INK[i]);
      label(ctx, RPS[rps.picks[i]], 250, y + 26, 36, INK[i], "Caveat");
      if (w !== null && w !== i) scribble(ctx, 120, y, 44, i + 9);
    });
    label(ctx, w === null ? "Tie!" : w === 0 ? "beats" : "loses to", W / 2, 236, 34, w === null ? RED : "#6d6a62", "Caveat"); // top pick vs bottom pick
    if (rps.orders) { // a rubber-stamped order across the page
      ctx.save(); ctx.translate(W / 2, 236); ctx.rotate(-.18);
      ctx.fillStyle = "#fbf8efee"; ctx.fillRect(-150, -50, 300, 112);
      ctx.strokeStyle = RED; ctx.lineWidth = 4; ctx.strokeRect(-150, -50, 300, 112); ctx.lineWidth = 1.5; ctx.strokeRect(-143, -43, 286, 98);
      ctx.restore();
      // the stamp also says who shoots first (1.1: the sentence above the page is gone)
      const f = rps.orders.first, mine = vsCpu() ? f === 0 : onlineOn() ? f === onl.seat : false;
      const who = mine ? (sidesOn() ? `You shoot first, ${sideName(f)}` : "You shoot first") : sidesOn() ? `The ${sideName(f)} shoot first`
        : vsCpu() ? "The computer shoots first" : `${players[f].name} shoots first`;
      ctx.save(); ctx.translate(W / 2, 236); ctx.rotate(-.18);
      label(ctx, "ORDERS FROM HQ", 0, -20, 16, RED);
      label(ctx, rps.orders.text, 0, 16, 36, RED, "Caveat");
      label(ctx, who, 0, 46, 22, RED, "Caveat");
      ctx.restore();
    }
  } else if (phase === "setup") {
    paper(ctx); holidayPage(ctx); drawTerrain(ctx, p.terrain);
    if (p.fort) drawFort(ctx, p.fort, INK[pi]);
    p.soldiers.forEach(u => drawSoldier(ctx, u, INK[pi], 1, pi));
    if (snowingOn()) drawSnow(ctx, opts.snowSeed, performance.now());
    const n = p.soldiers.length;
    const msg = n < MAX_UNITS ? `Tap to place soldier ${n + 1} of ${MAX_UNITS}` : (opts.fort && !p.fort ? "Tap to place your fort" : "Drag to adjust, then Ready");
    ctx.save(); ctx.font = '18px "Patrick Hand"'; const mw = ctx.measureText(msg).width + 20; ctx.restore();
    ctx.fillStyle = "#fbf8efdd"; ctx.fillRect(W / 2 - mw / 2, H - 32, mw, 26); // keep the hint readable over units
    label(ctx, msg, W / 2, H - 14, 18, "#6d6a62");
    if (onlineOn() && !p.setupReady && onl.hideEnds) { // the hiding clock (it was in the sentence above the page)
      const left = Math.max(0, Math.ceil((onl.hideEnds - performance.now()) / 1000));
      label(ctx, `${left}s`, W - 26, 34, left <= 10 ? 30 : 24, left <= 10 ? RED : "#6d6a62", "Caveat");
    }
    if (twoAtOnce() && p.setupReady) {
      ctx.fillStyle = "#fbf8efcc"; ctx.fillRect(0, H / 2 - 40, W, 80);
      label(ctx, "Ready! Waiting for the other side...", W / 2, H / 2 + 8, 28, INK[pi], "Caveat");
    }
    if (setupTalk && Date.now() < setupTalk.until && (!setupTalk.p || setupTalk.p === p)) {
      const u = setupTalk.who === "fort" ? p.fort && {x: p.fort.x, y: p.fort.y - 4} : p.soldiers[setupTalk.who];
      if (u) bubble(ctx, setupTalk.text, u.x, u.y, INK[pi]);
    }
  } else if (phase === "cpu" || (phase === "result" && p.cpu)) {
    // The computer's turn: you only ever see your own half, with its shot landing on it.
    drawHalf(ctx, 0, {highlightLast: phase === "result"}); drawTurkeys(ctx, 0); drawPresents(ctx, 0);
    const b = players[0].incoming[players[0].incoming.length - 1];
    if (phase === "result" && b && b.res !== "off") {
      const hit = b.res === "soldier" || b.res === "fort";
      label(ctx, resLabel(b.res), clamp(b.x, 50, W - 50), clamp(b.y + 40, 40, H - 10), hit ? 40 : 30, hit ? RED : "#6d6a62", "Caveat");
    }
  } else if (twoAtOnce() && pi !== cur && (phase === "aim" || phase === "fold" || phase === "result")) {
    // Tent mode, the player being shot at: their own army, with the shot landing on it.
    drawHalf(ctx, pi, {highlightLast: phase === "result"}); drawTurkeys(ctx, pi); drawPresents(ctx, pi);
    const b = p.incoming[p.incoming.length - 1];
    if (phase === "result" && b && b.res !== "off") {
      const hit = b.res === "soldier" || b.res === "fort";
      label(ctx, resLabel(b.res), clamp(b.x, 50, W - 50), clamp(b.y + 40, 40, H - 10), hit ? 40 : 30, hit ? RED : "#6d6a62", "Caveat");
    }
  } else if (phase === "aim" || phase === "result") {
    drawHalf(ctx, pi, {highlightLast: phase === "aim"});
    if (phase === "aim" && turnEnds && !p.cpu) {
      const ms = Math.max(0, turnEnds - performance.now()), left = Math.ceil(ms / 1000), urgent = left <= 5;
      ctx.save(); ctx.strokeStyle = urgent ? RED : "#6d6a62"; ctx.lineWidth = 3; ctx.lineCap = "round";
      ctx.beginPath(); ctx.moveTo(10, 9); ctx.lineTo(10 + (W - 20) * ms / (opts.timer * 1000), 9); ctx.stroke(); ctx.restore();
      label(ctx, `${left}s`, W - 26, 34, urgent ? 30 : 24, urgent ? RED : "#6d6a62", "Caveat");
    }
    if (phase === "aim" && setupTalk && Date.now() < setupTalk.until && p.soldiers[setupTalk.who]) {
      const u = p.soldiers[setupTalk.who]; bubble(ctx, setupTalk.text, u.x, u.y, INK[pi]);
    }
    if (airdrop && airdrop.p === p) drawAirdrop(ctx, airdrop);
    if (waterEgg && waterEgg.page === pi) drawWaterEgg(ctx, waterEgg);
    drawTurkeys(ctx, pi); drawPresents(ctx, pi);
    if (flick) {
      if (flick.aiming) {
        if (Math.hypot(flick.dx, flick.dy) >= 12) strokePath(ctx, gunPath(flick.sx, flick.sy, flick.dx, flick.dy, p.terrain), RED, .55);
        const cx = flick.sx + flick.dx, cy = flick.sy + flick.dy;
        ctx.save(); ctx.strokeStyle = RED; ctx.lineWidth = 1.6; ctx.beginPath(); ctx.arc(cx, cy, 9, 0, 7);
        ctx.moveTo(cx - 14, cy); ctx.lineTo(cx - 5, cy); ctx.moveTo(cx + 5, cy); ctx.lineTo(cx + 14, cy);
        ctx.moveTo(cx, cy - 14); ctx.lineTo(cx, cy - 5); ctx.moveTo(cx, cy + 5); ctx.lineTo(cx, cy + 14); ctx.stroke(); ctx.restore();
      }
      if (flick.path) inkPath(flick.path);
    }
    if (pending && phase === "aim") {
      if (pending.path) inkPath(pending.path);
      if (!pending.off) { blot(ctx, pending.x, pending.y, INK[pi], 3); ctx.save(); ctx.strokeStyle = RED; ctx.setLineDash([3, 3]); ctx.beginPath(); ctx.arc(pending.x, pending.y, 14, 0, 7); ctx.stroke(); ctx.restore(); }
    }
    if (phase === "result") {
      const sh = p.shots[p.shots.length - 1];
      if (sh.path) inkPath(sh.path, .35);
      if (sh.res !== "off") {
        const hit = sh.res === "soldier" || sh.res === "fort";
        const talk = lastResult.death || lastResult.ouch, v = lastResult.fling && lastResult.i != null && players[1 - pi].soldiers[lastResult.i];
        const at = v ? {x: W - v.x, y: v.y + 20 * sc()} : sh; // where the fling actually hit
        if (talk) bubble(ctx, talk.text, at.x, at.y, INK[1 - pi], true);
        label(ctx, resLabel(sh.res), clamp(at.x, 50, W - 50), clamp(at.y - 14, 30, H - 10), hit ? 40 : 30, hit ? RED : "#6d6a62", "Caveat");
      }
    }
  }
  if (!tentOn() || pi === cur) drawSparks(ctx, sparks);
}
function strokePath(c, path, color, alpha = 1) { // bullet lines: written as pen dashes
  c.save(); c.globalAlpha = alpha; c.strokeStyle = color; c.lineWidth = 2.2; c.lineCap = "round"; c.lineJoin = "round"; c.setLineDash([7, 5]);
  c.beginPath(); path.forEach(([x, y], i) => i ? c.lineTo(x, y) : c.moveTo(x, y)); c.stroke(); c.restore();
}
function inkPath(path, alpha = 1) {
  ctx.save(); ctx.globalAlpha = alpha; ctx.strokeStyle = INK[cur]; ctx.lineWidth = 2.2; ctx.lineCap = "round"; ctx.lineJoin = "round"; ctx.setLineDash([7, 5]);
  ctx.beginPath(); path.forEach(([x, y], i) => i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)); ctx.stroke(); ctx.restore();
}
let uiWho = 0, uiTentPass = false;
// A polite live region re-announces every write, even the same words: write only when the sentence changes.
function srSay(el, s) { s = String(s == null ? "" : s); if (el.textContent !== s) el.textContent = s; }
function updateUI() {
  if (tentOn() && !uiTentPass) { // once for each half
    uiTentPass = true;
    try { [0, 1].forEach(i => { uiWho = i; updateUI(); }); } finally { uiTentPass = false; }
    return;
  }
  const tent = tentOn(), on = onlineOn(), two = tent || on, me = tent ? uiWho : on ? onl.seat : cur;
  const bar = tent ? TENT[me].bar : $("bar"), stEl = tent ? TENT[me].st : $("status"); bar.innerHTML = "";
  // the VoiceOver sentence: only written when it changes (Operation Drumstick: it starts with whose side is shooting)
  const sided = v => v && players && sidesOn() && ["aim", "fold", "cpu"].includes(phase) ? `${sideName(cur)}' turn. ${v}` : v;
  const st = {set textContent(v) { srSay(stEl, sided(v)); }};
  const bn = tent ? TENT[me].bn : $("turnBanner"), hn = tent ? TENT[me].hn : $("turnHint"), bt = players ? turnBannerText() : "";
  bn.textContent = bt; bn.classList.toggle("long", bt.length > 15); hn.textContent = bt && players ? shootHintText(me) || turnSideText() : "";
  const btn = (t, cls, fn, dis) => { const b = document.createElement("button"); b.textContent = t; b.className = cls || ""; b.onclick = fn; b.disabled = !!dis; bar.appendChild(b); };
  const p = players && players[cur], foe = players && players[1 - cur];
  if (two && phase === "setup") {
    const q = players[me];
    if (q.setupReady) { st.textContent = "Ready! Waiting for the other side..."; return; }
    st.textContent = `${q.name}: hide your army at ${MAPS[opts.map].name}`; // (the hiding clock is on the page, not read out every second)
    btn("Clear", "", () => { q.soldiers = []; q.fort = null; render(); updateUI(); });
    btn("Ready", "primary", () => on ? onlineReady() : ready(me), !setupDone(q));
    return;
  }
  if (two && phase === "rps") { st.textContent = rps.picks[me] == null ? `${players[me].name}: Rock, Paper or Scissors? Pick in secret.` : "Picked! Waiting for the other side..."; return; }
  if (two && me !== cur && (phase === "aim" || phase === "fold")) {
    st.textContent = (p.tauntOut ? `${p.name} yells "${p.tauntOut}" ` : "") + `Incoming! ${p.name} is aiming at you...`; return;
  }
  if (two && me !== cur && phase === "result") { st.textContent = defenderText(lastResult, me); return; }
  if (phase === "setup") {
    st.textContent = `${p.name}: hide your army at ${MAPS[opts.map].name}`;
    btn("Clear", "", () => { p.soldiers = []; p.fort = null; render(); updateUI(); });
    btn("Ready", "primary", ready, !setupDone(p));
  } else if (phase === "aim") {
    const inc = p.incoming[p.incoming.length - 1];
    const incText = inc ? `Incoming: ${incomingText(inc, p)}${inc.spotted ? ", and you were spotted" : ""}. ` : "";
    if (airdrop) { st.textContent = incText + "Reinforcements incoming! Look up, soldier!"; return; }
    const heard = foe.tauntOut ? `${foe.cpu ? "The computer" : foe.name} yelled "${foe.tauntOut}" ` : "";
    st.textContent = heard + incText + (pending ? (opts.fireBy === "tap" ? "Fire!" : "Close the phone to fire.") : shotType === "dot" ? (opts.fireBy === "tap" ? `${p.name}: touch where to shoot, let go to fire` : `${p.name}: tap to place your dot`) : `${p.name}: touch one of your soldiers, drag where he should shoot${opts.fireBy === "tap" ? ", let go to fire" : ""}`);
    if (opts.flings) {
      const locked = !!flick || !!(pending && pending.fling);
      btn("Dot", shotType === "dot" ? "primary" : "", () => setShotType("dot"), locked);
      btn(`Machine gun (${p.flingsLeft} left)`, shotType === "fling" ? "primary" : "", () => setShotType("fling"), locked || !p.flingsLeft);
    }
    btn("Taunt!", "", () => taunt(p), p.taunted || !!flick);
    if (opts.fireBy !== "tap") btn("Fold to fire", "fire", fire, !pending);
  } else if (phase === "cpu") {
    st.textContent = players[1].tauntOut ? `The computer yells "${players[1].tauntOut}"` : `The computer (${opts.level}) is aiming...`;
  } else if (phase === "result" && p.cpu) {
    st.textContent = cpuShotText(lastResult);
  } else if (phase === "result") {
    st.textContent = shotText(lastResult, cur) + (lastResult.spotted ? ` Ink bleed spotted ${lastResult.spotted} new target${lastResult.spotted > 1 ? "s" : ""}!` : "")
      + (lastResult.reinforced ? ` That's ${opts.reinforce} misses in a row: the enemy gets reinforcements!` : "")
      + (armyGone(foe) ? "" : brassBonusOn() ? " Bonus turn for the brass: fire again!" : hitAgainOn() ? " Hit! Fire again!" : "");
    if (!foe.cpu && !two && (armyGone(foe) || bonusTurnOn())) btn(armyGone(foe) ? "See the battlefield" : "Fire again", "primary", next); // no "Pass to" button: the hand-off is automatic (user 2026-12-14)
  } else if (phase === "rps") {
    st.textContent = `${p.name}: Rock, Paper or Scissors?`;
  } else if (phase === "rpsReveal") {
    const w = rpsResult(), [a, b] = rps.picks;
    if (w === null) st.textContent = `Both picked ${RPS[a]}. Go again!`; // and it does, by itself (see rpsAuto)
    else {
      const won = `${RPS[w ? b : a]} beats ${RPS[w ? a : b]}. ${players[w].name} wins`;
      st.textContent = !rps.orders ? `${won}... but what does HQ say?` : `${rps.orders.text} ${players[rps.orders.first].name}${sidesOn() ? ` (the ${sideName(rps.orders.first)})` : ""} shoots first.`;
    }
  } else if (phase === "cover" || phase === "fold") {
    st.textContent = on && phase === "fold" ? "Shot away! Waiting to hear what it hit..." : "";
  }
}

// ---------- sound ----------
// Military sound effects, all synthesized (no audio files):
// click = rifle bolt, scratch = incoming shell whistle, thump = cannon, hit = explosion,
// miss = dirt puff, drum = snare roll, victory = bugle call (our own tune).
let ac, bus = null;
const out = () => { if (!bus) { bus = ac.createGain(); bus.connect(ac.destination); } return bus; };
function noiseBurst(t, len, type, freq, gain, q = 1, sweepTo) {
  const b = ac.createBuffer(1, Math.ceil(ac.sampleRate * len), ac.sampleRate), d = b.getChannelData(0);
  for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
  const n = ac.createBufferSource(), f = ac.createBiquadFilter(), g = ac.createGain();
  n.buffer = b; f.type = type; f.Q.value = q; f.frequency.setValueAtTime(freq, t);
  if (sweepTo) f.frequency.exponentialRampToValueAtTime(sweepTo, t + len);
  g.gain.setValueAtTime(gain, t); g.gain.exponentialRampToValueAtTime(.001, t + len);
  n.connect(f); f.connect(g); g.connect(sfxOut()); n.start(t); n.stop(t + len);
}
function tone(t, freq, len, gain, type = "sine", endFreq) {
  const o = ac.createOscillator(), g = ac.createGain();
  o.type = type; o.frequency.setValueAtTime(freq, t);
  if (endFreq) o.frequency.exponentialRampToValueAtTime(endFreq, t + len);
  g.gain.setValueAtTime(.001, t); g.gain.exponentialRampToValueAtTime(gain, t + .015); g.gain.exponentialRampToValueAtTime(.001, t + len);
  o.connect(g); g.connect(sfxOut()); o.start(t); o.stop(t + len + .02);
}
// Recorded effects (CC0) are inlined by build-sounds.py between the markers below.
// Each game sound maps to a file plus trim and volume; a missing file falls back to the synth.
const SFX_DATA = {/*SFX_DATA*/
  "boing": "",
  "bolt": "",
  "bugle": "",
  "cannon": "",
  "chicken": "",
  "crowdBoo": "",
  "crowdRoar": "",
  "dirt": "",
  "explode": "",
  "fart": "",
  "gobble": "",
  "jingle": "",
  "kazoo": "",
  "lament": "",
  "mgun": "",
  "pencil": "",
  "ping": "",
  "plane": "",
  "poof": "",
  "pop": "",
  "roast": "",
  "rockslide": "",
  "snare": "",
  "splash": "",
  "squelch": "",
  "taps": "",
  "wheelClick": "",
  "whistle": "",};
// start/dur trim each file (seconds); fade softens the cut at the end. Gains level the ElevenLabs set
// (its dirt thud came out very quiet, hence 5).
const SFX = {
  click:   {file: "bolt",    gain: 0.5},
  gobble:  {file: "gobble",  gain: 0.7},
  jingle:  {file: "jingle",  gain: 0.6}, // Operation Mistletoe
  boing:   {file: "boing",   gain: 0.7},
  pop:     {file: "pop",     gain: 0.7},
  poof:    {file: "poof",    gain: 0.8},
  roast:   {file: "roast",   gain: 0.8},
  scratch: {file: "whistle", gain: 0.5, start: .9, dur: 2,   fade: .3},
  thump:   {file: "cannon",  gain: 1.4,  dur: 2,   fade: .5},
  hit:     {file: "explode", gain: 0.6},
  miss:    {file: "dirt",    gain: 8,  dur: .45, fade: .15},
  drum:    {file: "snare",   gain: 0.5,  start: .2, dur: 1.5, fade: .35},
  victory: {file: "bugle",   gain: 0.5,  start: .45, dur: 3.7, fade: .4},
  lament:  {file: "lament",  gain: 0.5},
  fart:    {file: "fart",    gain: 0.7},
  plane:   {file: "plane",   gain: 0.8},
  pencil:  {file: "pencil",  gain: 0.7},
  squelch: {file: "squelch", gain: 0.7},
  ping:    {file: "ping",    gain: 0.7},
  gun:     {file: "mgun",    gain: 0.6},
  taps:    {file: "taps",    gain: 0.6},
  splash:  {file: "splash",  gain: 0.8},
  rockslide: {file: "rockslide", gain: 0.9},
  chicken: {file: "chicken", gain: 0.7},
  // the party: the taunt wheel and its crowd (levelled with volumedetect to sit near the others, about -17.5 dB)
  crowdBoo:   {file: "crowdBoo",   gain: 0.5},
  crowdRoar:  {file: "crowdRoar",  gain: 0.85},
  kazoo:      {file: "kazoo",      gain: 0.7},
  wheelClick: {file: "wheelClick", gain: 0.7},
};
const SFX_GENERATED = ["boing", "bolt", "bugle", "cannon", "chicken", "crowdBoo", "crowdRoar", "dirt", "explode", "fart", "gobble", "jingle", "kazoo", "lament", "mgun", "pencil", "ping", "plane", "poof", "pop", "roast", "rockslide", "snare", "splash", "squelch", "taps", "wheelClick", "whistle"];
const buffers = {};
let sfxLoading = null;
function loadSfx() {
  ac = ac || new (window.AudioContext || window.webkitAudioContext)();
  return sfxLoading = sfxLoading || Promise.all(Object.entries(SFX_DATA).map(async ([name, url]) => {
    try { buffers[name] = await ac.decodeAudioData(await (await fetch(url)).arrayBuffer()); } catch (e) { /* synth fallback */ }
  }));
}
function playSample(kind) {
  const cfg = SFX[kind], b = cfg && buffers[cfg.file];
  if (!b) return false;
  const src = ac.createBufferSource(), g = ac.createGain();
  const trim = SFX_GENERATED.includes(cfg.file) ? {} : cfg; // ElevenLabs sounds come cut to length
  const t = ac.currentTime, start = trim.start || 0, dur = trim.dur || b.duration - start;
  src.buffer = b; g.gain.setValueAtTime(cfg.gain, t);
  if (trim.fade) { g.gain.setValueAtTime(cfg.gain, t + dur - trim.fade); g.gain.linearRampToValueAtTime(0, t + dur); }
  src.connect(g); g.connect(sfxOut());
  src.start(t, start, dur);
  return true;
}
// Browsers only allow audio after a tap, so unlock and load on the first one.
// (and wake it again on any tap, in case the browser paused it while the page was in the background)
window.addEventListener("pointerdown", () => { loadSfx(); ac.state !== "running" && ac.resume(); });
// Soldier voices: decoded on first use, and a new line cuts off the one still talking.
const voiceBuffers = {};
let talking = null, sfxBus = null;
const sfxOut = () => { if (!sfxBus) { sfxBus = ac.createGain(); sfxBus.connect(out()); } return sfxBus; };
// Who gets to speak (everyone shares one drill-instructor voice, so two lines at once is a mess):
//   "chatter" (stamping, the fort) only plays when nobody is talking; the speech bubble still shows.
//   "event" (last words, farts, scratches, taunts) cuts off chatter but waits its turn behind the sergeant or another event.
//   "coach" (the Boot Camp sergeant) is never cut off and waits for a quiet moment.
const RANK = {chatter: 0, event: 1, coach: 2};
async function speak(text, delay = 0, kind = "event") {
  // With Full Arsenal, soldier lines play in their extra voice; everything else (and the free game) uses the drill instructor.
  const url = (fullArsenal() && VOICE_ARSENAL[text]) || VOICE_DATA[text], key = (url === VOICE_DATA[text] ? "d|" : "a|") + text;
  if (!url || !$("optVoices").checked) return 0;
  try {
    ac = ac || new (window.AudioContext || window.webkitAudioContext)();
    if (!voiceBuffers[key]) {
      const b = await ac.decodeAudioData(await (await fetch(url)).arrayBuffer()), d = b.getChannelData(0);
      let sum = 0, peak = 0; for (let i = 0; i < d.length; i++) { sum += d[i] * d[i]; peak = Math.max(peak, Math.abs(d[i])); }
      // The four sergeants come out at very different volumes, so level every line to the same loudness (without clipping).
      b.level = Math.min(.12 / (Math.sqrt(sum / d.length) || 1), .95 / (peak || 1), 8);
      // Skip the silence v3 sometimes leaves before and after a line, so soldiers answer right away.
      const loud = .08 * peak; let a = 0, z = d.length - 1;
      while (a < z && Math.abs(d[a]) < loud) a++;
      while (z > a && Math.abs(d[z]) < loud) z--;
      b.from = Math.max(0, a / b.sampleRate - .05); b.span = Math.min(b.duration - b.from, (z - a) / b.sampleRate + .15);
      voiceBuffers[key] = b;
    }
    const play = (waited = 0) => {
      const busy = talking && ac.currentTime < talking.ends - .05;
      if (busy && kind === "chatter") return;                              // don't talk over anyone
      if (busy && (RANK[talking.kind] >= RANK.event || kind === "coach")) {  // wait for them to finish
        if (waited > 6) return;
        const wait = talking.ends - ac.currentTime + .15;
        return setTimeout(() => play(waited + wait), wait * 1000);
      }
      if (busy) try { talking.src.stop(); } catch (e) {}                     // an event cuts off chatter
      const src = ac.createBufferSource(), g = ac.createGain(), vb = voiceBuffers[key];
      src.buffer = vb; g.gain.value = vb.level; src.connect(g); g.connect(out()); src.start(ac.currentTime, vb.from, vb.span);
      // duck the sound effects under the voice so every line can be heard
      const bus = sfxOut().gain, now = ac.currentTime;
      bus.cancelScheduledValues(now); bus.setTargetAtTime(.4, now, .04); bus.setTargetAtTime(1, now + vb.span, .25);
      talking = {src, kind, ends: now + vb.span};
    };
    setTimeout(play, delay);
    return voiceBuffers[key].span;
  } catch (e) { return 0; /* voices are optional */ }
}
function sound(kind) {
  try {
    ac = ac || new (window.AudioContext || window.webkitAudioContext)();
    if (ac.state !== "running") ac.resume();
    if (playSample(kind)) return;
    const t = ac.currentTime;
    switch (kind) {
      case "jingle": // sleigh bells: a few quick high tings
        [0, .07, .13, .2, .26].forEach((d, i) => tone(t + d, 2400 + (i % 2) * 700, .12, .05, "triangle")); break;
      case "poof": // a snowman's head bursts
        noiseBurst(t, .25, "lowpass", 1400, .6, 1, 400); break;
      case "pop": // a present pops
        noiseBurst(t, .07, "bandpass", 1800, .7, 2); tone(t + .02, 900, .12, .12, "triangle", 1500); break;
      case "boing": // a springy boing as the nose lights
        tone(t, 220, .45, .25, "sine", 660); break;
      case "click": // bolt action: two metallic clacks
        noiseBurst(t, .04, "bandpass", 3200, .5, 6); noiseBurst(t + .09, .05, "bandpass", 2400, .45, 6); break;
      case "scratch": // shell whistle falling in
        tone(t, 1900, .75, .07, "sine", 450); break;
      case "thump": // cannon: low boom plus a crack
        tone(t, 70, .5, .7, "sine", 35); noiseBurst(t, .6, "lowpass", 900, .9, .7, 80); noiseBurst(t, .05, "highpass", 3000, .3); break;
      case "hit": // explosion with a debris rumble
        noiseBurst(t, 1.1, "lowpass", 1800, 1, .8, 60); tone(t, 55, .8, .6, "sine", 28);
        for (let i = 0; i < 6; i++) noiseBurst(t + .15 + Math.random() * .5, .04, "bandpass", 1200 + Math.random() * 2000, .15, 3);
        break;
      case "miss": // shell into the dirt
        noiseBurst(t, .35, "lowpass", 500, .35, .7, 120); break;
      case "drum": // snare roll
        for (let i = 0; i < 14; i++) noiseBurst(t + i * .045, .06, "highpass", 1800, .12 + i * .015);
        noiseBurst(t + .66, .2, "highpass", 1500, .45); break;
      case "fart": { // a wobbly low raspberry
        const o = ac.createOscillator(), g = ac.createGain(), w = ac.createOscillator(), wg = ac.createGain(), lp = ac.createBiquadFilter();
        o.type = "sawtooth"; o.frequency.setValueAtTime(95, t); o.frequency.exponentialRampToValueAtTime(60, t + .55);
        w.frequency.value = 23; wg.gain.value = 25; w.connect(wg); wg.connect(o.frequency);
        lp.type = "lowpass"; lp.frequency.value = 600;
        g.gain.setValueAtTime(.001, t); g.gain.exponentialRampToValueAtTime(.35, t + .03); g.gain.exponentialRampToValueAtTime(.001, t + .6);
        o.connect(lp); lp.connect(g); g.connect(sfxOut()); o.start(t); w.start(t); o.stop(t + .62); w.stop(t + .62);
        noiseBurst(t, .5, "bandpass", 180, .25, 2);
        break;
      }
      case "lament": { // sad comic bugle: wah, wah, wah, waaah
        [[392, .32], [370, .32], [349, .32], [330, 1.1]].reduce((at, [f, d]) => {
          const o = ac.createOscillator(), g = ac.createGain(), v = ac.createOscillator(), vg = ac.createGain();
          o.type = "sawtooth"; o.frequency.value = f; v.frequency.value = 6; vg.gain.value = d > 1 ? 6 : 0; v.connect(vg); vg.connect(o.frequency);
          const lp = ac.createBiquadFilter(); lp.type = "lowpass"; lp.frequency.value = 1400;
          g.gain.setValueAtTime(.001, at); g.gain.exponentialRampToValueAtTime(.16, at + .05); g.gain.exponentialRampToValueAtTime(.001, at + d);
          o.connect(lp); lp.connect(g); g.connect(sfxOut()); o.start(at); v.start(at); o.stop(at + d); v.stop(at + d);
          return at + d + .04;
        }, t);
        break;
      }
      case "victory": { // bugle-style call on the natural notes G4 C5 E5 G5
        const n = [[392, .16], [523, .16], [659, .16], [784, .42], [659, .16], [784, .8]];
        let at = t; n.forEach(([f, d]) => { tone(at, f, d, .18, "triangle"); tone(at, f * 2, d, .05, "square"); at += d + .03; });
        break;
      }
    }
  } catch (e) { /* audio is optional */ }
}

// ---------- wiring ----------
$("optSize").oninput = e => $("sizeVal").textContent = e.target.value;
$("optReveal").oninput = e => $("revealVal").textContent = e.target.value;
$("optFlings").oninput = e => $("flingVal").textContent = e.target.value;
$("optReinforce").oninput = e => $("reinforceVal").textContent = e.target.value;

// ---------- ink picker ----------
const rgb = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16));
const lum = h => { const [r, g, b] = rgb(h).map(v => { v /= 255; return v <= .03928 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; }); return .2126 * r + .7152 * g + .0722 * b; };
const contrastOnPaper = h => (lum("#fbf8ef") + .05) / (lum(h) + .05);
const inkDistance = (a, b) => { const x = rgb(a), y = rgb(b); return Math.hypot(x[0] - y[0], x[1] - y[1], x[2] - y[2]); };
const inkName = h => (PENS.find(p => p[1] === h) || ["custom ink"])[0];
function inkProblem() {
  for (const i of [0, 1]) if (contrastOnPaper(INK[i]) < 3) return `Player ${i + 1}'s ink is too light to see on paper.`;
  if (inkDistance(INK[0], INK[1]) < 80) return "The two inks look too alike. Pick different colours.";
  return "";
}
function drawInkPickers() {
  document.querySelectorAll(".inks").forEach(box => {
    const p = +box.dataset.p; box.innerHTML = "";
    PENS.forEach(([name, hex]) => {
      const b = document.createElement("button");
      const locked = !fullArsenal() && !ARSENAL.freePens.includes(hex);
      b.className = "sw" + (INK[p] === hex ? " on" : "") + (locked ? " locked" : ""); b.style.background = hex; b.title = name; b.setAttribute("aria-label", `${name} ink${locked ? " (Full Arsenal)" : ""}`);
      b.onclick = () => { if (locked) return openArsenal(`${name} ink`); INK[p] = hex; saveInk(); drawInkPickers(); };
      box.appendChild(b);
    });
    const custom = !PENS.some(x => x[1] === INK[p]);
    const w = document.createElement("label"); w.className = "wheel" + (custom ? " on" : "") + (fullArsenal() ? "" : " locked"); w.title = "Any colour";
    if (!fullArsenal()) { w.onclick = e => { e.preventDefault(); openArsenal("The colour wheel"); }; box.appendChild(w); return; }
    if (custom) w.style.background = `radial-gradient(${INK[p]} 45%, transparent 47%), conic-gradient(red,yellow,lime,cyan,blue,magenta,red)`;
    const inp = document.createElement("input"); inp.type = "color"; inp.value = INK[p]; inp.setAttribute("aria-label", "Pick any ink colour");
    inp.onchange = () => { INK[p] = inp.value; saveInk(); drawInkPickers(); };
    w.appendChild(inp); box.appendChild(w);
  });
  $("inkWarn").textContent = inkProblem();
  $("startBtn").disabled = !!inkProblem();
  drawMenuPics();
}


// ---------- Full Arsenal (user, 2026-11-04: one in-app purchase, $4.99, Family Sharing on) ----------
// Unlocks the General, the Mountains / River / Lake maps, the Reinforcements and Fort must fall options, 5 more soldier
// voices, every pen plus the colour wheel, the Full Arsenal medal and the One-Man Army badge. The iPhone app tells the page
// whether it's owned (StoreKit) through paperWarsNative.setArsenal; the answer is also kept under a paperWars key so it
// shows at once next launch. The web version can't sell it: there the sheet points to the iPhone app (?arsenal=1 previews it).
const ARSENAL = {key: "paperWarsArsenal", owned: false, price: "$4.99",
  maps: ["pass", "river", "lake"], levels: ["general"], freePens: ["#1f4fa8", "#2a2a2a", "#1e7a46", "#b3261e"]};
try { ARSENAL.owned = localStorage.getItem(ARSENAL.key) === "1" || /[?&]arsenal=1/.test(location.search); } catch (e) {}
const fullArsenal = () => ARSENAL.owned;
const inApp = () => !!(window.webkit && webkit.messageHandlers && webkit.messageHandlers.paperWars);
function setArsenal(owned, price) { // called by the iPhone app
  const was = ARSENAL.owned; ARSENAL.owned = !!owned; if (price) ARSENAL.price = price;
  try { owned ? localStorage.setItem(ARSENAL.key, "1") : localStorage.removeItem(ARSENAL.key); } catch (e) {}
  applyArsenal();
  if (owned && !was && typeof onArsenalUnlocked === "function") onArsenalUnlocked();
}
window.paperWarsArsenal = {set: setArsenal, failed: msg => { $("arsenalMsg").textContent = msg == null ? "The purchase didn't go through." : msg; $("arsenalBuy").disabled = false; }}; // "" = cancelled
function askStore(what) { try { webkit.messageHandlers.paperWars.postMessage({store: what}); } catch (e) {} }
// Lock badges on paid tiles, pens and options; free players are steered back to free choices.
function applyArsenal() {
  const own = fullArsenal();
  document.querySelectorAll("#mapTiles .tile").forEach(t => t.classList.toggle("locked", !own && ARSENAL.maps.includes(t.dataset.map)));
  document.querySelectorAll("input[name=level]").forEach(r => r.closest(".tile").classList.toggle("locked", !own && ARSENAL.levels.includes(r.value)));
  ["optReinforce", "optFortWin"].forEach(id => { const el = $(id), row = el.closest(".row"); row.classList.toggle("locked", !own); el.disabled = !own; });
  if (!own) {
    if (ARSENAL.maps.includes($("optMap").value)) { $("optMap").value = "random"; markMap(); }
    const lv = document.querySelector("input[name=level]:checked"); if (lv && ARSENAL.levels.includes(lv.value)) document.querySelector("input[name=level][value=sergeant]").checked = true;
    $("optReinforce").value = 0; $("reinforceVal").textContent = "off"; $("optFortWin").checked = false;
    let fixed = false; [0, 1].forEach(i => { if (!ARSENAL.freePens.includes(INK[i])) { INK[i] = ["#1f4fa8", "#1e7a46"][i]; fixed = true; } });
    if (fixed && INK[0] === INK[1]) INK[1] = "#b3261e";
  } else if ($("reinforceVal").textContent === "off") { $("optReinforce").value = 3; $("reinforceVal").textContent = 3; }
  if (own && window.__settingsReady) applySettings(readSettings(), true);
  $("arsenalDepot").classList.toggle("hidden", own);
  $("arsenalPrice").textContent = ARSENAL.price;
  drawInkPickers();
}
function openArsenal(why) {
  $("arsenalWhy").textContent = why ? `${why} is part of the Full Arsenal.` : "";
  $("arsenalMsg").textContent = "";
  const buy = $("arsenalBuy");
  if (inApp()) { buy.disabled = false; buy.textContent = `Unlock for ${ARSENAL.price}`; $("arsenalRestore").classList.remove("hidden"); }
  else { buy.disabled = true; buy.textContent = "Get it in the iPhone app"; $("arsenalRestore").classList.add("hidden"); }
  $("arsenalSheet").classList.remove("hidden");
}

// ---------- menu pictures (user, 2026-11-03: "less text and more images") ----------
// Everything is drawn with the game's own pen functions, at the standard soldier size.
function picCtx(cv, w, h) {
  const d = Math.min(3, devicePixelRatio || 1); cv.width = w * d; cv.height = h * d;
  const c = cv.getContext("2d"); c.setTransform(d, 0, 0, d, 0, 0); return c;
}
function withStdSize(fn) { const o = opts; opts = {size: 46}; try { fn(); } finally { opts = o; } }
function miniPaper(c, w, h) {
  c.fillStyle = "#fbf8ef"; c.fillRect(0, 0, w, h); c.strokeStyle = "#dbe5f1"; c.lineWidth = 1;
  for (let y = 14; y < h; y += 14) { c.beginPath(); c.moveTo(0, y); c.lineTo(w, y); c.stroke(); }
}
function robot(c, x, y, ink) { // the computer: a stick soldier with a box head and an antenna
  const r = rand(5), L = pts => { c.beginPath(); pts.forEach(([a, b], i) => c[i ? "lineTo" : "moveTo"](a + (r() - .5) * .6, b + (r() - .5) * .6)); c.stroke(); };
  c.save(); c.strokeStyle = ink; c.lineWidth = 2; c.lineCap = c.lineJoin = "round";
  L([[x - 7, y], [x + 7, y], [x + 7, y + 12], [x - 7, y + 12], [x - 7, y]]); L([[x, y], [x, y - 5]]);
  c.beginPath(); c.arc(x, y - 6.5, 1.6, 0, 7); c.stroke();
  c.fillStyle = "#b3261e"; c.fillRect(x - 4, y + 4, 2.4, 2.4); c.fillRect(x + 1.6, y + 4, 2.4, 2.4);
  L([[x, y + 12], [x, y + 28]]); L([[x - 9, y + 21], [x, y + 16], [x + 9, y + 21]]); L([[x - 7, y + 42], [x, y + 28], [x + 7, y + 42]]);
  drawWeapon(c, {x, y, pose: 0, seed: 3, weapon: "bazooka", face: -1}, 1);
  c.restore();
}
const MAP_PIECES = {
  plain: [], boulders: [rock(28, 42, 14), rock(78, 28, 11), rock(118, 56, 16), rock(60, 72, 9)],
  pass: [mountain(42, 76, 64, 50), mountain(104, 82, 58, 40)],
  river: [{kind: "river", w: 18, pts: [[0, 50], [40, 38], [80, 56], [120, 42], [160, 52]]}],
  lake: [{kind: "lake", x: 74, y: 48, rx: 46, ry: 24}],
  bastogne: [{kind: "tree", x: 30, y: 44, r: 16}, {kind: "snowman", x: 76, y: 62, r: 15}, {kind: "tree", x: 120, y: 40, r: 14}, {kind: "snowman", x: 126, y: 78, r: 11}],
  frozen: [{kind: "lake", x: 70, y: 56, rx: 44, ry: 24}, {kind: "tree", x: 130, y: 36, r: 13}, {kind: "snowman", x: 22, y: 30, r: 12}],
  blizzard: [{kind: "tree", x: 34, y: 40, r: 15}, {kind: "snowman", x: 92, y: 60, r: 14}, {kind: "tree", x: 128, y: 74, r: 12}],
  harvest: [{kind: "hay", x: 34, y: 40, r: 15}, {kind: "pumpkin", x: 82, y: 66, r: 12}, {kind: "hay", x: 118, y: 34, r: 13}, {kind: "pumpkin", x: 120, y: 74, r: 9}],
};
function drawMap(c, id) {
  miniPaper(c, 150, 100);
  if (id === "random") {
    c.save(); c.globalAlpha = .35; drawTerrain(c, [rock(30, 30, 10), rock(124, 70, 12), mountain(120, 40, 40, 28)]); c.restore();
    label(c, "?", 75, 78, 74, "#b3261e", "Caveat"); return;
  }
  if (id === "plain") { // No Man's Land: grass tufts, a shell crater and barbed wire
    c.save(); c.strokeStyle = "#5f5b52"; c.lineWidth = 1.4; c.lineCap = "round";
    [[22, 30], [120, 24], [40, 82], [130, 80], [80, 20]].forEach(([x, y]) => { c.beginPath(); c.moveTo(x - 4, y); c.lineTo(x - 1, y - 6); c.moveTo(x, y); c.lineTo(x, y - 8); c.moveTo(x + 4, y); c.lineTo(x + 1, y - 6); c.stroke(); });
    c.beginPath(); c.ellipse(70, 70, 16, 7, 0, 0, 7); c.stroke(); c.globalAlpha = .4; c.beginPath(); c.ellipse(70, 71, 9, 3.5, 0, 0, 7); c.stroke(); c.globalAlpha = 1;
    c.beginPath(); for (let x = 6; x <= 146; x += 10) c.lineTo(x, 50 + (x / 10 % 2 ? -3 : 3)); c.stroke();
    for (let x = 16; x < 146; x += 20) { c.beginPath(); c.moveTo(x - 3, 47); c.lineTo(x + 3, 53); c.moveTo(x + 3, 47); c.lineTo(x - 3, 53); c.stroke(); }
    c.restore(); return;
  }
  drawTerrain(c, MAP_PIECES[id], null, !!(MAPS[id] && MAPS[id].ice));
  if (MAPS[id] && MAPS[id].snowing) { const r = rand(7); c.save(); c.fillStyle = "#fff"; c.strokeStyle = "#9fb3c8"; c.lineWidth = .6;
    for (let i = 0; i < 26; i++) { c.beginPath(); c.arc(r() * 150, r() * 100, 1.3 + r() * 1.2, 0, 7); c.fill(); c.stroke(); } c.restore(); }
}
function drawIcon(c, kind) {
  const ink = "#2b2a27"; c.strokeStyle = ink; c.fillStyle = ink; c.lineWidth = 2; c.lineCap = c.lineJoin = "round";
  const line = (...p) => { c.beginPath(); for (let i = 0; i < p.length; i += 2) c[i ? "lineTo" : "moveTo"](p[i], p[i + 1]); c.stroke(); };
  if (kind === "timer") { c.beginPath(); c.arc(17, 19, 12, 0, 7); c.stroke(); line(17, 19, 17, 11); line(17, 19, 22, 22); line(14, 4, 20, 4); line(17, 4, 17, 7); }
  else if (kind === "fire") { c.save(); c.translate(17, 18); c.rotate(-.5); c.strokeRect(-6, -2, 12, 14); c.restore(); c.strokeRect(9, 20, 18, 9); line(4, 9, 8, 13); line(6, 4, 10, 10); label(c, "!", 28, 14, 16, "#b3261e", "Caveat"); }
  else if (kind === "mg") drawWeapon(c, {x: 6, y: -4, pose: 0, seed: 1, weapon: "mg", face: 1}, .95);
  else if (kind === "fort") { c.save(); c.scale(.62, .62); drawFort(c, {x: 27, y: 4, hp: 3}, ink); c.restore(); }
  else if (kind === "chute") { c.beginPath(); c.arc(17, 13, 12, Math.PI, 0); c.closePath(); c.stroke(); line(5, 13, 15, 24); line(29, 13, 19, 24); line(17, 13, 17, 23);
    c.beginPath(); c.arc(17, 25, 2.2, 0, 7); c.stroke(); line(17, 27, 17, 31); }
  else if (kind === "flag") { line(9, 31, 9, 4); c.fillStyle = "#b3261e"; c.beginPath(); c.moveTo(9, 5); c.lineTo(27, 10); c.lineTo(9, 16); c.closePath(); c.fill(); line(4, 31, 16, 31); }
  else if (kind === "bleed") { c.save(); c.setLineDash([3, 3]); c.strokeStyle = "#b3261e"; c.beginPath(); c.arc(17, 17, 13, 0, 7); c.stroke(); c.restore(); blot(c, 17, 17, "#1f4fa8", 4); }
  else if (kind === "voice") { // a drill sergeant's megaphone, shouting
    line(4, 14, 9, 14, 20, 7, 20, 25, 9, 18, 4, 18, 4, 14); line(7, 18, 9, 25, 12, 25, 11, 19);
    c.strokeStyle = "#b3261e"; [5, 10].forEach(r => { c.beginPath(); c.arc(21, 16, r, -.7, .7); c.stroke(); }); }
  else if (kind === "whoosh") { c.globalAlpha = .9; [8, 15, 22].forEach((y, i) => { c.beginPath(); c.moveTo(3 + i * 3, y); c.quadraticCurveTo(14, y - 5, 24, y); c.stroke(); }); blot(c, 29, 15, "#b3261e", 2); }
  else if (kind === "size") { c.save(); c.translate(3, 8); c.scale(.42, .42); drawSoldier(c, {x: 10, y: 14, pose: 0, seed: 2, alive: true, name: "", weapon: "pistol"}, ink); c.restore();
    c.save(); c.translate(10, -1); c.scale(.66, .66); drawSoldier(c, {x: 20, y: 6, pose: 0, seed: 4, alive: true, name: "", weapon: "pistol"}, ink); c.restore(); }
}
function drawMenuPics() {
  withStdSize(() => {
    document.querySelectorAll("#menu canvas.pic, #campaigns canvas.pic").forEach(cv => {
      const k = cv.dataset.pic;
      if (k.startsWith("camp-")) { drawCampPic(picCtx(cv, 150, 100), k.slice(5)); return; }
      if (k.startsWith("map-")) { drawMap(picCtx(cv, 150, 100), k.slice(4)); return; }
      if (k === "ink0" || k === "ink1") {
        const i = +k[3], c = picCtx(cv, 44, 60);
        drawSoldier(c, {x: 18, y: 6, pose: i, seed: 31 + i, alive: true, name: "", weapon: i ? "tommy" : "rifle", face: 1}, INK[i]); return;
      }
      if (k === "recruit" || k === "sergeant" || k === "general") {
        const c = picCtx(cv, 84, 56); c.strokeStyle = INK[1]; c.fillStyle = INK[1]; c.lineWidth = 3.4; c.lineCap = c.lineJoin = "round";
        if (k === "general") [[28, 28], [56, 28]].forEach(([x, y]) => { c.beginPath(); for (let i = 0; i < 10; i++) { const a = i * Math.PI / 5 - Math.PI / 2, rr = i % 2 ? 6 : 14; c.lineTo(x + Math.cos(a) * rr, y + Math.sin(a) * rr); } c.closePath(); c.fill(); });
        else for (let i = 0; i < (k === "recruit" ? 1 : 3); i++) { const y = (k === "recruit" ? 22 : 12) + i * 11; c.beginPath(); c.moveTo(24, y + 10); c.lineTo(42, y); c.lineTo(60, y + 10); c.stroke(); }
        return;
      }
      const c = picCtx(cv, 150, 100); miniPaper(c, 150, 100);
      drawSoldier(c, {x: 38, y: 26, pose: 0, seed: 21, alive: true, name: "", weapon: "rifle", face: 1}, INK[0]);
      if (k === "friend") drawSoldier(c, {x: 112, y: 26, pose: 1, seed: 22, alive: true, name: "", weapon: "tommy", face: -1}, INK[1]);
      else robot(c, 112, 26, INK[1]);
      c.save(); c.strokeStyle = "#b3261e"; c.setLineDash([3, 4]); c.lineWidth = 1.6; c.beginPath(); c.moveTo(62, 30); c.quadraticCurveTo(75, 6, 88, 30); c.stroke(); c.restore();
    });
    document.querySelectorAll("#menu canvas.ico").forEach(cv => drawIcon(picCtx(cv, 34, 34), cv.dataset.ico));
  });
}
// The campaign folders: a manila file with its codename stamped on, and what's inside peeking out.
function drawCampPic(c, id) {
  c.save(); c.lineJoin = c.lineCap = "round";
  c.fillStyle = "#e9cf94"; c.strokeStyle = "#8a6a32"; c.lineWidth = 1.6;
  c.beginPath(); c.moveTo(14, 30); c.lineTo(14, 22); c.lineTo(52, 22); c.lineTo(58, 30); c.closePath(); c.fill(); c.stroke(); // the tab
  if (id === "regular") {
    drawSoldier(c, {x: 50, y: 10, pose: 0, seed: 41, alive: true, name: "", weapon: "rifle", face: 1}, INK[0]);
    drawSoldier(c, {x: 100, y: 10, pose: 1, seed: 42, alive: true, name: "", weapon: "tommy", face: -1}, INK[1]);
  } else if (id === "drumstick") {
    if (typeof drawTurkey === "function") drawTurkey(c, 56, 34, 1, 0); else drawPumpkin(c, 56, 40, 12);
    drawPumpkin(c, 104, 42, 13);
  } else if (id === "mistletoe") { // a sprig of mistletoe and a crayon Christmas tree peeking out
    c.save(); c.fillStyle = "#3f8f3f"; c.beginPath(); c.moveTo(104, 8); c.lineTo(120, 44); c.lineTo(88, 44); c.closePath(); c.fill();
    c.fillStyle = "#e3b341"; c.beginPath(); c.arc(104, 9, 3, 0, 7); c.fill();
    [[98, 30, "#c62828"], [110, 36, "#1f4fa8"], [104, 22, "#e3b341"]].forEach(([x, y, col]) => { c.fillStyle = col; c.beginPath(); c.arc(x, y, 2.2, 0, 7); c.fill(); });
    c.fillStyle = "#4f7a2a"; [[-1], [1]].forEach(([s]) => { c.beginPath(); c.ellipse(52 + s * 6, 30, 7, 3.5, s * .5, 0, 7); c.fill(); });
    c.fillStyle = "#f6f2e6"; c.strokeStyle = "#8a8a7a"; c.lineWidth = .8; [[49, 34], [55, 35]].forEach(([x, y]) => { c.beginPath(); c.arc(x, y, 2.3, 0, 7); c.fill(); c.stroke(); });
    c.strokeStyle = "#b3261e"; c.lineWidth = 2; c.beginPath(); c.moveTo(52, 26); c.lineTo(52, 14); c.stroke(); c.restore();
  }
  c.fillStyle = "#e9cf94"; c.strokeStyle = "#8a6a32"; c.fillRect(10, 46, 130, 50); c.strokeRect(10, 46, 130, 50); // the front cover
  const stamp = id === "regular" ? "PENCIL WAR" : id === "drumstick" ? "DRUMSTICK" : id === "mistletoe" ? "MISTLETOE" : "CLASSIFIED";
  c.translate(75, 72); c.rotate(-.05); c.font = '700 17px "Stardos Stencil", monospace'; c.textAlign = "center"; c.textBaseline = "middle";
  const w = c.measureText(stamp).width + 14; c.strokeStyle = "#b3261e"; c.lineWidth = 2.2; c.strokeRect(-w / 2, -13, w, 26);
  c.fillStyle = "#b3261e"; c.fillText(stamp, 0, 1);
  c.restore();
}
// A crayon pumpkin (picker art now; the Harvest map's pumpkins use it too).
// Crayon fall leaves scattered on a Harvest page (same spots every time for the same layout).
function drawLeaves(c, T) {
  const r = rand(Math.round(T[0].x * 7 + T[0].y)), cols = ["#d9622b", "#e3a12f", "#b8452a", "#c98a2a"];
  const w = c.canvas.width / (window.devicePixelRatio || 1), h = c.canvas.height / (window.devicePixelRatio || 1);
  c.save(); c.globalAlpha = .55;
  for (let i = 0; i < 14; i++) {
    const x = r() * Math.min(w, W), y = r() * Math.min(h, H), a = r() * 6.283, s = 4 + r() * 3;
    c.save(); c.translate(x, y); c.rotate(a); c.fillStyle = cols[i % 4];
    c.beginPath(); c.moveTo(-s, 0); c.quadraticCurveTo(0, -s * .9, s, 0); c.quadraticCurveTo(0, s * .9, -s, 0); c.fill();
    c.strokeStyle = "#7a3b17"; c.lineWidth = .8; c.beginPath(); c.moveTo(-s - 2, 0); c.lineTo(s, 0); c.stroke(); c.restore();
  }
  c.restore();
}
function drawPumpkin(c, x, y, r) {
  c.save(); c.lineJoin = c.lineCap = "round"; c.fillStyle = "#f08a24"; c.strokeStyle = "#a4520c"; c.lineWidth = 1.6;
  c.beginPath(); c.ellipse(x, y, r * 1.15, r * .9, 0, 0, 7); c.fill(); c.stroke();
  c.beginPath(); c.ellipse(x, y, r * .45, r * .9, 0, 0, 7); c.stroke(); // the ribs
  c.strokeStyle = "#4f7a2a"; c.lineWidth = 2.4; c.beginPath(); c.moveTo(x, y - r * .85); c.quadraticCurveTo(x + 2, y - r * 1.3, x + 5, y - r * 1.35); c.stroke(); // the stem
  c.restore();
}
// Each campaign shows its own battlefields: Drumstick only the Harvest Field, the regular war everything else.
function campaignMaps(id) {
  document.querySelectorAll("#mapTiles .tile").forEach(t => { const m = MAPS[t.dataset.map], own = (m && m.campaign) || "regular";
    t.style.display = t.dataset.map === "random" ? (id === "drumstick" ? "none" : "") : own === id ? "" : "none"; });
  if (id === "drumstick") $("optMap").value = "harvest";
  else if (id === "mistletoe") { if (!campaignMapIds("mistletoe").includes($("optMap").value)) $("optMap").value = "random"; }
  else if (MAPS[$("optMap").value] && MAPS[$("optMap").value].campaign) {
    const saved = window.__settingsReady ? readSettings().map : null;
    $("optMap").value = saved && MAPS[saved] && !MAPS[saved].campaign && (!ARSENAL.maps.includes(saved) || fullArsenal()) ? saved : "random";
  }
  markMap();
}
function markMap() { document.querySelectorAll("#mapTiles .tile").forEach(t => t.classList.toggle("on", t.dataset.map === $("optMap").value)); }
document.querySelectorAll("#mapTiles .tile").forEach(t => t.onclick = () => {
  if (t.classList.contains("locked")) return openArsenal(`The ${t.querySelector("span").textContent} map`);
  $("optMap").value = t.dataset.map; markMap();
});
document.querySelectorAll("input[name=level]").forEach(r => r.closest(".tile").addEventListener("click", e => {
  if (r.closest(".tile").classList.contains("locked")) { e.preventDefault(); openArsenal("The General"); }
}));
["optReinforce", "optFortWin"].forEach(id => $(id).closest(".row").addEventListener("click", () => !fullArsenal() && openArsenal(id === "optReinforce" ? "Reinforcements" : "Fort must fall")));
markMap();
drawInkPickers();
document.fonts.ready.then(drawMenuPics);

// A box sketched in pen: two slightly different passes, corners overshooting, drawn stroke by stroke up to k (0..1).
function penBox(c, x, y, w, h, color, seed, k = 1, lw = 2.6) {
  const r = rand(seed), j = () => (r() - .5) * 3.2, strokes = [];
  for (let pass = 0; pass < 2; pass++) strokes.push(
    [x - 6 + j(), y + j(), x + w + 6 + j(), y + j(), pass], [x + w + j(), y - 5 + j(), x + w + j(), y + h + 5 + j(), pass],
    [x + w + 6 + j(), y + h + j(), x - 6 + j(), y + h + j(), pass], [x + j(), y + h + 5 + j(), x + j(), y - 5 + j(), pass]);
  const upto = k * strokes.length;
  c.save(); c.strokeStyle = color; c.lineCap = "round";
  strokes.forEach(([x1, y1, x2, y2, pass], i) => {
    if (i >= upto) return; const f = Math.min(1, upto - i), bow = (r() - .5) * 4;
    c.globalAlpha = pass ? .55 : .95; c.lineWidth = pass ? lw * .6 : lw;
    c.beginPath(); c.moveTo(x1, y1); c.quadraticCurveTo((x1 + x2) / 2 + bow, (y1 + y2) / 2 + bow, x1 + (x2 - x1) * f, y1 + (y2 - y1) * f); c.stroke();
  });
  c.restore();
}
// The FOLD & FIRE stamp, inked once onto its own canvas (2x for sharpness): Stardos Stencil in a heavy frame,
// then worn with seeded specks and scuffs knocked out of the ink so it reads as a real rubber stamp.
let ffStamp = null;
function foldFireStamp() {
  if (ffStamp) return ffStamp;
  const k = 2, cnv = document.createElement("canvas"), g = cnv.getContext("2d"), text = "FOLD & FIRE";
  g.font = '700 30px "Stardos Stencil", "Special Elite", monospace'; const tw = g.measureText(text).width;
  cnv.width = (tw + 54) * k; cnv.height = 66 * k; g.scale(k, k);
  const w = tw + 54, h = 66;
  g.strokeStyle = g.fillStyle = "#b3261e"; g.lineWidth = 4.5; g.strokeRect(5, 5, w - 10, h - 10); g.lineWidth = 1.6; g.strokeRect(11, 11, w - 22, h - 22);
  g.font = '700 30px "Stardos Stencil", "Special Elite", monospace'; g.textAlign = "center"; g.textBaseline = "middle"; g.fillText(text, w / 2, h / 2 + 2);
  const r = rand(909); g.globalCompositeOperation = "destination-out";
  for (let i = 0; i < 520; i++) { g.globalAlpha = .35 + r() * .65; g.beginPath(); g.arc(r() * w, r() * h, .3 + r() * 1.1, 0, 7); g.fill(); } // ink specks
  for (let i = 0; i < 9; i++) { // dry scuffs where the rubber didn't take ink
    g.globalAlpha = .25 + r() * .35; g.lineWidth = 1 + r() * 2.5; g.lineCap = "round";
    const x = r() * w, y = r() * h; g.beginPath(); g.moveTo(x, y); g.lineTo(x + 10 + r() * 30, y + (r() - .5) * 6); g.stroke();
  }
  g.globalAlpha = .3; const grd = g.createLinearGradient(0, 0, w, 0); grd.addColorStop(0, "#000"); grd.addColorStop(.25, "transparent"); grd.addColorStop(1, "transparent");
  g.fillStyle = grd; g.fillRect(0, 0, w, h); // one side pressed lighter
  ffStamp = cnv; return cnv;
}
// ---------- intro ----------
// About 8 seconds of pencil and paper: the studio credit types out, a pencil writes the title, a FOLD & FIRE stamp,
// two stick armies stamp in, one shot arcs across (BOOM), the paper plane parachutes in a replacement, the drill
// instructor shouts "Paper Wars! Ten-hut!" over the bugle, and the page folds away like the Duo closing.
// It starts from a paper orders card because browsers only allow sound after a tap. Tap or Skip to jump to the menu.
const introCv = $("introCv"), ictx = introCv.getContext("2d");
const INTRO_MS = 8000, INTRO_SLOW = 1.35, introSparks = []; // intro clock runs 35% slower than real time
let introRun = 0, introT0 = 0, introCues = new Set();
const BLUE_ARMY = [[52, 338, 0], [96, 368, 1], [140, 334, 0]], BLACK_ARMY = [[308, 338, 1], [264, 368, 0], [220, 334, 1]];
function fitIntro() {
  const k = Math.min(innerWidth * .94 / W, (innerHeight - safeExtra() - 24) * .92 / IH), dpr = devicePixelRatio || 1;
  introCv.style.width = W * k + "px"; introCv.style.height = IH * k + "px";
  introCv.width = W * k * dpr; introCv.height = IH * k * dpr; ictx.setTransform(k * dpr, 0, 0, k * dpr, 0, 0);
}
function cue(name, at, t, fn) { if (t >= at && !introCues.has(name)) { introCues.add(name); fn(); } }
function drawIntro(t) { // the intro is the same for every campaign: no pilgrim hats or log cabins
  const o = opts; opts = o && {...o, campaign: "regular"};
  try { return drawIntroPlain(t); } finally { opts = o; }
}
function drawIntroPlain(t) {
  const c = ictx; opts = opts || {size: 46, reveal: 80}; // the drawing helpers read the soldier size
  paper(c, IH);
  // 1. the studio credit, typed
  const credit = "Tiny Bird, Big Dreams presents", n = Math.max(0, Math.min(credit.length, Math.floor((t - 150) / 38)));
  c.save(); c.font = '17px "Patrick Hand"'; c.fillStyle = "#6d6a62"; c.textAlign = "center"; c.globalAlpha = t > 2600 ? Math.max(.35, 1 - (t - 2600) / 900) : 1;
  c.fillText(credit.slice(0, n), W / 2, 58); c.restore();
  // 2. the pencil writes the title
  if (t > 500) {
    c.save(); c.font = '700 68px "Caveat"'; const tw = c.measureText("Paper Wars").width; c.restore();
    const k = Math.min(1, (t - 500) / 1400), x0 = W / 2 - tw / 2 - 4, x1 = W / 2 + tw / 2 + 8, edge = x0 + (x1 - x0) * k; // write exactly as wide as the title
    c.save(); c.beginPath(); c.rect(0, 80, k >= 1 ? W : edge, 110); c.clip(); label(c, "Paper Wars", W / 2, 156, 68, INK[0], "Caveat"); c.restore();
    if (k < 1) { // the pencil at the writing edge, wiggling
      const py = 132 + Math.sin(t / 45) * 14;
      c.save(); c.translate(edge + 4, py); c.rotate(-.75);
      c.fillStyle = "#f2c94c"; c.strokeStyle = PENCIL; c.lineWidth = 1.4; c.fillRect(0, -5, 52, 10); c.strokeRect(0, -5, 52, 10);
      c.fillStyle = "#f2b7c4"; c.fillRect(52, -5, 9, 10); c.strokeRect(52, -5, 9, 10);
      c.fillStyle = "#e9d3a8"; c.beginPath(); c.moveTo(0, -5); c.lineTo(-12, 0); c.lineTo(0, 5); c.closePath(); c.fill(); c.stroke();
      c.fillStyle = PENCIL; c.beginPath(); c.moveTo(-8, -1.6); c.lineTo(-12, 0); c.lineTo(-8, 1.6); c.closePath(); c.fill();
      c.restore();
    }
  }
  // 3. FOLD & FIRE rubber stamp, like the top-secret folder's (user, 2026-11-03): it drops in big and faint,
  //    slams onto the page with a little squash and shake, and leaves a worn, patchy ink print.
  if (t > 1700) {
    const img = foldFireStamp(), u = t - 1700, land = 260;
    let sc2 = 1, a = .9, dx = 0, dy = 0;
    if (u < land) { const e = u / land; sc2 = 1.7 - .7 * e * e; a = .2 + .7 * e * e; } // falling toward the paper
    else if (u < land + 220) { const e = (u - land) / 220; sc2 = 1 - .07 * Math.sin(e * Math.PI) ; dx = Math.sin(e * 40) * 3 * (1 - e); dy = Math.cos(e * 33) * 2 * (1 - e); } // the thump
    if (u < land) { // the stamp's shadow on the paper, shrinking as it comes down
      const e = u / land; c.save(); c.globalAlpha = .1 * e; c.fillStyle = "#3c301c"; c.filter = "blur(6px)"; c.translate(W / 2 + 4 + 10 * (1 - e), 214 + 8 * (1 - e)); c.rotate(-.09);
      c.fillRect(-img.width / 4 * .9, -img.height / 4 * .9, img.width / 2 * .9, img.height / 2 * .9); c.restore();
    }
    c.save(); c.translate(W / 2 + dx, 212 + dy); c.rotate(-.09); c.scale(sc2, sc2); c.globalAlpha = a;
    c.drawImage(img, -img.width / 4, -img.height / 4, img.width / 2, img.height / 2); c.restore();
  }
  // 4. the armies stamp in, one by one
  const s = sc();
  [[BLUE_ARMY, 0, 2300], [BLACK_ARMY, 1, 2380]].forEach(([army, side, start]) => {
    army.forEach(([x, y, pose], i) => {
      const at = start + i * 160;
      if (t < at) return;
      const pop = Math.min(1, (t - at) / 110), dead = side === 0 && i === 1 && t > 4560;
      c.save(); c.translate(x, y + 20); c.scale(1.35 - .35 * pop, 1.35 - .35 * pop); c.translate(-x, -(y + 20));
      drawSoldier(c, {x, y, alive: !dead, pose, seed: 40 + side * 10 + i, name: ""}, INK[side]); c.restore();
    });
    if (t > start + 520) drawFort(c, {x: side ? 296 : 64, y: 418, hp: 3}, INK[side]);
  });
  // 5. one shot arcs over from the black army and hits Blue's middle soldier
  if (t > 3900) {
    const from = [264, 360], to = [96, 388], k = Math.min(1, (t - 3900) / 650), pts = [];
    for (let j = 0; j <= 30 * k; j++) { const u = j / 30; pts.push([from[0] + (to[0] - from[0]) * u, from[1] + (to[1] - from[1]) * u - Math.sin(u * Math.PI) * 120]); }
    if (pts.length > 1) strokePath(c, pts, INK[1], .9);
    if (k >= 1) { blot(c, to[0], to[1], INK[1], 7); if (t < 6200) label(c, "HIT!", 96, 318, 42, RED, "Caveat"); }
  }
  drawSparks(c, introSparks);
  // 6. the paper plane parachutes in a replacement for Blue
  if (t > 4700) drawAirdrop(c, introDrop);
  // 7. the last line, under everything
  if (t > 6300) { c.save(); c.globalAlpha = Math.min(1, (t - 6300) / 300); label(c, "Ten-hut!", W / 2, 452, 38, RED, "Caveat"); c.restore(); }
}
const introDrop = {p: null, ink: INK[1], noStamp: true, pos: {x: 180, y: 318}, t0: 0, fly: 1600, tDrop: 750, tLand: 1650, tEnd: 2100, seed: 77, pose: 1};
// The intro ends on its final frame and waits (user, 2026-11-03): Replay, or To the menu (the page folds away).
const INTRO_END = 7300;
let introAtEnd = false;
function finishIntro() {
  introRun++; introAtEnd = true;
  introDrop.t0 = performance.now() - (INTRO_END - 4700); // the parachuted soldier has landed
  drawIntro(INTRO_END); $("introSkip").innerHTML = "To the menu &rsaquo;";
}
// Leaving the intro (user, 2026-11-03: the old flip was "lame"): the page is ripped in two down a jagged line,
// with a tearing sound, and the halves fall away to show the New mission page underneath.
function ripSound() {
  if (!ac) return; const t = ac.currentTime + .02;
  for (let i = 0; i < 16; i++) noiseBurst(t + i * .026 + Math.random() * .012, .045, "bandpass", 1400 + i * 160 + Math.random() * 400, .3, 1.6);
  noiseBurst(t, .46, "highpass", 2600, .12, .7);
}
function foldAway() {
  introRun++;
  const box = introCv.getBoundingClientRect(), img = introCv.toDataURL(), r = rand(Date.now() % 9973);
  // the tear line: top to bottom, wandering a little around the middle
  const line = []; for (let i = 0; i <= 30; i++) line.push([46 + (r() - .5) * 9 + Math.sin(i * 1.1) * 3, i / 30 * 100]);
  const pct = ([x, y]) => `${x.toFixed(1)}% ${y.toFixed(1)}%`;
  const left = `polygon(0 0, ${line.map(pct).join(", ")}, 0 100%)`;
  const right = `polygon(100% 0, ${line.map(pct).join(", ")}, 100% 100%)`;
  // under each half's edge, a ragged strip of bare white paper fibres sticks out past the print
  const fibre = d => line.map(([x, y]) => [x + d * (.9 + r() * 1.3), y]);
  const halves = [left, right].map((clip, side) => {
    const wrap = document.createElement("div"); wrap.className = "ripHalf " + (side ? "r" : "l");
    Object.assign(wrap.style, {left: box.left + "px", top: box.top + "px", width: box.width + "px", height: box.height + "px"});
    const edge = document.createElement("div"); edge.style.background = "#fffef9";
    edge.style.clipPath = side ? `polygon(100% 0, ${fibre(-1).map(pct).join(", ")}, 100% 100%)` : `polygon(0 0, ${fibre(1).map(pct).join(", ")}, 0 100%)`;
    const page = document.createElement("div"); page.style.backgroundImage = `url(${img})`; page.style.clipPath = clip;
    wrap.append(edge, page); document.body.appendChild(wrap); return wrap;
  });
  $("introBar").classList.add("hidden"); introCv.style.visibility = "hidden";
  $("intro").classList.add("ripping"); $("menu").classList.add("arrive");
  ripSound(); if (navigator.vibrate) try { navigator.vibrate([12, 30, 12, 30, 20]); } catch (e) {}
  // shiver as the tear starts, open a crack, then fall and spin away
  const fall = "cubic-bezier(.5,0,.85,.6)";
  [[-1, "-70vw, 115vh", -42], [1, "70vw, 125vh", 34]].forEach(([d, to, spin], i) => halves[i].animate([
    {transform: "none"}, {transform: `translate(${-2 * d}px, 1px)`, offset: .06}, {transform: `translate(${2 * d}px, -1px)`, offset: .12},
    {transform: `translate(${-2 * d}px, 0)`, offset: .18}, {transform: `translate(${6 * d}px, 2px) rotate(${2 * d}deg)`, offset: .28, easing: fall},
    {transform: `translate(${to}) rotate(${spin}deg)`}], {duration: 1100 + i * 60, fill: "forwards"}));
  setTimeout(() => { halves.forEach(h => h.remove()); introCv.style.visibility = ""; $("intro").classList.remove("ripping"); endIntro(); }, 1200);
  setTimeout(() => $("menu").classList.remove("arrive"), 1400);
}
function playIntro() { introDrop.ink = INK[1]; // the reinforcement joins the green army (user, 2026-11-03)
  introAtEnd = false; $("introSkip").innerHTML = "Skip &rsaquo;";
  const run = ++introRun; introCues = new Set(); introSparks.length = 0;
  $("intro").classList.remove("hidden", "folding", "carding"); $("introCard").classList.add("hidden"); $("introBar").classList.remove("hidden");
  fitIntro(); introT0 = performance.now();
  introDrop.p = {soldiers: []};
  const frame = () => {
    if (run !== introRun) return;
    const t = (performance.now() - introT0) / INTRO_SLOW; introDrop.t0 = performance.now() - (t - 4700); // the airdrop follows the slowed clock
    cue("pencil", 520, t, () => sound("pencil"));
    cue("stamp", 1960, t, () => sound("thump")); // lands at 1960 (1700 + the 260 ms drop)
    [...BLUE_ARMY, ...BLACK_ARMY].forEach((_, i) => cue("s" + i, (i < 3 ? 2300 + i * 160 : 2380 + (i - 3) * 160), t, () => sound("click")));
    cue("drum", 3300, t, () => sound("drum"));
    cue("fire", 3900, t, () => sound("thump"));
    cue("boom", 4560, t, () => { sound("hit"); burst(introSparks, "blood", 96, 388, INK[1]); });
    cue("plane", 4700, t, () => sound("plane"));
    cue("voice", 6250, t, () => { speak(bagPick("intro"), 0, "event"); setTimeout(() => run === introRun && sound("victory"), 900); });
    drawIntro(t);
    if (t < INTRO_END) return requestAnimationFrame(frame);
    finishIntro(); // hold the last frame until the player picks Replay or To the menu
  };
  requestAnimationFrame(frame);
}
// ---------- the start screen's battle in the distance (user, 2026-11-04) ----------
// A low rumble bed, plus distant shells (some with a whistle first), far-off machine-gun bursts and the odd plane, all
// muffled through a low-pass filter. Close hits shake the desk. It runs only while the case file is on screen.
// The iPhone app lets it play right away; a web browser keeps it quiet until the first tap.
const ambient = {on: false, timer: 0, bed: null};
function distant(name, gain, cutoff, delay = 0, rate = 1) {
  const b = buffers[name]; if (!b || !ambient.on) return;
  const src = ac.createBufferSource(), lp = ac.createBiquadFilter(), g = ac.createGain(), t = ac.currentTime + delay;
  src.buffer = b; src.playbackRate.value = rate; lp.type = "lowpass"; lp.frequency.value = cutoff;
  g.gain.value = gain; src.connect(lp); lp.connect(g); g.connect(sfxOut()); src.start(t);
}
function deskThud(power) { // 0..1: how close the shell landed
  const card = $("introCard"); if (!ambient.on || card.classList.contains("hidden")) return;
  const k = 1.5 + power * 4, jig = (n, a) => Array.from({length: n}, (_, i) => ({transform: `translate(${(Math.random() - .5) * a}px, ${(Math.random() - .5) * a * .5}px) rotate(${(Math.random() - .5) * a * .35}deg)`, offset: (i + 1) / (n + 1)}));
  card.animate([{translate: "0 0"}, {translate: `${(Math.random() - .5) * k}px ${k * .6}px`}, {translate: `${(Math.random() - .5) * k * .6}px ${-k * .3}px`}, {translate: "0 0"}], {duration: 380, easing: "ease-out"});
  card.querySelector(".pencils").animate([{transform: "none"}, ...jig(7, 1.5 + power * 3.5), {transform: "none"}], {duration: 650 + power * 300, easing: "ease-out"});
  card.querySelector(".eraser").animate([{transform: "none"}, {transform: `translate(${(Math.random() - .3) * (2 + power * 4)}px, ${-power * 3}px) rotate(${(Math.random() - .5) * 6}deg)`}, {transform: "none"}], {duration: 420, easing: "ease-out"}); // hops and settles back
  card.querySelector(".dim").animate([{opacity: 0}, {opacity: .45 * power + .1}, {opacity: .05}, {opacity: .3 * power}, {opacity: 0}], {duration: 520, easing: "steps(4)"});
  const dust = card.querySelector(".dust");
  for (let i = 0; i < 4 + power * 10; i++) {
    const d = document.createElement("i"); d.style.left = Math.random() * 100 + "%"; dust.appendChild(d);
    d.animate([{transform: "translateY(0)", opacity: .75}, {transform: `translate(${(Math.random() - .5) * 30}px, ${120 + Math.random() * 380}px)`, opacity: 0}], {duration: 1400 + Math.random() * 1600, easing: "ease-in"}).onfinish = () => d.remove();
  }
}
function battleEvent() {
  if (!ambient.on) return;
  const r = Math.random();
  if (r < .45) { // a shell lands somewhere out there
    const power = Math.random() ** 2, boom = Math.random() < .5 ? "explode" : "cannon";
    distant(boom, .15 + power * .45, 380 + power * 900, 0, .85 + Math.random() * .25);
    setTimeout(() => deskThud(power), 60);
  } else if (r < .7) { // incoming: the whistle first, then a close one
    distant("whistle", .08, 2600, 0, .9 + Math.random() * .2);
    const power = .45 + Math.random() * .55;
    setTimeout(() => { distant("explode", .3 + power * .4, 600 + power * 900); deskThud(power); }, 1250);
  } else if (r < .92) { // machine guns, far off
    distant("mgun", .07 + Math.random() * .06, 1100 + Math.random() * 600, 0, .9 + Math.random() * .2);
  } else distant("plane", .09, 900);
  ambient.timer = setTimeout(battleEvent, 1800 + Math.random() * 3800);
}
// If the player sits on the case file, the drill sergeant barks at them (user, 2026-11-04: after 15-30 seconds,
// something random like "It's time for battle, soldier!"; "No time to be chicken" gets chicken sounds).
function sergeantNag() {
  if (!ambient.on || $("introCard").classList.contains("hidden")) return;
  const line = bagPick("idle");
  speak(line, 0).then(len => { if (/chicken/i.test(line) && ambient.on) setTimeout(() => ambient.on && sound("chicken"), Math.max(900, (len || 1.4) * 1000 + 150)); });
  deskThud(.15); // he slams the desk a little
  ambient.nag = setTimeout(sergeantNag, 20000 + Math.random() * 15000);
}
async function startAmbient() {
  if (ambient.on) return; ambient.on = true;
  clearTimeout(ambient.nag); ambient.nag = setTimeout(sergeantNag, 15000 + Math.random() * 15000);
  try {
    ac = ac || new (window.AudioContext || window.webkitAudioContext)(); ac.state !== "running" && ac.resume().catch(() => {});
    await loadSfx(); if (!ambient.on) return;
    // the rumble bed: brown-ish noise, low-passed, with a slow swell
    const len = ac.sampleRate * 4, b = ac.createBuffer(1, len, ac.sampleRate), d = b.getChannelData(0);
    let last = 0; for (let i = 0; i < len; i++) { last = (last + .02 * (Math.random() * 2 - 1)) / 1.02; d[i] = last * 3.5; }
    const src = ac.createBufferSource(), lp = ac.createBiquadFilter(), g = ac.createGain(), lfo = ac.createOscillator(), lg = ac.createGain();
    src.buffer = b; src.loop = true; lp.type = "lowpass"; lp.frequency.value = 140;
    g.gain.setValueAtTime(0, ac.currentTime); g.gain.linearRampToValueAtTime(.22, ac.currentTime + 2.5);
    lfo.frequency.value = .09; lg.gain.value = .08; lfo.connect(lg); lg.connect(g.gain);
    src.connect(lp); lp.connect(g); g.connect(sfxOut()); src.start(); lfo.start();
    ambient.bed = {src, g, lfo};
  } catch (e) {}
  ambient.timer = setTimeout(battleEvent, 1600);
}
function stopAmbient() {
  ambient.on = false; clearTimeout(ambient.timer); clearTimeout(ambient.nag);
  const bed = ambient.bed; ambient.bed = null;
  if (bed) try { const t = ac.currentTime; bed.g.gain.cancelScheduledValues(t); bed.g.gain.setValueAtTime(bed.g.gain.value, t); bed.g.gain.linearRampToValueAtTime(0, t + .8); bed.src.stop(t + .9); bed.lfo.stop(t + .9); } catch (e) {}
}
function endIntro() { introRun++; $("intro").classList.add("hidden"); $("intro").classList.remove("folding"); afterIntro(); }
// ---------- Choose your campaign (Operation Drumstick, 1.1) ----------
// The first time, the picker comes after the intro; after that the game opens on the last campaign's New mission page,
// and "Campaigns" goes back to the picker (user-approved design, 2026-11-06).
const CAMPAIGNS = {regular: {name: "Regular War"}, drumstick: {name: "Operation Drumstick"}, mistletoe: {name: "Operation Mistletoe"}};
const SEEN_CAMPAIGNS = "paperWarsSeenCampaigns";
const currentCampaign = () => CAMPAIGNS[$("menu").dataset.campaign] ? $("menu").dataset.campaign : "regular";
function showCampaigns() {
  $("menu").classList.add("hidden"); $("campaigns").classList.remove("hidden"); window.scrollTo(0, 0);
  try { localStorage.setItem(SEEN_CAMPAIGNS, "1"); } catch (e) {}
}
function setCampaign(id) {
  if (!CAMPAIGNS[id]) id = "regular";
  $("menu").dataset.campaign = id;
  $("campName").textContent = id === "regular" ? "" : CAMPAIGNS[id].name;
  if (typeof campaignMaps === "function") campaignMaps(id);
}
function openCampaign(id) {
  setCampaign(id);
  $("campaigns").classList.add("hidden"); $("menu").classList.remove("hidden"); window.scrollTo(0, 0);
  if (window.__settingsReady) saveSettings();
  storyOnce(id); // the first time you open a holiday campaign, its true story
}
// True stories behind the holiday campaigns (user, 2026-11-06: "some real truth to it"). Checked against sources:
// National WWII Museum and Task & Purpose (Thanksgiving 1944); Wikipedia and Yokota Air Base (Operation Christmas Drop).
// 1.1 (user, 2026-11-13: "add emoji or something, make it fun facts"): a short emoji list. The 1944 turkey push had no code name.
const TRUE_STORIES = {
  drumstick: {title: "Thanksgiving, 1944",
    facts: [["🦃", "In November 1944, the U.S. Army set out to give every soldier in Europe a turkey dinner."],
      ["🚢", "One ship, the SS Great Republic, carried 1,604 tons of frozen turkey from New York."],
      ["🌲", "Even soldiers on the front line in the Hürtgen Forest got turkey, eaten out of their mess kits."],
      ["⏰", "Some dinners showed up a day or two late, but nearly everyone got their turkey."]],
    note: "🤫 It never had a code name. “Operation Drumstick” is our own made-up name, but the turkey was real."},
  mistletoe: {title: "Operation Christmas Drop",
    facts: [["✈️", "In 1952, a bomber crew flying from Guam saw islanders waving up at them from a tiny Pacific atoll."],
      ["🪂", "So they packed a box with supplies and dropped it to them by parachute."],
      ["🎁", "Every December since, Air Force crews have dropped food, supplies and toys to islands across Micronesia."],
      ["🏆", "It's the longest-running airdrop mission in the world."]],
    note: "✅ Operation Christmas Drop is the real name of a real mission."},
};
const STORY_SEEN = "paperWarsSeenStory";
function showStory(id) {
  const st = TRUE_STORIES[id]; if (!st) return;
  $("storyTitle").textContent = st.title; $("storyNote").textContent = st.note;
  $("storyText").replaceChildren(...st.facts.map(([e, t]) => { const li = document.createElement("li"); const i = document.createElement("span"); i.className = "factIcon"; i.setAttribute("aria-hidden", "true"); i.textContent = e; li.append(i, document.createTextNode(t)); return li; }));
  $("story").classList.remove("hidden");
}
function storyOnce(id) {
  let seen = {}; try { seen = JSON.parse(localStorage.getItem(STORY_SEEN)) || {}; } catch (e) {}
  if (!TRUE_STORIES[id] || seen[id]) return;
  seen[id] = 1; try { localStorage.setItem(STORY_SEEN, JSON.stringify(seen)); } catch (e) {}
  showStory(id);
}
$("storyClose").onclick = () => $("story").classList.add("hidden");
$("storyBtn").onclick = () => showStory(currentCampaign());
function afterIntro() {
  if (phase && phase !== "menu" && phase !== "over") return; // the Intro button mid-game never moves you
  let seen = false; try { seen = localStorage.getItem(SEEN_CAMPAIGNS) === "1"; } catch (e) {}
  if (!seen) showCampaigns();
}
document.querySelectorAll("#campaigns .camp").forEach(b => b.onclick = () => { if (b.disabled) return; pageTurn($("campaigns")); openCampaign(b.dataset.campaign); });
$("campaignsBtn").onclick = () => { pageTurn($("menu")); showCampaigns(); };
function showIntroCard() {
  introRun++; $("intro").classList.remove("hidden", "folding"); $("intro").classList.add("carding"); $("introCard").classList.remove("hidden"); $("introBar").classList.add("hidden");
  fitIntro(); ictx.clearRect(0, 0, W, IH); paper(ictx, IH); drawIntroPic();
  startAmbient();
}
// Each start-screen picture has its own layout: where its blank label is, where the stamps and orders go, and where
// its pencil cup and eraser sit (cut out so they can rattle). Numbers are percentages of the picture.
// ?art=pen or ?art=mixed previews the hand-drawn versions from art/ (user, 2026-11-04: "I like 3 or 5").
const START_ART = {
  // The built-in one: pen and marker on notebook paper (art/start-pen-*.webp, embedded). The cup and eraser are real
  // cut-outs along their outlines; the base picture has them filled in with desk, and the memo's eagle redrawn as a star.
  pen:   {lbl: [29.6, 55.4, 45, 7.4], secret: [10, 73, -9], orders: 65.5, tap: 82.5,
          pencils: [4.81, 3.91, 23.89, 19.79, "data:image/webp;base64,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"],
          eraser: [76.48, 20.52, 18.33, 8.18, "data:image/webp;base64,UklGRqojAABXRUJQVlA4WAoAAAAQAAAAxQAAnAAAQUxQSF0DAAANkGjbVttG74FKpEQumf7/P5cey2Rkq/GmSLaF4KavFREQJElu28ip6wwKcMLhjn4BPb8vzEwsJCLQpZI0VkS2q5seNzjKlutcs9jKbHc1aLBK89WXZaaF+6YymwEwRy8XsfSWSMcR7UZAHC3IPNa9sMoXRYYYrPN/0ajb/h58s1ScFyvA4Chbf1/+izYy/m6m2eIwUA5brnNrhtGTgXFYoapRdAogDisfWyGiqYA5DDU4yg4PcwNcyWk8zA2q2gq45OQG5X256wRacnKDs97cb/5fBGs2V1gWujflYA5MyckdVl8KvTebAcAkJ+c76ZfloW0SybAZFnxku4eUnNzNcQQokpMPgJCcPEH4yckfhD2bXwg4OXmHQJOTlwhxmK8ILjl5jKCSE2zobPXlUHKCDU5Wv9bqaTQMN1Ry+SXfD6PIwfF5xvvBzoUdSke2JyL4YKIjyRD7dC82VLWFBtdtM1Rw3zYDBfdtM0yYpW2GCKjaZv6f4F8kaUuI+BmA7XutFaGHtPs2PouZwMO2po2LWCGZbu53SDBvGAs8vQxo2fNhGR9x2mZCxFjbZpMKG7BtsylFJtq22ekFP960dfo7vDg1jB5CxM/Hse4tCI/bqrYEH1I93GybIUWIGTQuovLqYfjBNq1EicaMIu02ZvBOGrPp0iJLISOJpG2GH+uHqzK6WC0wg0lGn2+2Nw+VZMUIsF9sXW0fzY7gQ/p6t918YIUQMVZM635hxendLw33aU7sfl2w0+mAvUtc7y+4wkT4IUT8fOTfT9oQIvYIwRdnHiH04swnhF2c+YWQizPfEGxx5iECvcw75Kl6BvLW4L+OIib02OviyypLNXqUptfFcoEfm3vTnxUr9Oh25X35HBxPbV09H+XC+yCEiAOD1yVmYPC5xAwN/paY4cHXEjNEeFli4ocQ8dtS/hUhZviQvuk4ThRBh/T1ztTRqtAQnmbm9T91y58Zg5hu1rVzfpkrHPvLnOu+iBjKPjmzoGBGIYbYujomSHDVZzsoWHDU8xwLGhz0n8eCh6n3AtYJwzyfTrovc64Z6Tl76qaOFFOEFqcKLIo8VkS2rcwR4cUiVyy22h4WYkSxJurb7pAwo2p6Fp3kY6GGqaywys+Hd+1ho6k7S6TUQMghQuJynQQAVlA4ICYgAACQagCdASrGAJ0APlEgjEQjoiEWjGZIOAUEswFyl/qqUuccTx7//aPxQ92OuP4v+q/a7yeNQ+bj0j5zv976pf0P/2fcA/Tb9UfXQ9cP9w9B37XfuZ71HpL/2fqD/5n/mdaF6DHl3+zH/Z/+P6N3//zkPy9+BX3H8fvNnye+3/3X90+Pp1h5pfy38Cfs/Nfvv+QWod+Tfz7/WelZ9V27G2f7X0C/bD7F/y/ze/wHpy6uPWR7gH65/9Tj0fWfYI/Q3/b+6P6Zf7z/2f7D8svb7+i/6D/y/6L4Cf5t/Y/+B/g/3s/zH/////lK/d32gP3I//6bXqjT48djd/h5c8uJrRpmnp/VPZPiYWRaWlp6tJgsV6lvxtoIUd1P3Y9L3tvQHCbhfpCi/+LLtQ9ZuGEfazC4w2fdSZ/p6ngK2A7Xb3F0wTJc/ckLSp/dpbPEFM/jHEqqFncUQEFv8/bbbL3pIEGxxflFkN2ovRMYyC1KygI+fJWrKpmrDRFMOL2OcdtewAx3UH20KTOw0fWYHH3DSu9ybMHuYHZTJKWZPbEXkrzX3uYtjijoBI7dIYH9LQV2gSktugkagrSKDFUhQraT3G4iQ4GtMdEbjkq8j5eDY0Znpkn+sdQ+XGwXnSG5v5wNxqIJs4wWs+vf8aHJYi7zDHtrIM9hy7dcmRNlwitCtpt1IKuvgy7gfxK1VCUNlsNizHS+C0VuoXyeP+ymGpk8GVkVKYC6+TFC+S/CbazHGUOcW2/jCa1gtH63bnm6ysEHzKGWrnWxlVCkIVWCimoKYYD3qPO20PDnECSuLLpuLcMtwF8vfvT/2NuH4lfndB8FV/1J4vTKTZRinYuq3kMOCCMyda+ZtiTH2Mfm7Pi2823e1qu96GDbbCgeTH/WvqgHpgTtBBH6K+oF8psmy5uwB1LKcsSevepdtqPvE/9UrXwVo8otZNSXvxq9iEg5o6Iw1ZjD+tbVi5M6Uv7c32tsUCpzmtVGzdR0MIZst6LgJY+ho6Vp5eNcCMtjE3IU0aivE2Je+2KoSZAXkhPEVMVXhWmCTCB7mUhyupvPacrIqAzfw3GeLrP0lZU77FSgdQXbZPWPbNKrOOP+L+iwQ8jvi7pGN5VvUoO8+Oo4Lv55m+dut/cn+rPugcOH564VOAAA/vYBql//Hy62+HUH//+Hjsm3vv9Dp1xt9E+dEHTrylzC/uh2f77g/3yfPNiWvs5kn0Cf38h0uR/4a6sT7J3P4xcFfrn+/VpZjoWB+j/79PTDfMepIuWx1e8WPgZYSgsMbX2snZlRv/hS+S/5V+0Xgq+B3UV9umYvAsIjaU2LjzH9Hq814sPil/ztKyPu1D+fFfiwc69M9c6VDsLmqWMx8uyZ4LWL+sU7fduNfPNj1eeIJ4qX7kzoWIc3oIUbipuFCwow4KsdeqOxqs7gcTGISijl+z5pNHVrRWeUyqQ6GOmVua/bDEVHajTnjYoiwHRjittFbwpWECCcsusjNM1tefG0t4r97z+EtPbeE5NNDMBxx08KZY4MYcX1dk3QWcT0jTuZof/8o6ka8+8CtVJRuBbdUgKsWpmOmZacJV6fwVRtcEv7q/Yv0wDJ0yIBfirbvY6Xp33jp50gF+zRM8BNnw9pdcGZuljlQsd1Am4iG8fIHReTuqalsbIYC/AO9pSOWu0pN/UHG6lUTSgOYHTATYGZpQwz+f0TGNLHcschOoxyfH16q1QRg++33rfimA8B0Aw40d3Y0xlgb/l2dtIXpcVyBb79AuKVqOieIazhyLfZ92GHSOKsS2e/78dZl10BLuhT3TeS4QzTaj2g6d12oB72NT4MYTZNknM+u7lpn6IdpVYZy81sMklNf1/hH5t6H1ngSQgV2yDQ2DAgtuLmvy6L81K4VN//FBxuXESJ6huzrb9TOTBgzXeO5k9q8SKXNO8xuDy5j5RUD4qBfyxweJ19yqO0BYZmMGbZOS+QUA8evcTrKxf0u6xAJWb9o/srxiQztuTKO5aNkjJnPVKGd5gS22q6HJ2ifNMjp2WjXhZUp3GJP2je/r6ihNChFGXVLEsa+eYqTv9rObCWngAmcDvJ+LA23hOiXajofJL0nFQGp+qUzk7FliqQ2bEGW/Kx605uqM0X57ft7iQCSKvU/y67eSimxSuQrXVb1aPDVNbvrK0MpBN8XmuotCEzVLEwaVxXIDxwQR9AMRvJjAP4suQvWW+b0AqRK9LO6ui/D99jdGXV+B00QcbqKO/6HB0pinNd4gta0hXu5aJ2m3OKueQ9Yf1Rlfnj6QY0xwlsDjWZXXvkID8aEUTUob7hK+2J6fAO6dhlRh4u6vLSfITbHUGnTb0Hx+OXPr4+S9lis3KCQocdTTWZ90xDjwu84D7rDlqQfjBzDYp/ZDaD7Uig0y8HzXJ+QW1fnaXimFUIaafEFT64FNMd6c+B6ORgCiE2b8QV2gan8ejmUmlIKIFzcZq57HX4WWMYNevF+TOO+goH26nrt5U0B5apayp6SUfscPuiSPhYPJ8wb5SmhUTAyQgiHsEwx5HCl3dBn9yY+tDr6cX6ZkG/CgdkosWhCF+aNnTdwnk48gqH8EpVBh1lZ5zXwP5X6K/+cjwasATjiDTa0WmGfAJKYTRTf8AnWGvGwoFqWBPMJZylTp5gDVkS0VPTANdKau/vIgq64WyZkJV/zjFPXyL2PDTW7R7wNvkJmCIlToDdt+kerczrsqbK+sUfCw9pSYmMe/w/zkah/vZdB4ItiYtbPdOrkK/xYQDa4HHmMjyViVfZtFPnft8Z3yysB54aDykiPXLgTwpQo+6mcNEM9wfHDu1X/TXuYp3a+wQf1FxgpzTjmZovp6thw8CPy5ohF0jBU7ZLnKqSw1S85MRpA97vRwZD/PJgx03IMT4F3EpMSG+a7sHZFEKi61/k3+5PoojgNLgqkgUOSFDmULCKZhQKXWPJe6pSC7Kd43GPG5FVLuKluI1/CacZzelSbNTlMpxxe+jYjDt+jsA27q+z4y5ctcYOcxEnR1KxAhWXjD4EwiU2IXpOZ/bZARFoxeAoFDYn3xOyAPKwYrmV7B1S5gSyOUc42vT5JiFGgVjyEkuBLjv0sDtTduOZKr++K5glzlpqu6SPgnRZsKQLNC7MULJWgaZ52GFlZOOd45Il520unobjT4zRpn2yknZyNeGKA5qbskq1XAwWoxNkl88Qmyvcg5YKZ+9+LEsxY+0t3w4FJidOtT/rClBeNxDYm5Xn8CwYE7BDizec16oZcTOEV6gnQX9fKlzf4JsZOsWIXJjx8/w7i0n+AhqRK710uZDPuADQxUIBMgQyXEMG9vrK186rwxcsmAeouBlqOqDDj5Hygff+kA9XFyWfag/XrivfcSSXhHko34jv+E7uyyjL/GKpTfi5+dy1GolveSRkE52hnlN+B6z0B1KcDLvW/5ppXhSNDOsAUD/03wmH8KP05JwVJSqlVqjruIIhJl73EdPH3BWBLgz1gLyMOKBtu2Pp/yiDYfgS8Q0JxW7iq+/CJ17/Ho0+TfAFLQuqhGM3nWJFOuIMV/ZFf1FYjo8XgY9T6GTUZ34PnY/hJLkqp2O++1d0pxK36iWZz58l42OKeatWrF+4slvvDECzLYbSMALHcq8B7Ak2ytdJo6kKeiMCk0e1FFFrgWDNsLQBLPWQOgXNbnGY1WukwJWRAgu3Rcz++of1F7M7kjXp43bFvCEy4XSmPf5zfxxA1FOmh7xgI7E6i5AjjnowybGnYKbwVCikR6ttDhpwR2+HFyn3wKb/OBkTcIyVbGcZd/RAZjDOrIkJZMynuNe4O+FMi/NrB3QF/zsTg2P26j4EHraLk0GQHlAr0EXvzvCTA3M/24zFmLzMhbE1nZWt2/OV+0J3o8aPcQw6MX6jDEs8iIVhitfsT+9/XorsUpsVOHr+UGYNTeEqosCld9w19W8l+Knn+eSk/yd/F12UMJaZ85BZzigaMIHCOa1voGqiWATf1kh2r+B2BsosBQ+Vky0wN/4e60ElnfX0i8OC1+i9KEiR7yR0vUY1F4zFmuvv+aq8hCiUm8FQiZ5WzzitIxtzHp56dNSPNXUTBJcJrA9sgrTGOt9+H4XtHzyMs/hD7UAAu7YzoBAlKceOHBEHrOs8m1P3JJKBgAEal/3rsIy74+wMccFszr2p2TrtUTaG4W0EfXhfGE7/c+xWTOXLID27zbi+MuWsAc/Sjp9QLMBsqfpyu6cBZpnfwCfWp4EzB6qHkBOS93SYBe/mwq5Drg7QWiolDWOnc/kysaf46+kHoCk3e9cQxIEfPx8fObD31dr2MDm+MuNVXFHf3tL6ugnrk3QAro/rwBXinpg7cA/6L5lcXxj/V7PIZKtUQ338ixs0U9db2wVXh4h1R9nt5NqihP3Vmaybd76w3izD2aE+4KeKMCX+o6cZS1v0IMQ3W7YZWldAptLpITtvT6HldYrjGabIMST6453v9YsBSDQ2x2tetCNcDVuE4+bLJW3KHZKWjscccPhP59HR+kxyb9QEs8eoFbfhfi3N+hiKHtfAJxZICSYFNfLaXH2q0Vvt5NUK6hF9kOe3NIIrOeOp4TdgaD5P4x+UPvDqpem2j+mKUJ1VC/D39rW/UqggCdlRVqVZyuZlZVp3Wzx+yNBqRcMs+zBoJddlIN+/aLCUDvRFPWpQ+8dSW+Q64r53VwHpDoI10kQF9GXTdc5Gxcwgem+6dzhxUxoPIT9F8hHfi2UOXBtMR2d8k5n54z/LydJ4cK254iU1tgI2eb9+bY8Og/xuNvWlS6S8YSvVmG7Mzn79/l15BZXHjugrJCLKlIdUqVV1IZoPk0HaeV0dc2v0HJnCpPYmI9/kdp2IUi9Gt8BtZzAaGXRAT7cf9hl+oBIbq/CGk2USBNaoRhPxuoU4ZEGFuUFlWCplwOZs5YRyoVEBYIaLo7k2gCKtOwrFuDyYRKqBdOuuwXxxHRVa0n76qXNp9PoNJg5PntpVSgtSGwacdHhb2xy4i+GEL7Y68yd0Pnbi+EN8syQc18dNNJVUCi1EPRFjjl0spIwG/XhMZpa38v5GZ6y5yk8BC0Z1CO7BS8vhim3kuP4w4hZrdkldX3hwJkw1FHCvL1osl3683sXdGiOzjShpOkcSrOSJHIiwr+NS4+ppWoPUFVPD2qUgeo1DWGu8FmueKAXb6Fl4Q/4BMieqksApqa2qjclFzCIlEnyni3jQdjAE+R2WTlFkuUnkB+0Yon2S5Ukl6QFDGN6vWqvxGpPjLdVWXJTg9stYuV+YQ7PHiDgr63I0AYErWRv/4SzsfBf5EFihzOjyS6yBjvP4N1hvkLtJtOkgnY+VlzFwmbsutZlDRvMl3AQS7v0tNHX4yxe5WEExMhFQTxUU3WpWHG6j6AgHj2hMpdejgk46fqJMEF8RHvlgefuECTeOiPUCWUL1hfxoFdTU5VeuygsgzIB32b3yrVpesiygJTOpxQ0d0d+7N4pVxsH3nKdkyolE77qEEcCgKendu9HLOSwNa9lt63VhaZzqY7ao0DrIyGP0WAJRcy5O84wdgM4dzwjR3QRUWepJqF/+UKTrT/cDu8K+v7OTWyavXmqwcB5iygRPkG+Ga+hAdvs6MsMFT7WUl1JOxT1CUhgkrE2m3rHPn+AMG2tOnRlwJ+1HWGU336eMfi8yXXrmQ3HnIj6NISelNf/WTdDEuG+CLBEvOu6RHxJlcHyQZ3TGu9aQB1TxfOA/0dx7pECdDlZdM4sedeuUeXDSBZvOlpPsPo1lxF0ofrSGmd3txYBdzJ2d3LpMqehZF3NKaJ7NyB10OyYuHGxh4KZDyr/NWs0Sj4Pfc533WhSrAEbBTENpo1J6641ZnTjXooocBVi61j1TKvFNvkbP1O46PWspFYUM8MSFObJNdBw+2KrfRASm0v3nQepUetgCRnRey8sEvanyd/y50KBAphgLvAwR3AW9MESKkaSdLeEbaHl6r5H2FnA3tdxKdaFfSNafK6pTnOR5l3QND+e5NBjsfwLpRoDekeUctC+SGF3qWvLfAEwOLomfVFUrzwMBs/iLq3/Rg0+dGXRbOJBUoNTWzcA5Pi39Lpe3eShpxzdrVHjR6OVwlCRFBOlSKhTUmgnN/6m+/a1Ebqf8bRHRrhuI1Xmg/cd4t2UV2rNO43cngrJRbbhdfi/IZ88b3xrwSm8YIOhT8dahiCFMiFgX4gL30uRrS2GM159+Twi0oXfh+j0rIOz1BKSKapERRfEPMJzUlaVhriz62ByNQCgZB42tAzSAb6EcDHqY3GgqYsPO1JdNcV2uoEueoaNag0vIKhRLUEhGc3m7ZwGPdRArBS/54itEGpfux/B1GX7rM/Ubqpy6pQ0skgDiySAP6ovQDeaVcOeZTmyZf37Z9fxvCrWgfDmasynMx+dZeqa1kRd/gEfWrBHVRiciiMVeXjsoeYu7bkDA/jXV+719FLLzN3um1X08LStjMwjVeTwZuQZBQ+yGrlYGgBKYOkYlcwAsz7MvExH43wsSpl9srk4k2Yi1xQeUSVly6rOY77r2ozL/EbddEsnF9OOQmcVrrnexzcqRJ0/zEk0Kh2Cmnax7CT9V6s7aT8ZgHtTaLOTNKwhK3wPXwHZoRDI9XDAusVa19KyftJNB5CmULh1BSdniggzSN2uH+W+QPis86IujcJiIO7dt2c+NVBVi3ejXwS11gl7fvCuVaMo/+eOaIMRcJtsfkwrjVo7ZmLmiECNQADwIgwcoxl+NrBanTd4hsNKCLuvuA8JG34Wo7jk5KwAb58gnX0d+Al3Aswc0ZY/e3e4839E6iTh5o3ezY4quSw20UxTX1vZnDruZu4DcvZfGQrySBnvZxfuoy9I1CSYtIsioDXrzEDUm6zB9gRqHmf9uGPLQ5G+ir0cSVsVBEwznsotf9e6odQHFn3eJuJWRj0OR/Y2TeiI3PK/ufPv8IvAPEB1Vxa1JkkjpTKJVGNkLBuonlCRSOsBXP6cc/WvoXMgSSXdOW/Toxo4sxGX6059i7tHTxw/TZZkQjHMrXgGc1WO/zCpCyhg9i6DKnpQrXskDLV5ceUHTneokufmXbBr72HBFz6An7KfWcvZHzOFddN+fq+4cdyx2jd0EIF5/gFk4rB3/8Jaf/Hyde+v41/D12AAAAl2iNut75tUdf5yKsIk/zylhnLV50vNWBJahBtuNvUipNI34dUOYgVAgS8snQ1OuLDNfO8Nz6ExatP3xGytDtjSNdVtv1k5wma55Q7aLl+3rEqYHfX6osi2AlsGOmk/UBnOT7a+vY++s63xFaYBOlAGSExPdrRKQgJ5Zd1VmJ1mipbCNF/k/C/yuHT4uZcSjyeo4Y/tgjHbCADqcX443phDBeaKCpvWJyuraX0BkiINYghMR89uf6jRa8aVl7tJk7BUAMwUvUYcaD0uOWaaF27W/j19Fb9pT1BnGG2hvW5N0qDS/uoiAxLtXwxATra9nhYzjRNpoB0sKfMLM55CgxP9kqHH+PKgpJsCO+u0MOxSRJqBPZW9dzDLUNKiMEvFQUjcwLp9gRfGnRfTDkQBzYz/GFGcw8YKmSjlckQzFlgTCT3sJOnLOE6uVREvzScAu77pV6kInjhlImfuDpMgo4regHErvVnbesdyrB6liwF3kVeF2FX/rLrNs7Zfpsc48VYiRa97tB9xjXvy/GS4S5za9ZhaWqDiJsAd4I6Y/u41wfZLThGy7g7ItUxVvjsBbSDJ+jVd6N0w1wv+edXT3EQk7htjPcP+ZUo7r6LH6DaXQGhBOyrjBbN0X01BZs7yCzpAYqUDMCHDgXWIkZt690Eovqg/V/coSWcOiMIa0LYwOfsukF9WljjAXooi4wkeRJ+rm6i0HFbQQYvVbEMZtjj7Bu9rKZ446SkMs0gx/eQ69nUkUqWPVRwdKOy8iXoi4kQvkbDZopG404Js2HgMLym2NvTmbWraO3+H+cGgsJQAhMWfr7h2AE3mAN1eXRXonkhcLmNUEY7Rwe/5sI6yxMfD8y0j+0CbQAG8bd+rt51t93Xz9o0tSGcEDv4cPg/HA5tgYJChX64toFR8UKylgk0cvwSQjk5Ynn5a3QuavEtBHUZWQwTmuJtf1+PXbL2FIz0y0ZI4+7QH/QJbxWObdwvxNGVv1QiTedsGQTWaXyiQ+d36brhsNReu30aI5M43dlHkGMachqijoN2RxmMeKwN6KM/KquG0IN9/706vOs6J6B6xrhO4AAN/4l8wdlebwFQcXOo8m0R+Ud3+b9iYhPCuDfNNnJ+NQhrkLox1tRtc0wbbIlVRTFa2ahy52+YN9uRQUO1AiDmzDSbWCM21LL8tKutO6ftkMNCrV/LxZfe+63gcM4vvLkkgFr4766aW8ZqucFPpPtvHZYFdHfjhhbxupfFkxEOtXl3XXJmLUHoJ2nh9FuKd/3zaQ3Dnsk9fmXZ/SIdpXb0KvqN9GRS7GzRIx8oyK9jVurm+AxlnTngHQwfQQdkNqEmrKrmJ01CWBFcVYdyKjUhTc/O88wuKBi4ABZArjjlKDM8HvhIdJbIKVZRN0Ir4FvhvjZ3sfwlj/H/LN4ZhxZngXlh2wTLoxdckRey8/yOnJBbsyE8kMvGEsJqEo8hBPy9CXOUXpBtqjpye8E4Eesmd1lYTpGx99+fYLDx5aLN4drGU17cO6jNSFQsHvExArXQw3DNgAXemvBdU3HC1k0LqD9XbvI3v5LC+oMzBSh6JcJ/zX6XTSh1ct81BKbsPHsKmW/RXXG+0BLN3ZI0wc7PSPiizpGk7b4LnRQT6QQbYBxWE0RA0Qsx8KIZ2reSJmmYhNobcoz5wbRceMPFvMqH1bRcxrgsrFZfPmPYsj/Yvpe6WDUPFjlFFUupPL91HsIr7vX1gdW9Yhe1YmtW+SOt0Vl+gBYQ3Q03ufvpl9Ac+cK9U5FEhy4Fx2PgaaSXmGrP795845gmjeo+3g4jVILepvSufxCKL8zzz3gRLAXs7ktJME5GOFUY8vuhlvJQr1HHx2+gSxB1Bk8RGOzqA1WvHtpJAC/1uc4kQ7U7dhPIOyI0Zeq7uxjO2mQC4Esoj7pRu8M2PlCCVfv353LTrbj4LFHUVI+SkjtH9Fn/cx0/99voG9hgAjV+RVBZixIRn3CfLNf9+XUusYe99TXU4SWDSsLPXwYNit0ivxSxhPnNiMU/9Ry/8pFv/aG1Mb1gAADmbIYtAJZxUA3sqHFXvdoaEYvBt1z6bEEGOPvGFLIWHHmAqEBpJRaJku/vbwX2iorS3LLBwvEF+F7a86XwXv2ayl9HYcdL1S0sc1sLXW2t+iBDGlGHsxrrDGq9eMVakWmq0PlSvOsyU2I4Tm1vbr5BVPz9JEsoRrAQDYlCYof53zTHE4uloFsJ3e6oLMXgQvYpCmHpWSTXaBpQjfbssMWDgggwh6rzj6ajdWFxCdkJMYcBP8e6GlyJKgyfR41W5DADtmQBRJxFsjK0qCKvBAhhQD9a3U4E2+pToy8BSWuGN4MiGqMVgQyuTU4KbRPJ5AMwGOWeIi7FqP+Ur3D3MBudueWjQMMqZoYQeqWje8fx9KBPZjwDTd9MhWPL8OHpKikhHc9GVmXUdlDq123uZO8TfZlmp3ksb01hOFK/quDOCUiExEEQ8ZqoGNjXQmANsEVPlMpf/Ik1s25vLKfimD+T5/9rnooqT9iUvtKYeMmO0BzRsDmEP9kt9aHlIB6Tj/ZAjVZu2dfx8cojs0oJ95ou0BsMh68ZSdJZW2+aciwahOoW23VGMRPoiFM+z6sSsfcsjixZDPZ6T8LNVZdC7s2D/OR67bVCjuUetIk6Zj1ecBbwQ8mvXPa05BV4SHfpwKvtDYtcFKnra/BINett/oiYKUwPF0xYa6+zkpzrkCfVsOGn3M+qcl2tUkCEGLaaiZdNar8ODydvcxhI9Q14X8iBq1GQnfwAGiPnuLehr5/q87yjiVu2zI1gno/+X3ptOpTZ8guIfPRt52byAxEo8KEPN9JbNzMtGN2DfDVogTmzd+D+5LVvdHVrcnNHyn8X9WNWg7HqEOD9QGkgfBpHhnwqLYquqJRF6fffkPkVRp4jAd5obkeDjNyokGxCVcYM3Z4nptk9ym2E37mIiy377KxKrtmBANOSQYmg7RkplZY98kMaa/Xoz8ouV9w/9oX7atk9hxcwpX//E1iaEf/SNnjUSr3Bnu4+Et1dcgl9fj+BzsX28CrxJwX8k87/OqOtEkZMSp54sI3JHm6ieuAnVLcCd83cqa75z/jvuxZFeAX4c1f8mBxi79qcW3V6hmjb9jM/M0Vbr+APG1LlgWICpLSJ+gecKZnxCIVPfHcapIGNT1Mb+w/f4iccudl21r70kh6SvqLECQ271A43+D5o7JtXNxuU37YwNK2Hyyv98SmtA+jH2vPwIVviXhG8Bj+D7R+2d3cyy7EQ1AHfJ1yP+eiJgaPxi81T7gGvy3zh248OXU2ey51k7OHrkoySlWIoqNyLor5mW5RYJUrawOpAeZyAeZ5UmQD82u1xc8UKEWcdCWBYeV3xupi9PIz5o1yhTAN8x8+IB8kIwn1O0vFSyuB4Y98nFr6YvtJqtQ2SGbiOs5jnPX7ZPkL1O59/qDOhgr5XzCEP0ROuaaIE0zslyAP2YNmX1NiUVQs/vsvgiYG4B/Vu0bvbq/v7j8J63N2dNRsqlFUmz2fUiQvjZGBhCfUPa7ZRZgOzvElm+t0cT3Wi2a4EiPJxMzAkQ5H/JiC+2nFBGmExVx/tBYj653szqpv7/eVcub7QR0IIGgQ2gpIsFDM2jHH4aupC4+lFrRxYJiuSO+jfDbVBzlzqL470difkCq+1fYWSxH+ECZgYSFVFbrjb5UiZ/kwUozieA8VT3Lq6b9fvT1fpHuRYqwe0SdyU/x+o8S61oHb/y+VD8MVR7US7kum5TrUYbHhHVg61XHg5j2Gfp47+If5W6lKvQL4BXstTMSufQ0Wo54sA/1+0EKveohHXmJVvpm6Jpjxk9HI5wckGKmY/H6wPux8oauFY0danGdpTgWAAAA"]},
  // Earlier candidates, kept for comparison: ?art=paint or ?art=mixed (their pictures live in art/, not in the app).
  paint: {lbl: [33.6, 41.2, 32.2, 7.4], secret: [12, 53.5, -8], orders: 61, tap: 73, pencils: [67, -3, 27, 15], eraser: [84, 4, 18, 12], file: "art/start-folder.webp"},
  mixed: {lbl: [25.6, 44.6, 49.6, 8], secret: [33, 56, -8], orders: 63, tap: 87, pencils: [-4, -3, 27, 21], eraser: [30, -2, 22, 13], file: "art/start-mixed.webp"},
};
function layoutStartArt() {
  const key = (location.search.match(/[?&]art=(\w+)/) || [])[1], art = START_ART[key] || START_ART.pen, card = $("introCard");
  if (art.file) document.documentElement.style.setProperty("--folderArt", `url("${art.file}")`);
  const at = (el, l, t, w, h) => Object.assign(el.style, {left: l + "%", top: t + "%", ...(w != null ? {width: w + "%", height: h + "%"} : {})});
  at(card.querySelector(".lbl"), ...art.lbl);
  const sec = card.querySelector(".secretstamp"); at(sec, art.secret[0], art.secret[1]); sec.style.rotate = art.secret[2] + "deg";
  card.querySelector(".orders").style.top = art.orders + "%"; card.querySelector(".tap").style.top = art.tap + "%";
  [["pencils", art.pencils], ["eraser", art.eraser]].forEach(([cls, [l, t, w, h, cut]]) => {
    const el = card.querySelector("." + cls); at(el, l, t, w, h);
    if (cut) { el.classList.add("cut"); el.style.backgroundImage = `url("${cut}")`; el.style.backgroundSize = "100% 100%"; el.style.backgroundPosition = "0 0"; return; }
    el.style.backgroundSize = `${10000 / w}% ${10000 / h}%`; el.style.backgroundPosition = `${l / (100 - w) * 100}% ${t / (100 - h) * 100}%`;
  });
}
layoutStartArt();
function drawIntroPic() {
  if (!$("introPic")) return;
  const c = picCtx($("introPic"), 220, 92); miniPaper(c, 220, 92);
  withStdSize(() => {
    [[30, 0, "rifle"], [72, 1, "bazooka"]].forEach(([x, pose, weapon], i) => drawSoldier(c, {x, y: 22 + (i % 2) * 6, pose, seed: 61 + i, alive: true, name: "", weapon, face: 1}, INK[0]));
    [[190, 1, "tommy"], [148, 0, "grenade"]].forEach(([x, pose, weapon], i) => drawSoldier(c, {x, y: 22 + (i % 2) * 6, pose, seed: 71 + i, alive: true, name: "", weapon, face: -1}, INK[1]));
  });
  c.save(); c.strokeStyle = "#b3261e"; c.setLineDash([4, 5]); c.lineWidth = 1.6; c.beginPath(); c.moveTo(94, 30); c.quadraticCurveTo(110, 2, 126, 30); c.stroke(); c.restore();
  label(c, "vs", 110, 62, 26, "#b3261e", "Caveat");
}
document.fonts.ready.then(() => !$("introCard").classList.contains("hidden") && drawIntroPic());
$("introCard").onclick = async () => {
  stopAmbient();
  loadSfx(); ac.state !== "running" && ac.resume();
  await Promise.all([document.fonts.load('17px "Patrick Hand"'), document.fonts.load('700 30px Caveat'), document.fonts.load('700 30px "Stardos Stencil"')]).catch(() => {});
  playIntro();
};
$("introSkip").onclick = e => { e.stopPropagation(); introAtEnd ? foldAway() : finishIntro(); }; // Skip jumps to the last frame
$("introReplay").onclick = e => { e.stopPropagation(); if (talking) try { talking.src.stop(); } catch (err) {} playIntro(); }; // start again from the top
introCv.onclick = () => !introAtEnd && finishIntro(); // a tap during the intro skips to its last frame
$("introBtn").onclick = () => playIntro();
window.addEventListener("resize", () => !$("intro").classList.contains("hidden") && fitIntro());
if (/nointro/.test(location.search)) endIntro(); else showIntroCard();
// The voices setting is remembered on this device.
try { $("optVoices").checked = localStorage.getItem("paperWarsVoices") !== "off"; } catch (e) {}
$("optVoices").onchange = () => {
  if (!$("optVoices").checked && talking) try { talking.stop(); } catch (e) {}
  try { localStorage.setItem("paperWarsVoices", $("optVoices").checked ? "on" : "off"); } catch (e) {}
};
// The match settings (More orders, opponent, rank, battlefield) are remembered too (user, 2026-11-05: "I had unchecked
// fort ... closed the app and went back in and it was on again"). The key starts with paperWars, so the app keeps it in
// the player's iCloud like everything else. Full Arsenal choices are kept and come back once the purchase is confirmed.
const SETTINGS_KEY = "paperWarsSettings";
const readSettings = () => { try { const s = JSON.parse(localStorage.getItem(SETTINGS_KEY)); return s && typeof s === "object" ? s : {}; } catch (e) { return {}; } };
function saveSettings() {
  const radio = n => (document.querySelector(`input[name=${n}]:checked`) || {}).value;
  const s = {fort: $("optFort").checked, fortWin: $("optFortWin").checked, brassBonus: $("optBrassBonus").checked, near: $("optNear").checked, fireBy: radio("fireBy"),
    flings: +$("optFlings").value, size: +$("optSize").value, reveal: +$("optReveal").value, timer: +$("optTimer").value, hitAgain: +$("optHitAgain").value,
    foe: radio("foe"), level: radio("level"), map: $("optMap").value, campaign: currentCampaign()};
  const prev = readSettings(); // Full Arsenal choices the free game can't show are kept as they were
  if (MAPS[s.map] && MAPS[s.map].campaign) s.map = prev.map || "random"; // a campaign's own map never replaces your usual battlefield
  if (fullArsenal()) s.reinforce = +$("optReinforce").value; else { if ("reinforce" in prev) s.reinforce = prev.reinforce; s.fortWin = prev.fortWin;
    if (ARSENAL.maps.includes(prev.map) && s.map === "random") s.map = prev.map; if (ARSENAL.levels.includes(prev.level) && s.level === "sergeant") s.level = prev.level; }
  try { localStorage.setItem(SETTINGS_KEY, JSON.stringify(s)); } catch (e) {}
}
function applySettings(s, arsenalOnly = false) {
  const own = fullArsenal(), set = (id, v, label, show) => { if (v == null) return; $(id).value = v; if (label) $(label).textContent = show ? show(v) : v; };
  const pick = (n, v) => { const r = v != null && document.querySelector(`input[name=${n}][value="${v}"]`); if (r) r.checked = true; };
  if (!arsenalOnly) {
    if (typeof s.fort === "boolean") $("optFort").checked = s.fort;
    if (typeof s.near === "boolean") $("optNear").checked = s.near;
    if (typeof s.brassBonus === "boolean") $("optBrassBonus").checked = s.brassBonus;
    pick("fireBy", s.fireBy); pick("foe", s.foe);
    set("optFlings", s.flings, "flingVal"); set("optSize", s.size, "sizeVal"); set("optReveal", s.reveal, "revealVal");
    if (s.timer != null && [...$("optTimer").options].some(o => +o.value === +s.timer)) $("optTimer").value = s.timer;
    if (s.hitAgain != null && [...$("optHitAgain").options].some(o => +o.value === +s.hitAgain)) $("optHitAgain").value = s.hitAgain;
    if (!ARSENAL.levels.includes(s.level)) pick("level", s.level);
    if (s.map && !ARSENAL.maps.includes(s.map) && [...$("optMap").options].some(o => o.value === s.map)) { $("optMap").value = s.map; markMap(); }
  }
  if (own) { // the Full Arsenal ones only when it's owned
    if (typeof s.fortWin === "boolean") $("optFortWin").checked = s.fortWin;
    if (s.reinforce != null) set("optReinforce", s.reinforce, "reinforceVal");
    if (ARSENAL.levels.includes(s.level)) pick("level", s.level);
    if (ARSENAL.maps.includes(s.map)) { $("optMap").value = s.map; markMap(); }
  }
}
window.__settingsReady = true; applySettings(readSettings()); applyArsenal();
setCampaign(readSettings().campaign || "regular"); // shown on the New mission page (the picker, if it's up, stays up)
document.addEventListener("change", e => e.target.closest && e.target.closest("#menu") && e.target.matches("input, select") && e.target.name !== "rvMode" && saveSettings());
document.querySelectorAll("#mapTiles .tile").forEach(t => t.addEventListener("click", () => !t.classList.contains("locked") && saveSettings()));
$("startBtn").onclick = () => { if (inkProblem()) return; rematchFirst = null; pageTurn($("menu")); newMatch(); };
$("rematchBtn").onclick = () => opts && opts.online ? onlineBackToLobby() : pageTurn($("over")) || newMatch(opts.bootcamp ? {...opts, bootcamp: false} : null); // after Boot Camp, a rematch is a normal match
const rvHighlights = () => document.querySelector("input[name=rvMode]:checked").value === "hl";
$("watchBtn").onclick = () => { $("replayView").classList.remove("hidden"); $("videoNote").classList.add("hidden"); playReplay(rvHighlights()); };
$("rvPlay").onclick = () => playReplay(rvHighlights());
$("rvSave").onclick = () => saveReplayVideo(rvHighlights());
document.querySelectorAll("input[name=rvMode]").forEach(r => r.onchange = () => r.checked && playReplay(rvHighlights()));
$("rvBack").onclick = () => { replayRun++; if (talking) try { talking.src ? talking.src.stop() : talking.stop(); } catch (e) {} $("replayView").classList.add("hidden"); };
window.addEventListener("resize", () => !$("replayView").classList.contains("hidden") && replayLayout());
$("cabBtn").onclick = showCabinet;
// The lid swings up, the goods glow, then the sheet opens.
$("arsenalBtn").onclick = () => {
  const c = $("arsenalBtn"); if (c.classList.contains("opening")) return;
  c.classList.add("opening"); sound("click");
  setTimeout(() => openArsenal(), 750);
  setTimeout(() => c.classList.remove("opening"), 1600);
};
$("arsenalClose").onclick = () => $("arsenalSheet").classList.add("hidden");
$("arsenalBuy").onclick = () => { if (!inApp()) return; $("arsenalBuy").disabled = true; $("arsenalMsg").textContent = "Opening the App Store..."; askStore("buy"); };
$("arsenalRestore").onclick = () => { $("arsenalMsg").textContent = "Checking your purchases..."; askStore("restore"); };
window.awardArsenalMedal = () => { const r = loadRecord(); if (!r.medals["Full Arsenal"]) { r.medals["Full Arsenal"] = 1; saveRecord(r); updateCabCount(); } };
if (fullArsenal()) awardArsenalMedal();
window.onArsenalUnlocked = () => { $("arsenalSheet").classList.add("hidden"); typeof awardArsenalMedal === "function" && awardArsenalMedal(); };
applyArsenal(); askStore("status");
// Go AWOL: abandon the match and head back to HQ. It isn't counted on the service record.
function goAwol() {
  if (onlineOn()) onlineAwol(); // the other phone wins by forfeit
  const pages = ["game", "tent"].some(id => !$(id).classList.contains("hidden")) ? snapPages() : [];
  setTimeout(() => crumpleAway(pages), 0);
  matchId++; replayRun++; clearInterval(turnTimer); turnEnds = 0; phase = "menu"; pending = flick = dotAim = null; clearTurkeys();
  coachQ.length = 0; $("coach").classList.add("hidden");
  if (talking) try { talking.src ? talking.src.stop() : talking.stop(); } catch (e) {}
  ["game", "tent", "over", "replayView", "foldFx"].forEach(id => $(id).classList.add("hidden"));
  $("menu").classList.remove("hidden"); window.scrollTo(0, 0);
}
document.querySelectorAll("[data-awol]").forEach(b => {
  let armed = null;
  b.onclick = () => {
    if (armed) { clearTimeout(armed); armed = null; b.classList.remove("sure"); b.innerHTML = "&#9873; Go AWOL"; return goAwol(); }
    b.classList.add("sure"); b.textContent = "Desert your post? Tap again";
    armed = setTimeout(() => { armed = null; b.classList.remove("sure"); b.innerHTML = "&#9873; Go AWOL"; }, 3000);
  };
});
$("cabClose").onclick = () => $("cabinet").classList.add("hidden");
updateCabCount();
$("bootBtn").onclick = () => { rematchFirst = null; pageTurn($("menu")); newMatch(BOOTCAMP); };
document.querySelectorAll("input[name=foe]").forEach(r => r.onchange = () => {
  $("levelRow").classList.toggle("hidden", r.value !== "cpu" || !r.checked);
  $("p2InkLabel").textContent = r.value === "cpu" && r.checked ? "Computer" : "Player 2";
});
$("menuBtn").onclick = () => { if (opts && opts.online) { onlineLeave(); $("rematchBtn").textContent = "Rematch"; $("menuBtn").textContent = "Change settings"; } pageTurn($("over")); replayRun++; $("coach").classList.add("hidden"); $("over").classList.add("hidden"); $("menu").classList.remove("hidden"); };
window.addEventListener("resize", fit);
// Canvas text only uses web fonts once they have loaded.
Promise.all([document.fonts.load('700 30px Caveat'), document.fonts.load('20px "Patrick Hand"')]).then(() => players && render()).catch(() => {});
window.addEventListener("keydown", e => {
  if (e.target && e.target.closest && e.target.closest("#tauntWheel")) return; // the wheel's own buttons work from a keyboard
  if (e.code === "Space" || e.code === "Enter") { e.preventDefault(); fire(); }
});
// ---------- online: transport and match protocol (two-phone multiplayer, 1.2) ----------
// The game talks only to `net`. Under it sits one transport: Game Center (gameCenterNet, through the iPhone app's bridge)
// or, for automated tests, fakeNet (?fakenet=<room>: tabs of one browser talk over a BroadcastChannel). A relay can be
// another transport later without touching the game. A transport is
//   {kind, id, available(), connect(), host(), invite(), send(ids, data), leave(), onEvent(fn)}
// and calls fn({event: "auth", ok, id} | {event: "people", people: [{id}]} | {event: "message", from: id, data}
//   | {event: "left", id} | {event: "back", id}). Ids are the transport's (Game Center's gamePlayerID); the game only
// sees call-sign pids, which `hello` maps to ids.
// The game's side:
//   net.available(), net.me() -> {pid, isHost, id, tag, soldier}, net.host({owns}) -> {ok, why}, net.invite(),
//   net.send(msg, to: "all" | "opponent" | "spectators" | [pid]), net.on(type, fn) -> off, net.leave(),
//   net.peers(), net.roles() -> {host, seats, spectators, queue}, net.catchup(pid), net.hello().
//   on(): any message type, "message" (every one), "people", "hello", "left", "back", "update", "auth", "removed", "catchup",
//   "matchmaker" ({ok: false, reason: "cancelled" | "failed" | "signed-out"}: the invite screen closed without a match).
// Every message on the wire is {v: 1, t, from: pid, s: session, k: count, pub?, m?, ...}. Secrecy (sendGuard): army data
// (soldiers / fort / known / army / armies) never leaves this phone before this phone has itself sent `over` (an
// opponent's "over" can't trick it into revealing), and private content (a Rock-Paper-Scissors pick, or anything marked
// private) only ever goes to the opponent. Shots and results carry n and are handed to the game exactly once, in turn
// order (shot 1, result 1, shot 2, ...), however the network duplicates or reorders them.
// Only the two seated players' hidden / rps / shot / result / reinforce / over count (net.turnCheck adds whose turn it is),
// and a pid, once it has said hello from one transport id, can't be claimed from another.
const NET_V = 1, NET_UPDATE_TEXT = "Update Paper Wars to play together.";
const NET_TYPES = ["hello", "lobby", "start", "hidden", "rps", "shot", "result", "reinforce", "taunt", "spin", "queue", "remove", "over", "reveal", "catchup", "spinreq", "rematch", "ping"];
// The catch-up log is bounded: the host's own spins and the seated players' taunts count only up to a few dozen each
// (anyone may send a taunt or a queue request with pub: true, so neither can bloat or poison what a late spectator gets).
const NET_LOG_MAX = 1500, NET_LOG_SPINS = 30, NET_LOG_TAUNTS = 60;
const NET_HOST_ONLY = ["lobby", "start", "spin", "remove", "catchup"];
const NET_SEATED = ["hidden", "rps", "shot", "result", "reinforce", "over", "reveal", "ping"]; // only the two seated players may send these (ping: a keepalive, opponent only, never logged)
const NET_LOGGED = ["start", "hidden", "rps", "shot", "result", "reinforce", "taunt", "spin", "queue", "over", "reveal"]; // what a late spectator is caught up on
const NET_ARMY_KEYS = ["soldiers", "fort", "known", "army", "armies"];
const NET_MAX = 60000, NET_CHUNK = 40000; // Game Center's reliable messages top out near 87 KB
const NET_PID = /^[0-9a-f]{16}$/;
// Where a shot or result sits in the match's turn order (null for messages that aren't ordered).
const netPos = m => (m.t === "shot" || m.t === "result") && Number.isInteger(m.n) && m.n >= 1 && m.n < 1e6 ? 2 * m.n - (m.t === "shot" ? 2 : 1) : null;
// The first army key anywhere inside o (or "too deep"), else null.
function netArmyKey(o, depth = 0) {
  if (!o || typeof o !== "object") return null;
  if (depth > 30) return "too deep";
  for (const [k, v] of Object.entries(o)) { if (NET_ARMY_KEYS.includes(k)) return k; const d = netArmyKey(v, depth + 1); if (d) return d; }
  return null;
}
const netPrivate = m => !!m && (m.private === true || (m.t === "rps" && m.pick != null));
const netOwns = () => ({arsenal: fullArsenal()});
const netCleanOwns = o => ({arsenal: !!(o && o.arsenal === true)});
// A call sign from another phone: only words from our own lists, a 4-digit number and a soldier from the allowed looks,
// so a modified app can't get typed text onto anyone's screen. Anything else becomes a safe one made from the pid.
function netCleanTag(tag, pid) {
  const h = parseInt(String(pid).slice(0, 8), 16) || 0, w = tag && Array.isArray(tag.words) ? tag.words : [];
  const A = CALLSIGN_WORDS.a, B = CALLSIGN_WORDS.b;
  const n = tag && (typeof tag.num === "number" || typeof tag.num === "string") && /^\d{4}$/.test(String(tag.num)) && +tag.num >= 1000 ? +tag.num : 1000 + h % 9000;
  const rank = tag && Number.isInteger(tag.rank) && tag.rank >= 0 && tag.rank < RANK_ABBR.length ? tag.rank : 0;
  return {words: [A.includes(w[0]) ? w[0] : A[h % A.length], B.includes(w[1]) ? w[1] : B[(h >>> 8) % B.length]], num: n, rank};
}
// Which campaigns a phone can play, from its hello (1.2 on). A hello without them is from 1.1: Regular War and Drumstick.
const NET_OLD_CAMPS = ["regular", "drumstick"];
function netCamps() { return Object.keys(CAMPAIGNS); }
function netCleanCamps(c) { return Array.isArray(c) ? [...new Set(c.filter(k => typeof k === "string" && /^[a-z]{1,20}$/.test(k)))].slice(0, 20) : NET_OLD_CAMPS.slice(); }
function netCleanSoldier(s) {
  s = s && typeof s === "object" ? s : {};
  return {weapon: CALLSIGN_WEAPONS.includes(s.weapon) ? s.weapon : "rifle", pose: s.pose === 1 ? 1 : 0, hat: CALLSIGN_HATS.includes(s.hat) ? s.hat : "none"};
}
const netRank = () => { try { return rankOf(loadRecord().points); } catch (e) { return 0; } }; // the career rank shown before a call sign
const netPids = a => Array.isArray(a) ? [...new Set(a.filter(p => typeof p === "string" && NET_PID.test(p)))].slice(0, 4) : [];

// Game Center, through the iPhone app: posts {type: "gc", op, ...}; the app answers through window.gcEvent(evt).
// Game Center aliases are typed by people, so they're dropped here: the game only ever shows call signs.
// A line in the app's Game Center log (Settings > Game Center log). User, 2026-11-26: START BATTLE did nothing on the
// phones but worked in every test, so the page now writes down its errors and each step of starting a battle there.
function gcNote(text) {
  try { const b = window.webkit && webkit.messageHandlers && webkit.messageHandlers.paperWars; if (b) b.postMessage({type: "gc", op: "note", text: String(text).slice(0, 300)}); } catch (e) {}
}
addEventListener("error", e => gcNote("error: " + (e.message || e.error) + " @" + (e.lineno || "?") + ":" + (e.colno || "?")));
addEventListener("unhandledrejection", e => gcNote("error (promise): " + ((e.reason && e.reason.message) || e.reason)));
function gameCenterNet() {
  const bridge = () => window.webkit && webkit.messageHandlers && webkit.messageHandlers.paperWars;
  const post = (op, extra) => { try { bridge().postMessage({type: "gc", op, ...extra}); } catch (e) {} };
  let fn = () => {};
  const T = {kind: "gamecenter", id: null,
    available: () => !!bridge(),
    connect: () => post("auth"),
    host: () => post("host", {maxPlayers: 4}),
    invite: () => post("invite"),
    send: (ids, data) => post("send", {to: ids, data: JSON.stringify(data)}),
    leave: () => post("leave"),
    onEvent: f => { fn = f; }};
  const gid = e => e && e.gamePlayerID != null ? String(e.gamePlayerID) : e && e.id != null ? String(e.id) : null;
  window.gcEvent = e => {
    if (!e || typeof e !== "object") return;
    if (e.event === "auth") { if (e.ok !== false && gid(e)) T.id = gid(e); fn({event: "auth", ok: e.ok !== false, id: T.id, reason: typeof e.reason === "string" ? e.reason : null}); }
    else if (e.event === "people") fn({event: "people", people: (Array.isArray(e.players) ? e.players : Array.isArray(e.people) ? e.people : []).map(p => ({id: gid(p)})).filter(p => p.id && p.id !== T.id)});
    else if (e.event === "message" && e.from != null) fn({event: "message", from: String(e.from), data: e.data});
    else if ((e.event === "left" || e.event === "back") && gid(e)) fn({event: e.event, id: gid(e)});
    else if (e.event === "matchmaker") fn({event: "matchmaker", ok: e.ok === true, reason: typeof e.reason === "string" ? e.reason : null});
  };
  return T;
}
// Tests only: tabs of one browser on ?fakenet=<room>. Honours `to`; fakeNet.fault = (data, ids) => [{to, delay}, ...]
// replans each send (an empty list drops it, two entries duplicate it, delays reorder it). drop()/rejoin() fake a lost signal.
function fakeNetTransport(room) {
  const ch = new BroadcastChannel("paperwars-fakenet-" + room), members = new Set(), gone = new Set();
  let fn = () => {}, joined = false, id = null;
  try { id = sessionStorage.getItem("paperWarsFakeId"); } catch (e) {}
  if (!id) { id = "fake-" + newPid().slice(0, 8); try { sessionStorage.setItem("paperWarsFakeId", id); } catch (e) {} }
  const people = () => fn({event: "people", people: [...members].map(m => ({id: m}))});
  const T = {kind: "fake", id, room, fault: null, hosted: false, gk: false, invites: 0, awaitingInvite: false, dropSize: 0,
    available: () => true,
    connect() { if (joined) return; joined = true; T.awaitingInvite = false; ch.postMessage({kind: "hi", id}); fn({event: "auth", ok: true, id}); },
    host() { T.hosted = true; }, invite() { T.invites++; if (joined) ch.postMessage({kind: "invite", id}); },
    send(ids, data) {
      const json = JSON.stringify(data), plan = typeof T.fault === "function" ? T.fault(data, ids) : null;
      for (const d of Array.isArray(plan) ? plan : [{to: ids, delay: 0}]) {
        const go = () => joined && ch.postMessage({kind: "msg", from: id, to: d.to || ids, data: json});
        d.delay ? setTimeout(go, d.delay) : go();
      }
    },
    leave() { if (!joined) return; ch.postMessage({kind: "bye", id}); joined = false; members.clear(); },
    // gk = true behaves like GameKit: the phone that lost its signal sees everyone else leave, and in a match of three or
    // more nobody comes back by themselves (GameKit only re-invites in a match of two): the host's invite brings them back.
    drop() {
      if (!T.gk) return T.leave();
      const others = [...members]; T.dropSize = others.length + 1; T.leave();
      others.forEach(m => { gone.add(m); fn({event: "left", id: m}); }); people();
    },
    rejoin() { if (T.gk && T.dropSize > 2) { T.awaitingInvite = true; return; } T.connect(); },
    event(e) { fn(e); }, // what the app's Game Center side would say, e.g. {event: "matchmaker", ok: false, reason: "signed-out"}
    onEvent(f) { fn = f; }};
  ch.onmessage = ({data: m}) => {
    if (m && m.kind === "invite" && T.awaitingInvite && m.id !== id) { T.connect(); return; } // the host's invite, accepted
    if (!joined || !m || m.id === id || m.from === id) return;
    if (m.kind === "hi" || m.kind === "here") {
      if (m.kind === "hi") ch.postMessage({kind: "here", id});
      if (!members.has(m.id)) { members.add(m.id); if (gone.delete(m.id)) fn({event: "back", id: m.id}); people(); }
    } else if (m.kind === "bye") { if (members.delete(m.id)) { gone.add(m.id); fn({event: "left", id: m.id}); people(); } }
    else if (m.kind === "msg" && members.has(m.from) && Array.isArray(m.to) && m.to.includes(id)) fn({event: "message", from: m.from, data: m.data});
  };
  addEventListener("pagehide", () => T.leave());
  return T;
}
// fakeNet tabs share one localStorage, so each tab rolls its own call sign for the session.
function fakeCallsign() {
  let cs = null; try { cs = JSON.parse(sessionStorage.getItem("paperWarsFakeCallsign")); } catch (e) {}
  if (!(cs && NET_PID.test(cs.pid))) {
    cs = {pid: newPid(), words: [pickOf(CALLSIGN_WORDS.a), pickOf(CALLSIGN_WORDS.b)], num: 1000 + Math.floor(Math.random() * 9000),
      soldier: {weapon: pickOf(CALLSIGN_WEAPONS), pose: Math.floor(Math.random() * 2), hat: "none"}};
    try { sessionStorage.setItem("paperWarsFakeCallsign", JSON.stringify(cs)); } catch (e) {}
  }
  return cs;
}
// Test rooms only from a file or this computer: the published website copies never open the lobby from a ?fakenet= link.
const fakeNetLocal = location.protocol === "file:" || /^(localhost|127\.0\.0\.1|\[::1\])$/.test(location.hostname);
const fakeNetRoom = fakeNetLocal && (location.search.match(/[?&]fakenet=([\w-]{1,40})/) || [])[1] || null;

const net = (() => {
  const T = fakeNetRoom ? fakeNetTransport(fakeNetRoom) : gameCenterNet();
  const fakeCs = fakeNetRoom ? fakeCallsign() : null, mine = () => fakeCs || callsign();
  const session = newPid().slice(0, 8), handlers = {};
  const peers = new Map(), idOf = new Map(), present = new Set(), helloSent = new Set(), waiting = new Map();
  let k = 0, isHost = false, catchups = 0, authed = false, st;
  const reset = () => { st = {host: null, seats: [], spectators: [], queue: [], match: null, past: new Set(), over: false,
    next: 0, held: new Map(), early: [], seen: new Set(), log: [], parts: new Map(), updateNeeded: null, hostEpoch: 0}; };
  reset();
  const emit = (type, ...a) => (handlers[type] || []).slice().forEach(f => { try { f(...a); } catch (e) { setTimeout(() => { throw e; }); } });
  const idFor = pid => { const p = peers.get(pid); return p && present.has(p.id) ? p.id : null; };
  const opponent = () => { const me = mine().pid; return st.seats.includes(me) ? st.seats.find(p => p !== me) || null : null; };
  const list = () => [...peers.values()].filter(p => present.has(p.id)).map(p => ({...p, tag: {...p.tag, words: [...p.tag.words]}, soldier: {...p.soldier}, owns: {...p.owns}, camps: [...(p.camps || NET_OLD_CAMPS)]}));
  // Who `to` reaches: transport ids, and whether that's the opponent alone (the only place private content may go).
  function resolve(to) {
    const opp = opponent();
    if (to === "all") return {ids: [...present], onlyOpponent: false};
    if (to === "opponent") { if (!opp) throw new Error("net: not seated, so there's no opponent to send to"); const id = idFor(opp); return {ids: id ? [id] : [], onlyOpponent: true}; }
    if (to === "spectators") return {ids: [...present].filter(id => !st.seats.includes(idOf.get(id))), onlyOpponent: false}; // anyone not seated counts as a spectator
    if (Array.isArray(to) && to.length && to.every(p => typeof p === "string")) return {ids: [...new Set(to.map(idFor).filter(Boolean))], onlyOpponent: !!opp && to.every(p => p === opp)};
    throw new Error("net: every send names its recipients");
  }
  const envelope = msg => ({...msg, v: NET_V, from: mine().pid, s: session, k: ++k});
  function sendHello(ids) {
    if (!ids.length) return;
    const cs = mine();
    ids.forEach(id => helloSent.add(id));
    T.send(ids, envelope({t: "hello", pid: cs.pid, tag: {words: [...cs.words], num: cs.num, rank: netRank()}, soldier: {...cs.soldier}, owns: netOwns(), host: isHost, hostEpoch: st.hostEpoch, camps: netCamps()}));
  }
  function setRoles(d) {
    if (typeof d.host === "string" && NET_PID.test(d.host)) st.host = d.host;
    if (!(st.match && !st.over)) st.seats = netPids(d.seats).slice(0, 2); // a lobby can't change who is fighting mid-battle
    st.spectators = netPids(d.spectators); st.queue = netPids(d.queue);
  }
  function beginMatch(d) {
    if (st.match) st.past.add(st.match.matchId);
    st.match = {matchId: String(d.matchId).slice(0, 40), seats: netPids(d.seats).slice(0, 2), settings: d.settings && typeof d.settings === "object" ? d.settings : {}, seed: d.seed | 0};
    st.seats = st.match.seats.slice(); st.over = false; st.next = 0; st.held.clear(); st.log = [];
  }
  const logCount = t => st.log.reduce((n, e) => n + (e.t === t), 0);
  const loggable = d => st.match && d.pub === true && NET_LOGGED.includes(d.t) && d.t !== "result" && d.t !== "queue" && !netArmyKey(d) && !netPrivate(d)
    && st.log.length < NET_LOG_MAX && (d.t !== "spin" || (d.from === st.host && logCount("spin") < NET_LOG_SPINS))
    && (d.t !== "taunt" || (st.match.seats.includes(d.from) && logCount("taunt") < NET_LOG_TAUNTS));
  // Results go into the log only as spectators may see them (Task 8: no ink-bleed sightings), once per shot.
  function logIt(d) {
    if (loggable(d)) { st.log.push(d); return; }
    if (d.t !== "result" || !st.match || d.m !== st.match.matchId || st.log.length >= NET_LOG_MAX || typeof api.publicResult !== "function") return;
    if (st.log.some(e => e.t === "result" && e.n === d.n)) return;
    const v = api.publicResult(d); if (v && !netArmyKey(v)) st.log.push(v);
  }
  function flushHeld() {
    for (const p of [...st.held.keys()]) if (p < st.next) st.held.delete(p);
    while (st.held.has(st.next)) { const h = st.held.get(st.next); st.held.delete(st.next); st.next++; deliver(h); }
  }
  function flushEarly() { const e = st.early; st.early = []; e.forEach(route); }
  function deliver(d) {
    if (d.t === "lobby") setRoles(d);
    if (d.t === "catchup") return gotCatchup(d);
    if (d.t === "remove" && d.pid === mine().pid) { emit("removed", d); api.leave(); return; }
    logIt(d);
    emit(d.t, d); emit("message", d);
  }
  function route(d) {
    if (d.t === "start") {
      const id = String(d.matchId);
      if (st.past.has(id) || (st.match && st.match.matchId === id)) return;
      beginMatch(d); deliver(d); flushEarly(); return;
    }
    const pos = netPos(d), seated = NET_SEATED.includes(d.t);
    if (pos == null && !seated) return deliver(d);
    if (!st.match || d.m !== st.match.matchId) { // early (before its start): kept only from the last lobby's seats
      if (!st.past.has(d.m) && st.early.length < 200 && (!seated || st.seats.includes(d.from))) st.early.push(d); return; }
    if (!st.match.seats.includes(d.from)) return; // spectators and strangers don't play
    if (typeof api.turnCheck === "function" && !api.turnCheck(d)) return; // Task 7: is it this seat's turn to shoot (or to answer)?
    if (pos == null) return deliver(d);
    if (pos < st.next || st.held.has(pos)) return; // already had it
    if (pos - st.next >= 50) return; // too far ahead to be real: don't let anyone grow the buffer
    if (pos > st.next) { st.held.set(pos, d); return; } // too early: wait for the ones before it
    st.next++; deliver(d); flushHeld();
  }
  function gotHello(id, d) {
    const pid = d.pid;
    if (typeof pid !== "string" || !NET_PID.test(pid) || d.from !== pid || pid === mine().pid) return;
    const prev = peers.get(pid);
    if (prev && prev.id !== id) return; // a pid stays bound to its first transport id (it survives reconnects), so nobody can take over a dropped player's seat
    const key = `${pid}:${d.s}:${d.k}`; if (st.seen.has(key)) return; st.seen.add(key);
    const owns = netCleanOwns(d.owns), host = d.host === true && owns.arsenal; // only an owner can host
    const old = idOf.get(id); if (old && old !== pid) peers.delete(old);
    peers.set(pid, {pid, id, tag: netCleanTag(d.tag, pid), soldier: netCleanSoldier(d.soldier), owns, host, camps: netCleanCamps(d.camps)});
    idOf.set(id, pid);
    // Who hosts, one rule on every phone: each hand-off raises hostEpoch, the newest epoch wins, and at the same epoch the
    // lowest pid wins. A phone that thinks it hosts (back from a long drop, two owners hosting at once, a split hand-off)
    // steps down, follows the agreed host and says hello again so the others hear it promptly.
    const epoch = Number.isInteger(d.hostEpoch) && d.hostEpoch >= 0 && d.hostEpoch < 1e6 ? d.hostEpoch : 0;
    if (host && pid !== st.host && (epoch > st.hostEpoch || (epoch === st.hostEpoch && (!st.host || pid < st.host)))) {
      const was = isHost; st.host = pid; st.hostEpoch = epoch; isHost = false;
      if (was) { helloSent.clear(); sendHello([...present]); }
      emit("host", {pid});
    }
    if (!helloSent.has(id) && present.has(id)) sendHello([id]);
    emit("hello", list().find(p => p.pid === pid)); emit("people", list());
    const q = waiting.get(id); waiting.delete(id); if (q) q.forEach(m => receive(id, m));
  }
  function gotCatchup(d) {
    if (!Number.isInteger(d.parts) || d.parts < 1 || d.parts > 50 || !Number.isInteger(d.part) || d.part < 0 || d.part >= d.parts || !Array.isArray(d.log)) return;
    const key = `${d.from}:${d.cid}`, got = st.parts.get(key) || []; got[d.part] = d.log; st.parts.set(key, got);
    for (let i = 0; i < d.parts; i++) if (!got[i]) return; // wait for every part
    st.parts.delete(key);
    const m = d.match || {}, log = got.flat().filter(e => e && typeof e === "object" && NET_TYPES.includes(e.t));
    if (!st.match || st.match.matchId !== String(m.matchId)) beginMatch(m);
    let last = -1;
    for (const e of log) { st.seen.add(`${e.from}:${e.s}:${e.k}`); const p = netPos(e); if (p != null && p > last) last = p; }
    st.next = Math.max(st.next, last + 1); st.log = log.slice();
    emit("catchup", {match: {...st.match}, log}); emit("message", d);
    flushHeld(); flushEarly();
  }
  function receive(id, raw) {
    let d = raw;
    if (typeof d === "string") { if (d.length > NET_MAX * 2) return; try { d = JSON.parse(d); } catch (e) { return; } }
    if (!d || typeof d !== "object" || Array.isArray(d)) return;
    if (d.t === "hello" && d.v !== NET_V) { st.updateNeeded = NET_UPDATE_TEXT; emit("update", {text: NET_UPDATE_TEXT, v: d.v}); return; }
    if (d.v !== NET_V || !NET_TYPES.includes(d.t)) return;
    if (d.t === "hello") return gotHello(id, d);
    const pid = idOf.get(id);
    if (!pid) { const q = waiting.get(id) || []; if (q.length < 100) q.push(d); waiting.set(id, q); return; } // before its hello
    if (d.from !== pid) return; // nobody speaks for someone else
    if (NET_HOST_ONLY.includes(d.t) && pid !== st.host) return;
    const key = `${pid}:${d.s}:${d.k}`; if (st.seen.has(key)) return; st.seen.add(key);
    route(d);
  }
  T.onEvent(e => {
    if (e.event === "auth") { authed = e.ok === true; emit("auth", {ok: e.ok, reason: e.reason || null}); }
    else if (e.event === "people") {
      const now = (e.people || []).map(p => p.id).filter(Boolean), fresh = now.filter(id => !present.has(id));
      present.clear(); now.forEach(id => present.add(id));
      sendHello(fresh); emit("people", list());
    } else if (e.event === "message") receive(e.from, e.data);
    else if (e.event === "left") { present.delete(e.id); helloSent.delete(e.id); emit("left", {pid: idOf.get(e.id) || null, id: e.id}); emit("people", list()); }
    else if (e.event === "matchmaker") { // Apple's invite screen closed without a match
      if (e.reason === "signed-out" || e.reason === "failed") authed = false; // ask Game Center again next time
      emit("matchmaker", {ok: e.ok === true, reason: e.reason || null});
    }
    else if (e.event === "back") { present.add(e.id); sendHello([e.id]); emit("back", {pid: idOf.get(e.id) || null, id: e.id}); emit("people", list()); }
  });
  const api = {
    transport: T,
    available: () => T.available(),
    me: () => { const cs = mine(); return {pid: cs.pid, isHost, id: T.id, tag: {words: [...cs.words], num: cs.num, rank: netRank()}, soldier: {...cs.soldier}}; },
    auth: () => T.connect(),
    // Only a Full Arsenal (or future paid pack) owner can host; what this phone owns is checked here, not taken from the caller.
    host() {
      if (!netOwns().arsenal) return {ok: false, why: "Hosting needs the Full Arsenal. Anyone can join a friend's battle."};
      isHost = true; st.host = mine().pid; T.connect(); T.host(); helloSent.clear(); sendHello([...present]);
      return {ok: true};
    },
    // Only the host adds people to the match (inviting can't be a way round the Full Arsenal rule for hosting).
    invite() { if (!isHost) return {ok: false, why: "Only the host can invite."}; T.invite(); return {ok: true}; },
    send(msg, to) {
      const r = sendGuard(msg, to);
      const env = envelope(msg);
      env.pub = to === "all" || to === "spectators";
      if (msg.t === "start") { beginMatch(msg); env.m = st.match.matchId; }
      else if ((netPos(msg) != null || NET_SEATED.includes(msg.t)) && st.match) env.m = st.match.matchId;
      if (msg.t === "lobby" && isHost) setRoles(msg);
      if (msg.t === "over") st.over = true; // this phone's own "over": now its army may be revealed
      const pos = netPos(env);
      if (pos != null && pos >= st.next) { st.next = pos + 1; flushHeld(); }
      if (msg.t !== "result" || env.pub) logIt(env); // (a result to the opponent alone: its spectators' copy is the one logged)
      if (r.ids.length) T.send(r.ids, env);
      return env;
    },
    on(type, fn) { (handlers[type] = handlers[type] || []).push(fn); return () => { handlers[type] = handlers[type].filter(f => f !== fn); }; },
    leave() { T.leave(); present.clear(); peers.clear(); idOf.clear(); helloSent.clear(); waiting.clear(); isHost = false; reset(); },
    peers: list,
    roles: () => ({host: st.host, seats: st.seats.slice(), spectators: st.spectators.slice(), queue: st.queue.slice()}),
    hello: () => { helloSent.clear(); sendHello([...present]); },
    // Host -> a late spectator: everything public in this match so far (in parts small enough for Game Center).
    catchup(pid) {
      if (!isHost || !st.match) return 0;
      const chunks = [[]]; let size = 0;
      for (const e of st.log) { const n = JSON.stringify(e).length; if (size + n > NET_CHUNK && chunks[chunks.length - 1].length) { chunks.push([]); size = 0; } chunks[chunks.length - 1].push(e); size += n; }
      const cid = ++catchups;
      chunks.forEach((log, part) => api.send({t: "catchup", cid, match: {...st.match}, log, part, parts: chunks.length}, [pid]));
      return chunks.length;
    },
    // The host left: the lobby passes to a remaining Full Arsenal owner (the lowest pid, so every phone picks the same one),
    // else to nobody (the lobby then ends). Returns the new host's pid or null.
    passHost(gone) {
      if (!gone || gone !== st.host) return st.host;
      const me = mine().pid, owners = list().filter(p => p.pid !== gone && p.owns.arsenal).map(p => p.pid);
      if (netOwns().arsenal) owners.push(me);
      st.host = owners.sort()[0] || null; st.hostEpoch++;
      if (st.host === me && !isHost) { isHost = true; helloSent.clear(); sendHello([...present]); }
      return st.host;
    },
    get authed() { return authed; },
    get over() { return st.over; },
    get updateNeeded() { return st.updateNeeded; },
    _resolve: resolve,
    // Task 7 sets this: (msg) => true if msg.from may send this shot/result now (whose turn it is). Seats are already checked.
    turnCheck: null,
    // Task 8 sets this: a result as spectators may see it (for the catch-up log).
    publicResult: null,
  };
  if (fakeNetRoom) T.connect(); // a fake room is joined on load (like accepting a Game Center invite)
  return api;
})();
const fakeNet = fakeNetRoom ? net.transport : null;
// Throws instead of sending anything that would give away a hidden army or a private pick. Returns who `to` reaches.
function sendGuard(msg, to) {
  if (!msg || typeof msg !== "object" || Array.isArray(msg) || !NET_TYPES.includes(msg.t)) throw new Error("sendGuard: unknown message " + (msg && msg.t));
  const r = net._resolve(to);
  const army = netArmyKey(msg);
  if (!net.over && (army || msg.t === "reveal")) throw new Error(`sendGuard: ${army ? `"${army}"` : "a reveal"} can't leave this phone before the match is over`);
  if (netPrivate(msg) && !r.onlyOpponent) throw new Error("sendGuard: private content goes to the opponent only, never to a spectator");
  if (msg.t === "catchup" && Array.isArray(msg.log) && msg.log.some(netPrivate)) throw new Error("sendGuard: a catch-up can't carry private content");
  if (JSON.stringify(msg).length > NET_MAX) throw new Error("sendGuard: message too big");
  return r;
}

// ---------- Play friends online (iPhone app only) ----------
// The app answers net.auth() with Game Center's verdict. When it's off, the card explains how to turn it on; nothing
// else in the game changes.
const ONLINE_HELP = {
  notSignedIn: {title: "Turn on Game Center", steps: ["Open the Settings app.", "Tap Game Center and sign in with your Apple Account.", "Come back and tap Play friends online again."]},
  restricted: {title: "Game Center is limited on this iPhone", steps: ["Screen Time doesn't allow multiplayer games here.", "A parent can allow them in Settings, Screen Time, Content &amp; Privacy Restrictions, Game Center.", "Then tap Play friends online again."]},
  offline: {title: "Can't reach Game Center", steps: ["Check your Wi-Fi or mobile data.", "Then tap Play friends online again."]},
  unavailable: {title: "Game Center isn't ready", steps: ["Game Center isn't working for Paper Wars right now.", "Try again in a little while."]},
};
let onlineOpen = false;
function onlineStatus(text) { $("onlineHelp").classList.add("hidden"); $("onlineStatus").textContent = text; $("onlineStatus").classList.remove("hidden"); }
function onlineHelp(reason) {
  const h = ONLINE_HELP[reason] || ONLINE_HELP.notSignedIn;
  $("onlineStatus").classList.add("hidden");
  $("onlineHelpTitle").textContent = h.title;
  $("onlineSteps").innerHTML = h.steps.map(s => `<li>${s}</li>`).join(""); // our own words only
  $("onlineHelp").classList.remove("hidden");
}
function showOnline() {
  if (net.authed) { openLobby(); return; }
  onlineOpen = true; onlineStatus("Checking Game Center…"); $("online").classList.remove("hidden"); net.auth();
}
net.on("auth", e => {
  if (!onlineOpen) return;
  if (e.ok) { onlineStatus("You're signed in to Game Center."); openLobby(); }
  else onlineHelp(e.reason);
});
$("onlineRow").classList.toggle("hidden", !net.available()); // the app's bridge (or a test room); never the website
$("onlineBtn").onclick = () => { sound("click"); showOnline(); };
$("onlineBack").onclick = () => { onlineOpen = false; $("online").classList.add("hidden"); };
// 1.1 (user, 2026-11-18): a failed invite can't be traced from the outside, so the app keeps a Game Center log; this opens it.
document.querySelectorAll(".gcLogBtn").forEach(b => b.onclick = () => { try { webkit.messageHandlers.paperWars.postMessage({type: "gc", op: "log"}); } catch (e) {} });
// 1.1 ships with the button hidden (user, 2026-12-04: a debug tool, not for players). The log still records; five quick
// taps on the title of Play friends online or the Battle lobby bring the button back until the app closes.
document.querySelectorAll("#online .mtitle, #lobby .mtitle").forEach(t => {
  let taps = 0, last = 0;
  t.addEventListener("click", () => {
    const now = performance.now(); taps = now - last < 600 ? taps + 1 : 1; last = now;
    if (taps >= 5) document.querySelectorAll(".gcLogBar").forEach(b => b.classList.remove("hidden"));
  });
});

// ---------- the lobby ----------
// The host's phone is the one source of truth: it seats people, picks the battle orders, removes people and starts.
// Everyone else draws the host's `lobby` messages and can only ask, for themselves: queue {pid, join} (join = "Next game",
// not join = "I'd rather watch"). Up to 4 people: 2 seats and 2 spectator spots. Shared content is what BOTH seated players
// own (a free guest seated -> free battlefields and options only); the seasonal free campaigns are open to everyone.
// Lobby messages carry pids and battle orders only: call signs and soldiers come from each phone's own hello. (The fort
// option is "fortOn": "fort" is an army key sendGuard never lets out.)
const LOBBY_TIMERS = [0, 10, 15, 20, 30, 60];
// A host who drops (lost signal, phone asleep) has this long to come back before the lobby passes on. (The match itself
// waits 60 s; tests shorten this.)
let LOBBY_HOST_GRACE_MS = 20000;
let lobbyOpen = false, onlineStart = null;
const lob = {seats: [], spectators: [], queue: [], settings: null, removed: new Set(), pics: false, note: null,
  wait: new Map(), quit: new Set()}; // wait: dropped host pid -> hand-off timer; quit: hosts who said they're leaving
const lobbyMe = () => net.me().pid, lobbyHost = () => net.roles().host;
// What a person owns: this phone checks its own purchase; the others' come from their (cleaned) hello.
function lobbyOwns(pid) { if (pid === lobbyMe()) return fullArsenal(); const p = net.peers().find(q => q.pid === pid); return !!(p && p.owns.arsenal); }
const lobbyPaid = seats => seats.length > 0 && seats.every(lobbyOwns);
// Battle orders from anyone, made safe: known values only, paid ones dropped unless everyone seated owns them.
function lobbyClean(s, paid) {
  s = s && typeof s === "object" ? s : {};
  const int = (v, lo, hi, d) => Number.isInteger(v) && v >= lo && v <= hi ? v : d, bool = (v, d) => typeof v === "boolean" ? v : d;
  const camp = CAMPAIGNS[s.campaign] ? s.campaign : "regular";
  const o = {campaign: camp, map: s.map === "random" || (MAPS[s.map] && (MAPS[s.map].campaign || "regular") === camp) ? s.map : "random",
    fortOn: bool(s.fortOn, true), fortWin: bool(s.fortWin, false), reinforce: int(s.reinforce, 0, 6, 3), brassBonus: bool(s.brassBonus, false),
    timer: LOBBY_TIMERS.includes(s.timer) ? s.timer : 0, hitAgain: [0, 3, 99].includes(s.hitAgain) ? s.hitAgain : 0, flings: int(s.flings, 0, 5, 2), reveal: int(s.reveal, 0, 120, 80)};
  if (!paid) { if (ARSENAL.maps.includes(o.map)) o.map = "random"; o.reinforce = 0; o.fortWin = false; }
  if (!o.fortOn) o.fortWin = false;
  if (o.campaign === "drumstick") o.map = "harvest"; // Drumstick has its own battlefield
  return o;
}
// The host: fit everyone here into seats and spectator spots, tidy the orders, tell the room.
function lobbySync() {
  if (!lobbyOpen) return; // only while the lobby screen is in use
  if (onlineOn() && !onl.over) { renderLobby(); return; } // mid-battle: a dropped player keeps their seat
  if (!net.me().isHost) { renderLobby(); return; }
  const me = lobbyMe(), here = [me, ...net.peers().map(p => p.pid)].filter(p => !lob.removed.has(p));
  const keep = a => a.filter((p, i) => here.includes(p) && a.indexOf(p) === i);
  lob.seats = keep(lob.seats).slice(0, 2);
  lob.spectators = keep(lob.spectators).filter(p => !lob.seats.includes(p));
  here.forEach(p => { if (!lob.seats.includes(p) && !lob.spectators.includes(p)) (lob.seats.length < 2 ? lob.seats : lob.spectators).push(p); });
  lob.queue = keep(lob.queue).filter(p => lob.spectators.includes(p));
  if (!lob.settings) { const m = readSettings(); lob.settings = {...m, fortOn: m.fort, fort: undefined, campaign: currentCampaign()}; }
  lob.settings = lobbyClean(lob.settings, lobbyPaid(lob.seats));
  if (!lobbyCampaignOk(lob.settings.campaign)) lob.settings = lobbyClean({...lob.settings, campaign: "regular", map: "random"}, lobbyPaid(lob.seats)); // a friend on an older version
  net.send({t: "lobby", host: me, seats: lob.seats.slice(), spectators: lob.spectators.slice(), queue: lob.queue.slice(), settings: lob.settings}, "all");
  renderLobby();
}
// Mistletoe and later campaigns: only when everyone seated has a Paper Wars that knows it.
const LOBBY_UPDATE_CAMP = "Your friend needs to update to play Mistletoe", NEWER_TEXT = "This battle needs a newer Paper Wars. Update from the App Store.";
function lobbyCampaignOk(id) {
  return lob.seats.every(pid => pid === lobbyMe() ? !!CAMPAIGNS[id] : (((lobbyPerson(pid) || {}).camps) || NET_OLD_CAMPS).includes(id));
}
function lobbyPerson(pid) {
  if (pid === lobbyMe()) { const m = net.me(); return {pid, tag: m.tag, soldier: m.soldier}; }
  return net.peers().find(p => p.pid === pid) || null;
}
const lobbyName = p => `${RANK_ABBR[p.tag.rank] || RANK_ABBR[0]} ${p.tag.words[0]} ${p.tag.words[1]}`;
function lobbySpot(pid, seat, i) {
  const el = document.createElement("div"), p = pid && lobbyPerson(pid), me = lobbyMe(), amHost = net.me().isHost;
  el.className = "lbSpot";
  if (!p) { el.classList.add("empty"); el.textContent = seat ? "Empty seat" : "Spectator spot"; return el; }
  el.dataset.pid = pid;
  const add = (tag, cls, text) => { const e = document.createElement(tag); if (cls) e.className = cls; if (text != null) e.textContent = text; el.appendChild(e); return e; };
  if (seat) add("span", "lbStamp", `SEAT ${i + 1}`);
  if (pid === lobbyHost()) add("span", "lbCrown", "\u265B").title = "Host";
  const cv = add("canvas", "lbSoldier"), c = picCtx(cv, 56, 62), s = p.soldier; // their namesake soldier, with his star
  withStdSize(() => drawSoldier(c, {x: 27.7, y: 16, pose: s.pose, seed: parseInt(pid.slice(0, 6), 16) % 97, alive: true, name: "", weapon: s.weapon, hat: s.hat,
    namesake: true, face: 1}, seat ? ["#1f4fa8", "#b3261e"][i] : "#2a2a2a"));
  add("div", "lbName", lobbyName(p));
  add("small", null, `#${p.tag.num}${pid === me ? " · you" : ""}${!seat && lob.queue.includes(pid) ? " · next game" : ""}`);
  if (amHost) {
    const acts = add("div", "lbActs"), btn = (a, text, off) => { const b = document.createElement("button"); b.type = "button"; b.dataset.act = a; b.textContent = text; b.disabled = !!off; acts.appendChild(b); };
    if (seat) btn("watch", "Watch"); else btn("seat", "Seat", lob.seats.length >= 2);
    if (pid !== me) btn("remove", "Remove");
  }
  return el;
}
function renderLobby() {
  if (!lobbyOpen) return;
  const me = lobbyMe(), host = lobbyHost(), amHost = net.me().isHost;
  // nobody hosting yet: you're shown in Seat 1, ready to invite someone to fight (user, 2026-11-13: starting under
  // Watching looked like you'd only be a spectator); anyone else here waits under Watching
  const others = net.peers().map(p => p.pid), watch = host ? lob.spectators : others, seatList = host ? lob.seats : [me];
  const seats = $("lobbySeats"), spots = $("lobbyWatch");
  seats.replaceChildren(...[0, 1].map(i => lobbySpot(seatList[i], true, i)));
  spots.replaceChildren(...[0, 1, ...watch.slice(2).map((p, i) => i + 2)].map(i => lobbySpot(watch[i], false, i)));
  const hp = host && lobbyPerson(host);
  $("lobbyStatus").textContent = lob.note ? lob.note : host && lob.wait.has(host) ? "The host lost the connection. Waiting for them to come back…"
    : amHost ? "You're the host. Invite up to 3 friends, pick who plays, then start the battle."
    : host ? `${hp ? lobbyName(hp) : "A friend"} is the host.` + (onlineStart ? " The battle is starting…" : "")
    : fullArsenal() ? "Tap Invite friends to send a Game Center invite."
    : "Hosting needs the Full Arsenal. A friend who has it can invite you from their Paper Wars.";
  $("lobbyInvite").classList.toggle("hidden", !(amHost || (!host && fullArsenal())));
  $("lobbyStart").classList.toggle("hidden", !amHost);
  $("lobbyStart").disabled = lob.seats.length !== 2;
  const q = lob.queue.map(lobbyPerson).filter(Boolean);
  $("lobbyQueue").textContent = host && q.length ? "Next game: " + q.map(lobbyName).join(", ") : "";
  const seated = lob.seats.includes(me), queued = lob.queue.includes(me), asking = !!host && !amHost;
  $("lobbyAsk").classList.toggle("hidden", !asking);
  $("lobbyWatchBtn").classList.toggle("hidden", !(asking && (seated || queued)));
  $("lobbyNextBtn").classList.toggle("hidden", !(asking && !seated && !queued));
  // the battle orders: the host changes them; everyone sees them
  const paid = lobbyPaid(lob.seats), s = lobbyClean(lob.settings, paid);
  $("lobbyOrders").classList.toggle("hidden", !host);
  document.querySelectorAll("#lobby [data-lcamp]").forEach(b => { b.classList.toggle("on", b.dataset.lcamp === s.campaign); b.disabled = !amHost;
    if (b.dataset.lcamp === "mistletoe") { const ok = lobbyCampaignOk("mistletoe"); b.classList.toggle("locked", !ok); b.querySelector("small").textContent = ok ? "Free for everyone" : LOBBY_UPDATE_CAMP; } });
  document.querySelectorAll("#lobby [data-lmap]").forEach(b => { const m = b.dataset.lmap; b.classList.toggle("hidden", m !== "random" && (MAPS[m].campaign || "regular") !== s.campaign);
    b.classList.toggle("on", m === s.map); b.disabled = !amHost;
    b.classList.toggle("locked", !paid && ARSENAL.maps.includes(b.dataset.lmap)); });
  $("lobbyMapsWrap").classList.toggle("hidden", s.campaign === "drumstick");
  document.querySelectorAll("#lobby [data-lopt]").forEach(el => {
    const k = el.dataset.lopt, label = el.closest("label"), locked = label.hasAttribute("data-paid") && !paid;
    label.classList.toggle("locked", locked); el.disabled = !amHost || locked || (k === "fortWin" && !s.fortOn);
    if (k === "timer" || k === "hitAgain") el.value = s[k]; else if (k === "reinforce") el.checked = s.reinforce > 0; else el.checked = s[k];
  });
  $("lobbyFree").textContent = host && lob.seats.length && !paid ? "Free battlefields and orders this time: everyone fighting needs the Full Arsenal for the rest." : "";
}
function openLobby() {
  if (!net.available()) return;
  lobbyOpen = true; onlineOpen = false;
  $("online").classList.add("hidden"); $("lobby").classList.remove("hidden");
  if (!lob.pics) { lob.pics = true; withStdSize(() => document.querySelectorAll("#lobby canvas.pic").forEach(cv => {
    const k = cv.dataset.pic; if (k.startsWith("camp-")) drawCampPic(picCtx(cv, 150, 100), k.slice(5)); else drawMap(picCtx(cv, 150, 100), k.slice(4)); })); }
  renderLobby();
}
// Back to HQ, with a note on the Game Center card when there's something to say ("The host left").
function lobbyEnd(text, leave) {
  lobbyOpen = false; $("lobby").classList.add("hidden");
  lob.seats = []; lob.spectators = []; lob.queue = []; lob.settings = null; lob.removed.clear(); onlineStart = null; lob.note = null;
  lob.wait.forEach(clearTimeout); lob.wait.clear(); lob.quit.clear(); lob.lastMatch = null;
  spectatorEnd(); bigRevealHide(); wheelReset();
  // 1.1 (user, 2026-11-18: "when we leave lobby the screens go blank and freeze"): after a battle the lobby was the only
  // page up (game and over already hidden), so closing it left nothing. With no battle running, HQ always comes back.
  if (!onlineOn()) {
    replayRun++; clearInterval(turnTimer); turnEnds = 0; phase = "menu"; pending = flick = dotAim = null;
    ["game", "tent", "over", "replayView", "foldFx"].forEach(id => $(id).classList.add("hidden"));
    $("menu").classList.remove("hidden"); window.scrollTo(0, 0);
  }
  if (leave) { gcNote("leaving the lobby" + (text ? ": " + text : "")); net.leave(); }
  if (text) { onlineOpen = false; onlineStatus(text); $("online").classList.remove("hidden"); }
}
// Everyone gets the same start: seats, battle orders (limited to what both seated players own, checked again on each
// phone) and the seed for everything random.
function lobbyStartMsg(d) {
  const seats = netPids(d.seats).slice(0, 2);
  const camp = d.settings && d.settings.campaign, newer = typeof camp === "string" && !CAMPAIGNS[camp]; // a campaign this phone doesn't have yet
  return {t: "start", matchId: String(d.matchId).slice(0, 40), seats, settings: lobbyClean(d.settings, lobbyPaid(seats)), seed: d.seed | 0, ...(newer ? {newer: true} : {})};
}
// Task 7 plays the match from here.
function startOnlineMatch(start) {
  try {
    onlineStart = start; renderLobby();
    const seat = start.seats.indexOf(lobbyMe());
    gcNote(`start ${start.matchId}: seat ${seat}, ${start.seats.length} seated, ${start.settings && start.settings.campaign}`);
    if (start.seats.length !== 2 || (onl && onl.matchId === start.matchId) || (spec && spec.matchId === start.matchId)) { gcNote("start ignored"); return; }
    if (start.newer) { lob.note = NEWER_TEXT; onlineStart = null; renderLobby(); gcNote("start refused: newer campaign"); return; } // refuse, don't play a different war
    if (seat < 0) return spectatorBegin(start); // watching: both pages, only what both players know
    onlineBegin(start, seat);
    gcNote(`start ${start.matchId}: battle up, ${phase}`);
  } catch (e) {
    gcNote("start failed: " + e.message + " " + String(e.stack || "").split(/\n/).slice(0, 3).join(" < "));
    throw e;
  }
}
// The battlefield for a start, one rule on every phone: a map this phone may play as it is, else one picked by the seed
// from the maps everyone seated owns (a start whose paid map this phone had to drop still lands every phone on the same
// free map as long as their phones agree on who owns what).
function matchMap(map, seed, paid, campaign = "regular") {
  const mine = k => (MAPS[k].campaign || "regular") === campaign;
  if (map !== "random" && MAPS[map] && mine(map) && (paid || !ARSENAL.maps.includes(map))) return map;
  const ids = Object.keys(MAPS).filter(k => mine(k) && (paid || !ARSENAL.maps.includes(k)));
  return ids[Math.floor(mulberry32(seed)() * ids.length)];
}

$("lobbyInvite").onclick = () => {
  sound("click"); lob.note = null;
  if (net.me().isHost && net.peers().length) { net.invite(); renderLobby(); return; } // a match is running: add people to it
  const r = net.host({}); // checks the Full Arsenal on this phone; with no match yet (or after a cancel) this opens the invite screen
  if (!r.ok) { $("lobbyStatus").textContent = r.why; return; }
  lobbySync();
};
$("lobbyLeave").onclick = () => {
  sound("click");
  if (net.me().isHost) net.send({t: "remove", pid: lobbyMe()}, "all"); // a host leaving on purpose: hand over now, no waiting
  lobbyEnd(null, true);
};
$("lobbyStart").onclick = () => lobbyBeginMatch();
function lobbyBeginMatch() { // (also a Revenge, an Again or the next challenger, from the Big Reveal)
  if (!net.me().isHost || lob.seats.length !== 2) { gcNote(`START BATTLE: not now (host ${net.me().isHost}, ${lob.seats.length} seated)`); return; }
  const paid = lobbyPaid(lob.seats), settings = lobbyClean(lob.settings, paid), seed = Math.floor(Math.random() * 0x7fffffff);
  if (settings.map === "random") settings.map = matchMap("random", seed, paid); // picked here, so every phone fights on the same one
  const start = {t: "start", matchId: newPid().slice(0, 12), seats: lob.seats.slice(), settings, seed};
  sound("click"); net.send(start, "all"); startOnlineMatch(lobbyStartMsg(start));
}
$("lobby").addEventListener("click", e => {
  if (!net.me().isHost) return;
  const b = e.target.closest("[data-act],[data-lcamp],[data-lmap]");
  if (b && b.dataset.lcamp && b.classList.contains("locked") && !b.disabled) { lob.note = LOBBY_UPDATE_CAMP + "."; renderLobby(); return; }
  if (!b || b.disabled || b.classList.contains("locked")) return;
  sound("click"); lob.note = null;
  if (b.dataset.lcamp) lob.settings = {...lob.settings, campaign: b.dataset.lcamp};
  else if (b.dataset.lmap) lob.settings = {...lob.settings, map: b.dataset.lmap};
  else {
    const pid = b.closest("[data-pid]").dataset.pid, a = b.dataset.act;
    if (a === "seat" && lob.seats.length < 2) { lob.spectators = lob.spectators.filter(p => p !== pid); lob.seats.push(pid); }
    else if (a === "watch") { lob.seats = lob.seats.filter(p => p !== pid); lob.spectators.push(pid); }
    else if (a === "remove" && pid !== lobbyMe()) { lob.removed.add(pid); net.send({t: "remove", pid}, "all"); }
  }
  lobbySync();
});
$("lobbyOrders").addEventListener("change", e => {
  const el = e.target.closest("[data-lopt]"); if (!el || !net.me().isHost) return;
  const k = el.dataset.lopt;
  lob.settings = {...lob.settings, [k]: k === "timer" || k === "hitAgain" ? +el.value : k === "reinforce" ? (el.checked ? 3 : 0) : el.checked};
  lobbySync();
});
const lobbyAsk = join => { const h = lobbyHost(); if (h && !net.me().isHost) { sound("click"); net.send({t: "queue", pid: lobbyMe(), join}, [h]); } };
$("lobbyWatchBtn").onclick = () => lobbyAsk(false);
$("lobbyNextBtn").onclick = () => lobbyAsk(true);
// The host applies requests, each only for the person asking.
net.on("queue", d => {
  if (!lobbyOpen || !net.me().isHost || d.pid !== d.from || lob.removed.has(d.pid) || typeof d.join !== "boolean") return;
  if (d.join) { if (!lob.seats.includes(d.pid) && !lob.queue.includes(d.pid)) lob.queue.push(d.pid); }
  else { lob.queue = lob.queue.filter(p => p !== d.pid); if (lob.seats.includes(d.pid)) { lob.seats = lob.seats.filter(p => p !== d.pid); lob.spectators.push(d.pid); } }
  lobbySync();
});
// Everyone else draws the host's lobby (net only hands over lobby messages from the host). An invite accepted from
// Messages opens the lobby by itself.
net.on("lobby", d => {
  if (net.me().isHost) return;
  lob.seats = netPids(d.seats).slice(0, 2); lob.spectators = netPids(d.spectators); lob.queue = netPids(d.queue);
  lob.settings = lobbyClean(d.settings, lobbyPaid(lob.seats));
  if (!lobbyOpen && !onlineStart) { localBattleEnd(); openLobby(); } else renderLobby();
  bigRevealButtons(); specRender(); // the line for the next game
});
net.on("start", d => startOnlineMatch(lobbyStartMsg(d)));
net.on("people", () => { if (net.me().isHost) lobbySync(); else renderLobby(); });
net.on("removed", () => lobbyEnd("The host removed you from this battle.")); // net leaves the match itself
// Review Focus 5: the host left -> the lobby passes to the remaining Full Arsenal owner, else it ends politely. A host
// who only dropped gets LOBBY_HOST_GRACE_MS to come back first; one who tapped Leave hands over at once.
function lobbyHandOff(pid) {
  clearTimeout(lob.wait.get(pid)); lob.wait.delete(pid);
  if (!lobbyOpen || pid !== lobbyHost() || net.peers().some(p => p.pid === pid)) return; // back already, or not the host now
  const h = net.passHost(pid), gone = a => a.filter(p => p !== pid);
  lob.seats = gone(lob.seats); lob.spectators = gone(lob.spectators); lob.queue = gone(lob.queue);
  if (!h) { lobbyEnd("The host left, so this battle is over. Thanks for playing!", true); return; }
  if (h === lobbyMe()) {
    if (lob.seats.length < 2 && !lob.seats.includes(h)) { lob.spectators = lob.spectators.filter(p => p !== h); lob.seats.unshift(h); } // the new host fights
    lobbySync(); setTimeout(lobbySync, 800); // again, in case a phone heard the lobby before it heard the old host go
  } else renderLobby();
}
net.on("left", e => {
  if (onlineOn() && !onl.over) return; // in a battle the match's own 60 s wait applies (the lobby catches up afterwards)
  if (!lobbyOpen || !e.pid || e.pid !== lobbyHost() || lob.wait.has(e.pid)) return;
  if (lob.quit.has(e.pid)) { lobbyHandOff(e.pid); return; }
  lob.wait.set(e.pid, setTimeout(() => lobbyHandOff(e.pid), LOBBY_HOST_GRACE_MS));
  renderLobby();
});
net.on("back", e => { if (e.pid && lob.wait.has(e.pid)) { clearTimeout(lob.wait.get(e.pid)); lob.wait.delete(e.pid); renderLobby(); } });
net.on("remove", d => { // the host removing itself = leaving on purpose
  if (d.pid !== d.from || d.from !== lobbyHost()) return;
  lob.quit.add(d.pid); if (lob.wait.has(d.pid)) lobbyHandOff(d.pid);
});
net.on("host", () => renderLobby()); // this phone stepped down, or follows a new host
// The invite screen closed without a match: cancelled -> say so; signed out / failed -> how to fix Game Center.
net.on("matchmaker", e => {
  if (!e.ok && e.reason === "signed-out" && (onlineOn() || spec)) { onlineSignedOut(); return; }
  if (!lobbyOpen || e.ok) return;
  if (e.reason === "cancelled") { lob.note = "No invite sent. Tap Invite friends to try again."; renderLobby(); return; }
  lobbyEnd(null, true);
  onlineHelp(e.reason === "failed" ? "offline" : "notSignedIn"); $("online").classList.remove("hidden");
});

// Signed out of Game Center mid-battle: the app has left the match (so the other phones hear "left" and, after their wait,
// win by forfeit) and can't send anything more. This phone leaves the battle, off the record, with the sign-in help.
function onlineSignedOut() {
  onlineClear(); onlineStart = null; goAwol(); // (no online match any more, so Go AWOL only tidies the screens away)
  lobbyEnd(null, true);
  onlineHelp("notSignedIn"); $("online").classList.remove("hidden");
}
// A friend's invite accepted while this phone plays a battle of its own (vs the computer, pass-the-phone or tent): that
// battle ends first, the way Go AWOL ends it (nothing on the service record), so its timers and computer turns stop.
function localBattleEnd() {
  if (onlineOn() || spec || !opts || opts.online) return;
  if (["game", "tent", "over", "replayView"].some(id => !$(id).classList.contains("hidden"))) goAwol();
}

// ---------- the online match (two phones, 1.2) ----------
// Each phone holds only its own army. players[i] is seat i on every phone, so turn order, turkeys and the replay line up;
// the other seat is a stand-in ("remote") that only knows what the wire has said: the soldiers this phone spotted or took
// out, how many are left, its fort's hits. Both players hide at once (ONLINE_HIDE_MS, a soft timer: what isn't placed by
// then is placed for you); `hidden` carries no positions. Rock, Paper, Scissors picks go to the opponent only, and HQ's
// orders come from the seed, so both phones agree on who shoots first. A turn: the shooter sends `shot` n, the defender's
// phone works it out (resolveIncoming with shotRand(seed, n)) and sends `result` n (wireOutcome), and each phone applies
// it. The terrain comes from the seed; turkeys are planned per turn from the seed with times counted from the start of the
// turn (the shot says how long after its turn began it was fired). A dropped opponent gets MATCH_RECONNECT_MS to come back
// (each phone re-sends what the other may have missed), then the match is won by forfeit (not on the service record). At
// the end each phone sends its own `over`, then `reveal`: its army, the near-miss distances of the shots it took and its
// reinforcements, so both phones can show the Big Reveal and work out the same medals.
const LAST_STAND_LINES = { // the first two are said to the player who is down to one soldier, the others to the other side (recorded: LINES.lastStand)
  mine: LINES.lastStand.slice(0, 2), theirs: LINES.lastStand.slice(2),
};
function seeded(rng, fn) { const r = Math.random; Math.random = rng; try { return fn(); } finally { Math.random = r; } } // the same "random" on every phone
const onlNum = (v, lo, hi) => typeof v === "number" && isFinite(v) ? Math.max(lo, Math.min(hi, v)) : null;
const onlInt = (v, lo, hi) => Number.isInteger(v) && v >= lo && v <= hi ? v : null;
// Only lines from our own lists can come in from the other phone (no typed text, even from a modified app).
let onlineLines = null;
function onlineLineOk(t) {
  if (!onlineLines) { onlineLines = new Set([...BUGLE_CAPTIONS, ...TAPS_CAPTIONS]); Object.values(LINES).forEach(g => Array.isArray(g) && g.forEach(s => typeof s === "string" && onlineLines.add(s))); }
  return typeof t === "string" && onlineLines.has(t);
}
const onlineMine = d => onlineOn() && d && d.m === onl.matchId && d.from === onl.seats[onl.them]; // from this match's opponent
const stubSoldier = () => ({x: -999, y: -999, alive: true, pose: 0, seed: 1, name: "", unseen: true});
function onlineClear() {
  if (!onl) return;
  Object.values(onl.timers).forEach(t => { clearInterval(t); clearTimeout(t); }); wheelReset();
  $("onlineWait").classList.add("hidden"); $("lastStand").classList.add("hidden"); $("wheelBtn").classList.add("hidden"); onl = null;
}
function onlineBegin(start, seat) {
  onlineClear(); spectatorEnd(); bigRevealHide();
  const s = start.settings, them = 1 - seat, paid = lobbyPaid(start.seats);
  const map = s.campaign === "drumstick" ? "harvest" : matchMap(s.map, start.seed | 0, paid, s.campaign); // (lobbyStartMsg already re-checked what this phone may play)
  const person = pid => lobbyPerson(pid);
  onl = {matchId: start.matchId, seats: start.seats.slice(), seat, them, seed: start.seed | 0, first: null, handoffs: 0, bonusMax: (s.brassBonus ? 2 : 0) + (s.hitAgain ? 30 : 0),
    names: start.seats.map(pid => { const p = person(pid); return p ? lobbyName(p) : "A friend"; }), oppSoldier: (person(start.seats[them]) || {}).soldier || {},
    hidden: [false, false], sentHidden: false, picks: {}, myPick: null, lastShot: null, lastResult: null, awaiting: 0, turn: 0, turnStart: 0, hideEnds: 0,
    lastStand: new Set(), lastStandAt: null, over: null, overSent: false, overMsg: null, revealMsg: null, theirReveal: null, finished: false, waitEnds: 0, timers: {},
    heard: performance.now(), waitSince: 0, silentWait: false}; // the watchdog: when the opponent last said anything, since when this phone waits on them
  newMatch({fireBy: (document.querySelector("input[name=fireBy]:checked") || {value: "tap"}).value, flings: s.flings, fort: !!s.fortOn, fortWin: !!s.fortWin,
    brassBonus: !!s.brassBonus, hitAgain: s.hitAgain | 0, near: true, size: 46, reveal: s.reveal, reinforce: s.reinforce ? 3 : 0, reinforceMax: 1, timer: s.timer, foe: "human",
    level: "sergeant", bootcamp: false, map, campaign: s.campaign, online: {seat, matchId: start.matchId}});
}
// Called from newMatch: call signs on both seats, my namesake, and the other army as a stand-in.
function onlinePlayers() {
  const {seat, them} = onl, foe = players[them], me = net.me();
  players.forEach((p, i) => { p.name = onl.names[i]; p.cpu = false; });
  players[seat].namesake = {name: onl.names[seat], ...me.soldier};
  foe.namesake = {name: onl.names[them]};
  Object.assign(foe, {remote: true, aliveCount: MAX_UNITS, gone: false, soldiers: Array.from({length: MAX_REINFORCED}, stubSoldier),
    fort: opts.fort ? {x: -999, y: -999, hp: 3, unseen: true} : null});
}
function onlineSetup() {
  ["lobby", "online"].forEach(id => $(id).classList.add("hidden")); $("wheelBtn").classList.remove("hidden");
  cur = onl.seat; onl.hideEnds = performance.now() + ONLINE_HIDE_MS;
  const m = onl;
  onl.timers.hide = setInterval(() => {
    if (onl !== m || phase !== "setup") return clearInterval(m.timers.hide);
    if (performance.now() >= onl.hideEnds && !players[onl.seat].setupReady) onlineAutoHide(); else { render(); updateUI(); }
  }, 500);
  onlineWatch();
  go("setup");
}
// Time's up: whatever isn't placed yet is placed for you.
function onlineAutoHide() {
  const p = players[onl.seat];
  while (p.soldiers.length < MAX_UNITS) p.soldiers.push(cpuSoldier(p));
  if (opts.fort && !p.fort) p.fort = {...cpuSpot(p, true), hp: 3};
  onlineReady();
}
function onlineReady() {
  if (!onlineOn()) return;
  const p = players[onl.seat];
  if (phase !== "setup" || p.setupReady || !setupDone(p)) return;
  setupTalk = null; p.setupReady = true; onl.hidden[onl.seat] = true; sound("click");
  net.send({t: "hidden"}, "all"); onl.sentHidden = true; // that I'm ready: never where
  onlineMaybeRps();
}
function onlineMaybeRps() {
  if (!onl.hidden[0] || !onl.hidden[1] || phase !== "setup") { render(); updateUI(); return; }
  clearInterval(onl.timers.hide);
  replay.armies = players.map(p => clone({soldiers: p.soldiers, fort: p.fort})); // the other one is filled in by its reveal
  onlineRps(1);
}
function onlineRps(round) {
  if (!onlineOn() || (rps && rps.round >= round && phase === "rps")) return;
  rps = {picks: [null, null], round}; cur = onl.seat;
  go("rps");
  if (onl.picks[round] != null && rps.picks[onl.seat] != null) onlineRpsCheck();
}
function onlineRpsPick(i) {
  if (phase !== "rps" || rps.picks[onl.seat] != null || ![0, 1, 2].includes(i)) return;
  rps.picks[onl.seat] = i; sound("click"); onl.myPick = {round: rps.round, pick: i};
  net.send({t: "rps", round: rps.round, pick: i}, "opponent"); // private: never to a spectator
  onlineRpsCheck();
}
function onlineRpsCheck() {
  const theirs = onl.picks[rps.round];
  if (rps.picks[onl.seat] == null || theirs == null) { render(); updateUI(); return; }
  rps.picks[onl.them] = theirs; phase = "rpsReveal"; sound("drum"); render(); updateUI();
  const m = onl, round = rps.round, w = rpsResult();
  onl.timers.rps = setTimeout(() => {
    if (onl !== m || phase !== "rpsReveal" || rps.round !== round) return;
    if (w === null) return onlineRps(round + 1);
    openOrders();
    onl.timers.rps = setTimeout(() => onl === m && phase === "rpsReveal" && rps.orders && onlineToBattle(rps.orders.first), RPS_BATTLE_MS);
  }, w === null ? RPS_TIE_MS : RPS_ORDERS_MS);
}
function onlineToBattle(f) {
  if (!onlineOn() || onl.first != null) return;
  onl.first = f; first = cur = f;
  if (onl.seat === 0) net.send({t: "rps", round: rps.round, outcome: {first: f}}, "all"); // who shoots first, for anyone watching (no picks)
  onlineBeginTurn();
}
function onlineBeginTurn() {
  onl.turn = players[0].shots.length + players[1].shots.length + 1;
  onl.turnStart = performance.now();
  onlineTurkeys(onl.turn);
  go("aim");
}
// Operation Drumstick online: this turn's turkeys, the same on both phones (roasts stay; walkers are planned afresh).
function onlineTurkeys(n) {
  turkeys = turkeys.filter(tk => tk.cooked && tk.litAt == null); // roasts stay; lit reindeer have pranced off
  if (!walkersOn()) return;
  const r = mulberry32((onl.seed ^ 0x7a11) + n * 7919), T = players[0].terrain || [];
  let at = 3000 + r() * 4000;
  for (let k = 0; k < 8; k++) {
    let y = 70 + r() * (H - 140);
    for (let j = 0; j < 20 && T.some(f => { const q = footprint(f) || {y: -999, r: 0}; return Math.abs(q.y - y) < q.r + 16; }); j++) y = 70 + r() * (H - 140);
    const dir = r() < .5 ? 1 : -1;
    turkeys.push({id: n * 100 + k, y, dir, speed: 18 + r() * 10, x0: dir === 1 ? -30 : W + 30, t0: onl.turnStart + at, cooked: null});
    at += 9000 + r() * 7000;
  }
}
// Shot n: who fires it. Stateless per n (it runs before the ordering buffer): the agreed first shooter and the number of
// hand-offs before it, which every shot and result carries (t). Without a bonus-turn rule t is always n - 1; with Bonus
// turn for the brass a shot may skip up to two hand-offs (one namesake per side), with Hit, fire again one per soldier taken out. The game checks t against its own count when the shot lands.
function onlineTurnCheck(d) {
  if (d.t !== "shot" && d.t !== "result") return true;
  if (!onl || d.m !== onl.matchId || onl.first == null) return true; // nothing to judge by yet
  const t = onlInt(d.handoffs, Math.max(0, d.n - 1 - onl.bonusMax), d.n - 1);
  if (t == null) return false;
  const shooter = onl.seats[(onl.first + t) % 2];
  return d.t === "shot" ? d.from === shooter : d.from !== shooter;
}
net.turnCheck = onlineTurnCheck;
// The shooter's half: send the shot and wait for the other phone's word on what it hit.
function onlineShoot() {
  const s = pending, n = onl.turn, msg = {t: "shot", n, handoffs: onl.handoffs, x: s.x, y: s.y, at: Math.max(0, (s.at || performance.now()) - onl.turnStart)};
  if (s.fling) { msg.fling = true; msg.path = s.path.map(([x, y]) => [x, y]); }
  if (s.off) { msg.off = true; msg.timeout = !!s.timeout; }
  onl.lastShot = msg; onl.awaiting = n; net.send(msg, "all"); updateUI();
}
function onlineCleanShot(d) {
  const x = onlNum(d.x, -50, W + 50), y = onlNum(d.y, -50, H + 50); if (x == null || y == null) return null;
  const s = {x, y, at: onlNum(d.at, 0, 36e5) || 0};
  if (d.off === true) { s.off = true; s.timeout = d.timeout === true; }
  if (d.fling === true && players[onl.them].flingsLeft > 0 && Array.isArray(d.path) && d.path.length >= 2 && d.path.length <= 800) {
    const path = d.path.map(p => Array.isArray(p) ? [onlNum(p[0], -10, W + 10), onlNum(p[1], -10, H + 10)] : [null, null]);
    if (path.every(p => p[0] != null && p[1] != null)) { s.fling = true; s.path = path; }
  }
  return s;
}
// A shot that lands before this phone has moved on (it was still showing the last result, or the orders): catch up.
function onlineCatchUp() {
  if (phase === "rpsReveal" && rps && rpsResult() !== null) { openOrders(); onlineToBattle(rps.orders.first); }
  if (phase === "result") next();
}
net.on("shot", d => onlineShotIn(d));
function onlineShotIn(d) {
  if (!onlineMine(d) || onl.over) return;
  onlineCatchUp();
  if (phase !== "aim" || cur !== onl.them || onl.turn !== d.n || d.handoffs !== onl.handoffs) {
    // Not now (an overlay or a phase in between): the net layer has already counted this shot, so dropping it would stall
    // the match. Hold it and take it as soon as this phone is aiming again (go("aim") and a watchdog both try).
    if (Number.isInteger(d.n) && d.n >= onl.turn && (!onl.queuedShot || onl.queuedShot.n <= d.n)) {
      onl.queuedShot = d; if (!onl.timers.queued) onl.timers.queued = setInterval(onlineQueued, 400);
    } else console.warn("[paperwar] online: shot out of turn", d.n, onl.turn, phase);
    return;
  }
  if (onl.queuedShot && onl.queuedShot.n <= d.n) onl.queuedShot = null;
  const me = players[onl.seat], shot = onlineCleanShot(d); if (!shot) return;
  shot.at += onl.turnStart; // its turkeys, as they were when it was fired
  const o = resolveIncoming(me, shot, {terrain: me.terrain, campaign: opts.campaign, turkeys, presents, near: opts.near, reveal: opts.reveal, rand: shotRand(onl.seed, d.n), page: onl.seat, now: shot.at});
  const w = wireOutcome(o); // never o itself: what the shooter may learn, and nothing else
  if (w.shot.at != null) w.shot.at -= onl.turnStart; w.scares.forEach(c => { c.t0 -= onl.turnStart; }); // times from the start of the turn
  onl.lastResult = {t: "result", n: d.n, handoffs: d.handoffs, outcome: w}; onl.lastPublic = {t: "result", n: d.n, handoffs: d.handoffs, outcome: spectatorOutcome(w)};
  net.send(onl.lastResult, "opponent"); net.send(onl.lastPublic, "spectators"); // spectators: only what both players know
  applyOutcome(players[onl.them], me, o);
  onlineAfterShot(o, onl.seat);
}
function onlineQueued() {
  if (!onl) return;
  const d = onl.queuedShot;
  if (!onlineOn() || onl.over || !d || d.n < onl.turn) { onl.queuedShot = null; clearInterval(onl.timers.queued); onl.timers.queued = 0; return; }
  if (phase === "aim" && cur === onl.them && onl.turn === d.n) { onl.queuedShot = null; onlineShotIn(d); }
}
// What came over the wire, made safe: known values and our own lines only, the shot as this phone fired it.
function onlineCleanOutcome(w, shot) {
  if (!w || typeof w !== "object" || !w.res || typeof w.res !== "object") return null;
  const r = w.res, foe = players[onl.them];
  if (!["soldier", "miss", "scratch", "fort", "rock", "off", "turkey", "slide", "present"].includes(r.type)) return null;
  const res = {type: r.type};
  for (const k of ["timeout", "fling", "splash", "wet", "mountain", "fortHit"]) if (typeof r[k] === "boolean") res[k] = r[k];
  if (onlInt(r.kills, 1, MAX_REINFORCED) != null) res.kills = r.kills;
  if (["hay", "pumpkin", "snowman", "tree"].includes(r.crop)) res.crop = r.crop;
  if (r.type === "rock" && r.head === true && onlInt(r.piece, 0, 99) != null) { res.head = true; res.piece = r.piece; } // a snowman lost his head
  if (r.type === "present") { const i = onlInt(r.present, 0, 9), at = r.at && typeof r.at === "object" ? {x: onlNum(r.at.x, -50, W + 50), y: onlNum(r.at.y, -50, H + 50)} : null;
    if (i == null || !at || at.x == null || at.y == null || !presents[i] || presents[i].shooter !== onl.seat) return null; // only the present this phone could pop
    res.present = i; res.gift = presents[i].gift; res.at = at; } // what's inside comes from this phone's own plan
  if (r.type === "turkey" && r.turkey && typeof r.turkey === "object") { const x = onlNum(r.turkey.x, -200, W + 200), y = onlNum(r.turkey.y, -200, H + 200); if (x != null && y != null) res.turkey = {x, y}; }
  if (r.type === "soldier" && onlInt(r.i, 0, MAX_REINFORCED - 1) != null) res.i = r.i;
  if (r.type === "soldier" && r.namesake === true) { res.namesake = true; res.namesakeName = foe.namesake.name; } // their call sign as their own hello gave it
  const line = t => onlineLineOk(t) ? t : null;
  if (r.death && typeof r.death === "object" && line(r.death.text)) res.death = {text: r.death.text, ...(r.death.bugle === true ? {bugle: true, taps: r.death.taps === true} : {})};
  if (r.medic && line(r.medic.text)) res.medic = {text: r.medic.text};
  if (r.fart && line(r.fart.text)) res.fart = {text: r.fart.text, poop: r.fart.poop === true};
  if (r.ouch && line(r.ouch.text)) res.ouch = {text: r.ouch.text};
  const idx = a => Array.isArray(a) ? [...new Set(a.filter(i => onlInt(i, 0, MAX_REINFORCED - 1) != null))] : [];
  const unit = (u, dead) => {
    if (!u || typeof u !== "object") return null;
    const i = onlInt(u.i, 0, MAX_REINFORCED - 1), x = onlNum(u.x, -50, W + 50), y = onlNum(u.y, -50, H + 50); if (i == null || x == null || y == null) return null;
    const o = {i, x, y, pose: u.pose === 1 ? 1 : 0, seed: onlInt(u.seed, 0, 99999) == null ? 1 : u.seed, wading: u.wading === true};
    if (WEAPONS.includes(u.weapon)) o.weapon = u.weapon;
    if (dead) { o.name = u.namesake === true ? foe.namesake.name : SOLDIER_NAMES.includes(u.name) ? u.name : "A soldier"; if (u.namesake === true) o.namesake = true; }
    return o;
  };
  const units = (a, dead) => (Array.isArray(a) ? a : []).slice(0, MAX_REINFORCED).map(u => unit(u, dead)).filter(Boolean);
  const pt = p => p && typeof p === "object" && onlNum(p.x, -50, W + 50) != null && onlNum(p.y, -50, H + 50) != null ? {x: onlNum(p.x, -50, W + 50), y: onlNum(p.y, -50, H + 50)} : null;
  const scares = (Array.isArray(w.scares) ? w.scares : []).slice(0, 8).map(c => c && typeof c === "object" && {i: onlInt(c.i, 0, 99), x0: onlNum(c.x0, -500, W + 500),
    t0: onlNum(c.t0, -36e5, 36e5), speed: onlNum(c.speed, 0, 200)}).filter(c => c && c.i != null && c.x0 != null && c.t0 != null && c.speed != null)
    .map(c => ({...c, t0: c.t0 + onl.turnStart}));
  const turkey = onlInt(w.turkey, -1, 99);
  return {shot, res, killed: idx(w.killed), fortHit: w.fortHit === true, spotted: idx(w.spotted), spottedFort: w.spottedFort === true,
    spottedUnits: units(w.spottedUnits, false), killedUnits: units(w.killedUnits, true), spottedFortAt: pt(w.spottedFortAt), turkey: turkey == null ? -1 : turkey,
    scares, fortHp: onlInt(w.fortHp, 0, 3), alive: onlInt(w.alive, 0, MAX_REINFORCED) || 0, room: w.room === true, gone: w.gone === true, close: w.close === true, incoming: null};
}
net.on("result", d => {
  if (!onlineMine(d) || onl.over || d.n !== onl.awaiting || phase !== "fold" || cur !== onl.seat || !pending) return;
  const o = onlineCleanOutcome(d.outcome, pending); if (!o) return;
  onl.awaiting = 0;
  // what this phone now knows about the other army
  const foe = players[onl.them], s = o.shot;
  o.spottedUnits.forEach(u => { const k = foe.soldiers[u.i] || stubSoldier(); foe.soldiers[u.i] = {...k, ...u, alive: k.alive !== false, unseen: false}; });
  o.killedUnits.forEach(u => { foe.soldiers[u.i] = {...(foe.soldiers[u.i] || stubSoldier()), ...u, alive: false, unseen: false}; });
  o.killed.forEach(i => { foe.soldiers[i] = {...(foe.soldiers[i] || stubSoldier()), alive: false}; });
  foe.aliveCount = o.alive; foe.gone = o.gone;
  if (foe.fort && o.fortHp != null) foe.fort.hp = o.fortHp;
  if (foe.fort && o.spottedFortAt) Object.assign(foe.fort, o.spottedFortAt, {unseen: false});
  foe.incoming.push({x: W - s.x, y: s.y, res: s.off ? "off" : o.res.type, wet: !!o.res.wet, path: s.fling ? s.path.map(([x, y]) => [W - x, y]) : null}); // for the Big Reveal
  if (opts.near && o.close && !o.res.fart) o.res.whoosh = true; // "whoosh, close!" (the distance stays on their phone)
  applyOutcome(players[onl.seat], null, o);
  onlineAfterShot(o, onl.them);
});
// Close-match tuning: the "Last Stand" stamp and a line from the sergeant when a side is down to one soldier.
function onlineAfterShot(o, defSeat) {
  if (o.alive !== 1 || o.gone || onl.lastStand.has(defSeat)) return;
  onl.lastStand.add(defSeat); onl.lastStandAt = players[0].shots.length + players[1].shots.length;
  lastStand(defSeat);
}
function lastStand(side) {
  const mine = side === onl.seat, line = pickOf(mine ? LAST_STAND_LINES.mine : LAST_STAND_LINES.theirs), el = $("lastStand"), m = onl;
  el.querySelector("small").textContent = line; el.classList.remove("hidden");
  onl.lastStandLine = line; setTimeout(() => sound("drum"), 900); speak(line, 1600, "coach");
  onl.timers.stand = setTimeout(() => { if (onl === m) el.classList.add("hidden"); }, 4200);
}
net.on("hidden", d => {
  if (!onlineMine(d) || onl.hidden[onl.them]) return;
  onl.hidden[onl.them] = true; players[onl.them].setupReady = true;
  onlineMaybeRps();
});
net.on("rps", d => {
  if (!onlineMine(d) || onlInt(d.round, 1, 99) == null || ![0, 1, 2].includes(d.pick)) return;
  if (onl.picks[d.round] == null) onl.picks[d.round] = d.pick;
  if (rps && rps.round === d.round && phase === "rps") onlineRpsCheck();
});
net.on("taunt", d => {
  if (!onlineOn() || d.from !== onl.seats[onl.them] || !onlineLineOk(d.say) || phase === "over") return;
  players[onl.them].tauntOut = d.say; speak(d.say, 200); updateUI();
});
// ---------- leaving and coming back ----------
// GameKit brings a dropped player back by itself only in a match of two. With a spectator (three or four people) only the
// host can, so the host's banner has "Bring them back" (net.invite: Apple's invite screen, adding them to this match).
// The limit: a HOST who drops from a match of three or four can't be brought back by anyone (only the host invites, and
// guests can't host), so the other phone says so plainly and, unless the host's phone reconnects by itself within the
// wait, the forfeit stands.
function onlineWaitStart() {
  if (onl.waitEnds) return;
  onl.waitEnds = performance.now() + MATCH_RECONNECT_MS;
  const m = onl, el = $("onlineWait"), crowd = net.peers().some(p => p.pid !== onl.seats[onl.them]); // someone besides the two players is still here
  const reinvite = crowd && net.me().isHost, hostGone = crowd && onl.seats[onl.them] === lobbyHost();
  el.innerHTML = '<span id="onlineWaitText"></span><button type="button" id="onlineWaitInvite" class="hidden">Bring them back</button>';
  $("onlineWaitInvite").classList.toggle("hidden", !reinvite);
  $("onlineWaitInvite").onclick = () => { sound("click"); net.invite(); };
  const tick = () => {
    if (onl !== m || !onl.waitEnds) return;
    const left = Math.max(0, Math.ceil((onl.waitEnds - performance.now()) / 1000)), name = players[onl.them].name;
    $("onlineWaitText").textContent = hostGone
      ? `${name}, the host, lost the connection. Only the host can invite people, so nobody can bring them back: unless their phone reconnects in ${left}s, you win by forfeit.`
      : `${name} lost the connection. Waiting for them to come back... ${left}s`;
    if (performance.now() >= onl.waitEnds) { onlineWaitEnd(); onlineForfeit(onl.seat, "lost"); }
  };
  el.classList.remove("hidden"); tick(); onl.timers.wait = setInterval(tick, 250);
}
function onlineWaitEnd() { if (!onl) return; clearInterval(onl.timers.wait); onl.waitEnds = 0; onl.silentWait = false; $("onlineWait").classList.add("hidden"); }
// Is this phone waiting on the opponent right now? (their turn; my shot's result; or my army is hidden / my pick is in and theirs isn't)
function onlineWaitingOnThem() {
  if (!onlineOn() || onl.over || phase === "over") return false;
  if (phase === "setup") return !!onl.hidden[onl.seat] && !onl.hidden[onl.them];
  if (phase === "rps") return !!rps && rps.picks[onl.seat] != null && onl.picks[rps.round] == null;
  return onl.first != null && (!!onl.awaiting || (cur === onl.them && (phase === "aim" || phase === "fold")));
}
// How long a silence counts as a lost connection: never shorter than a soft clock the other phone keeps (+ a margin).
function onlineSilenceLimit() {
  const clock = phase === "setup" ? ONLINE_HIDE_MS : opts.timer ? opts.timer * 1000 : 0;
  return clock ? Math.max(clock + ONLINE_SILENCE_MARGIN_MS, ONLINE_SILENCE_MS) : ONLINE_SILENCE_MS;
}
// Both run on a seated phone from setup to the end of the battle (onlineClear stops them; spectators never start them).
function onlineWatch() {
  const m = onl;
  const ping = () => {
    if (onl !== m || !onlineOn() || onl.over) return;
    try { net.send({t: "ping"}, "opponent"); } catch (e) {} // a keepalive: no game data, to the opponent only
    onl.timers.ping = setTimeout(ping, ONLINE_PING_MS);
  };
  const watch = () => {
    if (onl !== m || !onlineOn() || onl.over) return;
    const now = performance.now();
    if (!onlineWaitingOnThem()) onl.waitSince = 0;
    else if (!onl.waitSince) onl.waitSince = now;
    else if (!onl.waitEnds && now - Math.max(onl.heard, onl.waitSince) >= onlineSilenceLimit()) { onlineWaitStart(); onl.silentWait = true; }
    onl.timers.silence = setTimeout(watch, Math.max(100, Math.min(1000, ONLINE_SILENCE_MS / 5)));
  };
  ping(); watch();
}
// Anything at all from the opponent: the line is alive. A wait the watchdog started (not a real "left") ends, and each
// phone re-sends what the other may have missed (the hello makes the other phone re-send too).
function onlineHeard(d) {
  if (!onlineOn() || !d || d.from !== onl.seats[onl.them] || (d.m != null && d.m !== onl.matchId)) return;
  onl.heard = performance.now();
  if (onl.silentWait && onl.waitEnds && !onl.over) { onlineWaitEnd(); onlineResend(); net.hello(); }
}
net.on("message", onlineHeard);
// Whatever the other phone may have missed while it was gone (it drops anything it already had).
function onlineResend() {
  if (!onlineOn()) return;
  if (onl.overSent) { net.send({t: "over", ...onl.overMsg}, "all"); if (onl.revealMsg) net.send(onl.revealMsg, "all"); return; }
  if (onl.first == null) {
    if (onl.sentHidden) net.send({t: "hidden"}, "all");
    if (onl.myPick) net.send({t: "rps", ...onl.myPick}, "opponent");
  }
  if (onl.lastResult) { net.send(onl.lastResult, "opponent"); if (onl.lastPublic) net.send(onl.lastPublic, "spectators"); }
  if (onl.awaiting && onl.lastShot) net.send(onl.lastShot, "all");
}
// onl.cut: the connection to the opponent is down (onl.cutBack: when it came back), the only time their forfeit win can be real.
const onlineReturned = () => { if (onl.cut) { onl.cut = false; onl.cutBack = performance.now(); } };
net.on("left", e => { if (onlineOn() && !onl.over && e.pid && e.pid === onl.seats[onl.them]) { onl.cut = true; onlineWaitStart(); onl.silentWait = false; } });
net.on("back", e => { if (onlineOn() && e.pid && e.pid === onl.seats[onl.them]) { onl.heard = performance.now(); onlineReturned(); onlineWaitEnd(); onlineResend(); } });
net.on("hello", p => { if (onlineOn() && p && p.pid === onl.seats[onl.them]) { onl.heard = performance.now(); onlineReturned(); onlineWaitEnd(); onlineResend(); } });
// why (user, 2026-11-18: "will the other player be notified that the other player retreated?"): "awol" = they went AWOL,
// "lost" = they lost the connection and never came back, "me" = this phone lost it. The over screen says which.
function onlineForfeit(winner, why) {
  if (!onlineOn() || onl.over) return;
  onl.forfeitWhy = why || null;
  clearInterval(turnTimer); turnEnds = 0; pending = flick = dotAim = null;
  gameOver(winner, true);
}
// Go AWOL online: the other phone wins by forfeit, and this phone leaves the battle.
function onlineAwol() {
  if (!onl.over) { onl.over = {winner: onl.them, forfeit: true}; net.send({t: "over", winner: onl.them, forfeit: true}, "all"); }
  onlineLeave();
}
function onlineLeave() {
  onlineClear(); onlineStart = null;
  if (net.me().isHost) net.send({t: "remove", pid: lobbyMe()}, "all"); // a host leaving on purpose hands over at once
  lobbyEnd(null, true);
}
// ---------- the end ----------
const ONLINE_CLAIM_MS = 30000; // how soon after the connection came back the other phone's forfeit win still counts
net.on("over", d => {
  if (!onlineMine(d) || onl.over || d.forfeit !== true) return; // (otherwise this phone works out the end from the last result itself)
  // They gave up: always. They say they waited this phone out: only if this phone really lost the connection (it's down
  // now, or came back moments ago), so a connected opponent can't simply declare a win; otherwise this phone's own wait starts.
  if (d.winner === onl.seat) onlineForfeit(d.winner, "awol");
  else if (d.winner === onl.them) {
    if (onl.cut || (onl.cutBack && performance.now() - onl.cutBack < ONLINE_CLAIM_MS)) onlineForfeit(d.winner, "me");
    else { onlineWaitStart(); onl.silentWait = false; } // not accepted: they may have lost us while this phone never noticed, so this phone starts its own wait (no-op if running) rather than waiting forever
  }
});
function onlineCleanArmy(a) {
  if (!a || typeof a !== "object" || !Array.isArray(a.soldiers)) return null;
  const foe = players[onl.them];
  const soldiers = a.soldiers.slice(0, MAX_REINFORCED).map(u => {
    const x = onlNum(u && u.x, -50, W + 50), y = onlNum(u && u.y, -50, H + 50); if (x == null || y == null) return null;
    const o = {x, y, alive: u.alive !== false, pose: u.pose === 1 ? 1 : 0, seed: onlInt(u.seed, 0, 99999) == null ? 1 : u.seed,
      name: SOLDIER_NAMES.includes(u.name) ? u.name : "A soldier", wading: u.wading === true};
    if (u.namesake === true) { const s = netCleanSoldier({...onl.oppSoldier, ...u}); Object.assign(o, {namesake: true, name: foe.namesake.name, weapon: s.weapon, pose: s.pose, hat: s.hat}); }
    else if (WEAPONS.includes(u.weapon)) o.weapon = u.weapon;
    return o;
  }).filter(Boolean);
  const f = a.fort && typeof a.fort === "object" ? {x: onlNum(a.fort.x, -50, W + 50), y: onlNum(a.fort.y, -50, H + 50), hp: onlInt(a.fort.hp, 0, 3) || 0} : null;
  return {soldiers, fort: f && f.x != null && f.y != null ? f : null};
}
net.on("reveal", d => {
  if (!onlineMine(d) || onl.theirReveal) return;
  const army = onlineCleanArmy(d.army); if (!army) return;
  const near = (Array.isArray(d.near) ? d.near : []).slice(0, 2000).filter(x => x && onlInt(x.n, 1, 1e5) != null).map(x => ({n: x.n,
    near: onlNum(x.near, 0, 1e4), soldierNear: onlNum(x.soldierNear, 0, 1e4), nearIdx: onlInt(x.nearIdx, 0, MAX_REINFORCED - 1), i: onlInt(x.i, 0, MAX_REINFORCED - 1)}));
  const drops = (Array.isArray(d.drops) ? d.drops : []).slice(0, MAX_REINFORCED).filter(x => x && onlInt(x.after, 0, 1e5) != null)
    .map(x => ({after: x.after, soldier: (onlineCleanArmy({soldiers: [x.soldier]}) || {soldiers: []}).soldiers[0]})).filter(x => x.soldier);
  onl.theirReveal = {army, initial: onlineCleanArmy(d.initial) || clone(army), near, drops};
  if (onl.over && !onl.finished) onlineFinish();
});
// This phone's end: its own "over" (which lets its army out), then the Big Reveal for everyone.
function onlineOver(winner, forfeit) {
  onl.over = {winner, forfeit: !!forfeit}; onlineWaitEnd(); clearInterval(onl.timers.hide); clearTimeout(onl.timers.rps);
  const me = players[onl.seat], shotEvents = () => { let n = 0; return replay.events.map(e => e.shot ? ++n : n); }, at = shotEvents();
  onl.overMsg = {winner, forfeit: !!forfeit}; net.send({t: "over", ...onl.overMsg}, "all"); onl.overSent = true;
  const near = [];
  replay.events.forEach((e, k) => { if (!e.shot || e.who !== onl.them) return; const r = e.res, x = {n: at[k]};
    ["near", "soldierNear"].forEach(key => { if (typeof r[key] === "number" && isFinite(r[key])) x[key] = r[key]; });
    if (Number.isInteger(r.nearIdx)) x.nearIdx = r.nearIdx; if (Number.isInteger(r.i)) x.i = r.i; near.push(x); });
  const drops = replay.events.map((e, k) => e.reinforce && e.who === onl.seat ? {after: at[k], soldier: e.reinforce} : null).filter(Boolean);
  onl.revealMsg = {t: "reveal", army: clone({soldiers: me.soldiers, fort: me.fort}), initial: clone(replay.armies ? replay.armies[onl.seat] : {soldiers: me.soldiers, fort: me.fort}), near, drops};
  net.send(onl.revealMsg, "all");
  $("medals").innerHTML = ""; $("careerNews").classList.add("hidden"); $("stats").textContent = "";
  $("recordNote").textContent = forfeit ? "" : "Waiting for the Big Reveal from the other phone..."; $("rivalNote").textContent = "";
  if (forfeit || onl.theirReveal) return onlineFinish();
  const m = onl; onl.timers.reveal = setTimeout(() => onl === m && onlineFinish(), ONLINE_REVEAL_WAIT_MS);
}
function onlineFinish() {
  if (!onl || onl.finished || !onl.over) return;
  onl.finished = true; clearTimeout(onl.timers.reveal);
  const r = onl.theirReveal, t = onl.them;
  if (r) {
    const foe = players[t];
    Object.assign(foe, {soldiers: r.army.soldiers, fort: r.army.fort, remote: false});
    if (replay.armies) replay.armies[t] = r.initial;
    const shots = replay.events.filter(e => e.shot);
    r.near.forEach(x => { const e = shots[x.n - 1]; if (!e || e.who !== onl.seat) return;
      ["near", "soldierNear", "nearIdx"].forEach(k => { if (x[k] != null) e.res[k] = x[k]; }); if (x.i != null && e.res.i == null) e.res.i = x.i; });
    r.drops.slice().sort((a, b) => b.after - a.after).forEach(dp => { // their reinforcements, where they landed in the war
      let n = 0, k = replay.events.findIndex(e => e.shot && ++n === dp.after); if (dp.after === 0) k = -1;
      replay.events.splice(k + 1, 0, {who: t, reinforce: dp.soldier}); });
  }
  gameOverTail(onl.over.winner, !onl.over.forfeit);
  if (!onl.over.forfeit) { // the rivalry record: this opponent's pid, today's call sign, what happened in the war
    const pid = onl.seats[t], c = rivalCounts(replay.events);
    recordRival(pid, onl.names[t], onl.over.winner === onl.seat, c.poops, c.roasts);
    $("rivalNote").textContent = rivalLine(pid);
  }
  partyOver(onl.matchId, onl.seats, onl.over.winner);
  if (r && !onl.over.forfeit) bigRevealOpen({matchId: onl.matchId, seats: onl.seats.slice(), winner: onl.over.winner, campaign: opts.campaign, terrain: players.map(p => p.terrain),
    roasts: turkeys.filter(tk => tk.cooked && tk.litAt == null).map(tk => ({...tk.cooked})), armies: players.map(p => clone({soldiers: p.soldiers, fort: p.fort})), incoming: players.map(p => clone(p.incoming))});
}
// "Back to the lobby": the same friends, ready for the next battle.
function onlineBackToLobby() {
  onlineClear(); bigRevealHide(); onlineStart = null; replayRun++;
  $("over").classList.add("hidden"); $("rematchBtn").textContent = "Rematch"; $("menuBtn").textContent = "Change settings";
  openLobby();
  const h = lobbyHost();
  if (h && h !== lobbyMe() && !net.peers().some(p => p.pid === h)) lobbyHandOff(h); // the host left during the battle
  if (lobbyOpen) { if (net.me().isHost) lobbySync(); else renderLobby(); }
}

// ---------- the party layer (1.2): spectators, the taunt wheel, the Big Reveal, Revenge ----------
// Spectators see only what BOTH players already know: every shot, what it hit, the soldiers who fell (where they fell,
// which both players learn), captions and last words. Never an ink-bleed sighting (only the shooter knows those) or an
// unhit soldier. The defender's phone sends the full wire outcome to the opponent only and this stripped copy to the
// spectators; the host's catch-up log keeps only stripped results (net.publicResult).
const SPEC_RES_KEYS = ["timeout", "kills", "fortHit", "fling", "splash", "wet", "crop", "mountain", "head", "gift"];
const SPEC_TYPES = ["soldier", "miss", "scratch", "fort", "rock", "off", "turkey", "slide", "present"];
function spectatorOutcome(w) {
  if (!w || typeof w !== "object" || !w.res || typeof w.res !== "object") return null;
  const r = w.res, res = {type: String(r.type)};
  SPEC_RES_KEYS.forEach(k => { if (r[k] !== undefined && (typeof r[k] !== "object" || r[k] === null)) res[k] = r[k]; });
  const killed = (Array.isArray(w.killed) ? w.killed : []).filter(i => Number.isInteger(i)).slice(0, MAX_REINFORCED);
  if (r.type === "soldier" && killed.includes(r.i)) res.i = r.i; // only a soldier who went down has an index
  if (r.type === "soldier" && r.namesake === true) { res.namesake = true; res.namesakeName = String(r.namesakeName || "").slice(0, 60); }
  if (r.type === "turkey" && r.turkey && typeof r.turkey === "object") res.turkey = {x: +r.turkey.x, y: +r.turkey.y};
  const txt = o => o && typeof o === "object" && typeof o.text === "string" ? o.text.slice(0, 200) : null;
  if (txt(r.death)) res.death = {text: txt(r.death), ...(r.death.bugle === true ? {bugle: true, taps: r.death.taps === true} : {})};
  if (txt(r.medic)) res.medic = {text: txt(r.medic)};
  if (txt(r.fart)) res.fart = {text: txt(r.fart), poop: r.fart.poop === true};
  if (txt(r.ouch)) res.ouch = {text: txt(r.ouch)};
  const s = w.shot && typeof w.shot === "object" ? w.shot : {};
  const shot = {x: +s.x, y: +s.y, fling: s.fling === true, path: Array.isArray(s.path) ? s.path.slice(0, 800) : null, off: s.off === true, timeout: s.timeout === true};
  const killedUnits = (Array.isArray(w.killedUnits) ? w.killedUnits : []).filter(u => u && typeof u === "object" && killed.includes(u.i)).slice(0, MAX_REINFORCED)
    .map(u => ({i: u.i, x: +u.x, y: +u.y, pose: u.pose === 1 ? 1 : 0, seed: u.seed | 0, weapon: String(u.weapon || ""), name: String(u.name || ""), ...(u.namesake === true ? {namesake: true} : {})}));
  return {shot, res, killed, killedUnits, fortHit: w.fortHit === true, fortHp: Number.isInteger(w.fortHp) ? w.fortHp : null,
    alive: Number.isInteger(w.alive) ? w.alive : null, gone: w.gone === true, turkey: Number.isInteger(w.turkey) ? w.turkey : -1};
}
net.publicResult = d => { const o = spectatorOutcome(d.outcome); return o ? {...d, pub: true, outcome: o} : null; };

// ---------- watching (spectators) ----------
// Both pages side by side, like the replay: the battlefield (from the seed), every shot's blot, the fallen soldiers and
// what they said; never an unhit soldier (no namesake star for anyone still standing either: only the fallen are drawn).
let spec = null;
const SPEC_GAP = 16, SPEC_TOP = 30;
const partyName = pid => { const p = pid && lobbyPerson(pid); return p ? lobbyName(p) : "A friend"; };
const specName = seat => partyName(spec && spec.seats[seat]);
const specMine = d => !!spec && !!d && d.m === spec.matchId && spec.seats.includes(d.from);
function withPartyOpts(campaign, fn) { const o = opts; opts = {size: 46, campaign: campaign || "regular"}; try { return fn(); } finally { opts = o; } }
function spectatorBegin(start) {
  onlineClear(); spectatorEnd(); bigRevealHide();
  const s = start.settings || {}, seed = start.seed | 0, paid = lobbyPaid(start.seats), campaign = CAMPAIGNS[s.campaign] ? s.campaign : "regular";
  const map = campaign === "drumstick" ? "harvest" : matchMap(s.map, seed, paid, campaign);
  H = IH; // the online page size, as on the players' phones
  const T = withPartyOpts(campaign, () => seeded(mulberry32((seed ^ 0x2545f491) | 0), () => generateMap(map))); // the same battlefield as theirs
  spec = {matchId: start.matchId, seats: start.seats.slice(), seed, map, campaign, terrain: [T, mirrorMap(T)], pages: [0, 1].map(() => ({dead: [], incoming: []})),
    shots: {}, done: new Set(), n: 0, alive: [MAX_UNITS, MAX_UNITS], fortHp: [3, 3], roasts: [], caption: "", last: null, first: null, hidden: [false, false],
    over: null, reveals: [null, null], revealed: false, asked: false};
  ["game", "over", "tent", "replayView", "online", "lobby"].forEach(id => $(id).classList.add("hidden"));
  $("spectate").classList.remove("hidden");
  specRender();
}
function spectatorEnd() { if (!spec) return; spec = null; $("spectate").classList.add("hidden"); }
function specRender() {
  if (!spec) return;
  $("specTitle").textContent = `${specName(0)} vs ${specName(1)}`;
  $("specStatus").textContent = spec.over ? `${specName(spec.over.winner)} wins${spec.over.forfeit ? " by forfeit" : ""}!`
    : spec.first == null ? (spec.hidden[0] && spec.hidden[1] ? "Both armies are hidden. Rock, Paper, Scissors for the first shot..." : "Both sides are hiding their armies...")
    : `${spec.n} shot${spec.n === 1 ? "" : "s"} so far · soldiers standing: ${spec.alive[0]} vs ${spec.alive[1]}` + (spec.asked || lob.queue.includes(lobbyMe()) ? " · you're up next game" : "");
  $("specCaption").textContent = spec.caption;
  $("specNext").classList.toggle("hidden", spec.asked || lob.queue.includes(lobbyMe()) || !lobbyHost() || net.me().isHost);
  specDraw();
}
function partyCanvas(cv) {
  const SW = W * 2 + SPEC_GAP, SH = IH + SPEC_TOP + 6, d = Math.min(2, window.devicePixelRatio || 1);
  if (cv.width !== SW * d || cv.height !== SH * d) { cv.width = SW * d; cv.height = SH * d; }
  const c = cv.getContext("2d"); c.setTransform(d, 0, 0, d, 0, 0); c.fillStyle = "#1b1b1b"; c.fillRect(0, 0, SW, SH);
  return c;
}
// One page of a two-page view: paper, battlefield, roasts, the given soldiers, the blots it took.
function partyPage(c, i, terrain, roasts, fort, soldiers, incoming, title) {
  const x0 = i * (W + SPEC_GAP);
  label(c, title, x0 + W / 2, 21, 18, i ? "#f2a19b" : "#a9c1f0");
  c.save(); c.translate(x0, SPEC_TOP); c.beginPath(); c.roundRect(0, 0, W, IH, 14); c.clip();
  paper(c, IH); holidayPage(c, IH); drawTerrain(c, terrain);
  roasts.forEach(q => { const r = onPage(i, q); drawRoast(c, r.x, r.y); });
  if (fort) drawFort(c, fort, INK[i]);
  soldiers.forEach(u => u && drawSoldier(c, u, INK[i], 1, i));
  incoming.forEach((b, k) => { if (!b || b.off || b.res === "off") return; if (b.path) strokePath(c, b.path, INK[1 - i], .85); blot(c, b.x, b.y, INK[1 - i], k * 31 + 5); });
  return c; // (still translated and clipped: the caller restores)
}
function specDraw() {
  const c = partyCanvas($("specCv"));
  withPartyOpts(spec.campaign, () => [0, 1].forEach(i => {
    const pg = spec.pages[i];
    partyPage(c, i, spec.terrain[i], spec.roasts, null, pg.dead, pg.incoming, specName(i));
    const L = spec.last;
    if (L && L.def === i && !L.off) {
      c.save(); c.strokeStyle = RED; c.setLineDash([4, 4]); c.lineWidth = 2; c.beginPath(); c.arc(L.x, L.y, 16, 0, 7); c.stroke(); c.restore();
      if (L.say && L.at) bubble(c, L.say, L.at.x, L.at.y, INK[i]);
    }
    c.restore();
  }));
}
function specShot(d, quiet) {
  if (!specMine(d) || onlInt(d.n, 1, 1e5) == null || spec.shots[d.n]) return;
  const x = onlNum(d.x, -50, W + 50), y = onlNum(d.y, -50, IH + 50); if (x == null || y == null) return;
  const path = d.fling === true && Array.isArray(d.path) ? d.path.slice(0, 800).map(p => Array.isArray(p) ? [onlNum(p[0], -10, W + 10), onlNum(p[1], -10, IH + 10)] : [null, null])
    .filter(p => p[0] != null && p[1] != null) : null;
  spec.shots[d.n] = {who: spec.seats.indexOf(d.from), x, y, off: d.off === true, path: path && path.length >= 2 ? path : null};
  if (!quiet) specRender();
}
function specText(who, res, fell, def) {
  const a = specName(who), left = spec.alive[def];
  switch (res.type) {
    case "soldier": return res.namesake ? `${a} took out ${specName(def)} himself! ${left} left.` : res.kills > 1 ? `${a} takes out ${res.kills} soldiers! ${left} left.`
      : `${a} hits ${fell ? fell.name : "a soldier"}! ${left} left.`;
    case "fort": return `${a} ${spec.fortHp[def] > 0 ? "cracks" : "destroys"} the fort!`;
    case "scratch": return "Just a scratch! Arms and legs don't count.";
    case "off": return res.timeout ? `${a} ran out of time.` : `${a}'s shot went off the paper.`;
    case "rock": return res.crop === "snowman" ? (res.head ? "Poof! A snowman loses his head." : "Thud! A snowman takes the hit.") : res.crop === "tree" ? "Fwump! A Christmas tree takes the hit." : res.crop === "hay" ? "Thwump! A hay bale takes the hit." : res.crop === "pumpkin" ? "Splat! A pumpkin takes the hit." : res.mountain ? "Thud! A mountain takes the hit." : "Ping! A boulder takes the hit.";
    case "turkey": return spec.campaign === "mistletoe" ? `Jingle?! ${a} lit up a reindeer's nose.` : `Gobble?! ${a} roasts a turkey.`;
    case "present": return res.gift === "bonus" ? `Pop! ${a} finds an extra shot in a present.` : `Pop! ${a} pops a present. Confetti everywhere!`;
    case "slide": return `${a} starts a rockslide... nobody's home.`;
    default: return res.fart ? `Miss... ${res.fart.poop ? "*squelch*" : "*pfffrt*"} Somebody over there is nervous!` : "Miss.";
  }
}
function specResult(d, quiet) {
  if (!specMine(d) || onlInt(d.n, 1, 1e5) == null || spec.done.has(d.n)) return;
  const sh = spec.shots[d.n]; if (!sh || sh.who < 0) return; // (each shot comes before its result)
  const def = 1 - sh.who; if (d.from !== spec.seats[def]) return;
  const o = spectatorOutcome(d.outcome); if (!o || !SPEC_TYPES.includes(o.res.type)) return;
  spec.done.add(d.n); spec.n = spec.done.size;
  const pg = spec.pages[def], res = o.res, line = t => onlineLineOk(t) ? t : null;
  o.killedUnits.forEach(u => {
    const i = onlInt(u.i, 0, MAX_REINFORCED - 1), x = onlNum(u.x, -50, W + 50), y = onlNum(u.y, -50, IH + 50); if (i == null || x == null || y == null) return;
    pg.dead[i] = {x, y, alive: false, pose: u.pose, seed: onlInt(u.seed, 0, 99999) == null ? 1 : u.seed, ...(WEAPONS.includes(u.weapon) ? {weapon: u.weapon} : {}),
      name: u.namesake === true ? specName(def) : SOLDIER_NAMES.includes(u.name) ? u.name : "A soldier"};
  });
  if (!sh.off) pg.incoming.push({x: W - sh.x, y: sh.y, path: sh.path ? sh.path.map(([x, y]) => [W - x, y]) : null});
  if (o.alive != null) spec.alive[def] = Math.max(0, Math.min(MAX_REINFORCED, o.alive));
  if (o.fortHp != null) spec.fortHp[def] = Math.max(0, Math.min(3, o.fortHp));
  if (res.turkey && spec.campaign !== "mistletoe" && isFinite(res.turkey.x) && isFinite(res.turkey.y) && spec.roasts.length < 40) spec.roasts.push({x: res.turkey.x, y: res.turkey.y});
  const fell = res.i != null ? pg.dead[res.i] : null, death = res.death && line(res.death.text);
  spec.last = {def, x: W - sh.x, y: sh.y, off: sh.off, say: death && fell && !res.death.bugle ? death : null, at: fell ? {x: fell.x, y: fell.y} : null};
  spec.caption = [specText(sh.who, res, fell, def), res.death && res.death.bugle ? death : null, res.medic && line(res.medic.text), res.fart && line(res.fart.text),
    res.ouch && line(res.ouch.text)].filter(Boolean).join(" ");
  if (quiet) return;
  const k = res.type === "soldier" || res.type === "fort" ? "hit" : res.type === "off" ? null : "miss"; if (k) sound(k);
  if (res.death && res.death.bugle) setTimeout(() => sound(res.death.taps ? "taps" : "lament"), 700);
  if (res.fart) setTimeout(() => sound(res.fart.poop ? "squelch" : "fart"), 450);
  if (death && !res.death.bugle) speak(death, 900);
  specRender();
}
net.on("shot", d => specShot(d));
net.on("result", d => specResult(d));
net.on("hidden", d => { if (!specMine(d)) return; spec.hidden[spec.seats.indexOf(d.from)] = true; specRender(); });
net.on("rps", d => { if (!specMine(d) || !d.outcome || ![0, 1].includes(d.outcome.first)) return; spec.first = d.outcome.first; spec.caption = `${specName(spec.first)} fires first!`; specRender(); });
net.on("taunt", d => { if (!specMine(d) || !onlineLineOk(d.say) || spec.over) return; spec.caption = `${specName(spec.seats.indexOf(d.from))}: "${d.say}"`; specRender(); });
net.on("over", d => {
  if (!specMine(d) || spec.over || ![0, 1].includes(d.winner)) return;
  spec.over = {winner: d.winner, forfeit: d.forfeit === true}; spec.caption = `${specName(d.winner)} wins${spec.over.forfeit ? " by forfeit" : ""}!`;
  sound("victory"); partyOver(spec.matchId, spec.seats, d.winner); specReveal(); specRender();
});
net.on("reveal", d => {
  if (!specMine(d)) return;
  const seat = spec.seats.indexOf(d.from); if (spec.reveals[seat]) return;
  const a = partyCleanArmy(d.army, d.from); if (!a) return;
  spec.reveals[seat] = a; specReveal();
});
// A revealed army from a seated player's phone, made safe (as onlineCleanArmy, for a phone that isn't fighting).
function partyCleanArmy(a, pid) {
  if (!a || typeof a !== "object" || !Array.isArray(a.soldiers)) return null;
  const p = lobbyPerson(pid), look = netCleanSoldier(p ? p.soldier : {});
  const soldiers = a.soldiers.slice(0, MAX_REINFORCED).map(u => {
    const x = onlNum(u && u.x, -50, W + 50), y = onlNum(u && u.y, -50, IH + 50); if (x == null || y == null) return null;
    const o = {x, y, alive: u.alive !== false, pose: u.pose === 1 ? 1 : 0, seed: onlInt(u.seed, 0, 99999) == null ? 1 : u.seed,
      name: SOLDIER_NAMES.includes(u.name) ? u.name : "A soldier", wading: u.wading === true};
    if (u.namesake === true) Object.assign(o, {namesake: true, name: partyName(pid), weapon: look.weapon, pose: look.pose, hat: look.hat});
    else if (WEAPONS.includes(u.weapon)) o.weapon = u.weapon;
    return o;
  }).filter(Boolean);
  const f = a.fort && typeof a.fort === "object" ? {x: onlNum(a.fort.x, -50, W + 50), y: onlNum(a.fort.y, -50, IH + 50), hp: onlInt(a.fort.hp, 0, 3) || 0} : null;
  return {soldiers, fort: f && f.x != null && f.y != null ? f : null};
}
function specReveal() {
  if (!spec || !spec.over || spec.over.forfeit || spec.revealed || !spec.reveals[0] || !spec.reveals[1]) return;
  spec.revealed = true;
  bigRevealOpen({matchId: spec.matchId, seats: spec.seats.slice(), winner: spec.over.winner, campaign: spec.campaign, terrain: spec.terrain, roasts: spec.roasts,
    armies: spec.reveals, incoming: spec.pages.map(p => p.incoming)});
}
// A spectator who joins mid-match: the host's catch-up (public messages only) rebuilds the view (Review Focus 3).
net.on("catchup", e => {
  const m = e && e.match; if (!m || !Array.isArray(m.seats) || m.seats.includes(lobbyMe())) return;
  const start = lobbyStartMsg(m); if (start.seats.length !== 2) return;
  onlineStart = start; spectatorBegin(start);
  for (const d of Array.isArray(e.log) ? e.log : []) {
    if (!d || typeof d !== "object") continue;
    if (d.t === "shot") specShot(d, true);
    else if (d.t === "result") specResult(d, true);
    else if (d.t === "hidden" && specMine(d)) spec.hidden[spec.seats.indexOf(d.from)] = true;
    else if (d.t === "rps" && specMine(d) && d.outcome && [0, 1].includes(d.outcome.first)) spec.first = d.outcome.first;
  }
  if (spec.n && spec.first == null) spec.first = 0;
  specRender();
});
// The host: someone new says hello while a battle is on -> they watch, caught up on everything public so far.
net.on("hello", p => {
  if (!p || !net.me().isHost) return;
  const seats = onlineOn() && !onl.over ? onl.seats : spec && !spec.over ? spec.seats : null;
  if (!seats || seats.includes(p.pid)) return;
  if (!lob.spectators.includes(p.pid) && !lob.removed.has(p.pid)) lob.spectators.push(p.pid);
  if (!lob.removed.has(p.pid)) net.catchup(p.pid);
});
$("specWheel").onclick = () => { sound("click"); wheelOpen(); };
$("specNext").onclick = () => { lobbyAsk(true); if (spec) { spec.asked = true; specRender(); } };
$("specLeave").onclick = () => { sound("click"); spectatorEnd(); lobbyEnd(null, true); };

// ---------- the Big Reveal and what comes after ----------
// When a battle ends, everyone (both players and the spectators) sees both armies, from the reveals both phones sent.
// Then: "Revenge!" (the loser) or "Again" (the winner) asks the host for the same seats again; "Next challenger" (the
// winner or the host, when someone is queued) puts the first in line in the loser's seat; the loser goes to the back of
// the line (winner stays on). Every one of these goes through the host, who starts the new battle like the lobby does.
let bigRev = null;
function partyOver(matchId, seats, winner) {
  lob.lastMatch = {matchId, seats: seats.slice(), winner};
  if (!net.me().isHost) return;
  setTimeout(lobbySync, 0); // everyone hears the line for the next game
  const p = lob.pendingRematch; lob.pendingRematch = null;
  if (p && p.matchId === matchId) setTimeout(() => lobbyRematch(p.pid, p.want, p.matchId), 0);
}
function bigRevealOpen(b) {
  bigRev = b; $("bigReveal").classList.remove("hidden"); $("bigReveal").scrollTop = 0;
  $("brTitle").textContent = `${partyName(b.seats[b.winner])} wins! Here's where everyone was hiding.`;
  bigRevealButtons(); bigRevealDraw(); setTimeout(() => sound("drum"), 200);
}
function bigRevealButtons() {
  if (!bigRev) return;
  const me = lobbyMe(), seat = bigRev.seats.indexOf(me), won = seat === bigRev.winner, here = p => p === me || net.peers().some(x => x.pid === p);
  const q = lob.queue.filter(p => !bigRev.seats.includes(p) && here(p));
  $("brRevenge").classList.toggle("hidden", seat < 0 || won);
  $("brAgain").classList.toggle("hidden", seat < 0 || !won);
  $("brNext").classList.toggle("hidden", !q.length || !(won || net.me().isHost));
  $("brNext").textContent = q.length ? `Next challenger: ${partyName(q[0])}` : "Next challenger";
  $("brClose").textContent = seat < 0 ? "Back to the lobby" : "Medals";
}
function bigRevealDraw() {
  const b = bigRev, c = partyCanvas($("brCv"));
  withPartyOpts(b.campaign, () => [0, 1].forEach(i => {
    const a = b.armies[i] || {soldiers: [], fort: null};
    partyPage(c, i, b.terrain[i], b.roasts || [], a.fort, a.soldiers, b.incoming[i] || [], partyName(b.seats[i]) + (i === b.winner ? "  ★" : ""));
    c.restore();
  }));
}
function bigRevealHide() { bigRev = null; $("bigReveal").classList.add("hidden"); }
function rematchAsk(want) {
  const h = lobbyHost(); if (!h || !bigRev) return;
  sound("click"); $("brTitle").textContent = want === "next" ? "Calling up the next challenger..." : "Asking for a rematch...";
  if (h === lobbyMe()) lobbyRematch(h, want, bigRev.matchId); else net.send({t: "rematch", want, match: bigRev.matchId}, [h]);
}
net.on("rematch", d => { if (net.me().isHost && typeof d.want === "string") lobbyRematch(d.from, d.want, d.match); });
// The host: one answer per battle, and only from the right person (Revenge from the loser, Again / Next from the winner).
function lobbyRematch(pid, want, matchId) {
  const last = lob.lastMatch;
  if (!net.me().isHost || !lobbyOpen) return;
  if (!last || matchId !== last.matchId) { // asked before this phone finished the battle itself: answered once it has
    if (matchId && matchId === (onlineOn() ? onl.matchId : spec ? spec.matchId : null)) lob.pendingRematch = {pid, want, matchId};
    return;
  }
  if (lob.rematched === last.matchId) return;
  if ((onlineOn() && !onl.over) || (spec && !spec.over)) return;
  const win = last.winner, lose = 1 - win, seats = last.seats.slice(), here = p => p === lobbyMe() || net.peers().some(x => x.pid === p);
  if (want === "revenge" ? pid !== seats[lose] : want === "again" ? pid !== seats[win] : want === "next" ? pid !== seats[win] && pid !== lobbyMe() : true) return;
  if (want === "next") {
    const q = lob.queue.filter(p => !seats.includes(p) && here(p) && !lob.removed.has(p)); if (!q.length) return;
    const loser = seats[lose]; seats[lose] = q[0];
    lob.queue = lob.queue.filter(p => p !== q[0] && p !== loser).concat(loser); // the loser goes to the back of the line
    lob.spectators = lob.spectators.filter(p => p !== q[0] && p !== loser).concat(loser);
  }
  if (!seats.every(here)) return;
  lob.rematched = last.matchId; lob.seats = seats;
  lobbySync(); lobbyBeginMatch();
}
$("brRevenge").onclick = () => rematchAsk("revenge");
$("brAgain").onclick = () => rematchAsk("again");
$("brNext").onclick = () => rematchAsk("next");
$("brClose").onclick = () => {
  sound("click"); const watching = !!bigRev && bigRev.seats.indexOf(lobbyMe()) < 0; bigRevealHide();
  if (watching) { spectatorEnd(); openLobby(); }
};

// ---------- the taunt wheel ----------
// 12 pen-drawn slices. Anyone in the battle can flick it (spectators most of all); the HOST's phone picks where it lands
// and says so (spin {pid, slice}: host-only on the wire), and every phone's wheel lands there after a 2.5 s spin. One
// spin per spinner every 8 s, enforced by the host (the wheel just says when you can go again). Golden (about 1 in 15)
// throws confetti and the crowd roars (or a kazoo salute plays); backfire (about 1 in 20) boos the spinner. Each of the
// nine taunts and the backfire line is a recorded voice (LINES.crowdWheel, keyed by the slice's text) on top of a sound.
const WHEEL_SLICES = [
  {id: "noodle", short: "Wet noodle", text: "Is that a pencil or a wet noodle?", sound: "chicken", kind: "taunt"},
  {id: "chicken", short: "Bawk!", text: "Bawk bawk! Somebody's a chicken!", sound: "chicken", kind: "taunt"},
  {id: "nap", short: "Nap time", text: "Wake up! Nap time is over!", sound: "drum", kind: "taunt"},
  {id: "goldfish", short: "Goldfish", text: "My goldfish aims better than that!", sound: "splash", kind: "taunt"},
  {id: "pfffrt", short: "Pfffrt", text: "Was that your cannon or your lunch?", sound: "fart", kind: "taunt"},
  {id: "wahwah", short: "Wah wah", text: "Wah wah waaah!", sound: "lament", kind: "taunt"},
  {id: "turkey", short: "Gobble", text: "Gobble gobble, you big turkey!", sound: "gobble", kind: "taunt"},
  {id: "crayon", short: "Crayons", text: "Your army looks like crayon scribbles!", sound: "pencil", kind: "taunt"},
  {id: "ping", short: "Grandma", text: "My grandma shoots straighter than that!", sound: "ping", kind: "taunt"},
  {id: "backfire", short: "Backfire", text: "Boo! Who let YOU in the game?", sound: "crowdBoo", kind: "backfire"},
  {id: "goldenCheer", short: "GOLDEN", text: "GOLDEN TAUNT! The crowd goes wild!", sound: "crowdRoar", kind: "golden"},
  {id: "goldenSalute", short: "GOLDEN", text: "GOLDEN TAUNT! A twenty-one kazoo salute!", sound: "kazoo", kind: "golden"},
];
const WHEEL_GOLDEN = [10, 11], WHEEL_BACKFIRE = 9, WHEEL_ODDS = {golden: 1 / 15, backfire: 1 / 20}, WHEEL_SPIN_MS = 2500, TAU = 2 * Math.PI;
let WHEEL_COOLDOWN_MS = 8000;
const wheel = {angle: 0, spinning: null, queue: [], shown: [], picked: [], hostLast: new Map(), asked: -1e12, open: false, sparks: [], seq: 0, hideT: 0, coolT: 0, landT: 0, flick: null};
// Leaving the battle (or a new one starting): nothing spinning or queued may turn up, or be heard, later.
function wheelReset() {
  clearTimeout(wheel.hideT); clearTimeout(wheel.landT); clearInterval(wheel.coolT);
  wheel.spinning = null; wheel.queue = []; wheel.open = false; wheel.flick = null; wheel.sparks = [];
  $("tauntWheel").classList.add("hidden"); $("tauntWheel").classList.remove("passive");
}
// The host's pick: golden slices share about 1 in 15, backfire about 1 in 20, the nine taunts share the rest.
function wheelPick(rand = Math.random) {
  const r = rand(), g = WHEEL_ODDS.golden, b = WHEEL_ODDS.backfire;
  if (r < g) return WHEEL_GOLDEN[r < g / 2 ? 0 : 1];
  if (r < g + b) return WHEEL_BACKFIRE;
  return Math.min(8, Math.floor((r - g - b) / (1 - g - b) * 9));
}
const wheelSliceAt = () => Math.floor(((-wheel.angle % TAU + TAU) % TAU) / (TAU / 12)) % 12; // the slice under the pointer
function wheelOpen() { wheel.open = true; $("tauntWheel").classList.remove("hidden", "passive"); wheelCool(); wheelDraw(); }
function wheelClose() { wheel.open = false; $("tauntWheel").classList.add(wheel.spinning ? "passive" : "hidden"); }
function wheelCool() { // true while this phone's last spin is still cooling down
  const left = Math.ceil((wheel.asked + WHEEL_COOLDOWN_MS - performance.now()) / 1000);
  $("twCool").textContent = left > 0 ? `Ready again in ${left} s` : "Flick or tap the wheel to spin it!";
  return left > 0;
}
function wheelAsk() {
  if (wheelCool() || wheel.spinning) return;
  const h = lobbyHost(); if (!h) return;
  wheel.asked = performance.now(); sound("click"); wheelCool();
  if (h === lobbyMe()) hostSpin(h); else net.send({t: "spinreq"}, [h]);
  clearInterval(wheel.coolT); wheel.coolT = setInterval(() => { if (!wheelCool()) clearInterval(wheel.coolT); }, 500);
}
function hostSpin(pid) {
  if (!net.me().isHost || (pid !== lobbyMe() && !net.peers().some(p => p.pid === pid))) return;
  const now = performance.now(), last = wheel.hostLast.get(pid);
  if (last != null && now - last < WHEEL_COOLDOWN_MS) return; // one spin per spinner every 8 s
  wheel.hostLast.set(pid, now);
  const spin = {t: "spin", pid, slice: wheelPick(), id: ++wheel.seq};
  wheel.picked.push({pid, slice: spin.slice});
  net.send(spin, "all"); wheelPlay(spin);
}
net.on("spinreq", d => { if (net.me().isHost) hostSpin(d.from); });
net.on("spin", d => { // net hands over the host's spins only
  if (onlInt(d.slice, 0, WHEEL_SLICES.length - 1) == null || typeof d.pid !== "string" || !NET_PID.test(d.pid)) return;
  wheelPlay({pid: d.pid, slice: d.slice});
});
function wheelPlay(s) {
  if (wheel.spinning) { if (wheel.queue.length < 4) wheel.queue.push(s); return; }
  const el = $("tauntWheel"); el.classList.remove("hidden"); el.classList.toggle("passive", !wheel.open); clearTimeout(wheel.hideT);
  const from = wheel.angle, target = -(s.slice + .5) * TAU / 12, end = from + 4 * TAU + ((target - from) % TAU + TAU) % TAU, t0 = performance.now();
  wheel.spinning = {...s, end};
  $("twSay").textContent = `${partyName(s.pid)} spins the taunt wheel...`; sound("wheelClick"); srSay($("twSr"), "");
  const loop = () => { if (!wheel.spinning || wheel.spinning.end !== end) return;
    const k = Math.min(1, (performance.now() - t0) / WHEEL_SPIN_MS); wheel.angle = from + (end - from) * (1 - Math.pow(1 - k, 3)); wheelDraw();
    if (k < 1) requestAnimationFrame(loop); };
  requestAnimationFrame(loop);
  clearTimeout(wheel.landT); wheel.landT = setTimeout(wheelLand, WHEEL_SPIN_MS); // lands on time even where animation frames are held back
}
function wheelLand() {
  const s = wheel.spinning; if (!s) return;
  wheel.spinning = null; wheel.angle = (s.end % TAU + TAU) % TAU;
  const sl = WHEEL_SLICES[s.slice], who = partyName(s.pid);
  wheel.shown.push({pid: s.pid, slice: s.slice});
  $("twSay").textContent = sl.kind === "backfire" ? `${who} spun BACKFIRE! ${sl.text}` : `${who}: "${sl.text}"`;
  srSay($("twSr"), $("twSay").textContent); // VoiceOver hears where it landed (once: the live region is written only when it changes)
  sound(sl.sound);
  if (sl.kind !== "golden") speak(sl.text, sl.kind === "backfire" ? 900 : 450, "event"); // the crowd heckles (the golden slices are all roar and confetti)
  if (sl.kind === "golden") { burst(wheel.sparks, "confetti", 150, 150, "#e3b341"); burst(wheel.sparks, "confetti", 110, 170, "#e3b341"); burst(wheel.sparks, "confetti", 190, 170, "#e3b341");
    const loop = () => { wheelDraw(); if (wheel.sparks.length) requestAnimationFrame(loop); }; requestAnimationFrame(loop); }
  wheelDraw(); wheelCool();
  wheel.hideT = setTimeout(() => { if (wheel.queue.length) return wheelPlay(wheel.queue.shift()); if (!wheel.open) $("tauntWheel").classList.add("hidden"); }, 2600);
}
function wheelDraw() {
  const cv = $("twCv"), S = 300, d = Math.min(2, window.devicePixelRatio || 1);
  if (cv.width !== S * d) { cv.width = S * d; cv.height = S * d; }
  const c = cv.getContext("2d"); c.setTransform(d, 0, 0, d, 0, 0); c.clearRect(0, 0, S, S);
  const cx = 150, cy = 158, R = 130, w = TAU / 12, r = rand(41);
  c.save(); c.translate(cx, cy); c.rotate(wheel.angle); c.lineJoin = c.lineCap = "round";
  WHEEL_SLICES.forEach((sl, i) => {
    const a0 = -Math.PI / 2 + i * w;
    c.beginPath(); c.moveTo(0, 0); c.arc(0, 0, R, a0, a0 + w); c.closePath();
    c.fillStyle = sl.kind === "golden" ? "#f3d27a" : sl.kind === "backfire" ? "#f2b8b2" : i % 2 ? "#fbf8ef" : "#e3ebf7"; c.fill();
    c.strokeStyle = "#1b1b1b"; c.lineWidth = 1.6 + r() * .8; // a pen line, a little uneven
    c.beginPath(); c.moveTo(0, 0); c.lineTo(Math.cos(a0) * (R + r() * 2 - 1), Math.sin(a0) * (R + r() * 2 - 1)); c.stroke();
    c.save(); c.rotate(a0 + w / 2 + Math.PI / 2); c.fillStyle = sl.kind === "backfire" ? RED : sl.kind === "golden" ? "#8a6a1b" : "#1b1b1b";
    c.font = '700 15px "Patrick Hand"'; c.textAlign = "center"; c.fillText(sl.short, 0, -R + 24); c.restore();
  });
  c.strokeStyle = "#1b1b1b"; c.lineWidth = 2.6; c.beginPath(); c.arc(0, 0, R, 0, TAU); c.stroke();
  c.fillStyle = "#1b1b1b"; c.beginPath(); c.arc(0, 0, 12, 0, TAU); c.fill();
  c.restore();
  c.beginPath(); c.moveTo(cx - 13, 6); c.lineTo(cx + 13, 6); c.lineTo(cx, 34); c.closePath(); c.fillStyle = RED; c.fill(); c.strokeStyle = "#1b1b1b"; c.lineWidth = 2; c.stroke();
  drawSparks(c, wheel.sparks);
}
$("twCv").addEventListener("pointerdown", e => { wheel.flick = {x: e.clientX, y: e.clientY}; });
$("twCv").addEventListener("pointerup", () => { if (!wheel.flick) return; wheel.flick = null; wheelAsk(); });
$("twClose").onclick = () => { sound("click"); wheelClose(); };
$("twSpin").onclick = () => wheelAsk(); // the same spin request as a flick, for VoiceOver, Switch Control and keyboards
$("wheelBtn").onclick = () => { sound("click"); wheelOpen(); };

// test hook for automated play-testing
window.paperWar = {get state() { return {phase, cur, players, opts, pending, lastResult, replay}; }, hitTest, mirror, W, H, cpuAim, playReplay, awards};

// The made-up battle the trial draws. No real match goes anywhere near it. Every picture depends only on the campaign and the time.
const TV_LOOP = 4000, TV_LANDS = 600, TV_TALKS = 900;
const TV_SCENES = {regular: "river", drumstick: "harvest", mistletoe: "blizzard"};
let tvCanvas = null, tvBattle = null;

function tvMakeScene(campaign) {
  if (!Object.prototype.hasOwnProperty.call(TV_SCENES, campaign)) throw Error(`no trial scene for: ${campaign}`);
  const map = TV_SCENES[campaign]; H = IH;
  tvBattle = seeded(mulberry32(1), () => withPartyOpts(campaign, () => {
    opts.map = map; tvNow = TV_LANDS;
    const land = generateMap(map), terrain = [land, mirrorMap(land)];
    const pages = [0, 1].map(i => {
      const soldiers = [];
      for (let tries = 0; soldiers.length < 5 && tries < 5000; tries++) {
        const p = {x: between(48, W - 40), y: between(60, IH - 90)};
        if (clearOfTerrain(terrain[i], p, false) && Math.hypot(p.x - W / 2, p.y - 400) > 80 && soldiers.every(o => Math.hypot(o.x - p.x, o.y - p.y) > 74))
          soldiers.push({...p, alive: false, pose: soldiers.length % 2, seed: 1 + Math.floor(Math.random() * 9999), name: SOLDIER_NAMES[i * 5 + soldiers.length]});
      }
      const blots = Array.from({length: 20}, () => ({x: between(20, W - 20), y: between(30, IH - 20), path: null}));
      const target = soldiers[0], from = i ? 0 : W; // the shot comes in from the other page
      const path = Array.from({length: 25}, (_, k) => [from + (target.x - from) * k / 24, target.y + 18 + Math.sin(k / 24 * Math.PI) * -60]);
      const sparks = []; burst(sparks, "blood", target.x, target.y + 18, INK[i]); if (campaign === "mistletoe") burst(sparks, "confetti", target.x, target.y, INK[i]);
      return {soldiers, blots, fort: {x: W / 2, y: 400, hp: 3 - i}, target, path, sparks};
    });
    return {campaign, map, terrain, pages, names: ["Sgt. Soggy Pancake", "Pvt. Crispy Waffle"]};
  }));
}

function tvDrawScene(c, ms) {
  if (!tvBattle) throw Error("tvScene has not been called");
  tvNow = ms;
  const {width, height} = c.canvas, SW = W * 2 + SPEC_GAP, SH = IH + SPEC_TOP + 6, k = Math.min(width / SW, height / SH);
  const at = ms % TV_LOOP, aimed = Math.floor(ms / TV_LOOP) % 2 ? 0 : 1; // the two sides take turns
  c.setTransform(1, 0, 0, 1, 0, 0); c.fillStyle = "#1b1b1b"; c.fillRect(0, 0, width, height);
  c.setTransform(k, 0, 0, k, (width - SW * k) / 2, (height - SH * k) / 2);
  withPartyOpts(tvBattle.campaign, () => [0, 1].forEach(i => {
    opts.map = tvBattle.map;
    const p = tvBattle.pages[i], [tx, ty] = p.path[p.path.length - 1];
    partyPage(c, i, tvBattle.terrain[i], [], p.fort, p.soldiers, p.blots, tvBattle.names[i]);
    if (tvBattle.campaign !== "regular") for (let w = 0; w < 2; w++) { // drawTurkey draws a reindeer in Mistletoe
      const dir = (i + w) % 2 ? 1 : -1, x = (ms * .024 + w * 190) % (W + 60) - 30; drawTurkey(c, dir === 1 ? x : W - x, 120 + w * 190, dir, ms); }
    if (tvBattle.map === "blizzard") drawSnow(c, 7 + i, ms, IH);
    if (i === aimed) {
      const seen = p.path.slice(0, Math.max(2, Math.ceil(p.path.length * Math.min(1, at / TV_LANDS))));
      strokePath(c, seen, INK[1 - i], .85);
      if (at >= TV_LANDS) {
        blot(c, tx, ty, INK[1 - i], 77);
        c.save(); c.strokeStyle = RED; c.setLineDash([4, 4]); c.lineWidth = 2; c.beginPath(); c.arc(tx, ty, 16, 0, 7); c.stroke(); c.restore();
        tvNow = at; drawSparks(c, p.sparks.slice()); tvNow = ms; // a copy: drawSparks throws away the ones that have faded
      }
      if (at >= TV_TALKS) bubble(c, "Tell my mom... I was coloring inside the lines!", p.target.x, p.target.y, INK[i]);
    }
    c.restore();
  }));
}

tvRoot.tvLoad = (width, height) => { tvCanvas = new TvCanvas(width, height, (text, font) => tvRoot.nativeMeasure(text, font)); };
tvRoot.tvScene = campaign => tvMakeScene(campaign);
tvRoot.tvFrame = ms => { if (!tvCanvas) throw Error("tvLoad has not been called"); tvDrawScene(tvCanvas.getContext("2d"), ms); return tvCanvas.take(); };
tvRoot.tvDraw = tvDrawScene; // for the tests: the same scene straight onto a real canvas

})(globalThis);
