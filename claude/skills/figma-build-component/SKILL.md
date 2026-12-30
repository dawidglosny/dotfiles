---
name: figma-build-component
description: Use when the user gives a Figma URL (figma.com/design/... or /file/...) from this design system and wants a React component built or reconstructed from it — especially when `generate_jsx` returns a trivial/empty result, an unmatched `<div data-figma="...">` tree, or the exact variant doesn't exist yet in the component library (packages/components). Covers the full manual workflow: scoping the node, cross-referencing the closest existing library component, and producing a fully prop-driven component (types + constants + component + index), not just a static JSX dump. Family-specific knowledge (cards, etc.) lives in references/ and is loaded only once the component family is identified.
---

# Building a component from a Figma node

This project's `generate_jsx` MCP tool is a **fast path**, not the full answer. It works well
when a Figma `INSTANCE` maps 1:1 onto an already-exported library component. It is *not* enough
when:

- the exact variant doesn't exist yet in `packages/components` (e.g. a Figma variant that has
  never been implemented),
- the node is a whole page/canvas with dozens of top-level frames (component sets, examples,
  tests) rather than a single instance,
- you need a real, prop-driven, reusable component — not a one-off static tree.

Follow this workflow instead of stopping at the first tool result. Steps 1–2 and 6–9 apply to
**any** component family. Steps 3–5 (finding a template, mapping layers, the props shape) are
family-specific — once you know which family you're in, load the matching file from `references/`
instead of guessing; if none exists for this family, do steps 3–5 from first principles using the
same method (closest existing sibling, trust Figma layer names, don't invent primitives) and
consider proposing a new reference file afterwards (see "Adding a new family reference" below).

## 1. Scope the node before doing anything else

Call `get_node` with `depth: 1` first on any URL you haven't inspected yet. Check `type`:

- `INSTANCE` of a single component → good, proceed to step 2.
- `COMPONENT_SET` → this is a whole variant matrix (see `props` in the response for the boolean/
  variant/text axes) — ask the user which variant/state they actually want, don't guess.
- `CANVAS` → this is an entire Figma page. It will contain many unrelated frames (`Configurations
  Examples`, `TEST`, multiple example frames, etc.). **Do not deep-fetch this** (it will blow past
  the tool's token limit). List `depth: 1` children and ask the user to point at one, or ask them
  to right-click the specific layer in Figma → "Copy link to selection".
- **Any other type (`FRAME`, `GROUP`, ...) with a large `size` or many children** — this file has
  plain `FRAME`s named things like "Configurations Examples" that are 5000–10000px wide and
  contain dozens of variant instances side by side. Don't assume only `CANVAS` is dangerous: if
  `size.width`/`size.height` is in the thousands, or `children` at depth 1 already has more than
  ~10 entries, treat it exactly like `CANVAS` — ask which single instance inside it is wanted
  instead of fetching deeper.

Only once you have a concrete, single `INSTANCE` or `COMPONENT` id (not a container of many),
increase `depth` (up to 5) to read the full layer tree (names, types, sizes). If it's still too
deep/large, fetch depth in smaller steps rather than guessing structure.

**Known API limitation:** children nested *inside* a component instance (Figma node ids shaped
like `I<rootId>;<innerId>`) cannot be fetched on their own via `get_node`/`get_nodes` — the API
returns a 400. If a leaf shows up with no children at your chosen `depth`, that's either genuinely
empty or hidden behind an instance boundary you can't drill into further; don't retry with the
inner id, and don't burn time trying variations of it. Rely on the closest existing sibling
implementation (step 3+) for what that leaf likely contains instead.

## 2. Try `generate_jsx` first

Always try it before doing manual work — for exact matches (e.g. a component already exported from
the library) it's correct and fast. A single-line result like `<SomeComponent />` is not a failure
— it means the whole subtree already exists as one library component. Verify with
`get_component_props` whether that instance has variant/content props worth surfacing to the
caller.

**On a clean match, don't just stop and hand back `<Component />`.** Ask the user which they want:
use the existing ready-made component as-is (fast, matches the design system's intent), or rebuild
it from the raw Figma layers per steps 3–5 below (useful when the existing component doesn't
actually match the design pixel-for-pixel, or the user wants to see/own the underlying structure).
Default assumption if unstated: they want the existing component — but ask rather than assume when
it's not obvious from context, since picking wrong means redoing real work.

Unmatched instances render with:
- their real `TEXT` content (`node.characters`) instead of an empty `<div>`,
- a `{/* Figma (niedopasowana instancja) — aktywne propsy: ... */}` comment showing the active
  boolean/variant/text props on that instance.

Use that output as a shortcut for step 4 below — it tells you which props were actually toggled on
in the specific Figma instance you're looking at, without extra `get_component_props` calls.

## 3. Identify the component family and load its reference

Look at the Figma node names and the closest matches in `packages/components/` to work out which
family this is (a "family" = a group of components sharing structural primitives and a props
shape — e.g. all cards share `CardContainer`/`CardWrapper` and a `data`/`size`/`surface` props
shape; a table family would share entirely different primitives and a `columns`/`rows` shape).

- **List the `references/` directory next to this file to see what's actually available** (it stays on the user's
  machine, out of git, so it may be missing: then go on as for a family without a reference) — don't
  rely on any fixed list written here, it will go stale as references get added. At the time of
  writing there's `cards.md` (for `card-container`/`card-wrapper`/`Vertical`/`Horizontal`/
  `Overlay`/`noImage`-style nodes under `packages/components/cards/`), but treat that as an example,
  not a ceiling.
- If the family matches one of these, load that file now — it has the template list, the
  Figma-layer→primitive mapping table, and the standard props shape for that family. Use it in
  place of steps 4–5 below.
- **Also read the package's own docs** (`README.md`, `AGENTS.md`, dev-guide `.mdx` under
  `src/stories/`) if they exist — they're maintained alongside the code and win over the reference
  file when the two disagree. If you spot such a disagreement, tell the user the reference is stale.
