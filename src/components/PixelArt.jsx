import React, { useMemo } from 'react';

// Unified 16-bit Pixel Palette matching the Paper-vs-Obsidian Diptych
export const PIXEL_PALETTE = {
  W: '#ffffff', // wig bright / jabot / parchment / feather tip
  w: '#d6d3cb', // wig curl shading / parchment edge
  g: '#57534a', // warm graphite outline
  S: '#fde0b6', // warm skin
  s: '#e2b27c', // skin shadow
  p: '#f497a3', // rosy old-man cheek
  K: '#1e242d', // judge robe charcoal-navy
  E: '#0b0e12', // eyes / shoes / ink
  R: '#364152', // robe highlight fold (pops on dark side)
  G: '#e5a93c', // court brass trim / gavel band / balance scale
  Y: '#fde047', // bright gold spark
  B: '#7a4016', // walnut gavel / desk dark
  b: '#b86c29', // walnut light / quill shaft
  L: '#38bdf8', // oscilloscope cyan glass lens / glint
  l: '#0284c7', // deep cyan glass rim
  C: '#34d399', // verified emerald phosphor / wax seal
  c: '#059669', // dark emerald seal shadow
  A: '#fb7185', // crimson bug alert / red seal / exclamation
  Q: '#f8fafc', // quill feather bright
};

// Reusable 20x22 Pixel Judge Head Poses (strictly 20 chars per row)
const HEAD_NEUTRAL = [
  '.....gggggggg.......',
  '....gWWWWWWWWg......',
  '...gWWwWWWWwWWg.....',
  '..gWWwWWWWWwWWwg....',
  '..gWwWSSSSSSWwWg....',
  '..gWwSWWSSWWwWWg....',
  '..gWwgELKKELEwWg....',
  '..gWwSpSSSSpSwWg....',
  '..gWwwWWWWWWwwWg....',
  '...gwwWWWWWWwwg.....',
];

const HEAD_BLINK = [
  '.....gggggggg.......',
  '....gWWWWWWWWg......',
  '...gWWwWWWWwWWg.....',
  '..gWWwWWWWWwWWwg....',
  '..gWwWSSSSSSWwWg....',
  '..gWwSWWSSWWwWWg....',
  '..gWwgKKsSKKswWg....',
  '..gWwSpSSSSpSwWg....',
  '..gWwwWWWWWWwwWg....',
  '...gwwWWWWWWwwg.....',
];

const HEAD_THINK = [
  '.....gggggggg.......',
  '....gWWWWWWWWg......',
  '...gWWwWWWWwWWg.....',
  '..gWWwWWWWWwWWwg....',
  '..gWwWSSSSSSWwWg....',
  '..gWwWWSssWWwWWg....',
  '..gWwgLEKKLEgwWg....',
  '..gWwSpSSSSpSwWg....',
  '..gWwwWWWWWWwwWg....',
  '...gwwWWWWWWwwg.....',
];

const HEAD_EUREKA = [
  '.....gggggggg....A..',
  '....gWWWWWWWWg...A..',
  '...gWWwWWWWwWWg..A..',
  '..gWWwWWWWWwWWwg....',
  '..gWwWSSSSSSWwWg.Y..',
  '..gWwWWSSSSWWwWg....',
  '..gWwgELKKELEwWg....',
  '..gWwSpSSSSpSwWg....',
  '..gWwwWWWWWWwwWg....',
  '...gwwWWWWWWwwg.....',
];

const HEAD_HAPPY = [
  '.....gggggggg.......',
  '....gWWWWWWWWg......',
  '...gWWwWWWWwWWg.....',
  '..gWWwWWWWWwWWwg....',
  '..gWwWSSSSSSWwWg....',
  '..gWwSWWSSWWwWWg....',
  '..gWwgKKsSKKswWg....',
  '..gWwSpSSSSpSwWg....',
  '..gWwwWWWWWWwwWg....',
  '...gwwWWWWWWwwg.....',
];

// Reusable 20x12 Pixel Judge Body Poses (strictly 20 chars per row)
const BODY_IDLE = [
  '....RRRWWWWRRR......',
  '...RKKKWWWWKKKR.....',
  '..RKKRKWWWWKRKKR....',
  '..RKKRKRGGKRKKKR.bB.',
  '..KSSKKRKKKRKSSKBbB.',
  '...RKKRRKKRRKKR..b..',
  '...RKKRRRRRRKKR..b..',
  '...RKKKKKKKKKKR.....',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE..EEE.......',
  '....GGGG..GGGG......',
];

