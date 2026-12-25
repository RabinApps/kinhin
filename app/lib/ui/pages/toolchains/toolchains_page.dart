import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../i18n/translations.g.dart';
import '../../../schema/host_info.dart';
import '../../../state/config_controller.dart';
import '../../../state/host_controller.dart';
import '../../../state/toolchains_controller.dart';
import '../../components/app_banner.dart';
import '../../components/live.dart';
import '../../components/page_layout.dart';
import '../../theme/colors.dart';
import '../../theme/width_class.dart';
import 'base_images_card.dart';
import 'catalog_card.dart';
import 'guide_card.dart';
import 'inspection.dart';
import 'repos_card.dart';

/// Which toolchains the jobs of each repository get. Nothing is chosen here: the page explains, shows and rebuilds base
/// images.
class ToolchainsPage extends StatefulWidget {
  /// Creates the page.
  const ToolchainsPage({super.key, required this.widthClass, this.now = DateTime.now});

  /// The window's class.
  final WidthClass widthClass;

  /// The clock that "last used" counts to.
  final DateTime Function() now;

  @override
  State<ToolchainsPage> createState() => _ToolchainsPageState();
}

class _ToolchainsPageState extends State<ToolchainsPage> {
  // Here and not in the cards, which move to another column when the window grows.
  bool _guideOpen = true;
  String? _group;
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final toolchains = context.watch<ToolchainsController>();
    final config = context.watch<ConfigController>();
    final system = context.select((HostController host) => host.value?.system);
    final widthClass = widget.widthClass;
    final overview = toolchains.value;
    final problem = config.value?.problem ?? overview?.problem;
    final readable = problem == null;
    final now = widget.now();
    // What the daemon said last stays on screen, greyed, while it does not answer.
    Widget known(Widget card) => Opacity(opacity: toolchains.failure == null ? 1 : 0.5, child: card);
    final guide = GuideCard(
      widthClass: widthClass,
      onMac: system == HostSystem.macos,
      open: _guideOpen,
      onToggle: () => setState(() => _guideOpen = !_guideOpen),
    );
    return WhileShown(
      controllers: [toolchains, config],
      child: PageLayout(
        widthClass: widthClass,
        title: t.sections.toolchains,
        subtitle: t.toolchains.subtitle,
        banners: [
          ...connectionBanners(context, [toolchains, config], widthClass: widthClass),
          if (problem != null)
            AppBanner(
              t.toolchains.configProblem(reason: problem),
              widthClass: widthClass,
              color: context.colors.error,
            ),
        ],
        columns: overview == null
            ? [
                [guide],
              ]
            : _columns(
                guide: guide,
                repos: [
                  known(
                    ReposCard(
                      readable ? overview.repos : null,
                      makesImages: overview.projectImages,
                      widthClass: widthClass,
                      now: now,
                    ),
                  ),
                  if (readable) ...[
                    if (overview.repoFileImages.isNotEmpty)
                      known(RepoFileImagesCard(overview.repoFileImages, widthClass: widthClass, now: now)),
                    known(
                      InspectionCard(
                        widthClass: widthClass,
                        filter: _filter,
                        onFilter: (filter) => setState(() => _filter = filter),
                        now: widget.now,
                      ),
                    ),
                  ],
                ],
                baseImages: known(
                  BaseImagesCard(
                    readable ? overview.baseImages : const [],
                    widthClass: widthClass,
                    canRebuild: readable && toolchains.failure == null,
                  ),
                ),
                catalog: CatalogCard(
                  overview.catalog,
                  widthClass: widthClass,
                  group: _group,
                  onGroup: (group) => setState(() => _group = group),
                ),
              ),
      ),
    );
  }

  /// The cards of each column (`flutter-design.md`, "Desktop widths").
  List<List<Widget>> _columns({
    required Widget guide,
    required List<Widget> repos,
    required Widget baseImages,
    required Widget catalog,
  }) => switch (widget.widthClass) {
    WidthClass.narrow || WidthClass.compact || WidthClass.regular => [
      [guide, ...repos, baseImages, catalog],
    ],
    WidthClass.wide => [
      [guide, catalog],
      [...repos, baseImages],
    ],
    WidthClass.extraWide => [
      [guide],
      repos,
      [baseImages, catalog],
    ],
  };
}
