import { BUILTIN_IO_FORMATS, IORegistry } from '@open-pencil/core/io'
import { renderTree } from '@open-pencil/core/design-jsx'
import { Ellipse, Frame, Rectangle, Text, backgroundBlur, dropShadow } from '@open-pencil/design-jsx'
import { SceneGraph } from '@open-pencil/scene-graph'

// KharchaLens modern direction (from Insights reference, improved):
// light rounded cards, chart-first, floating tab bar, phone frame.
// Coherent dataset: spent 10,450 = categories sum = daily bars sum.

const Icon = (props: Record<string, unknown>) => ({ type: 'icon', props })

const C = {
  bg: '#F5F5F7', card: '#FFFFFF', ink: '#111827', gray: '#6B6B72', faint: '#9C9CA3',
  line: '#ECECF0', black: '#111111', blue: '#2563EB', blueSoft: '#DBEAFE', barLight: '#B9D2F5',
  lime: '#D9F99D', limeText: '#21360A', green: '#16A34A', greenBg: '#DCFCE7',
  amber: '#B45309', amberBg: '#FEF3C7', red: '#B91C1C'
}
const CAT = [
  { name: 'Food', amount: '₹3,860', pct: '37%', frac: 3860 / 10450, color: '#2563EB' },
  { name: 'Bills', amount: '₹2,180', pct: '21%', frac: 2180 / 10450, color: '#7C3AED' },
  { name: 'Transport', amount: '₹1,640', pct: '16%', frac: 1640 / 10450, color: '#F97316' },
  { name: 'Shopping', amount: '₹1,540', pct: '15%', frac: 1540 / 10450, color: '#EC4899' },
  { name: 'Groceries', amount: '₹1,230', pct: '11%', frac: 1230 / 10450, color: '#10B981' }
]
const DAILY = [1240, 640, 2120, 980, 2760, 1420, 850, 440] // Dec 1..8, sum 10,450
const TXNS = [
  { merchant: 'Swiggy', sub: 'Food & Dining', amount: '₹850', icon: 'material-symbols-rounded:restaurant', tint: '#EFF6FF', color: '#2563EB', review: false },
  { merchant: 'Apollo Pharmacy', sub: 'Uncategorized', amount: '₹640', icon: 'material-symbols-rounded:local_pharmacy', tint: '#FEF3C7', color: '#B45309', review: true },
  { merchant: 'BigBasket', sub: 'Groceries & Essentials', amount: '₹1,320', icon: 'material-symbols-rounded:shopping_basket', tint: '#ECFDF5', color: '#059669', review: false },
  { merchant: 'BESCOM', sub: 'Bills & Utilities', amount: '₹1,180', icon: 'material-symbols-rounded:receipt_long', tint: '#F5F3FF', color: '#7C3AED', review: false },
  { merchant: 'IRCTC', sub: 'Transport & Fuel', amount: '₹2,760', icon: 'material-symbols-rounded:train', tint: '#FFF7ED', color: '#EA580C', review: false }
]

const shadow = [dropShadow({ x: 0, y: 6, radius: 18, color: '#0F172A12' })]
const navShadow = [dropShadow({ x: 0, y: 10, radius: 24, color: '#0F172A1A' })]

