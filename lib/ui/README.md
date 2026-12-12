# Maku UI

Maku's component library. Feature code imports one file:

```dart
import '../ui/ui.dart';
```

## The look in one paragraph

Ink and slate surfaces frame the artwork. Coral marks selections and progress. White draws attention to Play. Inter is used throughout, with tight bold headings and tabular numerals for metadata.

## Tokens (`tokens.dart`)

| Token | What it is for |
|---|---|
| `Palette.deep / canvas / surface / raised` | Depth. Chrome (sidebar, title bar), page, cards, things that float. |
| `Palette.control / field / hover / active` | Translucent fills for controls, inputs, hover and selected rows. |
| `Palette.hoverOnFill / pressedOnFill` | Overlays for hovering and pressing solid accent fills. |
| `Palette.fg / fgMuted / fgFaint` | Primary, secondary and tertiary text. |
| `Palette.accent / accentSoft / onAccent` | The one brand colour, its tint for selected chips, and text on it. |
| `Palette.success / warning / danger` (+ `Soft`) | State. Never decoration. |
| `Shadows.*` | Layered elevation: `control`, `fill`, `field`, `media`, `well`, `key`, `raised`, `popover`, `dialog`. |
| `Sheens.*` | Top-lit gradients: `strong` (primary), `soft` (keys, thumbnails), `field`, `track`, `trackOn`, `knob`. |
| `Fs`, `ui()` | Type scale and base text style. `ui(size, control: true)` gives weight 530. |
| `Radii`, `Ctl`, `Motion` | Corner radii, control heights (24/28/32/36), and the 120ms ease. Use `context.motion` for reduced motion. |

## Typography

Use `displayType` for the featured title, identity or main heading. Use `sectionType(context)` for shelves and content groups. A count shares its heading’s baseline in quieter, tabular text.

Use `itemTitle()` for a card or list title above metadata. Allow two lines when the name distinguishes similar results. Fixed-height rows must reserve space for the scaled text. Keep body copy at 13–15 logical pixels with a line height of 1.4–1.6. Use `fgMuted` for supporting facts and descriptions, and `fgFaint` for tertiary details such as attribution.

## Primitives

| Component | What it is for |
|---|---|
| `Skin` | The library's one decoration: fill, sheen, overlay, CSS-style shadows, outline. Outer shadows paint only outside the shape, so translucent fills stay clean. It animates in `AnimatedContainer`. |
| `Sh` | One box shadow. A ring is `Sh(spread: 1)`, a top highlight is `Sh(y: -1)`. |
| `Pressable` | Hover, press, focus, keyboard activation and semantics for anything tappable. `stateBuilder` gets an `Interaction` with `overlay()` for the right tint. `focusRing` puts the 2px outline outside, inside or nowhere. |
| `PopOverlay`, `PopTransition` | Bonsai's popover motion: fade plus 0.97 scale from the anchored edge, reversed on close. Menus, tooltips and dialogs share it. |

## Actions

| Component | What it is for |
|---|---|
| `Btn` | Text buttons. `primary`: the one main action on a screen. `secondary`: everything else. `ghost`: low emphasis or toolbars. `danger`: destructive. `media`: dark fill for small controls over artwork. Sizes `sm`, `md`, `lg`. |
| `IconBtn` | Icon-only buttons with a required tooltip `hint`. Supports `badge`, `active` and `circle`. |
| `ToggleButton` | A button that stays pressed (like, subtitles). The icon can swap when pressed. |
| `TextLink` | Inline links in tones `accent`, `name`, `muted`, `verified`, `danger`, `inherit`; the underline fades in on hover. |
| `ChipButton` | Filters you toggle in a row (genres, kinds). |
| `MoreMenu`, `Popover`, `MenuPanel`, `MenuItem` | Overflow actions and menus. |
| `SelectButton` | Picks one option from a short list (sort order, language). |

## Selection and input

