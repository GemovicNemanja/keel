# Design configuration

Keel's look is data. One JSON file defines every colour, type size, line height, letter spacing, space, radius, shadow, brand and glass value an app draws with, and the rule for which surfaces are glass. This folder is the contract for that file.

| File | What it is |
|---|---|
| `README.md` | This contract: the layers, the format, merging, aliases, appearances, validation, versioning and the consumers. |
| `accessibility.md` | What every part keeps for a screen reader, the keyboard, the pointer and the accessibility settings, and the test that holds each rule. |
| `design.schema.json` | The JSON Schema (2020-12) of one configuration file, default or override. |
| `default.json` | Keel's default configuration. Every app that imports Keel draws with it unless it overrides values. |
| `examples/` | Override files: `one-colour.json`, `accent-and-radius.json`, `dark-only-language.json`. |
| `fixtures/` | Inputs (default plus override) with expected diagnostics and resolved values, which Keel's tests load. |

## 1. Layers

- **The default.** Keel ships one configuration, `default.json`. An app that registers nothing draws with it.
- **The app's file.** An app may register one configuration file of its own, in the same format. Every value present in it overrides the default; every value it leaves out is read from the default. An override can be a single colour in a single appearance or a whole design language.
- **Nothing else.** There are two layers, never more: the default and at most one registered file. A later registration replaces the earlier one; it does not stack on it.
- **Immediately.** The app registers its file at launch, before its first scene is built, so the first frame already draws with it. Resolution is synchronous and has no side effects beyond the diagnostics it returns. Every view reads the resolved values from the SwiftUI environment (section 10), so a new registration redraws every view at once, with no relaunch.
- **Live in debug builds.** When Keel is compiled with the `DEBUG` condition, a file registered by URL is watched: each change to it is read, validated and resolved again, and the new values replace the old ones in the running app. A change that makes the file unreadable or refused (half-written JSON, for example) keeps the last good resolution and reports its diagnostics. Release builds read the file once, at registration, and never watch it.

## 2. The file

A configuration file is one JSON object, UTF-8, with these top-level members:

| Member | Required | Meaning |
|---|---|---|
| `formatVersion` | yes | The format version, an integer. This document defines version `1`. |
| `$schema` | no | A path or URL to the schema, for editors. Never merged. |
| `description` | no | What the file is, for people. Never merged. |
| `appearances` | no | The appearances the design supports: `["light", "dark"]`, `["light"]` or `["dark"]`. |
| `color`, `data`, `type`, `space`, `radius`, `shadow`, `brand`, `glass`, `motion` | no | Groups of tokens (section 7). |

**Keys and key paths.** A group is an object of keys; a leaf is a key that holds a token. A key path joins keys with dots from the top: `color.edge`, `type.size.body`, `glass.menu-panel.solid.fill`. Keys are lowercase with hyphens, or digits (`space.12`). The set of key paths and the token type of each is fixed by the schema; a file cannot add keys.

**Token types.**

| Type | Plain value | Notes |
|---|---|---|
| colour | `"#rrggbb"`, `"#rrggbbaa"` (alpha as a byte), an alias, or a tint `{ "color": <hex or alias>, "opacity": 0-1 }` | sRGB. A tint multiplies the colour's alpha by `opacity`. |
| dimension | a number of points, at least 0, or an alias | Sizes, spaces, radii, blur. |
| factor | a number at least 0, or an alias | Unitless multipliers (`glass.backdrop-saturation`, `type.line-height.*`). |
| fraction | a number from 0 to 1, or an alias | An opacity or a spring's bounce (`motion.pressed-opacity`). |
| duration | a number of seconds, at least 0, or an alias | How long a motion takes (`motion.fade`). |
| tracking | a number of points, negative to tighten, or an alias | Letter spacing (`type.tracking.*`). |
| weight | an integer 1-1000, or an alias | 400 is regular, 700 bold. |
| shadow | `{ "x", "y", "blur", "spread", "color" }` (numbers in points and a plain colour), or an alias | A drop shadow. |
| heat levels | an array of five opacities, each above 0 and at most 1, strictly ascending | Section 7.2. |
| step levels | an array of six levels, each above 0 and below 1, strictly ascending | Section 7.2. |
| family | an array of font family names, at least one | First available wins. `system-ui` and `ui-monospace` name the platform's own faces. |
| list | an array of names from a fixed set, no repeats | `appearances`, `data.hue-order`, `glass.surfaces`. |

**Appearances.** There are four: `light`, `dark`, `light-contrast` and `dark-contrast`. The contrast appearances are the base appearance with the system's Increase Contrast setting on.

A leaf value is either **plain**, the same in every appearance, or an **appearance object** whose members are named by appearance and hold plain values: `{ "light": "#f1f5f9", "dark": "#12151b" }`. Reading a leaf in appearance A takes the plain value, or else member A, or else, for a contrast appearance, the member of its base appearance. The keys of type family and list (`appearances`, `data.hue-order`, `type.family.*`, `glass.surfaces`) are appearance-independent: they take plain values only.

An appearance object and a tint or shadow are told apart by their member names: an object at a colour key with a `color` member is a tint, an object at a shadow key with any of `x`, `y`, `blur`, `spread` or `color` is a shadow, and any other object is an appearance object.

## 3. Merging

Merging the app's file (O) over the default (D) gives one merged configuration M. It is defined per key path:

1. **Groups merge by key.** For a group in O, each of its keys is merged into the same group of D, recursively. A key O does not name keeps D's value.
2. **Plain values replace.** A plain leaf in O replaces D's leaf whole, in every appearance, contrast members included.
3. **Appearance objects merge by member.** For an appearance object in O, D's leaf is first written as an appearance object (a plain value P becomes `{ "light": P, "dark": P }`), then each member O names replaces or adds that member. Members O leaves out keep D's members. So `{ "dark": "#3a4252" }` changes dark only, and dark with Increase Contrast too, unless D has a `dark-contrast` member, which then stays.
4. **Arrays replace.** An array is a leaf: O's array replaces D's whole, never element by element (`data.heat-levels`, `data.step-levels`, `data.hue-order`, `type.family.*`, `glass.surfaces`, `appearances`).
5. **Tints and shadows replace.** A tint or a shadow is one plain value: O's replaces D's whole, never member by member.
6. **Invalid means absent.** A value of O that fails validation (section 6) takes no part in the merge: its key keeps D's value. Validation is per value, so one bad value never discards the rest of the file.

The merge is the same for every consumer and every platform; `fixtures/merge-rules.json` checks it.

## 4. Aliases

An alias is a string `"{key.path}"` in place of a plain value: `"data": { "grid": "{color.edge}" }`. It names another leaf of the same token type.

- **Late binding.** Aliases are resolved after merging, in the appearance being read. So when an app overrides `color.edge`, every key that aliases it (`data.grid`, `data.missing-ring`, the solid borders of the glass surfaces) follows without being named. `fixtures/one-colour.json` checks it.
- **Overriding an aliased key.** A plain value or an appearance member in O at an aliased key replaces the alias where it applies: `"grid": { "dark": "#222222" }` fixes dark (and dark with Increase Contrast) to that colour and leaves the light alias in place. A new alias at that key re-points it: `"goal": "{color.muted}"`. `fixtures/alias-override.json` checks both.
- **Tints of aliases.** A tint's `color` may be an alias: `{ "color": "{color.accent}", "opacity": 0.16 }` follows the accent. Alpha multiplies along a chain: an alias to a tinted value, tinted again, takes both opacities.
- **Chains** are allowed and resolve to the end. A chain that returns to a key on it is a cycle.
- **Allowed types.** Aliases point at colour, dimension, factor, fraction, duration, tracking, weight and shadow leaves, of the same type as the key that holds them. Arrays cannot be aliased and cannot hold aliases.
- **Failures.** An alias whose target is not a leaf (`alias_unknown_target`), whose target has another type (`alias_type_mismatch`), or that is part of a cycle (`alias_cycle`) is dropped if it came from O, and its key keeps D's value in that appearance; resolution then runs again. For a cycle, every value of O on the cycle is dropped. The default never fails to resolve on its own (section 5), so this always ends.

## 5. Resolution