function txt(children: string, size: number, color = C.ink, weight = 500, name = '') {
  return Text({ name: name || undefined, font: 'Allo', weight, size, color, fontFeatures: { tnum: true }, children })
}
function card(name: string, children: unknown[], pad = 18) {
  return Frame({ name, flex: 'col', w: 'fill', bg: C.card, rounded: 24, p: pad, stroke: C.line, strokeWidth: 1, effects: shadow, children })
}
function iconCircle(icon: string, tint: string, color: string, size = 40, iconSize = 20) {
  return Frame({
    w: size, h: size, rounded: 999, bg: tint, items: 'center', justify: 'center', flexShrink: 0,
    children: [Icon({ name: icon, size: iconSize, color })]
  } as never)
}
function chevron() {
  return Icon({ name: 'material-symbols-rounded:chevron_right', size: 20, color: C.faint })
}
function divider() {
  return Rectangle({ h: 1, w: 'fill', bg: C.line })
}
function badge(children: string) {
  return Frame({
    rounded: 999, bg: C.lime, px: 10, py: 4, h: 24, items: 'center', justify: 'center',
    children: [txt(children, 11, C.limeText, 600)]
  })
}
function progressBar(pct: number, h = 10) {
  const w = Math.round(354 * pct)
  return Frame({
    flex: 'row', h, rounded: 999, overflow: 'hidden', w: 'fill', bg: '#ECECF0',
    children: [Rectangle({ w, h, bg: C.black, rounded: 999 })]
  })
}
function segmented(options: string[], selected: string, name: string) {
  return Frame({
    name, flex: 'row', w: 'fill', h: 40, rounded: 999, bg: '#ECECF0', p: 3, gap: 2,
    children: options.map((o) =>
      Frame({
        grow: 1, h: 34, rounded: 999, items: 'center', justify: 'center',
        bg: o === selected ? C.black : '#00000000',
        children: [txt(o, 13, o === selected ? '#FFFFFF' : '#55555C', o === selected ? 600 : 500)]
      })
    )
  })
}
function txnRow(txn: (typeof TXNS)[number], last: boolean) {
  return Frame({
    flex: 'col', w: 'fill',
    children: [
      Frame({
        flex: 'row', items: 'center', gap: 12, py: 10, w: 'fill',
        children: [
          iconCircle(txn.icon, txn.tint, txn.color),
          Frame({
            flex: 'col', gap: 2, grow: 1,
            children: [
              txt(txn.merchant, 15, C.ink, 600),
              txt(txn.sub, 12, C.gray, 400)
            ]
          }),
          Frame({
            flex: 'col', items: 'end', gap: 3,
            children: [
              txt(txn.amount, 15, C.ink, 600),
              ...(txn.review ? [txt('NEEDS YOU', 9, C.amber, 600)] : [])
            ]
          })
        ]
      }),
      ...(last ? [] : [divider()])
    ]
  })
}
function statusBar() {
  return Frame({
    name: 'StatusBar', flex: 'row', justify: 'between', items: 'center', w: 'fill', h: 52, px: 30,
    children: [
      txt('9:41', 15, C.ink, 600),
      Frame({
        flex: 'row', items: 'center', gap: 6,
        children: [
          Icon({ name: 'material-symbols-rounded:signal_cellular_alt', size: 16, color: C.ink }),
          Icon({ name: 'material-symbols-rounded:wifi', size: 16, color: C.ink }),
          Icon({ name: 'material-symbols-rounded:battery_full', size: 20, color: C.ink })
        ]
      })
    ]
  })
}
function island() {
  return Frame({ name: 'DynamicIsland', position: 'absolute', x: 150, y: 11, w: 110, h: 30, rounded: 999, bg: '#000000' })
}
type Platform = 'apple' | 'android'
// Set per frame build below; phone() reads it. FAB lives outside the nav.
let platform: Platform = 'apple'

const NAV_ITEMS = [
  { key: 'home', label: 'Home', icon: 'material-symbols-rounded:home' },
  { key: 'ledger', label: 'Ledger', icon: 'material-symbols-rounded:receipt_long' },
  { key: 'insights', label: 'Insights', icon: 'material-symbols-rounded:bar_chart' },
  { key: 'profile', label: 'Profile', icon: 'material-symbols-rounded:person' }
]

// Apple: floating Liquid Glass pill, translucent + backdrop blur.
function navApple(active: string) {
  return Frame({
    name: 'AppleLiquidNav', position: 'absolute', x: 14, y: 792, w: 382, h: 64, rounded: 32,
    bg: '#FFFFFFB8', stroke: '#FFFFFF73', strokeWidth: 1,
    effects: [backgroundBlur({ radius: 18 }), ...navShadow], flex: 'row', px: 10,
    children: NAV_ITEMS.map((item) =>
      Frame({
        grow: 1, flex: 'col', items: 'center', justify: 'center', gap: 2,
        children: [
          Frame({
            w: 54, h: 36, rounded: 999, bg: active === item.key ? '#11111114' : '#00000000',
            items: 'center', justify: 'center',
            children: [Icon({ name: item.icon, size: 22, color: active === item.key ? C.ink : C.faint })]
          }),
          txt(item.label, 10, active === item.key ? C.ink : C.gray, active === item.key ? 600 : 400)
        ]
      })
    )
  })
}

