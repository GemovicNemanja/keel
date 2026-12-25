# 0010 Window management for a menu bar app

- **Status:** proposed, waiting for the owner's sign-off
- **Date:** 2026-12-24
- **Gates:** Decisions, Plan, Public API
- **Supersedes:** in record 0002, "window raising rules" in the list of what stays in each product

## Context

A menu bar app is an accessory app: it has no Dock icon and no main menu, and macOS treats its windows differently from a regular app's. A window it opens from the menu bar panel comes up behind the app the person was in unless the app activates ahead of it; after a system dialog such as an authentication prompt, macOS hands the keyboard back to the app that was active before, and the window that asked came back behind that app's windows or blinked; when one of its windows closes, AppKit hands the keyboard to no other window of the app; a window opened from another one opens on whichever screen the system ranks first, not beside it. Each of these was found and fixed in a founding consumer's shell, with tests on stand-ins for every case, over many releases.

Record 0002 left window raising rules in each product, because the study read them as one product's model. Moving that shell onto Keel showed they are not: the rules take only which window to show, which to raise and which the person closed, and decide nothing from the product's state. A second menu bar app without them meets every one of the same faults again. The owner asked for Keel to hold every generic piece of the founding consumers' Mac interfaces, so that each can move onto Keel without losing anything.

## Options

1. **Leave them in each product,** as record 0002 says. Each app keeps its own copy of the hardest AppKit behaviour it has, and a fix found in one never reaches the other.
2. **A new package** for windows. It would hold one file's worth of AppKit edges beside a package that already holds the app's other edges with the system, and would add a product, a budget and a set of rules for little separation.
3. **`KeelMacEdge`,** which already holds the app's edges with the system (the hot key, the login item, the move to Applications) and depends on no other Keel product.

## Decision

Option 3. `KeelMacEdge` holds window management for a menu bar app, as `spec/windows/README.md` specifies it:

- **The follower.** `WindowFollower` opens one window per surface the app declares (`WindowSurface`), draws each snapshot's view in it (`WindowView`, `WindowSnapshot`), fits its frame, brings it forward and closes it. The app keeps no window of its own choosing: a window shows while a snapshot holds its view and closes only when one names it closed.
- **Placement.** Every frame is the placement's: as tall as the content and no taller than the app's bound or the screen less a margin, centred a quarter above the middle when new, cascaded from an open window it would cover, on the screen of the window the person's press was in (`ActionOrigin`), and refitted at the next turn whenever the content's own size changes.
- **The keyboard.** A raised window activates the app ahead of the app in front and is made key again once the activation completes; the window whose press showed a system dialog floats above other apps until the dialog answers (`WindowFront`); a window that closes with the keyboard hands it to the next.
- **Values.** The bound, the margin and the cascade step are the app's arguments (`WindowBounds`): `KeelMacEdge` depends on no other Keel product, so it reads no design value.

`KeelMacEdge` imports SwiftUI for the window's hosting view. The rest of what record 0002 lists as staying in each product still stays, the menu bar host among it.

## Why

- The rules are generic: they take keys, views and closures, and every one of them holds for any accessory app on the macOS versions Keel supports.
- Each rule was a fault a person saw; the cases that prove them travel with the code, so a second app gets the fixes and their tests together.
- `KeelMacEdge` already is the package of the app's edges with the system, so no product is added and no new dependency between products appears.

## Consequences

- `PLAN.md` §2.1's `KeelMacEdge` row, its budget in `scripts/budgets.tsv`, §2.2's areas and the ticket table say so; `spec/windows/` is the contract.
- `KeelMacEdge`'s `AGENTS.md` lists SwiftUI among its frameworks and the window management among its purposes.
- An app that adopts the follower stops opening, raising and closing its windows itself; what each window shows, its words and when to raise or close it stay the app's.
