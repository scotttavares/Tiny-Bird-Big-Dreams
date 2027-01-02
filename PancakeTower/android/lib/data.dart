/// The game's fixed content: friends to feed, things to buy, ways to play.
library;

class Customer {
  const Customer({
    required this.id,
    required this.emoji,
    required this.name,
    required this.title,
    required this.target,
    required this.bonus,
    required this.story,
    required this.beats,
    required this.sprite,
  });

  final String id, emoji, name, title, story, sprite;
  final int target, bonus;
  final List<String> beats;
}

const customers = <Customer>[
  Customer(
    id: 'ch1', emoji: '🐰', name: 'Bunny', sprite: 'cust_bunny',
    title: '1. The Morning Garden Hop', target: 5, bonus: 3,
    story: 'Mochi Bunny hopped through morning clover and heard your griddle sizzle!',
    beats: [
      '🌱 "Good morning! My paws are chilly—got anything warm?"',
      '🍓 "Ooh, the strawberries smell like the sunny patch!"',
      '🎉 "Best breakfast ever! I’ll tell Bear about your kitchen!"',
    ],
  ),
  Customer(
    id: 'ch2', emoji: '🐻', name: 'Bear', sprite: 'cust_bear',
    title: '2. The Honey Tree Trail', target: 9, bonus: 5,
    story: 'Maple Bear followed a ribbon of sweet golden syrup straight from Honey Woods.',
    beats: [
      '🍯 "My tummy rumbled so loud it woke the squirrels!"',
      '✨ "Make it nice and wobbly—just like a honey jar!"',
      '🎉 "Yum! Pip Chick is flying over next—get ready!"',
    ],
  ),
  Customer(
    id: 'ch3', emoji: '🐤', name: 'Chick', sprite: 'cust_chick',
    title: '3. The Sunrise Rooftop Picnic', target: 14, bonus: 7,
    story: 'Pip Chick invited the whole chirpy flock for fluffy sky-high pancake bites.',
    beats: [
      '🌤️ "Chirp chirp! We need enough pancakes for every tiny beak!"',
      '🥞 "Higher, higher! We can see the bakery roof from up here!"',
      '🎉 "You saved our picnic! Butter Kitty heard the cheers!"',
    ],
  ),
  Customer(
    id: 'ch4', emoji: '🐱', name: 'Kitty', sprite: 'cust_kitty',
    title: '4. The Cozy Window Cafe', target: 20, bonus: 10,
    story: 'Butter Kitty just opened a cozy window cafe and wants a showstopper stack!',
    beats: [
      '☕ "Meow! My first morning rush—let’s dazzle the street!"',
      '💛 "Whoa, steady those paws! Everyone is watching!"',
      '🎉 "Purr-fect! Wait—is that a hungry baby dragon?!"',
    ],
  ),
  // The dragon and the unicorn have no painted portrait yet; a friend stands in.
  Customer(
    id: 'ch5', emoji: '🐉', name: 'Dragon', sprite: 'cust_bunny',
    title: '5. The Toasty Ember Feast', target: 27, bonus: 14,
    story: 'A tiny dragon sneezes golden sparkles and dreams of extra-toasty stacks.',
    beats: [
      '🔥 "Rawr! Just a gentle puff of warmth for extra fluff!"',
      '⭐ "So close to a castle-sized stack—don’t tip!"',
      '🎉 "Legendary feast! Time for the Starlight Party!"',
    ],
  ),
  Customer(
    id: 'ch6', emoji: '🦄', name: 'Uni', sprite: 'cust_kitty',
    title: '6. The Cloud Kingdom Party', target: 35, bonus: 20,
    story: 'Starlight Uni invited the whole sky kingdom for the grand royal breakfast.',
    beats: [
      '🌈 "Welcome, Master Chef! Stack right up into the clouds!"',
      '💫 "The stars are dancing around your golden tower!"',
      '👑 "You completed the Great Breakfast Journey! Royal Chef!"',
    ],
  ),
];

/// Who is at the counter for order number [index]. After the six story
/// friends come endless royal orders, ten pancakes taller each time.
Customer customerAt(int index) {
  if (index < customers.length) return customers[index];
  final extra = index - customers.length + 1;
  return Customer(
    id: '', emoji: '👑', name: 'Royal', sprite: 'cust_bunny',
    title: 'Royal Order', target: 35 + extra * 10, bonus: 60,
    story: '', beats: const [],
  );
}

enum GameMode { story, rush, precision, zen }

class ModeInfo {
  const ModeInfo(this.mode, this.icon, this.name, this.desc);
  final GameMode mode;
  final String icon, name, desc;
}

const modes = <ModeInfo>[
  ModeInfo(GameMode.story, '📖', 'Story Mode', 'Serve all 6 animal tales!'),
  ModeInfo(GameMode.rush, '⚡', 'Rush 45s', 'Fast timer, big bonus!'),
  ModeInfo(GameMode.precision, '🎯', 'Precision', 'Tight wobble, 2x combos!'),
  ModeInfo(GameMode.zen, '☁️', 'Zen Freeplay', 'No falls, cozy stacking!'),
];

class Flavor {
  const Flavor(this.id, this.name, this.cost, this.sprite);
  final String id, name, sprite;
  final int cost;
}

const flavors = <Flavor>[
  Flavor('classic', 'Buttermilk', 0, 'pancake'),
  Flavor('strawberry', 'Strawberry', 25, 'pancake_strawberry'),
  Flavor('matcha', 'Matcha', 45, 'pancake_matcha'),
  Flavor('blueberry', 'Blueberry', 70, 'pancake_blueberry'),
  Flavor('unicorn', 'Golden', 110, 'pancake_unicorn'),
];

class ShopItem {
  const ShopItem(this.id, this.emoji, this.name, this.desc, this.cost);
  final String id, emoji, name, desc;
  final int cost;
}

const decorItems = <ShopItem>[
  ShopItem('balloons', '🎈', 'Balloons', 'Pastel balloons', 40),
  ShopItem('lights', '💡', 'Fairy Lights', 'Cozy glowing cord', 65),
  ShopItem('bunting', '🎏', 'Party Flags', 'Rainbow bunting', 90),
  ShopItem('sparkles', '✨', 'Star Shimmer', 'Floating star dust', 130),
];

const powerUps = <ShopItem>[
  ShopItem('honey', '🍯', 'Honey Glue', 'Steadies wobble!', 20),
  ShopItem('cushion', '🛡️', 'Soft Cushion', 'Saves 1 miss!', 35),
  ShopItem('magnet', '⭐', '2x Star Boost', 'Double stars run!', 50),
];

class Rival {
  const Rival(this.name, this.score, this.avatar);
  final String name, avatar;
  final int score;
}

/// The story friends' own best stacks, to beat on the trophy board.
const rivals = <Rival>[
  Rival('StarlightUni', 34, '🦄'),
  Rival('TinyDragon', 26, '🐉'),
  Rival('ButterCat', 19, '🐱'),
  Rival('PipChick', 14, '🐤'),
  Rival('MapleBear', 9, '🐻'),
  Rival('MochiBunny', 6, '🐰'),
];

const spriteNames = <String>[
  'bg_kitchen.jpg', 'splash_art.jpg', 'crown.png', 'plate.png', 'spatula.png',
  'pancake.png', 'pancake_strawberry.png', 'pancake_matcha.png',
  'pancake_blueberry.png', 'pancake_unicorn.png',
  'cust_bunny.png', 'cust_bear.png', 'cust_chick.png', 'cust_kitty.png',
];