// Android: Material 3 floating bar, pill indicator behind the active icon.
function navAndroid(active: string) {
  return Frame({
    name: 'AndroidLiquidNav', position: 'absolute', x: 14, y: 786, w: 382, h: 72, rounded: 28,
    bg: '#FFFFFF', stroke: C.line, strokeWidth: 1, effects: navShadow, flex: 'row', px: 8,
    children: NAV_ITEMS.map((item) =>
      Frame({
        grow: 1, flex: 'col', items: 'center', justify: 'center', gap: 3,
        children: [
          Frame({
            w: 56, h: 30, rounded: 999, bg: active === item.key ? '#DBEAFE' : '#00000000',
            items: 'center', justify: 'center',
            children: [Icon({ name: item.icon, size: 20, color: active === item.key ? C.blue : C.gray })]
          }),
          txt(item.label, 11, active === item.key ? C.ink : C.gray, active === item.key ? 600 : 400)
        ]
      })
    )
  })
}

// Separate FAB (never inside the nav): glass circle on Apple, tonal rounded-square on Android.
function fabFor(p: Platform) {
  if (p === 'apple') {
    return Frame({
      name: 'Fab', position: 'absolute', x: 330, y: 712, w: 64, h: 64, rounded: 999,
      bg: '#FFFFFFD9', stroke: '#FFFFFF8C', strokeWidth: 1,
      effects: [backgroundBlur({ radius: 16 }), ...navShadow], items: 'center', justify: 'center',
      children: [Icon({ name: 'material-symbols-rounded:add', size: 28, color: C.ink })]
    })
  }
  return Frame({
    name: 'Fab', position: 'absolute', x: 338, y: 720, w: 56, h: 56, rounded: 16, bg: C.blue,
    effects: navShadow, items: 'center', justify: 'center',
    children: [Icon({ name: 'material-symbols-rounded:add', size: 26, color: '#FFFFFF' })]
  })
}

function statusBarAndroid() {
  return Frame({
    name: 'StatusBarAndroid', flex: 'row', justify: 'between', items: 'center', w: 'fill', h: 44, px: 24,
    children: [
      txt('9:41', 13, C.ink, 500),
      Frame({
        flex: 'row', items: 'center', gap: 5,
        children: [
          Icon({ name: 'material-symbols-rounded:signal_cellular_alt', size: 15, color: C.ink }),
          Icon({ name: 'material-symbols-rounded:wifi', size: 15, color: C.ink }),
          Icon({ name: 'material-symbols-rounded:battery_full', size: 18, color: C.ink })
        ]
      })
    ]
  })
}
function punchHole() {
  return Frame({
    name: 'PunchHole', position: 'absolute', x: 199, y: 15, w: 13, h: 13, rounded: 999, bg: '#000000',
    items: 'center', justify: 'center',
    children: [Frame({ w: 5, h: 5, rounded: 999, bg: '#334155' })]
  })
}

function phone(name: string, active: string, content: unknown[]) {
  const apple = platform === 'apple'
  return Frame({
    name, w: 426, h: 886, rounded: apple ? 54 : 36, bg: apple ? '#111111' : '#20242B', p: 8,
    children: [
      Frame({
        name: `${name}Screen`, w: 410, h: 870, rounded: apple ? 46 : 30, bg: C.bg, overflow: 'hidden', flex: 'col',
        children: [
          apple ? statusBar() : statusBarAndroid(),
          Frame({ name: 'Content', flex: 'col', justify: 'start', grow: 1, w: 'fill', px: 16, pt: 6, pb: 92, gap: 14, children: content }),
          apple ? island() : punchHole(),
          apple ? navApple(active) : navAndroid(active),
          fabFor(platform)
        ]
      })
    ]
  })
}
function titleRow(title: string, right?: unknown) {
  return Frame({
    flex: 'row', items: 'center', justify: 'between', w: 'fill',
    children: [txt(title, 28, C.ink, 700), ...(right ? [right as never] : [])]
  })
}
function monthPill() {
  return Frame({
    flex: 'row', items: 'center', gap: 4, h: 36, px: 14, rounded: 999, bg: C.card,
    stroke: C.line, strokeWidth: 1,
    children: [txt('December', 13, C.ink, 600), Icon({ name: 'material-symbols-rounded:keyboard_arrow_down', size: 18, color: C.gray })]
  })
}

