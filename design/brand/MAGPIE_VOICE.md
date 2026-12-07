# The magpie's voice

Since design direction D (ADR-056) the magpie talks: a short line at the moments that matter, with its gist on
label-maker tape where it helps (direction E, ADR-058). This page is the copy, the rules behind it, and a brief for
an illustration set. Until the illustrations exist, the logo mark (`brand_svg(:mark)`) stands in.

## Rules

- **Short and plain.** One or two sentences, everyday words. Read at a glance by someone holding a box.
- **First person, about the work.** "I'm keeping what you record on this device." The magpie looks after things; the
  person does the work. It never says "we".
- **Only what's true.** It says "sent" only once the server has it, "saved on this device" only once it's in the
  outbox. No guessing about what will happen.
- **Calm, never cute at a bad moment.** A refused entry, a cancelled count or lost work gets plain words and the way
  out, not a joke. Warmth is for good news and waiting.
- **No exclamation marks, no emoji.** "Nice." is as excited as it gets.
- **The tape is the gist, the sentence is the detail.** Tape: two to four words ("4 low or out"). It's uppercase on
  screen but written in normal case, so screen readers read it as words.
- **Screen readers hear "Magpie says:"** before the line (`shared/_magpie_says`); the bird itself is decoration.
- **Offline is normal here.** The banner is calm blue with the magpie, not a warning; warnings are for things that
  need a person.

## Where it speaks

| Where | Tape | Line | Code |
|---|---|---|---|
| Home, a count under way | 8 of 15 counted | You're partway through Full count. *Carry on counting* | `HomeHelper#home_magpie_line` |
| Home, items low or out | 4 low or out | 4 items are low or out. Worth a look before you run short. *See what's low* | same |
| Home, nothing low | All stocked | Nothing is running low. Nice. | same |
| Offline banner, no signal | | No signal. I'm keeping what you record on this device and I'll send it when you're back online. | `shared/_offline_banner` |
| Offline banner, weak signal | | Weak signal. This is the copy on this device. What you record waits here until Magpie answers. | same |
| Offline page | No signal | This page needs a connection. The counts you opened lately and your items still work: what you change stays on this device, and I'll send it when you're back online. | `home/offline` |
| Count finished offline | | You're offline, so this is kept on this device. I'll send it the moment we're back online. | `stock_counts/show` |
| Count receipt | Nice work | You counted 12 items in 18 minutes. Next, check the differences before stock changes. | `stock_counts/finished` |
| Everything counted | | Nice. Check the list if you like, then press Done counting. | `stock_counts/show`, `lib/offline_count.js` |
| Empty: no counts, first item, nothing low | | The empty state's own words, with the magpie in place of the icon. | `empty_state(magpie: true)` |
| Offline: nothing kept yet | | I keep it here the next time Magpie opens with a connection. | `offline_view_controller.js`, `lib/offline_items.js` |

## Illustration brief (for a designer)

Six poses of the magpie, drawn from the logo: same black, white and teal, same shapes, no new colours, and no cream,
paper or beige behind it. Each works at 40 px (empty states, the banner) and 160 px (finish screens), on light
(`#f2f4f7`) and dark (`#0a0d12`) backgrounds, as SVG without gradients so it can be recoloured for forced colours.

1. **Counting**: holding a tiny clicker, one eye on a shelf. Home with a count under way; the tally screen.
2. **Keeping safe**: wings folded over a small parcel. Offline banner and page; finishing offline.
3. **Proud**: chest out beside a receipt with a stamp. The count receipt.
4. **Looking**: head tilted, peering into an empty box. Empty states (no items, nothing found).
5. **Relaxed**: perched on a full shelf. Nothing running low.
6. **Waving**: one wing up. First run and sign-in.

Deliver each as `app/assets/images/brand/magpie-<pose>.svg` with a 1:1 view box, so `brand_svg` and
`lib/offline_count.js#magpieMark` can switch from the logo mark to the right pose per screen (not built yet).