| Component | What it is for |
|---|---|
| `Toggle` | A setting that takes effect immediately. |
| `Check` | Opting in to something in a list or form. |
| `Segmented` | Switching between two to four views of the same content. |
| `Tabs` | Switching between sibling sections of a page, with optional counts. |
| `Field` | Text input with an icon and a focus outline. `label`, `description` and `error` add the field furniture; `multiline` grows to about five lines; `readOnly`, `enabled` and `maxLength` work as expected. |
| `RadioGroup`, `RadioOption` | One of a few options, vertical or `horizontal`. The dot scales in from 0.4. The name clashes with Flutter's, so files importing `material_ui` add `hide RadioGroup`. |
| `ValueSlider` | A range with an optional `step`, `ticks`, labelled `marks`, a value readout and double-click to `resetValue`. The knob grows while dragged. |
| `Combobox`, `ComboOption` | One of many, with a search box, keyboard navigation, `loading` and an optimistic pick that reverts if `onChanged` returns false. |

## Display

| Component | What it is for |
|---|---|
| `Thumbnail` | Generated key art: a hue, two radial blooms, a horizon and an optional poster title. Use `MediaArt` (`widgets/media.dart`) for catalog items. |
| `Tag`, `CountPill` | Status labels (tones: neutral, accent, success, warning, danger, media) and counts. |
| `Kbd`, `Keys` | Keyboard shortcuts. |
| `ProgressLine` | Watch progress. Use `onMedia` when it is drawn over artwork. |
| `Initials` | Avatar disc for people and profiles. |
| `Avatar` | Sizes `xs`–`xl` with a `presence` dot (online, watching, away, offline), a `count` badge and a `ring`. |
| `PersonTile`, `VerifiedBadge` | People in rows and grids. |
| `Alert`, `Skeleton` | Inline notices in four tones with optional actions, and shimmering placeholders. |
| `Rating`, `MetaLine` | Star score and dot-separated metadata. |
| `Spinner` | Indeterminate loading inside a control. |

## Layout and feedback

| Component | What it is for |
|---|---|
| `PageScroll` | The scroll view every page starts with. |
| `SectionHeader`, `SeeAll` | Headings over shelves and blocks, with actions pinned right. |
| `Panel`, `Rule` | A raised card grouping related content, and a hairline. |
| `ListItem` | A row with leading art, title, subtitle, meta and actions that can appear on hover; `unread`, `selected` and `dim` states. |
| `ShelfScroller` | A horizontal shelf with edge fades and arrows that appear on hover and step 80% of the view. |
| `ScrollEdges` | State mixin: whether a horizontal scroll has more to show back and forward, for custom edge fades and arrows. |
| `WindowControls` | Minimize, maximize/restore and close for the custom title bar. Glyphs are drawn on whole device pixels; close turns red on hover; everything fades back when the window loses focus. |
| `NavItem` | Sidebar rows. The active row gets the lit overlay and an accent icon. |
| `EmptyState` | What to show when a list has nothing in it, and what to do next. |
| `Fade` | A soft banded fade for melting artwork into the page (no gradient shaders: Impeller GLES draws them as hard blocks). |
| `FrostScope`, `FrostSource`, `Frost` | Frosted glass without `BackdropFilter`. `FrostSource` wraps still art (backdrop + scrims) and re-captures it at 1/12 scale, blurred once, only when it changes. `Btn`/`IconBtn` in secondary, danger or media kinds frost themselves inside a `FrostScope` by drawing their slice of that cached image. No per-frame cost; not for live video. |
| `HoverHint`, `TooltipBubble` | Tooltips. |
| `Toaster`, `toast()`, `ToastCard` | Transient confirmations, bottom right, at most five, four seconds each (paused on hover), swipe right to dismiss. Variants `neutral`, `success`, `warning`, `error`. |
| `showUiDialog`, `prompt`, `confirm`, `DialogFrame` | Modal dialogs: the scrim fades and the panel pops from 0.97. `prompt` asks for text; `confirm` for a yes, optionally `danger`. |

## Not ported from Bonsai

| Component | Why |
|---|---|
| `ThemeCard` | Maku has one theme. |
| `Robux` | Specific to Roblox. |

## Rules

- Use one `primary` button per view. If two things feel primary, one of them is not.
- Colour means state or brand. Never decorate with success, warning or danger.
- Do not hand-roll `BoxDecoration` with borders for controls. Use `Skin` with a `Shadows` list, so the ring and highlight match everywhere.
- Every icon-only control needs a `hint`, and every `Pressable` needs a `semanticLabel`.
- Wrap animated values in `context.motion` so reduced motion is respected.