// --- Pulse ---
function pulseScreen() {
  return phone('01_pulse', 'home', [
    Frame({
      flex: 'row', items: 'center', justify: 'between', w: 'fill',
      children: [
        Frame({
          flex: 'col', gap: 2,
          children: [txt('Good morning', 13, C.gray, 400), txt('December', 28, C.ink, 700)]
        }),
        Frame({ w: 44, h: 44, rounded: 999, bg: C.black, items: 'center', justify: 'center', children: [txt('A', 17, '#FFFFFF', 700)] })
      ]
    }),
    card('SafeCard', [
      Frame({
        flex: 'row', items: 'center', justify: 'between', w: 'fill',
        children: [txt('Safe to spend', 13, C.gray, 500), badge('12% less than Nov')]
      }),
      Frame({ h: 6 }),
      txt('₹34,550', 36, C.ink, 700),
      Frame({ h: 4 }),
      txt('of ₹45,000 budget · ₹10,450 spent', 12, C.gray, 400),
      Frame({ h: 12 }),
      progressBar(10450 / 45000),
      Frame({ h: 8 }),
      Frame({
        flex: 'row', justify: 'between', w: 'fill',
        children: [txt('23% used', 12, C.gray, 500), txt('23 days left', 12, C.gray, 500)]
      })
    ]),
    Frame({
      name: 'NeedsCard', flex: 'row', items: 'center', gap: 12, w: 'fill', bg: C.card, rounded: 24, p: 14,
      stroke: C.line, strokeWidth: 1, effects: shadow,
      children: [
        iconCircle('material-symbols-rounded:notifications', C.amberBg, C.amber),
        Frame({
          flex: 'col', gap: 2, grow: 1,
          children: [txt('3 need review', 15, C.ink, 600), txt('Uncategorized payments', 12, C.gray, 400)]
        }),
        Frame({ h: 34, px: 14, rounded: 999, bg: C.black, items: 'center', justify: 'center', children: [txt('Review', 12, '#FFFFFF', 600)] })
      ]
    }),
    card('RecentCard', [
      Frame({
        flex: 'row', items: 'center', justify: 'between', w: 'fill',
        children: [txt('Recent', 17, C.ink, 700), txt('See all', 13, C.blue, 600)]
      }),
      Frame({ h: 4 }),
      ...TXNS.slice(0, 4).map((t, i) => txnRow(t, i === 3))
    ])
  ])
}

// --- Ledger ---
function ledgerScreen() {
  const dayHead = (label: string, total: string) =>
    Frame({
      flex: 'row', justify: 'between', w: 'fill', px: 2, pb: 2,
      children: [txt(label, 12, C.gray, 600), txt(total, 12, C.gray, 600)]
    })
  const group = (label: string, total: string, txns: typeof TXNS) =>
    Frame({
      flex: 'col', gap: 8, w: 'fill',
      children: [dayHead(label, total), card(`${label}Card`, txns.map((t, i) => txnRow({ ...t, review: false }, i === txns.length - 1)), 6)]
    })
  return phone('02_ledger', 'ledger', [
    titleRow('Ledger', monthPill()),
    Frame({
      name: 'SearchBar', flex: 'row', items: 'center', gap: 10, h: 48, px: 16, w: 'fill', rounded: 999,
      bg: C.card, stroke: C.line, strokeWidth: 1,
      children: [
        Icon({ name: 'material-symbols-rounded:search', size: 20, color: C.faint }),
        txt('Search transactions', 14, C.gray, 400)
      ]
    }),
    Frame({
      flex: 'row', gap: 8, w: 'fill',
      children: [
        Frame({ h: 36, px: 16, rounded: 999, bg: C.black, items: 'center', justify: 'center', children: [txt('All', 13, '#FFFFFF', 600)] }),
        Frame({ h: 36, px: 16, rounded: 999, bg: C.card, stroke: C.line, strokeWidth: 1, items: 'center', justify: 'center', children: [txt('Needs you', 13, C.gray, 500)] }),
        Frame({ h: 36, px: 16, rounded: 999, bg: C.card, stroke: C.line, strokeWidth: 1, items: 'center', justify: 'center', children: [txt('Income', 13, C.gray, 500)] }),
        Frame({ h: 36, px: 16, rounded: 999, bg: C.card, stroke: C.line, strokeWidth: 1, items: 'center', justify: 'center', children: [txt('Expenses', 13, C.gray, 500)] })
      ]
    }),
    group('TODAY', '₹1,490', TXNS.slice(0, 2)),
    group('YESTERDAY', '₹2,500', TXNS.slice(2, 4)),
    group('DEC 6', '₹2,760', TXNS.slice(4, 5))
  ])
}

