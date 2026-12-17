// ListItem now comes from Taiga (taiga-flutter, docs/maku.md group E).
// PersonTile stays here. To revert, restore this file's previous implementation.
import 'package:material_ui/material_ui.dart';

import 'avatar.dart';
import 'pressable.dart';
import 'text_link.dart';
import 'tokens.dart';
import '../l10n/l10n.dart';

export 'package:taiga/taiga.dart' show ListItem;

/// A person in a grid: an 88px avatar over their name and @username. Hover tints
/// and focus rings the picture, not a box around the whole tile.
class PersonTile extends StatelessWidget {
  const PersonTile({required this.name, this.username, this.presence, this.image, this.verified = false, this.onTap, super.key});
  final String name;
  final String? username;
  final Presence? presence;
  final ImageProvider? image;
  final bool verified;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    semanticLabel: [name, if (verified) context.l10n.verified, if (username != null) '@$username'].join(', '),
    cursor: SystemMouseCursors.basic,
    focusRing: FocusRing.none,
    stateBuilder: (context, s) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Avatar(name: name, size: AvatarSize.xl, presence: presence, image: image, hovered: s.hovered, focused: s.focused),
          const SizedBox(height: 6),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ui(Fs.meta, weight: FontWeight.w500, color: verified ? Palette.verified : Palette.fg),
                ),
              ),
              if (verified) ...[const SizedBox(width: 4), const VerifiedBadge(size: 12)],
            ],
          ),
          if (username != null) ...[
            const SizedBox(height: 2),
            Text(
              '@$username',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ui(Fs.small, color: Palette.fgMuted),
            ),
          ],
        ],
      ),
    ),
  );
}