const BODY_WALK_1 = [
  '....RRRWWWWRRR......',
  '...RKKKWWWWKKKR.....',
  '..RKKRKWWWWKRKKR.bB.',
  '..RKKRKRGGKRKSSKBbB.',
  '..KSSKKRKKKRKKR..b..',
  '...RKKRRKKRRKKR.....',
  '...RKKRRRRRRKKR.....',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE....EEE.....',
  '....GGGG....GGGG....',
  '....................',
];

const BODY_WALK_2 = [
  '....RRRWWWWRRR......',
  '...RKKKWWWWKKKR.....',
  '..RKKRKWWWWKRKKR....',
  '..RKKRKRGGKRKKKR....',
  '..KSSKKRKKKRKSSK.bB.',
  '...RKKRRKKRRKKR.BbB.',
  '...RKKRRRRRRKKR..b..',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '......EEE.EEE.......',
  '.....GGGG.GGGG......',
  '....................',
];

const BODY_THINK_1 = [
  '....RRRWWWWRRR......',
  '...RKKKWWSSKKKR.....',
  '..RKKRKWWSSKRKKR....',
  '..RKKRKRGGKRKKKR....',
  '..KSSKKRKKKRKKR.....',
  '...RKKRRKKRRKKR.....',
  '...RKKRRRRRRKKR.....',
  '...RKKKKKKKKKKR.....',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE..EEE.......',
  '....GGGG..GGGG......',
];

const BODY_THINK_2 = [
  '....RRRWWWWRRR......',
  '...RKKKWWwSKKKR.....',
  '..RKKRKWWSSKRKKR....',
  '..RKKRKRGGKRKKKR....',
  '..KSSKKRKKKRKKR.....',
  '...RKKRRKKRRKKR.....',
  '...RKKRRRRRRKKR.....',
  '...RKKKKKKKKKKR.....',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE..EEE.......',
  '....GGGG..GGGG......',
];

// Act 2: Holding a crisp 16-bit Pixel Magnifying Glass!
const BODY_INSPECT_1 = [
  '....RRRWWWWRRR..lll.',
  '...RKKKWWWWKKKRlLLWl',
  '..RKKRKWWWWKRKKlLLLl',
  '..RKKRKRGGKRKSS.lll.',
  '..KSSKKRKKKRKKR.b...',
  '...RKKRRKKRRKKR.b...',
  '...RKKRRRRRRKKR.....',
  '...RKKKKKKKKKKR.....',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE..EEE.......',
  '....GGGG..GGGG......',
];

const BODY_INSPECT_2 = [
  '....RRRWWWWRRR...lll',
  '...RKKKWWWWKKKR.lWLL',
  '..RKKRKWWWWKRKK.lLLL',
  '..RKKRKRGGKRKSS..lll',
  '..KSSKKRKKKRKKR..b..',
  '...RKKRRKKRRKKR..b..',
  '...RKKRRRRRRKKR.....',
  '...RKKKKKKKKKKR.....',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE..EEE.......',
  '....GGGG..GGGG......',
];

// Act 3: Raising and slamming the Court Gavel!
const BODY_GAVEL_UP = [
  '....RRRWWWWRRR..BbB.',
  '...RKKKWWWWKKKR.bBb.',
  '..RKKRKWWWWKRKKR.b..',
  '..RKKRKRGGKRKSSK.b..',
  '..KSSKKRKKKRKKR.....',
  '...RKKRRKKRRKKR.....',
  '...RKKRRRRRRKKR.....',
  '...RKKKKKKKKKKR.....',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE..EEE.......',
  '....GGGG..GGGG......',
];

const BODY_GAVEL_DOWN = [
  '....RRRWWWWRRR......',
  '...RKKKWWWWKKKR.....',
  '..RKKRKWWWWKRKKR.Y..',
  '..RKKRKRGGKRKKKRY.Y.',
  '..KSSKKRKKKRKSSK.b..',
  '...RKKRRKKRRKKR.BbB.',
  '...RKKRRRRRRKKR.bBb.',
  '...RKKKKKKKKKKR.GGG.',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE..EEE.......',
  '....GGGG..GGGG......',
];

