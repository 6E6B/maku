import 'package:material_ui/material_ui.dart';

import '../core/data.dart';
import '../core/state.dart';
import '../shell/shell.dart' show Layout;
import '../ui/ui.dart';
import 'media.dart';
import '../l10n/l10n.dart';

/// Runs [load] once (again when [deps] change, or on retry) and builds from the
/// result, with loading and error states.
class Loaded<T> extends StatefulWidget {
  const Loaded({required this.load, required this.builder, this.deps, this.loading, this.error, super.key});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T value) builder;
  final Object? deps;
  final WidgetBuilder? loading;
  final Widget Function(BuildContext context, Object error, VoidCallback retry)? error;

  @override
  State<Loaded<T>> createState() => _LoadedState<T>();
}

class _LoadedState<T> extends State<Loaded<T>> {
  late Future<T> _future = widget.load();

  @override
  void didUpdateWidget(Loaded<T> old) {
    super.didUpdateWidget(old);
    if (old.deps != widget.deps) _future = widget.load();
  }

  void _retry() => setState(() => _future = widget.load());

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
    future: _future,
    builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) return widget.loading?.call(context) ?? const LoadingNote();
      if (snap.hasError) {
        return widget.error?.call(context, snap.error!, _retry) ?? ErrorNote(snap.error!, onRetry: _retry);
      }
      if (!snap.hasData) return widget.loading?.call(context) ?? const LoadingNote();
      return widget.builder(context, snap.data as T);
    },
  );
}

class LoadingNote extends StatelessWidget {
  const LoadingNote({this.label, super.key});
  final String? label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Center(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Spinner(),
          if (label != null) ...[
            const SizedBox(width: 10),
            Flexible(
              child: Text(label!, style: ui(Fs.body, color: Palette.fgMuted)),
            ),
          ],
        ],
      ),
    ),
  );
}

/// A failed request, said plainly, with a retry.
class ErrorNote extends StatelessWidget {
  const ErrorNote(this.error, {this.onRetry, this.compact = false, super.key});
  final Object error;
  final VoidCallback? onRetry;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final retry = onRetry == null ? null : Btn(context.l10n.tryAgain, icon: TaigaIcons.rotateCw, kind: BtnKind.secondary, onTap: onRetry);
    if (!compact) {
      return EmptyState(icon: TaigaIcons.wifiOff, title: context.l10n.couldntLoadThis, body: '$error.', action: retry);
    }
    return Row(
      children: [
        const Icon(TaigaIcons.wifiOff, size: 16, color: Palette.fgMuted),
        const SizedBox(width: 10),
        Flexible(
          child: Text('$error.', style: ui(Fs.body, color: Palette.fgMuted)),
        ),
        if (retry != null) ...[const SizedBox(width: 12), retry],
      ],
    );
  }
}

/// A [Shelf] of posters from a catalog request.
class CatalogShelf extends StatelessWidget {
  const CatalogShelf({
    required this.title,
    required this.load,
    required this.posterWidth,
    this.ranked = false,
    this.limit = 20,
    this.onSeeAll,
    super.key,
  });

  final String title;
  final Future<List<Media>> Function() load;
  final double posterWidth;
  final bool ranked;
  final int limit;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final h = PosterCard.heightFor(context, posterWidth);
    return Loaded<List<Media>>(
      load: load,
      deps: title,
      loading: (context) => Shelf(
        title: title,
        height: h,
        itemCount: 8,
        itemBuilder: (context, i) => PosterSkeleton(width: posterWidth),
      ),
      error: (context, e, retry) => Padding(
        padding: EdgeInsets.symmetric(horizontal: Layout.of(context).gutter),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SectionHeader(title),
            const SizedBox(height: 8),
            ErrorNote(e, onRetry: retry, compact: true),
          ],
        ),
      ),
      builder: (context, items) {
        final list = items.where(AppScope.of(context).visible).take(limit).toList();
        if (list.isEmpty) {
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: Layout.of(context).gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SectionHeader(title),
                Text(context.l10n.catalogNoTitles, style: ui(Fs.body, color: Palette.fgMuted)),
              ],
            ),
          );
        }
        return Shelf(
          title: title,
          onSeeAll: onSeeAll,
          height: h,
          itemCount: list.length,
          itemBuilder: (context, i) => PosterCard(list[i], width: posterWidth, rank: ranked ? i + 1 : null),
        );
      },
    );
  }
}

/// The outline of a [PosterCard] while its data loads.
class PosterSkeleton extends StatelessWidget {
  const PosterSkeleton({this.width = 168, super.key});
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Skeleton(width: width, height: width * 1.5, radius: Radii.lg),
        const SizedBox(height: 10),
        Skeleton(width: width * 0.7),
        const SizedBox(height: 8),
        Skeleton(width: width * 0.4, height: 10),
      ],
    ),
  );
}