// --- Insights (reference, improved) ---
function donut() {
  let acc = -90
  const slices = CAT.map((c) => {
    const start = acc
    acc += c.frac * 360
    return Ellipse({ w: 132, h: 132, innerRadius: 0.66, startAngle: start + 2, endAngle: acc - 2, bg: c.color })
  })
  return Frame({
    name: 'Donut', w: 132, h: 132,
    children: [
      ...slices,
      Frame({
        position: 'absolute', x: 0, y: 52, w: 132, items: 'center',
        children: [txt('₹10,450', 15, C.ink, 700)]
      }),
      Frame({
        position: 'absolute', x: 0, y: 72, w: 132, items: 'center',
        children: [txt('total', 10, C.gray, 400)]
      })
    ]
  })
}
function insightsScreen() {
  const maxBar = Math.max(...DAILY)
  return phone('03_insights', 'insights', [
    titleRow('Insights', monthPill()),
    segmented(['Week', 'Month', 'Year'], 'Month', 'PeriodSwitch'),
    card('TotalCard', [
      Frame({
        flex: 'row', items: 'center', justify: 'between', w: 'fill',
        children: [txt('Total spent this month', 13, C.gray, 500), badge('12% less than Nov')]
      }),
      Frame({ h: 4 }),
      txt('₹10,450', 34, C.ink, 700),
      Frame({ h: 14 }),
      Frame({
        name: 'Bars', flex: 'row', items: 'end', justify: 'between', w: 'fill', h: 108,
        children: DAILY.map((v, i) =>
          Rectangle({ w: 26, h: Math.max(10, Math.round((v / maxBar) * 100)), rounded: 6, bg: i === DAILY.length - 1 ? C.blue : C.barLight })
        )
      }),
      Frame({ h: 10 }),
      Frame({
        flex: 'row', justify: 'between', w: 'fill',
        children: [txt('Dec 1', 11, C.gray, 400), txt('Avg ₹1,306/day', 11, C.gray, 500), txt('Today', 11, C.blue, 600)]
      })
    ]),
    card('CategoryCard', [
      Frame({
        flex: 'row', items: 'center', justify: 'between', w: 'fill',
        children: [txt('By category', 17, C.ink, 700), txt('See all', 13, C.blue, 600)]
      }),
      Frame({ h: 14 }),
      Frame({
        flex: 'row', items: 'center', gap: 16, w: 'fill',
        children: [
          donut(),
          Frame({
            flex: 'col', gap: 10, grow: 1,
            children: CAT.map((c) =>
              Frame({
                flex: 'row', items: 'center', gap: 8, w: 'fill',
                children: [
                  Ellipse({ w: 8, h: 8, bg: c.color }),
                  Frame({
                    flex: 'col', gap: 1, grow: 1,
                    children: [txt(c.name, 13, C.ink, 600), txt(c.amount, 11, C.gray, 400)]
                  }),
                  txt(c.pct, 14, C.ink, 700)
                ]
              })
            )
          })
        ]
      })
    ]),
    Frame({
      name: 'InsightStrip', flex: 'row', items: 'center', gap: 10, w: 'fill', bg: '#EFF6FF', rounded: 20, p: 14,
      children: [
        Icon({ name: 'material-symbols-rounded:auto_awesome', size: 20, color: C.blue }),
        Frame({
          flex: 'col', gap: 2, grow: 1,
          children: [
            txt('Food is 37% of spend', 13, C.ink, 600),
            txt('Up ₹620 vs Nov · Top merchant: Swiggy', 12, C.gray, 400)
          ]
        })
      ]
    })
  ])
}

