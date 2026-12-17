// The About tab: facts, links, where to watch and cast.
part of 'details.dart';

/// Label-over-value facts in even columns.
class _FactGrid extends StatelessWidget {
  const _FactGrid(this.facts);
  final List<(String, Widget)> facts;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      const gap = 32.0;
      final cols = (c.maxWidth / 240).floor().clamp(1, 4);
      final w = ((c.maxWidth - gap * (cols - 1)) / cols).floorToDouble();
      return Wrap(
        spacing: gap,
        runSpacing: 22,
        children: [
          for (final (label, value) in facts)
            SizedBox(
              width: w,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: ui(Fs.meta, color: Palette.fgMuted)),
                  const SizedBox(height: 4),
                  value,
                ],
              ),
            ),
        ],
      );
    },
  );
}

class _FactText extends StatelessWidget {
  const _FactText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: ui(Fs.body, height: 1.5));
}

/// Comma-separated links that underline on hover.
class _Links extends StatelessWidget {
  const _Links(this.labels, {required this.onTap});
  final List<String> labels;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) => Wrap(
    children: [
      for (var i = 0; i < labels.length; i++) ...[
        if (i > 0) Text(', ', style: ui(Fs.body, height: 1.5)),
        Pressable(
          onTap: () => onTap(labels[i]),
          semanticLabel: labels[i],
          radius: Radii.sm,
          builder: (context, hovered) => Text(
            labels[i],
            style: ui(
              Fs.body,
              height: 1.5,
            ).copyWith(decoration: TextDecoration.underline, decorationColor: hovered ? Palette.fg : const Color(0x66FFFFFF)),
          ),
        ),
      ],
    ],
  );
}

/// Services carrying the title, as logo chips. Each opens the provider's page,
/// or TMDB's list of them all; JustWatch's data is credited as its terms ask.
class _WhereToWatch extends StatelessWidget {
  const _WhereToWatch(this.watch, {this.region});
  final WatchOptions watch;

  /// Set for TMDB's regional data; null for Kitsu's official streams.
  final String? region;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SectionHeader(context.l10n.whereToWatch),
      const SizedBox(height: 14),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [for (final option in watch.options.take(12)) _WatchChip(option, url: option.url ?? watch.link)],
      ),
      if (region != null) ...[
        const SizedBox(height: 14),
        Text(context.l10n.justWatchCredit(region!), style: ui(Fs.small, color: Palette.fgFaint)),
      ],
    ],
  );
}

class _WatchChip extends StatelessWidget {
  const _WatchChip(this.option, {this.url});
  final WatchOption option;
  final String? url;

  @override
  Widget build(BuildContext context) {
    const size = 36.0;
    final logo = ClipRRect(
      borderRadius: BorderRadius.circular(Radii.md),
      child: SizedBox.square(
        dimension: size,
        child: switch (option.logo) {
          final logo? => Image.network(logo, fit: BoxFit.cover, errorBuilder: (_, _, _) => _monogram()),
          null => _monogram(),
        },
      ),
    );
    Widget chip(bool hovered) => AnimatedContainer(
      duration: context.motion,
      padding: const EdgeInsets.fromLTRB(6, 6, 16, 6),
      decoration: Skin(color: hovered ? Palette.controlHover : Palette.control, radius: Radii.lg + 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          logo,
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(option.name, style: ui(Fs.body, weight: FontWeight.w500, height: 1.3)),
              if (option.access case final access?)
                Text(access.label(context.l10n), style: ui(Fs.meta, color: Palette.fgMuted, height: 1.35)),
            ],
          ),
        ],
      ),
    );
    final target = url;
    if (target == null) return chip(false);
    return Pressable(
      onTap: () => openExternal(context, target),
      semanticLabel: [option.name, ?option.access?.label(context.l10n)].join(', '),
      radius: Radii.lg + 2,
      builder: (context, hovered) => chip(hovered),
    );
  }

  Widget _monogram() => ColoredBox(
    color: Palette.raised,
    child: Center(
      child: Text(
        option.name.characters.first.toUpperCase(),
        style: ui(Fs.section, weight: FontWeight.w600, color: Palette.fgMuted),
      ),
    ),
  );
}

/// A round headshot over the name and the character (or job). Opens the
/// person's page, the portrait flying into its header. Without a TMDB photo it
/// asks Wikipedia for one.
class _CastCard extends StatefulWidget {
  const _CastCard(this.p, {required this.width, super.key});
  final Person p;
  final double width;

  static double widthFor(BuildContext context) => Layout.of(context).compact ? 96 : 120;

  /// Portrait and two lines each for long names and roles.
  static double heightFor(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return widthFor(context) + 12 + 2 * (scaler.scale(Fs.body) * 1.35).ceil() + 2 + 2 * (scaler.scale(Fs.meta) * 1.3).ceil();
  }

  @override
  State<_CastCard> createState() => _CastCardState();
}

class _CastCardState extends State<_CastCard> {
  late String? _photo = widget.p.photo;

  @override
  void initState() {
    super.initState();
    if (_photo == null) _lookUp();
  }

  @override
  void didUpdateWidget(_CastCard old) {
    super.didUpdateWidget(old);
    // TMDB's cast arrived after Cinemeta's: take its photo.
    if (widget.p.photo != null && widget.p.photo != old.p.photo) _photo = widget.p.photo;
  }

  Future<void> _lookUp() async {
    try {
      final info = await AppScope.read(context).api.person(widget.p.name, role: widget.p.role);
      if (mounted && _photo == null && info?.photo != null) setState(() => _photo = info!.photo);
    } catch (_) {
      // Initials stay.
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.p;
    final subtitle = p.subtitle(context.l10n);
    final tag = personHeroTag(p);
    return ContextMenu(
      items: (close) => personMenu(context, p.name, close, role: p.role, photo: _photo),
      child: Pressable(
        onTap: () => Shell.of(context).openPerson(p.name, role: p.role, photo: _photo, heroTag: tag),
        semanticLabel: subtitle.isEmpty ? p.name : '${p.name}, $subtitle',
        radius: Radii.lg,
        builder: (context, hovered) => SizedBox(
          width: widget.width,
          child: Column(
            children: [
              AnimatedScale(
                scale: hovered ? 1.04 : 1,
                duration: context.motionSlow,
                curve: Motion.ease,
                child: HeroMode(
                  enabled: !context.reduceMotion,
                  child: Hero(
                    tag: tag,
                    child: PersonPhoto(name: p.name, url: _photo, size: widget.width),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                p.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: ui(Fs.body, weight: FontWeight.w500, height: 1.35),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: ui(Fs.meta, color: Palette.fgMuted, height: 1.3),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Episodes