// Act 4: Holding a 16-bit Feather Quill Pen revising the Spec scroll!
const BODY_WRITE_1 = [
  '....RRRWWWWRRR...QQ.',
  '...RKKKWWWWKKKR..QQQ',
  '..RKKRKWWWWKRKKR.bQ.',
  '..RKKRKRGGKRKSSK.b..',
  '..KSSKKRKKKRKKR.E.C.',
  '...RKKRRKKRRKKRWWWW.',
  '...RKKRRRRRRKKRWwwW.',
  '...RKKKKKKKKKKRWWWW.',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE..EEE.......',
  '....GGGG..GGGG......',
];

const BODY_WRITE_2 = [
  '....RRRWWWWRRR..QQ..',
  '...RKKKWWWWKKKR.QQQ.',
  '..RKKRKWWWWKRKKR.bQ.',
  '..RKKRKRGGKRKSSK..b.',
  '..KSSKKRKKKRKKR.C.E.',
  '...RKKRRKKRRKKRWWWW.',
  '...RKKRRRRRRKKRWCCW.',
  '...RKKKKKKKKKKRWWWW.',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE..EEE.......',
  '....GGGG..GGGG......',
];

// Act 5: Slamming the Emerald Kernel-Verified Wax Seal Stamp!
const BODY_STAMP_UP = [
  '....RRRWWWWRRR..CCC.',
  '...RKKKWWWWKKKR.CcC.',
  '..RKKRKWWWWKRKKR.b..',
  '..RKKRKRGGKRKSSK.b..',
  '..KSSKKRKKKRKKR.....',
  '...RKKRRKKRRKKR.....',
  '...RKKRRRRRRKKR.....',
  '...RKKKKKKKKKKR.....',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE..EEE.......',
  '....GGGG..GGGG......',
];

const BODY_STAMP_DOWN = [
  '....RRRWWWWRRR......',
  '...RKKKWWWWKKKR..C..',
  '..RKKRKWWWWKRKKRC.C.',
  '..RKKRKRGGKRKKKR.Y..',
  '..KSSKKRKKKRKSSK.b..',
  '...RKKRRKKRRKKR.CCC.',
  '...RKKRRRRRRKKR.cCc.',
  '...RKKKKKKKKKKR.CCC.',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE..EEE.......',
  '....GGGG..GGGG......',
];

// Act 1: Holding open archival dossier & flipping pages beside the highlighted Spec!
const BODY_FLIP_1 = [
  '....RRRWWWWRRR......',
  '...RKKKWWWWKKKR.....',
  '..RKKRKWWWWKRKKR....',
  '..KSSKKRGGKRKSSK....',
  '..BWWWWWWwWWWWWB....', // open book with page lifting on right
  '..BWKKWwwWwwWKKB....',
  '..BWWWWwWWwWWWWB....',
  '...BBBBgBBgBBBB.....',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE..EEE.......',
  '....GGGG..GGGG......',
];

const BODY_FLIP_2 = [
  '....RRRWWWWRRR......',
  '...RKKKWWWWKKKR.....',
  '..RKKRKWWWWKRKKR....',
  '..KSSKKRWWKRKSSK....', // page mid-turn arching over center!
  '..BWWWWWwWWwWWWB....',
  '..BWKKWWwWKKWwwB....',
  '..BWWWWWWwWWWWWB....',
  '...BBBBgBBgBBBB.....',
  '...RKKKKKKKKKKR.....',
  '....RKKKKKKKKR......',
  '.....EEE..EEE.......',
  '....GGGG..GGGG......',
];

export const JUDGE_FRAMES = {
  idle: [...HEAD_NEUTRAL, ...BODY_IDLE],
  blink: [...HEAD_BLINK, ...BODY_IDLE],
  walk1: [...HEAD_NEUTRAL, ...BODY_WALK_1],
  walk2: [...HEAD_NEUTRAL, ...BODY_WALK_2],
  think1: [...HEAD_THINK, ...BODY_THINK_1],
  think2: [...HEAD_THINK, ...BODY_THINK_2],
  flip1: [...HEAD_THINK, ...BODY_FLIP_1],
  flip2: [...HEAD_NEUTRAL, ...BODY_FLIP_2],
  inspect1: [...HEAD_THINK, ...BODY_INSPECT_1],
  inspect2: [...HEAD_EUREKA, ...BODY_INSPECT_2],
  gavelUp: [...HEAD_NEUTRAL, ...BODY_GAVEL_UP],
  gavelDown: [...HEAD_EUREKA, ...BODY_GAVEL_DOWN],
  write1: [...HEAD_THINK, ...BODY_WRITE_1],
  write2: [...HEAD_HAPPY, ...BODY_WRITE_2],
  stampUp: [...HEAD_NEUTRAL, ...BODY_STAMP_UP],
  stampDown: [...HEAD_HAPPY, ...BODY_STAMP_DOWN],
};