Resolving M in one appearance gives one plain value per key path, with no aliases left:

- **Colours** resolve to red, green and blue bytes and an alpha between 0 and 1. The alpha of `#rrggbbaa` is `aa / 255`; each tint along the way multiplies it by its opacity. The canonical text form, which fixtures compare, is lowercase `#rrggbbaa` with `aa = floor(alpha * 255 + 0.5 + 1e-9)`. Drawing code uses the alpha itself, unrounded.
- **Heat ramps** are derived, never written: `data.heat.<hue>` is that hue five times, its alpha multiplied by each of `data.heat-levels` in turn. Writing a `data.heat` key in a file is an unknown key.
- **Solid steps** are derived, never written: `data.step.<hue>` is six colours, that hue laid over `color.surface` of the same appearance at each of `data.step-levels` in turn, never a tint. With the hue's alpha times the level as *a* and the surface's alpha as *s*, a step's alpha is *a* + *s*(1 − *a*), unrounded, and each of its channels is (hue × *a* + surface × *s*(1 − *a*)) divided by that alpha, rounded half up to a byte (`floor(x + 0.5 + 1e-9)`); a step whose alpha is 0 is transparent black. Over an opaque surface every step is opaque. Steps are derived after merging and alias resolution, so they follow an overridden hue, surface or level list. The full step is `data.hue.<hue>` itself. Writing a `data.step` key in a file is an unknown key.
- **Every other type** resolves to its plain value; a shadow's colour resolves as a colour.
- **The default is complete.** `default.json` names every key path the schema defines, and resolves in all four appearances with no diagnostics. Keel's tests check both; the merged configuration therefore always has a value at every key in every appearance.
- **Supported appearances.** When the resolved `appearances` holds one appearance, the app always draws it (KeelDesign sets the window and view colour scheme), and Increase Contrast still selects its contrast appearance. Values for an appearance a design does not support are kept but never drawn.

## 6. Validation and diagnostics

Keel validates the app's file when it is registered, and the default in its own tests. Each problem is one diagnostic:

| Code | Severity | Raised when | Effect |
|---|---|---|---|
| `file_unreadable` | error | The registered URL cannot be read. | The file is refused; the default applies alone. |
| `json_invalid` | error | The bytes are not one JSON object in UTF-8. | Refused. |
| `format_version_missing` | error | `formatVersion` is absent. | Refused. |
| `format_version_unsupported` | error | `formatVersion` is not a version this Keel reads. | Refused. |
| `unknown_key` | warning | A key the schema does not define, at any depth. | Ignored. |
| `unknown_appearance` | warning | An appearance object member that is not one of the four appearances. | That member is ignored. |
| `type_mismatch` | error | A value of the wrong JSON shape for its key: a string where a number belongs, an appearance object at an appearance-independent key, a non-object where a group belongs. | That value is dropped. |
| `value_out_of_range` | error | The right shape but an invalid value: an opacity outside 0-1, a negative dimension, a weight outside 1-1000, heat levels not five or not strictly ascending, step levels not six, not strictly ascending or not between 0 and 1 exclusive, an unknown or repeated name in a list, an empty `appearances` or family. | That value is dropped. |
| `alias_unknown_target` | error | An alias names no leaf. | Dropped (section 4). |
| `alias_type_mismatch` | error | An alias names a leaf of another type. | Dropped. |
| `alias_cycle` | error | An alias is on a cycle. | Every value of the app's file on the cycle is dropped. |