// --- Split & Settle ---
function personRow(initials: string, tint: string, color: string, name: string, note: string, right: string, rightColor = C.ink) {
  return Frame({
    flex: 'row', items: 'center', gap: 12, w: 'fill',
    children: [
      Frame({ w: 40, h: 40, rounded: 999, bg: tint, items: 'center', justify: 'center', children: [txt(initials, 13, color, 700)] }),
      Frame({
        flex: 'col', gap: 2, grow: 1,
        children: [txt(name, 15, C.ink, 600), txt(note, 12, C.gray, 400)]
      }),
      txt(right, 14, rightColor, 700)
    ]
  })
}
function splitScreen() {
  return phone('04_split', '', [
    titleRow('Split & Settle'),
    segmented(['Split a bill', 'Settle up'], 'Split a bill', 'ModeSwitch'),
    card('BillCard', [
      Frame({
        flex: 'row', items: 'center', gap: 12, w: 'fill',
        children: [
          iconCircle('material-symbols-rounded:restaurant', '#FFF7ED', '#EA580C'),
          Frame({
            flex: 'col', gap: 2, grow: 1,
            children: [txt('Swiggy · Dinner', 15, C.ink, 600), txt('Dec 7 · 3 people', 12, C.gray, 400)]
          }),
          txt('₹2,400', 17, C.ink, 700)
        ]
      }),
      Frame({ h: 14 }),
      divider(),
      Frame({ h: 14 }),
      Frame({ flex: 'col', gap: 14, w: 'fill', children: [
        personRow('AS', '#EFF6FF', C.blue, 'You', 'Paid ₹2,400', '₹800 share'),
        personRow('MK', '#FDF2F8', '#BE185D', 'Meera', 'Share', 'Owes ₹800', C.amber),
        personRow('RS', '#ECFDF5', '#047857', 'Rohit', 'Share', 'Owes ₹800', C.amber)
      ] })
    ]),
    Frame({
      name: 'ReceiveCard', flex: 'row', items: 'center', gap: 12, w: 'fill', bg: C.greenBg, rounded: 20, p: 16,
      children: [
        Icon({ name: 'material-symbols-rounded:south_west', size: 22, color: C.green }),
        Frame({
          flex: 'col', gap: 2, grow: 1,
          children: [txt('You’ll receive ₹1,600', 15, '#14532D', 700), txt('₹800 × 2 · settles automatically', 12, '#3F6212', 400)]
        })
      ]
    }),
    Frame({
      name: 'SettleButton', h: 52, w: 'fill', rounded: 999, bg: C.black, items: 'center', justify: 'center',
      children: [txt('Send reminders', 15, '#FFFFFF', 600)]
    }),
    card('SavedCard', [
      txt('Saved splits', 15, C.ink, 700),
      Frame({ h: 10 }),
      Frame({ flex: 'col', gap: 14, w: 'fill', children: [
        personRow('AR', '#EFF6FF', C.blue, 'Apartment rent', 'Dec 1 · 2 people', '₹9,000'),
        personRow('GT', '#FFF7ED', '#C2410C', 'Goa trip taxi', 'Nov 28 · 4 people', '₹340')
      ] })
    ])
  ])
}