// Left Landmark: Spec Scroll Lectern (normal vs active revision glow)
export const SPEC_DESK_NORMAL = [
  '..WWWWWWWW..',
  '.WwwwwwwwwW.',
  '.WKKKWWKKKW.',
  '.WwwwwwwwwW.',
  '.WGGGGGGWWW.',
  '.WwwwwwwwwW.',
  '..WWWWWWWW..',
  '.BBBBBBBBBB.',
  '.BbbbbbbbbB.',
  '..BB....BB..',
  '..BB....BB..',
  '............',
];

export const SPEC_DESK_REVISING = [
  '..WWWWWWWW.Y',
  '.WwwwwwwwwW.',
  '.WCCCWWCCCW.',
  '.WwwwwwwwwW.',
  '.WGGGGCCWWW.',
  '.WwwwwwwwwW.',
  '..WWWWWWWW..',
  '.BBBBBBBBBB.',
  '.BbbbbbbbbB.',
  '..BB....BB..',
  '..BB....BB..',
  '............',
];

// Right Landmark: Lean 4 Phosphor Balance Scale (level, tipLeft, tipRight, certified)
export const LEAN_SCALE_LEVEL = [
  '.....GG.....',
  '..GGGGGGGG..',
  '.G...GG...G.',
  'LLL..GG..LLL',
  '.L...GG...L.',
  '.....GG.....',
  '....GGGG....',
  '.RRRRRRRRRR.',
  '.RCCCCCCCCR.',
  '..RR....RR..',
  '..RR....RR..',
  '............',
];

export const LEAN_SCALE_TILT = [
  '.....GG.....',
  '.GGGG.......',
  '.G...GGGGGG.',
  'AAA..GG...G.',
  '.A...GG..LLL',
  '.....GG...L.',
  '....GGGG....',
  '.RRRRRRRRRR.',
  '.RLLLLLLLLR.',
  '..RR....RR..',
  '..RR....RR..',
  '............',
];

// Tiny 10x10 matching pixel icons for cross-pane status banners & badges
export const PIXEL_ICONS = {
  scroll: [
    '.WWWWWWWW.',
    'WwwwwwwwwW',
    'WKKKWWKKKW',
    'WwwwwwwwwW',
    'WLLLLLLWWW',
    'WwwwwwwwwW',
    '.WWWWWWWW.',
    '..GGGGGG..',
    '..........',
    '..........',
  ],
  magnifier: [
    '..llll....',
    '.lLLWll...',
    '.lLLLLl...',
    '.lLLLLl...',
    '..llllb...',
    '......bb..',
    '.......bb.',
    '........b.',
    '..........',
    '..........',
  ],
  gavel: [
    '....BbB...',
    '...bBBBb..',
    '....BbB...',
    '.....b....',
    '.....b....',
    '....bb....',
    '..GGGGGG..',
    '.BBBBBBBB.',
    '..........',
    '..........',
  ],
  quill: [
    '......QQQ.',
    '.....QQQQ.',
    '....QQbQ..',
    '...QQb....',
    '..WWb.....',
    '.Wwb..CC..',
    '..E.CCCC..',
    '..........',
    '..........',
    '..........',
  ],
  seal: [
    '...CCCC...',
    '.CCcCCcCC.',
    '.CcWCCWcC.',
    '.CCcWWcCC.',
    '.CcCCCCcC.',
    '..CCCCCC..',
    '...C..C...',
    '..CC..CC..',
    '..........',
    '..........',
  ],
  alert: [
    '....AA....',
    '...AAAA...',
    '...AAAA...',
    '....AA....',
    '....AA....',
    '..........',
    '....YY....',
    '....YY....',
    '..........',
    '..........',
  ],
};

// Large 18x18 16-bit Pixel Magnifying Glass (for roaming over Spec text in Act 2!)
export const LARGE_MAGNIFIER = [
  '....gggggg........',
  '..ggllllllgg......',
  '.glLLWWWWLLlg.....',
  '.glLWWLLLLLlg.....',
  'glLWLLLLLLLLlg....',
  'glLLLLLLLLLLlg....',
  'glLLLLLLLLLLlg....',
  'glLLLLLLLLLLlg....',
  '.glLLLLLLLLlg.....',
  '.glLLLLLLLLlg.....',
  '..ggllllllggB.....',
  '....gggggg.BBb....',
  '...........bBBb...',
  '............bBBb..',
  '.............bBBb.',
  '..............bBB.',
  '...............bG.',
  '..................',
];