- **Decide whether the node is a new variant or an existing one plus an extra element.** Some
  families compose extensions instead of forking (cards: a "type" like `rating` is a thin wrapper
  injecting one element through a slot into an existing orientation). If the Figma node is an
  existing component with one added element, build the wrapper the family prescribes — never copy
  the whole base component into a new folder.
- If no reference file matches, don't force-fit the card reference onto an unrelated family (e.g.
  a table, a form control, a media embed) — its primitives and props conventions won't apply.
  Do steps 4–5 from scratch instead, using the same method, scoped to whatever package the closest
  sibling component lives in.

## 4. Find the closest existing implementation as a template (generic, if no reference matched)

Never invent structure from scratch. Search the relevant package under `packages/components/` for
the closest existing variant/sibling to the node you're building — even an imperfect match beats
guessing. Read its full set of source files (component body, its props type, any per-size/variant
constants) and note which shared building blocks (other `@design-system/*` packages) it composes
from.

## 5. Map Figma layer names onto library primitives (generic, if no reference matched)

Figma layer naming in this file is consistent and semantic — trust it. Match each layer to the
closest structural primitive or shared component the sibling implementation used, and reproduce
the **order** of children exactly as Figma has them — that order is the real spec, more reliable
than guessing from a similar-but-not-identical sibling component.

## 6. Build the full component, not just JSX

Deliver the same set of files a real component of that family has in this repo — check the
closest sibling's folder, don't assume (for cards: a new orientation is `<name>.types.ts` +
`<name>.constants.ts` + `<name>.tsx` under `src/lib/default/`, with no per-folder `index.ts`; a new
type is a single wrapper `.tsx` — see `references/cards.md`). Gate every optional section behind a `has*` boolean, matching the sibling's
convention.

**Write a real JSDoc block above the component, documenting every prop** — follow the style
already used by sibling components in this repo (see e.g. `card-overlay.tsx`'s `@description`/
`@param`/`@example` block): a one/two-line `@description` of what the component renders, then one
`@param` line per top-level prop explaining what it does and, for non-obvious ones, why it exists
or what picking a given value changes visually. Copy the explanation of a prop from the closest
sibling when it's the same prop (e.g. `surface`, `elevation`, `interaction`) — don't reword
correct documentation just to sound original.

**If you can't confidently explain what a prop does or why it exists, don't invent a description
for it — ask the user.** This applies to: props on the closest sibling that you're carrying over
into the new component without being sure of their exact effect, and any prop whose purpose can't
be inferred from its type, the Figma node, or the sibling's own JSDoc/usage in its `.tsx` body.
Guessing a plausible-sounding docstring is worse than an honest question, because a wrong docstring
looks authoritative and will be trusted by whoever reads it next.

## 7. Build a Storybook story, if the family has existing ones

If sibling components in the same package have `*.stories.tsx` files under `src/stories/`, build one
for the new component too — don't skip this just because it wasn't explicitly asked for; it's part
of delivering "the same set of files a real component of that family has" (step 6). Load
`references/storybook.md` now (no such file: take the pattern from the sibling's story) — it has the full pattern (the `Props` vs `Storybook (mock data)`
args split, `Visibility`/`Values` subcategories, shared story helpers, file shape, and known
gotchas), taken from `cards/src/stories/`. Use that pattern as-is; don't substitute a different
approach (e.g. fixed per-state stories, or relying on Storybook's autogenerated controls) unless the
user explicitly asks for something else.

If no sibling story exists anywhere in the package (first component in a brand-new family), ask the
user whether they still want a story — don't invent the convention from scratch for a family that
has never had one.

## 8. Flag integration gaps — don't silently paper over them

- Check whether the package's public `index.ts` actually exports the new component — implemented-
  but-not-exported components have existed in this codebase. Call this out explicitly rather than
  assuming the import path works.
- Check narrow TS unions the new variant might not fit (e.g. a closed string-literal union that
  doesn't yet include your new variant's value). Say so, offer to fix it, don't quietly work around
  it with `as any`.
- **Before handing over code, verify every import actually resolves** — for each `import { X }
  from '@design-system/y'` you write, grep that package's `index.ts` (or the file you sourced the
  primitive from) to confirm `X` is really exported from there, not just defined somewhere inside
  `src/lib/`. Don't rely on memory of what a sibling component imported; the sibling might depend
  on an internal path (`@design-system/y/src/lib/...`) that isn't part of the public API either —
  flag that too if you see it.

## 9. Ask before writing to the design-system repo

This skill produces code to hand to the user (in chat) by default. Only write files into the
design-system repo (or add exports) if the user explicitly asks — treat it like any other repo you
don't own by default. Inside `/ticket` the user's yes to the plan is that request: write the files in the ticket's
worktree, and put the questions of the steps above into the plan.

## Adding a new family reference

When you do steps 4–5 from scratch for a family that doesn't have a `references/*.md` yet, and it
turns out to have real recurring structure (shared primitives, a consistent props shape), consider
writing a new `references/<family>.md` file (same shape as `references/cards.md`) so the next
session doesn't redo the discovery work — but only propose this to the user, don't add it silently.
