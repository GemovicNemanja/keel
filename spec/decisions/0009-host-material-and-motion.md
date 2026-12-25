# 0009 Glass over the host's material, and motion as design data

- **Status:** proposed, waiting for the owner's sign-off
- **Date:** 2026-12-24
- **Gates:** Decisions, Design, Public API, Plan
- **Supersedes:** in record 0001, decision 3's "with solid fallbacks under Reduce Transparency and Increase Contrast" for the menu panel, and decision 5's example of the macOS 26 glass material

## Context

The menu panel drew its own material: on macOS 26 a Liquid Glass effect, on macOS 15 a behind-window visual effect view, each under the configured tint, inside its own corner, border, light and shadow. A consumer had to take away the material the system's menu bar panel draws, so the two did not stack. In a running menu bar app the result read as flat and opaque: the panel showed one uniform colour from edge to edge, and the segmented switch, whose tints were right, looked solid over it. A Liquid Glass effect drawn in a window whose own material was taken away has nothing behind it to show.

The menu the owner approved for the founding consumers is drawn the other way: it sits in the system's own panel, which draws the material, the corner, the edge and the shadow, and the app lays only its tint over it. Under Increase Contrast that menu thickens its tint rather than going solid; only its switch goes solid. It also has a motion system: five tokens with springs that carry velocity, Reduce Motion fallbacks, and a list of what is never animated. Keel had no motion at all.

The owner asked for Keel to hold everything the founding consumers' Mac interfaces need, so each can draw with Keel alone, starting with this glass and this motion.

## Options

1. **Keep drawing Keel's own material** and find why it renders flat in a menu bar panel. It depends on how the system composites a cleared window, which differs between releases and cannot be proven offscreen.
2. **Lay the tint over the host's material**, as the approved menu does. Nothing needs an API newer than macOS 15; offscreen drawing keeps its backdrop stand-in.
3. **Motion as Swift constants** beside the components, or **motion as design data** in the configuration, like every other value.

## Decision

- **Glass lies over the host's material.** In an app the menu panel lays `glass.menu-panel.fill` over the material of the system's panel that holds it, and draws no material, corner, border, light or shadow of its own; the app leaves that material in place. Over an offscreen backdrop Keel draws the corner, border, light and shadow itself, as before. The macOS 26 path and its macOS 15 fallback are removed; nothing in `KeelDesign` needs a newer API than macOS 15. (`spec/design/README.md` section 7.4.)
- **Increase Contrast thickens the panel and makes the switch solid.** The panel stays glass and reads its contrast appearance's values; the default gives `fill` a 0.85 opacity and `border` the control edge. Reduce Transparency and a surface the design does not list still draw solid.
- **Motion is design data.** A `motion` group in the configuration holds the five tokens' springs, the pressed look, the Reduce Motion fades, the tooltip's fades, the distances an arriving view travels and a loader's period, with two new token types, fraction and duration. `KeelDesign` resolves every animation from them and names a token for each; a test refuses any other spring, curve or duration in its sources. (`spec/design/README.md` section 7.5.)
- **The whole motion system lands at once,** the loader's turn included, although the first consumer's menu has no loader yet: the second founding consumer draws one, and the owner asked for Keel to hold what both need. This is the one exception to record 0004 here, and it is named in the pull request's sign-off.

## Why

- The approved look is the system's own panel with a tint; drawing a second material over or instead of it is what made it flat.
- Motion values are as much a part of a design language as its colours; an app that wants slower or calmer motion changes data, not code, and every consumer reads the same values.
- Removing the macOS 26 path removes the only piece that needed a newer API, so both floors are the same code.

## Consequences

- A consumer that cleared its menu bar panel's material must stop doing so. This is a behaviour change, so the release that carries it is a breaking one, with migration notes in `CHANGELOG.md`.
- `PLAN.md` §2.1, §3.3, §3.4 and §5.3 describe the panel and the motion as this record does.