// --- Profile ---
function switchPill(on: boolean) {
  return Frame({
    w: 46, h: 27, rounded: 999, bg: on ? C.black : '#E5E5EA', p: 2, flex: 'row',
    justify: on ? 'end' : 'start',
    children: [Frame({ w: 23, h: 23, rounded: 999, bg: '#FFFFFF' })]
  })
}
function settingRow(icon: string, tint: string, color: string, label: string, right?: unknown) {
  return Frame({
    flex: 'row', items: 'center', gap: 12, w: 'fill', py: 6,
    children: [
      iconCircle(icon, tint, color, 36, 18),
      txt(label, 15, C.ink, 500),
      Frame({ grow: 1, h: 1 }),
      ...(right ? [right as never] : [chevron()])
    ]
  })
}
function profileScreen() {
  const stat = (value: string, label: string) =>
    Frame({
      flex: 'col', items: 'center', gap: 2, grow: 1,
      children: [txt(value, 16, C.ink, 700), txt(label, 11, C.gray, 400)]
    })
  return phone('05_profile', 'profile', [
    titleRow('Profile', Frame({
      w: 40, h: 40, rounded: 999, bg: C.card, stroke: C.line, strokeWidth: 1, items: 'center', justify: 'center',
      children: [Icon({ name: 'material-symbols-rounded:settings', size: 20, color: C.ink })]
    })),
    card('IdentityCard', [
      Frame({
        flex: 'row', items: 'center', gap: 14, w: 'fill',
        children: [
          Frame({ w: 60, h: 60, rounded: 999, bg: C.black, items: 'center', justify: 'center', children: [txt('AS', 20, '#FFFFFF', 700)] }),
          Frame({
            flex: 'col', gap: 3, grow: 1,
            children: [
              txt('Aarav Sharma', 19, C.ink, 700),
              txt('aarav@example.in', 13, C.gray, 400),
              txt('On-device only · No cloud', 12, '#166534', 600)
            ]
          })
        ]
      }),
      Frame({ h: 16 }),
      divider(),
      Frame({ h: 12 }),
      Frame({
        flex: 'row', w: 'fill', items: 'center',
        children: [
          stat('₹10,450', 'Spent (Dec)'),
          Rectangle({ w: 1, h: 34, bg: C.line }),
          stat('42', 'Transactions'),
          Rectangle({ w: 1, h: 34, bg: C.line }),
          stat('6', 'Smart rules')
        ]
      })
    ]),
    card('BudgetCard', [
      Frame({
        flex: 'row', items: 'center', justify: 'between', w: 'fill',
        children: [txt('December budget', 15, C.ink, 600), txt('₹45,000', 15, C.ink, 700)]
      }),
      Frame({ h: 10 }),
      progressBar(10450 / 45000),
      Frame({ h: 8 }),
      txt('₹34,550 safe to spend · 23 days left', 12, C.gray, 400)
    ]),
    card('SettingsCard', [
      settingRow('material-symbols-rounded:account_balance_wallet', '#EFF6FF', C.blue, 'Monthly budget'),
      divider(),
      settingRow('material-symbols-rounded:visibility_off', '#F5F3FF', '#7C3AED', 'Privacy mask', switchPill(false)),
      divider(),
      settingRow('material-symbols-rounded:lock', '#FEF3C7', C.amber, 'App lock', switchPill(true)),
      divider(),
      settingRow('material-symbols-rounded:download', '#ECFDF5', '#059669', 'Export CSV'),
      divider(),
      settingRow('material-symbols-rounded:dark_mode', '#FDF2F8', '#DB2777', 'Appearance', txt('Light', 13, C.gray, 500))
    ]),
    Frame({
      name: 'Logout', h: 48, w: 'fill', items: 'center', justify: 'center',
      children: [txt('Log out', 15, C.red, 600)]
    })
  ])
}

const graph = new SceneGraph()
const builders: Array<{ base: string; x: number; build: () => ReturnType<typeof pulseScreen> }> = [
  { base: '01_pulse', x: 0, build: pulseScreen },
  { base: '02_ledger', x: 470, build: ledgerScreen },
  { base: '03_insights', x: 940, build: insightsScreen },
  { base: '04_split', x: 1410, build: splitScreen },
  { base: '05_profile', x: 1880, build: profileScreen }
]
const ids: Record<string, string> = {}
for (const p of ['apple', 'android'] as Platform[]) {
  platform = p
  const y = p === 'apple' ? 0 : 930
  for (const b of builders) {
    const name = `${b.base}_${p}`
    const result = await renderTree(graph, b.build(), { x: b.x, y })
    ids[name] = result.id
    console.log(`FRAME ${name} ${result.id}`)
  }
}
// Run from the openpencil checkout with KHARCHA_EXPLORE_FIG set to the
// absolute output path (see MODERN_DIRECTION_LOCKED.md).
const out = process.env.KHARCHA_EXPLORE_FIG ?? 'docs/design/explore/modern-screens.fig'
const written = await new IORegistry(BUILTIN_IO_FORMATS).writeDocument('fig', graph)
await Bun.write(out, written.data as Uint8Array)
console.log(`WROTE ${out}`)
console.log(`IDS_JSON ${JSON.stringify(ids)}`)