A diagnostic carries its `severity`, `code`, the key `path` (`formatVersion` for the two format-version codes, empty for `file_unreadable` and `json_invalid`) and, for one appearance member, its `appearance`. Registration returns them. Debug builds also print each one to the console through `os.Logger` (subsystem the app's bundle identifier, category `design`); release builds log errors only. No diagnostic is ever shown to the person using the app, and none stops the app: the worst case is the default.

The schema checks every shape, range and name rule above that JSON Schema can express. Strictly ascending heat and step levels, alias targets, alias types and cycles are checked by Keel's resolver only. A consumer that validates with the schema alone treats each schema failure inside a value as that value being absent, exactly as section 3 rule 6 says, and must refuse a whole file only for the four refusal codes.

## 7. The tokens

Values live in `default.json` only; this section says what each key is for. Section 9 says why the canvas names are not recorded here.

### 7.1 Colour roles (`color.*`)

| Key | Its job |
|---|---|
| `canvas` | A window's ground, under its panels. |
| `surface` | A panel, a secondary button, a title bar and a footer; the menu panel where glass is off. |
| `inset` | Code and output lines, a notice, a segmented switch's track where glass is off. |
| `raised` | A selected row, a tile, an off switch's track, a neutral badge. |
| `edge` | Every hairline: a panel's border, rules, dividers. |
| `control-edge` | The border of a secondary or small button and of a field; an off switch's knob. |
| `ink` | Titles and strong words. |
| `body` | Values, sentences, a button's label. |
| `muted` | Labels, captions, meta lines, glyphs that carry no state. |
| `action`, `action-text` | The primary button and an on switch's track, and the text and knob on it. |
| `accent`, `accent-bg` | The interface's one hue, for focus and selection marks, and its tinted background. |
| `ok`, `ok-bg` | Success or a met state, and its badge fill. |
| `warn`, `warn-bg` | Needs attention, and its badge fill. |
| `danger`, `danger-bg` | Failure or a destructive word, and its badge fill. |
| `danger-border` | A danger panel's border. |
| `danger-fill`, `on-danger` | A destructive button's fill, and the text on it. |
| `paper-border`, `paper-ink` | Words the app quotes from a source it does not check, set apart from its own: the border around them and their ink. They keep one value in every appearance, on the light ground the quote keeps. |

### 7.2 Data (`data.*`)

| Key | Its job |
|---|---|
| `hue.sky`, `hue.blue`, `hue.indigo`, `hue.violet`, `hue.pink`, `hue.fuchsia`, `hue.teal`, `hue.cyan`, `hue.green`, `hue.lime` | The ten hue families that tell series apart, in hue order: the same family in light and dark, each at least 3 to 1 against `color.surface` and against `data.empty` at full strength, and 2 to 1 against `color.surface` at its 60 percent step, in the default. A hue never carries a judgement and is never used for text. The accent, the status tones and the interface greys are never a hue. |
| `hue.amber`, `hue.orange`, `hue.slate` | The three earlier hues, deprecated: they still read and resolve, with their steps and heat ramps, but are no family and stand outside the default `hue-order`. Orange is close to `over`, slate to the interface greys. |
| `hue-order` | The order in which a writer picks a hue for a new series. The default lists the ten families in hue order. |
| `heat-levels` | The five opacities of a heat ramp; each hue's ramp is derived from it (section 5). |
| `step-levels` | The six levels of the solid steps, named by their default percent (16, 28, 48, 60, 68 and 84); each hue's steps are derived from it over `color.surface` (section 5). |
| `grid` | Chart grid lines and axes. Default: an alias of `color.edge`. |
| `goal` | A goal or reference line. Default: an alias of `color.control-edge`. |
| `missing` | The fill of a missing value. Default: an alias of `color.inset`. |
| `missing-ring` | The outline of a missing value. Default: an alias of `color.edge`. |
| `empty` | An empty track or cell. Default: an alias of `color.raised`. |
| `over` | The fill of the part of a value past its limit. It is never a hue and never used for text, which takes `color.warn`. Default: its own colour in light; in dark an alias of `color.warn`. |

### 7.3 Type, space, radius and shadow

| Keys | Their job |
|---|---|
| `type.family.text`, `type.family.mono` | The text face and the face for quoted data. Keel bundles the default text face's files and registers them at launch; when no listed family is available the platform's system face is used. |
| `type.size.display`, `title`, `metric`, `heading`, `body`, `caption`, `section`, `mono` | The type scale in points: a display number, a window's or sheet's title, a metric's value, a panel heading, body text, captions and meta lines, uppercase section labels, quoted data. |
| `type.weight.regular`, `medium`, `semibold`, `bold` | The four weights the design uses. |
| `type.line-height.display`, `tight`, `heading`, `standard`, `normal`, `relaxed`, `notice`, `code` | Line heights as multiples of the size: a display line, a title's, a dialog's heading, every line that names no other, a footer's note, a summary or a sentence in a panel, a notice's words, a line of code or output. A line box never stands shorter than the face's own line. |
| `type.tracking.display`, `title`, `wordmark` | Letter spacing in points: display text, a title, a wordmark. Other text is not tracked. |
| `space.2` to `space.24` | The spacing scale, named by its default value in points. |
| `radius.sm`, `md`, `lg`, `xl` | Corner radii: a badge, a button or row or field, a panel, a large card. |
| `shadow.floating` | The shadow under a floating panel (the menu panel). |
| `shadow.selected` | The shadow under a selected segment of a segmented switch. |
| `shadow.tooltip` | The shadow under a tooltip card. |

### 7.4 Glass (`glass.*`)

**The glass rule.** `glass.surfaces` lists the surfaces drawn as glass. Keel knows two: `menu-panel`, the panel opened from the menu bar icon, and `menu-switch`, the segmented switch inside it. The default lists both. Every other surface (windows, sheets, popovers, floating panels, controls in windows) is always solid and takes its colours from `color.*`; no key makes it glass. An app turns glass off by setting `"surfaces": []`.

| Keys | Their job |
|---|---|
| `backdrop-blur`, `backdrop-saturation` | The blur radius and saturation of what shows through glass, where Keel draws the material itself (offscreen snapshots). |
| `menu-panel.fill`, `border`, `highlight` | The panel's tint over the material, its 1 point border, and its 1 point light along the top edge inside the border. The default fill is `color.surface` at an opacity, so it follows the surface. |
| `menu-panel.shadow`, `radius` | The panel's shadow and corner where Keel draws the panel's shape itself; the system's own panel keeps its own. |
| `menu-panel.solid.fill`, `solid.border` | The panel where it is solid. No highlight is drawn. |
| `menu-switch.track`, `track-border`, `track-highlight` | The switch's track tint, border and top light. The switch is a capsule. |
| `menu-switch.selected`, `selected-border`, `selected-highlight`, `selected-shadow` | The selected segment's fill, border, top light and shadow. |
| `menu-switch.solid.track`, `track-border`, `selected`, `selected-border` | The switch where it is solid. No highlight or shadow is drawn. |

**Where the material comes from.** The menu panel sits in the system's own menu bar panel, as the system's menu bar menus do. That panel draws the material, the corner, the edge and the shadow; Keel lays only `menu-panel.fill` over it, and the panel's rows, tiles, badges and buttons keep their own fills over that. The app leaves the system's material in place: a panel whose material is taken away shows the tint over nothing, flat and opaque. Offscreen drawing has no desktop and no system panel, so there a fixed backdrop, blurred by `backdrop-blur` and saturated by `backdrop-saturation`, stands in for the material, and Keel draws the panel's corner (`radius`), `border`, `highlight` and `shadow` itself. The segmented switch lays its tints, borders and lights over the panel's ground in both cases. Nothing here needs an API newer than macOS 15.

**When glass is solid.**

| Setting | Menu panel | Segmented switch |
|---|---|---|
| The surface is not in `glass.surfaces` | Its `solid` values. | Its `solid` values. |
| Reduce Transparency | Its `solid` values: `solid.fill` over the system's material, which then draws opaque itself. | Its `solid` values. |
| Increase Contrast | Glass, with the contrast appearance's values: the default thickens `fill` to 0.85 opacity and gives `border` the control edge (`color.control-edge`), so the tint reads as nearly solid. | Its `solid` values. |

### 7.5 Motion (`motion.*`)

Five tokens say what a motion is for; every animation a consumer draws with `KeelDesign` names one. Springs carry what is interrupted on to its new target with the velocity it had, so nothing waits for a motion to end before the person can act. Reduce Motion replaces every spring with a short fade; opacity is not motion, so a fade and a pressed button's dimming stay.

| Token | What moves | Its motion | With Reduce Motion |
|---|---|---|---|
| select | An indicator travelling between options: a segmented switch's selected segment. | Two springs, one per edge: the edge in the direction of travel on `select-front`, the other on `select-back`, so the segment stretches toward where it goes and settles as its back edge catches up. The words under it hold still: each segment is as wide selected as not, and each word's ink and weight crossfade on `state`. | The segment fades out where it was and in where it lands, over `fade`. |
| state | A control or mark changing in place: a knob, a check, a chip, a count. A count's changed digits roll. | `state`. | A crossfade over `fade`. |
| reveal | Something appearing in place: a question, an editor, an in-panel sheet, a page. | In on `reveal-in`, coming `drop` down from its edge while it fades in; out on `reveal-out`, a fade. A page fades in where the last one was, which leaves at once. | In over `fade`, out over `fade-out`, fades only. |
| list | Rows inserted or removed, and their siblings closing the gap. | `list`; an inserted row comes `rise` down from its edge while it fades in, a removed one fades out. | A fade over `fade`. |
| press | A button's pressed look. | Pressing is instant; the button dims to `pressed-opacity` and eases back over `press-release` on release. | The same. |

| Keys | Their job |
|---|---|
| `select-front`, `select-back`, `state`, `reveal-in`, `reveal-out`, `list` | The springs, each a `duration` and a `bounce`. Only `select-front` bounces; every exit is quicker than its entrance, and small things move faster than large ones. |
| `pressed-opacity`, `press-release` | A pressed button's opacity, and how long it takes to come back. |
| `fade`, `fade-out` | Reduce Motion's crossfade, and its exit for what appeared in place. |
| `tooltip-in`, `tooltip-out` | The tooltip card's fade in and out; the card never moves. |
| `rise`, `drop` | How far an inserted row and a revealed view come from, in points. |
| `spin-period` | One turn of a running loader, linear; still under Reduce Motion. |

**Never animated:** keyboard focus moving between rows, hover, a running time, the colours when the appearance flips, and a window or the menu panel opening. A view that would otherwise follow a change around it takes `keelStill()`. A whole state published at once is never wrapped in an animation, since that would animate every colour, size and word in it.

### 7.6 Brand (`brand.*`)

An app's mark is its own drawing, in two tones of one ink: its back parts are drawn first and its front parts cross over them. Its wordmark is two parts of one word set directly one after the other, the first in the bold weight and the rest in the regular one. The app supplies the drawings and the words; these keys give their colours.

| Key | Its job |
|---|---|
| `mark` | The mark's front parts. Default: an alias of `color.ink`. |
| `mark-back` | The mark's back parts. Default: `color.ink` at 40 percent. |
| `wordmark` | The wordmark's strong part. Default: an alias of `color.ink`. |
| `wordmark-rest` | The rest of the wordmark. Default: an alias of `color.muted`; a wordmark in one ink sets it to `{color.ink}`. |

The mark stands bare, with no tile, border or corner; the tile of an app icon is the icon's, never these keys'. A lockup sets the mark, then `space.8`, then the wordmark on one line, and is read as one header named for the app.

## 8. Versioning

- **`formatVersion`** is an integer in every file, independent of Keel's release version. This document is version 1.
- **Additive changes keep the version:** a new key, a new token, a new appearance-independent list member. An older file stays valid; a newer file read by an older Keel gets `unknown_key` warnings for the new keys and keeps the rest.
- **Breaking changes raise it:** removing or renaming a key, changing a key's type or meaning, changing the merge, alias or resolution rules. Each raise is a section of this document that maps every version-N file to version N+1, with fixtures for the mapping.
- **Keel reads every version it has published,** mapping older files forward on load, so an app's file never stops working because Keel moved on. A file newer than the running Keel is refused (`format_version_unsupported`) and the default applies.
- **Default changes are releases.** A changed value in `default.json` changes every app that does not override it, so it is listed in Keel's changelog, and a changed expected value in `fixtures/` is a breaking change for consumers' tests.

## 9. Names on the canvas

Keel's keys are neutral. The canvas that the default values come from, and the apps that draw with them, use their own names for the same values; the record mapping every key to the canvas token and the app names it was seeded from names products, so the first consumer keeps it in its own plan. It is not part of this contract.

## 10. Consumers

### 10.1 Swift (KeelDesignConfig and KeelDesign)

A sketch of the public API. Names are settled in those packages' pull requests, under Keel's public API gate. The model, merge and resolver are `KeelDesignConfig` and import only Foundation, so they build and run their fixture tests on Linux; the SwiftUI layer is `KeelDesign`, Darwin only. Everything builds for macOS 15.

```swift
// KeelDesignConfig: Foundation only.
public struct DesignConfiguration: Sendable, Equatable {
    public static let keelDefault: DesignConfiguration          // default.json, bundled
    public init(data: Data) throws(DesignFileError)            // json_invalid, format_version_*
    public init(contentsOf url: URL) throws(DesignFileError)   // also file_unreadable
}

public enum DesignAppearance: String, CaseIterable, Sendable {
    case light, dark
    case lightContrast = "light-contrast", darkContrast = "dark-contrast"
}

public struct DesignDiagnostic: Sendable, Equatable {
    public enum Severity: String, Sendable { case error, warning }
    public let severity: Severity
    public let code: String          // section 6
    public let path: String          // key path (section 6)
    public let appearance: String?   // the member's name as written; unknown_appearance names an unknown one
}

public struct ResolvedDesign: Sendable, Equatable {
    public let appearances: [DesignAppearance]                 // light, dark or both
    public func tokens(_ appearance: DesignAppearance) -> DesignTokens
}

public enum DesignResolver {
    /// Pure: merges `override` over `base` and resolves every appearance.
    public static func resolve(_ override: DesignConfiguration?,
                               over base: DesignConfiguration = .keelDefault)
        -> (design: ResolvedDesign, diagnostics: [DesignDiagnostic])
}

public struct DesignTokens: Sendable, Equatable {
    public let color: ColorRoles      // canvas, surface, ..., controlEdge, onDanger
    public let data: DataTokens       // hue(_:), hueOrder, heat(_:) (five colours), step(_:_:) (DataStep), over, grid, goal, ...
    public let type: TypeTokens       // family.*, size.*, weight.*, lineHeight.*, tracking.*
    public let space: SpaceScale
    public let radius: Radii
    public let shadow: Shadows
    public let glass: GlassTokens     // surfaces, menuPanel, menuSwitch, backdrop
    public let motion: MotionTokens   // the springs (DesignSpring), fades, distances, spin period
    public let brand: BrandColors     // mark, markBack, wordmark, wordmarkRest
}

// KeelDesign: SwiftUI, Darwin only.
@MainActor public enum KeelDesign {
    /// Registers the app's file (nil: the default alone), resolves it, publishes the result
    /// to every view, and with DEBUG watches `url` and reapplies each change.
    @discardableResult public static func register(configuration url: URL?) -> [DesignDiagnostic]
    @discardableResult public static func register(configuration: DesignConfiguration?) -> [DesignDiagnostic]
    /// The resolved design in force; observable, for AppKit code and tests.
    public static var resolved: ResolvedDesign { get }
}

extension EnvironmentValues {
    /// The tokens for the view's appearance, set by `keelDesign()`.
    @Entry public var keelTokens: DesignTokens = DesignResolver.resolve(nil).design.tokens(.light)
}

extension View {
    /// Applied once at the root of each scene: reads `colorScheme` and `colorSchemeContrast`,
    /// picks the appearance, sets `keelTokens`, and fixes the colour scheme when the design
    /// supports one appearance only.
    public func keelDesign() -> some View
    /// Draws `surface` as glass or solid per section 7.4, reading
    /// `accessibilityReduceTransparency` and `colorSchemeContrast`.
    public func keelGlass(_ surface: GlassSurface) -> some View
    /// Motion per section 7.5, reading `accessibilityReduceMotion`: each names a
    /// `KeelMotionToken` (select, state, reveal, list, press).
    public func keelAnimates<V: Equatable>(_ token: KeelMotionToken, value: V) -> some View
    public func keelTransition(_ token: KeelMotionToken, from edge: VerticalEdge = .top) -> some View
    public func keelShown(_ shown: Bool, _ token: KeelMotionToken = .state) -> some View
    public func keelCrossfade<V: Hashable>(_ value: V) -> some View
    public func keelPage<K: Hashable>(_ key: K) -> some View
    public func keelNumber<V: Equatable>(_ value: V) -> some View
    public func keelPressed(_ pressed: Bool) -> some View
    public func keelSpinning() -> some View
    public func keelStill() -> some View
}
```

An app calls `KeelDesign.register(configuration:)` in its `App` initializer, or in `applicationWillFinishLaunching` for an AppKit app, with its bundled file. In debug builds it may pass the file's path in its source tree instead, so an edit there redraws the running app. The watcher observes the file's folder, because editors replace files by renaming, and coalesces bursts of events into one reload. Views read `@Environment(\.keelTokens)`; nothing reads a colour literal.

### 10.2 Type, appearance and brand in KeelDesign

These are `KeelDesign`'s, beside the sketch above.

```swift
extension DesignTokens {
    /// The AppKit face of `font(_:weight:)`, for measuring and for drawing outside SwiftUI.
    public func nsFont(_ role: TypeRole, weight: TypeWeight = .regular) -> NSFont
}

/// The appearance a person picks: the Mac's, or always light, or always dark. The raw values
/// are a settings file's words; the words a person reads are the app's.
public enum AppearancePreference: String, CaseIterable, Sendable {
    case system, light, dark
    public var colorScheme: ColorScheme? { get }          // for preferredColorScheme(_:)
    public var appearanceName: NSAppearance.Name? { get } // aqua, darkAqua, nil
    public var appearance: NSAppearance? { get }          // for NSApplication.appearance
}

/// Section 7.6, each part's colour from `brand.*`.
public struct KeelMark: View {
    public init(back: GlyphDrawing, front: GlyphDrawing, size: Double)
}
public struct KeelWordmark: View {
    public init(strong: String, rest: String, role: TypeRole = .heading,
                tracking: Double? = nil,      // nil: type.tracking.wordmark
                lineHeight: Double? = nil)    // nil: the face's own line
}
public struct KeelLockup: View {
    public init(name: String, gap: Double? = nil,  // nil: space.8
                mark: KeelMark, wordmark: KeelWordmark)
}
```

- **Line heights and letter spacing** are tokens a view passes: `keelType(.title, weight: .semibold, lineHeight: tokens.type.lineHeight.tight)` followed by `.tracking(tokens.type.tracking.title)`.
- **The appearance preference** is applied by the app where it draws: `NSApp.appearance = preference.appearance` for an AppKit app, or `preferredColorScheme(preference.colorScheme)` on a SwiftUI scene. `keelDesign()` follows the appearance the view is drawn in, so the change redraws every view, and Increase Contrast still picks the contrast appearance on top of it. Keel never stores the preference; the app keeps it where it keeps its other settings.
- **The brand.** `KeelMark` draws the app's two drawings on one square, back first; its stroke widths are the drawings' own, on their grid. `KeelWordmark` is one run of text, so a screen reader hears one word. `KeelLockup` centres the two on one line and is one accessibility element: a header labelled `name`.

### 10.3 Other languages

A consumer in another language, such as a plugin written in JavaScript, reads `default.json` and the app's file and applies sections 3 to 6 itself: the same merge, aliases, appearances and canonical colours. It validates with `design.schema.json`, refuses a file only for the four refusal codes, and treats any other invalid value as absent. It runs the `fixtures/` cases as its conformance tests; a case it fails is a bug in the consumer, never a change to the fixture. It does not need to emit Keel's exact diagnostics, but the resolved values it draws must equal the fixtures'.

## 11. Examples and fixtures

`examples/` holds three override files, each valid against the schema:

- `one-colour.json`: one colour in one appearance (the dark edge), showing that aliases of it follow.
- `accent-and-radius.json`: a new accent with an accent background that aliases it, and two radii.
- `dark-only-language.json`: a complete alternative language that supports dark only, with its own Increase Contrast values, heat levels, hue order, system face, radii and shadows, and no glass. It was written before the hue families, so it sets the eight earlier hues and leaves the five later families, the step levels and the over-limit fill to the default. It sets every other value except the five data roles, which follow its colours through the default's aliases, the space scale, which it keeps, and the glass tints and backdrop, which no surface draws while glass is off.

Each file in `fixtures/` is one case:

```json
{
  "description": "What the case proves.",
  "input": {
    "default": "../default.json",
    "override": null | { "formatVersion": 1, "...": "..." } | "../examples/<name>.json"
  },
  "expected": {
    "refused": false,
    "diagnostics": [ { "severity": "error", "code": "type_mismatch", "path": "color.surface" } ],
    "appearances": ["light", "dark"],
    "resolved": {
      "dark": { "data.grid": "#313745ff", "radius.md": 6 }
    }
  }
}
```

Paths are relative to the fixture. `diagnostics` is the exact set, in any order, and an empty array means none. `appearances` is checked when present. `resolved` lists some key paths per appearance, with colours in canonical form, shadows with a canonical colour, derived heat ramps under `data.heat.<hue>` and derived solid steps under `data.step.<hue>`; every listed value must match, and keys not listed are not checked. Keel's tests load every file in the folder through its fixture loader and fail on an empty folder.

| Fixture | Proves |
|---|---|
| `default-only.json` | Defaults, alias resolution per appearance, tints, heat ramps, contrast fallback. |
| `default-steps.json` | The ten families in hue order and every solid step in light and dark, each equal to the canvas's solid token; the over-limit fill. |
| `steps.json` | Steps derived after merging: they follow an overridden hue, surface and step levels, and a contrast appearance's base; the over-limit fill re-pointed in one appearance. |
| `one-colour.json` | A one-colour override and the aliases that follow it. |
| `accent-and-radius.json` | A tinted alias of an overridden colour; keys left out keep the default. |
| `dark-only-language.json` | One supported appearance, contrast members, replaced arrays, glass off; a file written before the hue families reads with no diagnostic, its earlier hues and order standing. |
| `alias-override.json` | Overriding an aliased key per appearance; re-pointing an alias; a tinted alias. |
| `merge-rules.json` | Member-wise merging, contrast members, a plain default split by appearance, arrays replaced. |
| `diagnostics.json` | Every per-value diagnostic, including a cycle, and that the rest of the file still applies. |
| `type-and-brand.json` | Line heights, negative and aliased letter spacing, the paper roles, the tooltip shadow, and the brand colours following the ink and the muted role. |
| `format-version-unsupported.json`, `format-version-missing.json` | Whole-file refusal. |

## 12. Where the default values come from

- **Colour roles, data, type, space and radii** are the design canvas's tokens, light and dark, with aliases kept as aliases (`data/grid` is `edge`, and so on). The dark values are the cooler blue-grey palette.
- **Glass** values are the values the owner decided for the menu bar panel (decision record 0001 fixes where glass appears): the panel's tint in each appearance, its dark border and top light, the switch's track, border, selected fill and selected border. The values that decision leaves to the canvas (the light panel's border and top light, the switch's top lights, both shadows, the panel's 16 point corner, the 40 point blur and 1.5 saturation) are read from the canvas's menu artboards. The panel's tint is written as `color.surface` at the decided opacities, which equals the decided colours in both appearances.
- **Hue families, step levels and the over-limit fill** are the canvas's chart palette: each family's full colour in light and dark, its solid step tokens, which are the full colour laid over the card surface at 16, 28, 48, 60, 68 and 84 percent and which the derived steps reproduce byte for byte, and the warn fill the canvas gives the part of a value past its limit, whose dark value is the dark warn tone. Violet is the canvas's violet family, apart from the accent. The three earlier hues keep the values they had before the families.
- **Heat levels** are the alphas of the canvas's violet heat ramp from before its charts moved to solid steps: 16, 36, 60, 84 and 100 percent.
- **Increase Contrast** values exist only for the menu panel's `fill` and `border` (section 7.4), from the approved menu's behaviour: its tint at 0.85 opacity and its border at the control edge. Every other key's contrast appearances read their base.
- **Motion** values are the motion system the owner approved for the menu bar menu: its five tokens' springs, fades, distances and the loader's period, unchanged.
- **Line heights, letter spacing, the paper roles and the tooltip shadow** are the values the canvas's window pages set on their text, their quoted words and their tooltip card, which the canvas writes on each layer rather than as tokens.
- **Brand** colours are the canvas's menu head: the mark's back parts at 40 percent of the ink, and the wordmark's rest in the muted role.
- **Not in the default:** Increase Contrast values other than the menu panel's (the canvas defines none); border and fill roles for `ok` and `warn` (the canvas defines them for `danger` only).

## 13. Components

How `KeelDesign`'s components are drawn from the tokens. Every measure is a line of the type scale plus space steps, the hairline, or the icon set's 16 point grid; no component holds a colour or a size of its own. A component takes its words, glyphs and actions from the app and decides nothing from them.

### 13.1 Buttons

`KeelButtonStyle` (`.keel(_:size:)`, and `.keel(_:size:glyph:glyphSize:)` with a leading glyph):

| Role | Fill, edge and words | Off |
|---|---|---|
| `primary` | `action` inside an `action` edge, words in `action-text` | `raised`, words in `muted` |
| `secondary` | `surface` inside `control-edge`, words in `body`; `raised` while pressed | the same frame, words in `muted` |
| `secondaryDestructive` | as `secondary`, words in `danger`: a deletion offered beside other choices | the same frame, words in `muted` |
| `destructive` | `danger-fill` inside a `danger-fill` edge, words in `on-danger` | `raised`, words in `muted` |
| `quiet` | no frame, words in `body`; `raised` while pressed | words in `muted` |
| `link` | as `quiet`, its words underlined, at `radius.sm`, `space.8` across at every size | words in `muted` |

| Size | Words | Across | Down | Glyph gap |
|---|---|---|---|---|
| `regular` | `body`, medium | `space.12` | `space.10` | `space.8` |
| `small` | `caption`, medium | `space.10` | `space.6` | `space.6` |
| `compact` | `caption`, medium | `space.8` | `space.4` | `space.6` |

Every role but `link` is at `radius.md`. A leading glyph is drawn in the words' colour, as tall as their line unless the app gives its side. `KeelIconButton` is one glyph in the `secondary` square: a 16 point glyph padded by `space.6` (`regular`), or a glyph as tall as a medium `section` line padded by `space.4` and the hairline (`compact`); its glyph is in `body` (`standard`), `ink` (`emphasized`, an action that turns something on) or `danger` (`destructive`), and in `muted` when off. Its label is what a screen reader says, followed by the app's hint; its tooltip shows the app's help, such as why it is off, or else its label.

### 13.2 Split buttons and menus

`KeelSplitButton` is one `primary` button at the regular size in two parts: the words after their glyph, `space.12` across, a hairline in `control-edge` the full height, and a 16 point chevron `space.8` across that shows the app's menu under the button. The main part runs the app's action; the chevron sets the binding the menu shows while, which the app reads to learn the menu opened. Off, both parts sit on `raised` in `muted`. A screen reader hears two buttons, both named by the words.

A menu is `KeelMenuList` (its rows on `surface`, padded by `space.6`, as wide as the app sets) holding `KeelMenuGroupLabel` (a heading at medium `section` in `muted`, `space.10` across, `space.8` above and `space.4` below), `KeelMenuItem` (a whole-width button `space.10` across and at least a `body` line plus `space.8` above and below, on `raised` at `radius.md` while it is the selected one or under the pointer) and `KeelMenuDivider` (a hairline in `edge`, `space.4` in from the sides and `space.6` from the rows). `KeelCheckbox` draws a box as tall as a medium `section` line at `radius.sm`: off on `surface` inside `control-edge`, on on `action` with a check in `action-text`; the row it sits in takes the click and says the state.

### 13.3 Badges and notices

`KeelBadge` sets its word at medium `section` on `radius.sm`, led by a glyph as tall as the word's line or a dot `space.6` across in the tone's ink. Given a size, `regular` is `space.8` across and `space.4` down with `space.6` before the word, `compact` `space.6` and `space.2` with `space.4`; without one it keeps its first form, `space.8` and `space.2` with `space.4`. Its style is `filled` (the tone's ink on its fill), `outlined` (the tone's ink on `surface` inside `edge`, the hairline inside the padding) or `remark` (a neutral word in `body` on `raised`; a toned one is filled).

`KeelNotice` given its words' line height is the notice at the top of what it speaks for: its words in the `caption` role in those lines, a 16 point glyph centred on them `space.12` before them, `space.16` across and `space.10` down; without a glyph its words sit at the top, `space.16` in on every side; the hairline sits inside the padding. Its colours are the first form's: a neutral notice on `inset` in `muted`, a toned one on its fill in `body`, a danger one inside `danger-border`.

### 13.4 Panels, tables and questions in place

- `KeelInsetPanel` holds code and output lines: on `inset` inside `edge` at `radius.lg`.
- `KeelTable` is a `KeelPanel` with a hairline in `edge` under every row but the last, its rows keyed by the app's identity. `KeelTableHeader` is a bar on `raised` over a rule inside it, its words at medium `caption` in `body`, `space.20` across and `space.10` down.
- `KeelCheckList` leads each line with a 16 point check in `ok` or a cross in `muted`, `space.10` before its words in `body`, the lines `space.12` apart; the app's words say which way each went.
- `KeelQuestionInPlace` asks before a deletion or a stop, on `danger-bg`: its title at medium `body` in `ink` over its sentence in `caption` in `body`, then the app's small buttons at its end. `KeelQuestionPlace` sets its frame: `panel` (inside `danger-border` at `radius.lg`, `space.16` in, words `space.4` apart, buttons `space.12` under them), `menu` (inside `danger-border` at `radius.md`, `space.12` across and `space.10` down, `space.2`, `space.10`), `table` (over a `danger-border` rule, `space.20` across and `space.12` down, `space.4`, `space.12`) and `window` (under a `danger-border` rule, `space.24` across and `space.12` down, `space.4`, `space.12`). A framed one has the hairline inside its padding.

### 13.5 Layout and lines of parts

- `keelRule(_:color:shown:)` draws a hairline on one side of a view, outside it, in `edge` or the colour role the app names; none while `shown` is false.
- `KeelFlowLayout` lays its subviews in rows, as many as fit, the app's space step apart across and down; one wider than the row is offered the row's width.
- `KeelPartsText` sets a line of parts in one role: words in the line's colour role, toned words in the tone's ink, accented words in `accent`, quoted data in the face for quoted data; a screen reader hears the parts joined.

### 13.6 Switches, fields, selects and chips

- `KeelSwitchLook` is a capsule as tall as its knob and `space.2` on either side, as wide as two knobs and `space.2` on either side; the knob is as tall as a `section` line at medium weight (32 by 18, a 14 point knob, at the default tokens). On, the `action` track with the knob in `action-text` at its end; off, the `raised` track inside `edge` with a knob the hairline smaller on each side, on `surface` inside a `control-edge` ring, at its start.
- `KeelSwitchButton` shows that look in a button, so the app's state says whether it is on: it runs the app's action, shows the app's help in its tooltip, and a screen reader hears its label, the toggle trait, whether it is on, and its hint.
- `keelFieldChrome(ground:)` draws a field's chrome round a text field, a secure field, a time field or a menu's label: `space.12` and the hairline across, `space.8` down, on `surface` or the colour role the app names (`canvas` or `inset` on a dark page) inside `control-edge` at `radius.md`.
- `KeelSelect` is a menu drawn as a field: its value in `ink` and a 16 point chevron in `muted`. `regular` sets the value in `body` `space.8` before the chevron, `space.12` across; `small` at medium `caption` `space.6` before it, `space.10` across. A screen reader hears its name and its value.
- `KeelToggleChip` is chosen or not, such as a day of a week: its word at medium `caption` centred in a square of 16 points and `space.6` on each side at `radius.md`; chosen on `action` in `action-text`, otherwise on `surface` inside `control-edge` in `body`. A screen reader hears its name and whether it is chosen.

### 13.7 Instants and byte counts

`KeelFormatting` writes an instant in the system's words for the now, locale, time zone and calendar its app gives it, so an instant reads alike in a window, a snapshot and a test; it reads no clock, locale or time zone of its own. Every word around an instant is the app's. `date(fromTimestamp:)` reads an RFC 3339 timestamp with or without fractional seconds; `string(timestamp:_:startsSentence:)` writes one in a form, or returns it as it is when it cannot be read. The forms (`KeelFormatting.Form`):

| Form | Today | Within one day | Within six days | Further |
|---|---|---|---|---|
| `clock` | "10:31" | as `dayAndClock` | as `dayAndClock` | as `dayAndClock` |
| `time` | "10:31" | "10:31" | "10:31" | "10:31" |
| `clockOrShortDay` | "9:00" | "Mon" | "Fri" | "Sep 8", "Sep 8, 2025" in another year |
| `day` | "today" | "tomorrow", "yesterday" | "Sunday" | "Saturday, Oct 3" |
| `dayAndClock` | "today at 7:00" | "tomorrow at 7:00" | "Sunday at 9:00" | "Saturday, Oct 3 at 10:00" |
| `shortDate` | "Sep 15" | "Sep 16" | "Sep 18" | "Sep 18, 2025" in another year |

A day is counted in the calendar's days in its time zone. Days within one of today take the system's names, capitalized when the instant starts a sentence; the time of day is the system's shortened time in every form, so a region that writes its own hour in a day and time ("09:30") still reads "9:30" beside a bare time. `bytes(_:locale:)` writes a byte count in the system's file style.

## 14. The menu

The menu opened from the menu bar icon is drawn by `KeelMenu` in `KeelDesign`, as the `menu-panel` glass surface (section 7.4). Its parts take words, glyphs, keys and actions from the app and decide nothing from them; every measure comes from the configuration, except the 20 point drawings of the icon set's tiles and the 1 point rules.

**Layout.** Top to bottom: the head over a 1 point rule in `color.edge`; the sections, one region; the foot rows in `space.8` of padding, under a rule only when sections show, since the head's rule stands for the first one. The menu is the app's width, and no taller than its bound: the app's own height (the first consumer's is 720) and never more than the visible height of the lowest screen less the app's margin above and below, since the screen the panel opens on is known only once it shows (`KeelMenuBound.tallest(screens:bound:margin:)`). While the head, sections and foot fit under the bound the menu is as tall as they are; past it, the head and the foot keep their height and the sections alone give way and scroll as one. The menu reports the height it needs at any height it is offered, so a menu bar panel sized earlier grows to rows that arrive later and shrinks when they go.

**Keyboard.** The app names, in order, every row the keyboard reaches. Down moves to the next row and Up to the previous, stopping at the first and the last; from no row, Down goes to the first and Up to the last. Return presses the row the keyboard is on and hands its key to the app. A row the keyboard reaches is scrolled into view. The keyboard's place ends each time the panel becomes key, as it opens, and resigns it, as it closes, so the menu opens with no row focused. A row answers a Command shortcut while the menu shows only when the app gives it one.

**Rows.**

| Part | What it draws |
|---|---|
| `KeelMenuRow` | The whole row is the button. While the keyboard is on it, and with `hovers` while the pointer is, it sits on `color.raised` at `radius.md`; the fill moves at once, never animated. |
| `KeelMenuHead` | The app's brand, heard as the title and a heading, an accessory at its end, and notes under them in `type.size.caption` in `color.muted`, `space.16` across and `space.12` down. Its first line keeps the app's least height, so a badge that comes and goes leaves the head's height alone. |
| `KeelMenuSection` | Rows `space.2` apart and `space.8` in from the edges, under a rule when the app asks for one. |
| `KeelMenuSectionLabel` | The section's words at `type.size.section`, medium, in `color.muted`, figures of one width, `space.8` across, `space.4` above and `space.6` below, heard as a heading. |
| `KeelMenuFootRow` | A glyph in `color.muted` as tall as the label's line, the label in `color.body`, and at the end a detail and a shortcut in `type.size.caption` in `color.muted`, the shortcut at the end of a `space.24` column; `space.8` all round. |
| `KeelMenuControlRow` | A foot row's glyph and label with a control at its end, such as the segmented switch that sets the appearance, `space.4` above and below the control; never shorter than a foot row. |
| `KeelMenuTile`, `KeelMenuTileRow` | A glyph's 20 point drawing on the app's fill at `radius.md`, `space.4` in; a row led by it, its title at medium weight in `color.ink`, its detail under it in the caption role, and a chevron, pointing down while what it leads to is open, heard as one element. |
| `KeelMenuRowGroup` | A row with a button of its own at its end, `space.10` after it, and the question that button asks, when it asks one, `space.8` under both, in place in the menu. |

**Motion.** The menu animates nothing itself: rows that join or leave, the question that opens under a row and the appearance switch's selection take the motion the app attaches to its own content.

## 15. The menu bar icon

The icon in the menu bar is an app's own drawing (a `GlyphDrawing`) drawn by `KeelDesign` as one template image, so macOS tints it with the menu bar. `KeelStatusIcon` holds its measures and its flow; an app passes its own or takes the first consumer's: a 16 point drawing, an 8 point badge reaching 1 point past the drawing's end and 2 above its top, a flow of 1.8 seconds at 30 frames a second.

- **One size in every state.** The image is the drawing with the badge's reach kept on both sides, so the drawing sits at the image's middle, where macOS centres it in the menu bar's highlight; nothing the state says, no number included, widens it.
- **States.** Idle: the solid drawing. Needs you: the badge at the image's top right, ringed by 1 point of the menu bar's own colour through a cleared band, never touching the drawing outside its square. Running: the flow, the drawing at `dim` (30%) with a solid segment `segment` (34%) of each stroked part's length travelling along it; filled parts stay dimmed. Running and needs you: the flow with the badge.
- **Frames.** One loop is drawn ahead in `loop` × `framesPerSecond` frames, frame `n` at `n / frameCount` of the way, and every image at each of `scales` (1x and 2x), each made once, so the same state always gets the same image. A tick counts as its frame from an eighth of a frame early, so a steady display's ticks never fall on a boundary and each frame stays up as long as the next; a late tick puts the frame then due.
- **Reduce Motion, and the label.** With Reduce Motion on, a run shows the still frame, the segment at `stillPhase` (a third of the way), and nothing turns. `KeelStatusIconFollower` holds the image the label draws and publishes only a new one; the app's ticker turns it while it says the flow runs, and stops when nothing runs, Reduce Motion is on or the icon leaves the menu bar, so an idle app does no work per frame. The words a screen reader hears are the app's, put on the status item's button only when they change.

## 16. Windows and long content

A window is solid (section 7.4) and as tall as its content, never taller than its bound. The bound and every window's width are the app's measures, not tokens: an app passes the width to `keelCanvas(width:)` and puts the bound in `keelTallest` for each window it hosts, its menu panel's own bound for the menu, and leaves it nil where an offscreen snapshot draws a long surface whole.

- **The canvas width.** A surface laid out by `keelCanvas(width:)` is offered exactly its width and is as tall as it is at that width. Content that cannot fit the width keeps its own width rather than being cut at both edges, so a test that measures the surface finds it. With a bound, the surface is as tall as its content while that fits and otherwise exactly the bound.
- **One scroll, the footer in view.** A window's body (`KeelScrollingBody`) is laid out whole while there is room and is otherwise the one thing that scrolls, so the title bar, a question asked in place and the footer with its buttons stay in view at the bound and on a lower screen. `KeelWindowPage` stacks them in that order and gives Escape to the app's close, which decides nothing.
- **The title bar.** Its leading slot holds `KeelWindowControls`: room for the system's controls, which a real window draws there, or three dots on the raised fill inside the edge when `keelDrawsWindowControls` is set, as snapshots set it. Its trailing slot may hold `KeelPager`, the position in the caption role between two chevrons; a chevron with nowhere to go is off in the muted role. Each chevron is named for a screen reader by the app.
- **The footer's sentence** (`KeelFooterNote`) is broken greedily in the caption role, in the muted ink or a tone's, no wider than the width the app gives.
- **Questions.** `KeelQuestion` is the small window that asks one thing: its title in the heading role, its sentence in the body role in the muted ink, why the last answer failed in the danger ink, and the app's buttons under them on the surface with no rule. The app gives each button its keyboard shortcut (the dismissal takes Escape).
- **Pages and steps.** `KeelPageHeading` is a page's line above in the caption role, its title in the title role and its summary in the body role. A window that walks through steps shows `KeelStepBar`, one capsule a step on the action fill once reached; `KeelProgressBar` fills one capsule by a fraction; `KeelNumberedStep` lists a step's number on a round badge beside its words; `KeelCardGrid` lays cards two to a row, every card as tall as the tallest. Bars are skipped by screen readers: the words beside them say where things stand.
- **The window's frame** (`KeelWindowFrame`) is drawn only where there is no window: the canvas fill at the extra large radius inside the edge.

## 17. Code, diffs and output

Code, diffs and captured output are drawn in the face for quoted data (`type.family.mono`, the `mono` size) on the inset fill, each line made inert first (`KeelText`'s `InertText.escape(_:keeping:)`, a tab kept), so a character that would draw as nothing or turn the text around shows as its escape. Line heights are the app's argument, as everywhere in `KeelDesign`.

- **Code** (`KeelCodeLines`): each line after its number in the muted ink, the numbers' column as wide as the widest number and at least `space.12`, `space.16` before the code. A line wider than its room wraps, and its rows after the first start where its text does: its leading spaces, a tab counted as four, become the indent every row keeps, and no row runs under the numbers. A screen reader reads the lines, not the numbers.
- **Diffs** (`KeelDiffLines`) draw the hunks of a `LineDiff` (`hunks(context:)`) with the two versions it compares: a removed line on `danger-bg` after a minus in `danger`, an added one on `ok-bg` after a plus in `ok`, a kept line with no mark, and the row between two hunks in the muted ink. The app gives the words (`KeelDiffWords`): a screen reader says a changed line after the word for its change, and the gap row in words. Colour never carries the change alone.
- **Output** (`KeelOutputLines`): both streams in the order the app gives them, each line kept whole after its number when it has one; while the widest line is wider than the box, the box keeps its width and scrolls across (`KeelWideLines`). A line from the error stream is in `danger` on `danger-bg` across the box and is said after the app's label for that stream; what a capture left out is in the muted ink, in the app's words. Lines arrive as they are written and are never animated.

## 18. Charts

`KeelCharts` draws a tracked value's charts with Swift Charts and SwiftUI. A chart takes plain values the app computes: buckets in order, each a value or none (`KeelChartBucket`), a goal, a data hue, the app's tick and axis words, and the words VoiceOver reads (`KeelChartWords`). It computes nothing a person reads: every value, average and trend is the app's, and so is every word.

- **Missing is not zero.** A bucket with no value is a gap: in bars an empty slot the chart's full height on `data.missing` with a dashed `data.missing-ring` outline; in a line a break, which the app may mark with a dashed rule at each missing bucket or bridge with thin dots in the hue's lighter step, with no dots of its own; in a calendar an empty square outlined in `data.missing-ring`. A logged zero is a stub `space.2` tall in the muted ink, so the two never look alike.
- **So far.** An open bucket, a period still running, is drawn in the hue's lighter step (heat ramp step 2), except where a lighter step is another series' colour (grouped bars), and VoiceOver says the app's word for it. The bucket the chart points at, such as today, is outlined in ink and its label is in ink at semibold.
- **Goals.** An "at least" goal is a dashed line in `data.goal`, with the buckets under it in the lighter step and those at or over it in the full hue. An "at most" goal is the same dashed line, and every bar keeps the full hue: the chart never judges a limit with colour. A band is the hue's lightest step behind the marks. The app's words for a goal may sit at the line's end. A goal's track (`KeelGoalBar`) and ring (`KeelGoalRing`) fill in the hue toward the goal, with a tick in `data.goal` at the goal and, when the app gives a pace, an ink tick where the value should be by now; an "at most" track fills with what is used and only past the limit takes the `warn` tone, while the app's words say what is left. Past the limit a track or ring spans what is used: the hue up to the limit, a cut `space.6` wide at it with the `data.goal` tick standing in it (across a ring, `1.5` points), and the `warn` tone on past it, at least twice the track's thickness long; a ring is cut again before the top. Going over so shows by shape, never only by the `warn` tone, which may be close to the hue.
- **No judgement by colour.** Hues come from `data.hue.*`, their heat ramps and their solid steps (`data.step.<hue>`, read through `DataTokens.step(_:_:)`); a hue never means good or bad, and no chart runs from red to green. An app picks a chart's hue from the ten families of `data.hue-order`; the three earlier hues still draw but are deprecated. The fill of the part of a value past its limit is `data.over`, which is never a hue. A delta's direction picks a glyph (`trendUp`, `trendDown`), never a colour.
- **Shapes, not only colour.** A calendar day is done (a square in the full hue), skipped (a ring in the hue, `1.5` points), paused (the pale step, heat ramp step 1), not done (`data.empty`), no entry (outlined), not due (a dot a third of the cell across in `data.grid`), still to come (the inset fill), outside the span (nothing) or a value on the heat ramp; an open day is ringed in ink. A legend (`KeelChartLegend`) draws each entry with the same shape the chart draws.
- **Axes.** A bar's value axis starts at zero and is never cropped; it reaches 1.15 times the highest of the values and the goal. A line's axis is the app's, or the values', the trend's, the goal's and the ticks' with a tenth of their span above and below. The app's ticks are hairline grid lines in `data.grid` with its words beside them; bucket labels sit under the chart in the `section` role in the muted ink, the first and last kept inside its width.
- **Measures.** Charts are as wide and tall as the app lays them. Bars stand `space.6` apart, `space.2` for more than 14; corners take `space.2`; a goal's track is `space.6` tall and its ticks `space.2` by `space.12`; a ring's stroke is `space.6` inside a `space.2` margin; raw dots are `space.4` across and joined values' dots `space.6`; a legend's mark is `space.10`. Like the icon set's stroke widths, the chart format's own constants are written in `KeelCharts`: a line 2 points, a spark line 1.5, a goal line, grid line and outline 1, an outline of a marked bucket or a skipped day and a pace tick 1.5, and dashes of 3 on 3.
- **VoiceOver.** Each chart is one element read by the app's title and its one summary sentence, with an accessibility chart descriptor (`AXChartDescriptor`) for Audio Graphs: the buckets on a category axis by the app's names for them, a gap as a point with no value and the app's word for no entry, an open bucket with its word for "so far", the goal's lines as the value axis's grid lines, and a calendar day's state in the app's words.
- **Motion.** A change of values animates on the `state` token through `keelAnimates(_:value:)`, so Reduce Motion takes its fade; no chart names a spring or a curve of its own.
- **Stacked bars** (`KeelStackedBarChart`) stack a bucket's parts by category from zero, each category a hue or a step of one hue's ramp, a hairline of the surface between segments and the top one rounded at its upper corners. A missing bucket is the gap's slot; an open bucket takes each category two ramp steps lighter, and the marked one is outlined in ink. The app's words above each bar, such as its total, are in the `section` role in the muted ink, the marked bucket's in ink at semibold.
- **Ranges** (`KeelRangeChart`) draw a bar a bucket from where its span starts to where it ends, on an axis that runs down with the earlier value at the top, the way a day is read; the marked bucket is the full hue outlined in ink, an open one the lighter step, the rest a step under the full hue, and a missing bucket the gap's slot the chart's full height. Grid lines stand only at the ticks inside the axis. A dot strip (`KeelDotStrip`) sets values along one strip on the inset fill, `space.20` tall, its dots `space.8` across in two lanes `space.4` either side of the middle so close values stay apart, the usual window a band in the hue's lightest step, the marked dot ringed in ink; a bucket with no value has no dot.
- **Week strips.** `KeelWeekStrip` is a week of several trackers, a row each: a `space.8` mark in the row's hue before its name, a `space.16` square a day `space.4` apart, and the app's count at the row's end. Done is the row's hue, part done a ramp step, skipped `data.empty` with a muted dash half the square across, not done `data.empty`, no entry outlined, not due a dot a fifth of the square across, and the open day a dashed ring in the hue with nothing under it until something is entered. `KeelDayRow` is one tracker's week as circles `space.16` twice across, the app's label under each: done is the hue with a check in the surface colour, a day still to come the inset fill, not due a `space.4` dot, and the open day ringed in ink with its label in ink.
- **Streaks.** A streak is counted forgivingly by the app; Keel draws what it is given. `KeelStreakBadge` sits on the raised fill at the medium radius: a glyph in the tracker's hue, the count in the `caption` role at semibold, what it keeps in reserve in the muted ink, and a notice on `warn-bg` in `warn` after the warning glyph when the run needs an entry soon. The words carry every meaning; neither the glyph nor its hue says anything alone. `KeelStreakTile` holds the current or the best run's number in the `metric` role over the app's words. `KeelStreakRuns` lays every run on a `space.12` track on the inset fill: earlier runs, kept after the miss that ended them, in the lighter step, paused stretches in the pale step, the best and the current run in the full hue.
- **Bar rows** (`KeelBarRows`) set values side by side on one scale, each bar a capsule filling its share of an inset track from the scale's start: stacked, the name in the `caption` role at medium and the app's words above a `space.6` track with its caption under it; inline, the name before a `space.8` track and the words after it, the names and words in columns. A row with no value keeps the gap's dashed track, so it never reads as zero. A row may take a lighter ramp step to stand beside another.
- **Grouped bars** (`KeelGroupedBarChart`) set a bar a series side by side in each bucket, `space.4` apart, the groups `space.16` apart, each series a hue or a step of one and every bar rounded at its upper corners. A series with no entry in a bucket is the gap's slot the chart's full height; a logged zero is the stub; an open bucket keeps every series' own colour under a hatch, stripes `1.5` points wide every `5` points rising to the right, in the surface colour or the ink, whichever stands further from the bar laid on the surface, so it never takes another series' colour; the marked one's bars are outlined in ink over the hatch. The app's words may sit under a bucket's label in the muted ink, such as the days it holds entries for, the label then in the body ink.
- **Count circles** (`KeelCountCircles`) write a count a bucket in a circle `space.16` twice across, `space.6` apart, the app's label `space.6` under each. A count over zero fills the circle in the hue with the number in the surface colour, in the `caption` role at medium; a logged zero is a ring in the hue, `1.5` points, with its number in the body ink; no entry is the gap's circle with no number. An open count takes the lighter step with its number in ink; the marked circle is ringed in ink a hairline wide `space.2` outside it, its label in ink at medium.
- **Segment meter** (`KeelSegmentMeter`) fills a row of segments `space.6` tall and `space.2` apart, each rounded by a hairline, to a value's share of a short scale: the filled ones in the hue, the lighter step while open, the rest in `data.empty`. With no value none is filled and the app's words beside it say so. It sits in a metric tile's footer.
- **Dot rows** (`KeelDotRows`) give each bucket a row: its label, a `space.12` capsule track on the inset fill with a hairline in `data.grid` at each of the app's ticks inside the axis, a `space.8` dot in the hue at its value, and the app's words after it in the body ink, or in the muted ink when there is no value and no dot. The labels and the words each take a column as wide as the widest; the rows stand `space.6` apart. The marked dot is ringed by a hairline of the surface colour and one of ink, its label in ink at medium. The app's ticks sit under the tracks.
- **Bars under a line** (`KeelBarLineChart`) draw bars in the hue's pale step (heat ramp step 1), the lightest while open, so the line over them reads first, with the gap's slot and the stub as in bars. The line is 2 points in its own hue and breaks wherever it has no value: on the bars' axis, such as the app's running average with a dot on its last value, or on an axis of its own spanning the plot's height, such as another tracker's readings with a dot on each, which VoiceOver says in the line's own words. A goal is the dashed line on the bars' axis.
- **Consistency** (`KeelConsistencyTile`) is the app's score in the `metric` role with its change after the direction's glyph, a spark line of the score and the app's sentence on what it counts, on the surface at the large radius, padded `space.12`.
- **Tiles.** `KeelMetricTile` is a value at a glance: its name in the `section` role after a glyph in its hue and, at the end, where it stands in a tone's ink with a glyph or in the muted ink; the value in the `metric` or `display` role at semibold with its unit and the app's caption; an accessory at the value's end; a delta with its period; a footer. It sits on the surface at the large radius inside the edge, padded `space.12`.
