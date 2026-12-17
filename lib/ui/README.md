# Maku UI

Feature code imports one file:

```dart
import '../ui/ui.dart';
```

`ui.dart` re-exports [Taiga](../../../taiga-flutter), Maku's control library, and adds the few pieces that belong to Maku. Taiga's own documentation and component gallery describe the tokens, primitives and controls. Its `showCommandPalette` is hidden because Maku's palette in `shell/palette.dart` has the same name.

## The look in one paragraph

Ink and slate surfaces frame the artwork. Coral marks selections and progress. White draws attention to Play. Inter is used throughout, with tight bold headings and tabular numerals for metadata.

## Maku's own pieces

| File | What it holds |
|---|---|
| `brand.dart` | `Brand`: the coral accent, its hover and soft tints, text on accent, the focus ring and the state colours. `main.dart` passes them to `TaigaTheme`; use `Brand` where Maku draws them directly. |
| `icons.dart` | `MakuIcon`, the app mark. Use `TaigaIcons` for everything else. |
| `list_item.dart` | `PersonTile` for people in rows and grids. |
| `text_link.dart` | `VerifiedBadge`. |
| `text.dart` | `Rating`, the star score. |
| `util.dart` | `copyText`. |

The settings form's `FormToggle` and `SubtitlePreview` stay in `widgets/settings_form.dart`.

## Rules

- Use one `primary` button per view. If two things feel primary, one of them is not.
- Colour means state or brand. Never decorate with success, warning or danger.
- Do not hand-roll `BoxDecoration` with borders for controls. Use `Skin` with a `Shadows` list, so the ring and highlight match everywhere.
- Every icon-only control needs a `hint`, and every `Pressable` needs a `semanticLabel`.
- Wrap animated values in `context.motion` so reduced motion is respected.