// Large 18x18 16-bit Pixel Feather Quill Pen (for scribbling over Spec paper in Act 4!)
export const LARGE_QUILL = [
  '.............QQQ..',
  '...........QQQQQQ.',
  '..........QQQQwQQQ',
  '.........QQQwQQQQ.',
  '........QQQQQQwQQ.',
  '.......QQQwQQQQQ..',
  '......QQQQQQwQQ...',
  '.....QQQwbQQQQ....',
  '....QQQbbQQQ......',
  '....QQbbQQ........',
  '...QbbQ...........',
  '...bb.............',
  '..bG..............',
  '..G...............',
  '.EC...............',
  'EC..C.............',
  '....CC............',
  '..................',
];

// Large 18x18 16-bit Pixel Court Gavel (for slamming in Q&A Act 3!)
export const LARGE_GAVEL = [
  '.....BBBBBB.......',
  '....BbbbbbbB......',
  '...BGbbbbbbGB.....',
  '...BGbbbbbbGB.....',
  '...BGbbbbbbGB.....',
  '....BbbbbbbB......',
  '.....BBbbBB.......',
  '.......bb.........',
  '.......bb.........',
  '.......bb.........',
  '.......bb.........',
  '.......bb.........',
  '......GbbG........',
  '......BBBB........',
  '..................',
  '...GGGGGGGGGG.....',
  '..BBBBBBBBBBBB....',
  '..................',
];

// Large 20x20 16-bit Pixel Emerald Wax Verification Seal (for slamming in Act 5!)
export const LARGE_WAX_SEAL = [
  '......ccCCCCcc......',
  '....ccCCCCCCCCcc....',
  '...cCCcCCCCCCcCCc...',
  '..cCCcCCCCCCCCcCCc..',
  '.cCCcCCCCCCCCCCcCCc.',
  '.cCcCCCCCCCCCCCCcCc.',
  'cCCcCCCCCCCCWWCCcCCc',
  'cCCcCCCCCCCWWCCCcCCc',
  'cCCcCCWWCCWWCCCCcCCc',
  'cCCcCCCWWWWCCCCCcCCc',
  'cCCcCCCCWWCCCCCCcCCc',
  '.cCcCCCCCCCCCCCCcCc.',
  '.cCCcCCCCCCCCCCcCCc.',
  '..cCCcCCCCCCCCcCCc..',
  '...cCCcCCCCCCcCCc...',
  '....ccCCCCCCCCcc....',
  '......cC....Cc......',
  '.....cCC....CCc.....',
  '.....cC......Cc.....',
  '....................',
];

export function PixelSprite({ rows, scale = 2, flipX = false, className = '' }) {
  const height = rows.length;
  const width = rows[0]?.length || 0;

  const rects = useMemo(() => {
    const out = [];
    for (let y = 0; y < height; y++) {
      const row = rows[y];
      for (let x = 0; x < row.length; x++) {
        const fill = PIXEL_PALETTE[row[x]];
        if (fill) {
          out.push(<rect key={`${x}-${y}`} x={x} y={y} width={1} height={1} fill={fill} />);
        }
      }
    }
    return out;
  }, [rows, height]);

  return (
    <svg
      width={width * scale}
      height={height * scale}
      viewBox={`0 0 ${width} ${height}`}
      shapeRendering="crispEdges"
      aria-hidden="true"
      className={className}
      style={{
        imageRendering: 'pixelated',
        transform: flipX ? 'scaleX(-1)' : undefined,
      }}
    >
      {rects}
    </svg>
  );
}

// Crisp stepped pixel progress blocks (replaces generic spinner/bar)
export function PixelStepProgress({ active = true, color = '#38bdf8' }) {
  return (
    <span className="inline-flex items-center gap-1" aria-hidden="true">
      {[0, 1, 2, 3].map((i) => (
        <span
          key={i}
          style={{
            backgroundColor: color,
            animationDelay: `${i * 140}ms`,
          }}
          className={`w-1.5 h-1.5 inline-block ${active ? 'animate-pulse' : 'opacity-40'}`}
        />
      ))}
    </span>
  );
}
