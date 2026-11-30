import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/config/config.dart';
import '../../../core/utils/appColor/appColor.dart';
import '../../../widgets/app_card.dart';
import '../../../widgets/marine_inspect_logo.dart';
import '../../../widgets/state_views.dart';

/// Open-source licenses of every package the app uses, in the app's own
/// style: app banner, then every package; tap one to read its license.
class LicensesScreen extends StatefulWidget {
  const LicensesScreen({super.key});

  @override
  State<LicensesScreen> createState() => _LicensesScreenState();
}

class _LicensesScreenState extends State<LicensesScreen> {
  late Future<List<_PackageLicenses>> _future = _load();
  /// Groups Flutter's license registry by package name, A-Z.
  static Future<List<_PackageLicenses>> _load() async {
    final Map<String, List<LicenseEntry>> byPackage = {};
    await for (final LicenseEntry entry in LicenseRegistry.licenses) {
      for (final String package in entry.packages) {
        byPackage.putIfAbsent(package, () => <LicenseEntry>[]).add(entry);
      }
    }
    final List<_PackageLicenses> list = byPackage.entries
        .map((e) => _PackageLicenses(e.key, e.value))
        .toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const Text(
          'Licenses',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                Config.appVersion,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontFamilyFallback: const ['RobotoMono', 'Courier'],
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                ),
              ),
            ),
          ),
        ],
      ),
      body: FutureBuilder<List<_PackageLicenses>>(
        future: _future,
        builder: (context, snapshot) {
          final bool loading =
              snapshot.connectionState != ConnectionState.done;
          final bool failed =
              !loading && (snapshot.hasError || snapshot.data == null);
          final List<_PackageLicenses> all =
              snapshot.data ?? const <_PackageLicenses>[];

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              const _AppBanner(),
              const SizedBox(height: 14),
              if (loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (failed)
                ErrorStateView(
                  message: "Couldn't load the licenses.",
                  onRetry: () => setState(() => _future = _load()),
                )
              else
                AppCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (int i = 0; i < all.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: scheme.outline),
                        _PackageRow(package: all[i]),
                      ],
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Dark-blue header card: app icon, name, tagline, "Powered by Flutter".
class _AppBanner extends StatelessWidget {
  const _AppBanner();

  static const Color _subtitle = Color(0xFFBFE6F7);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.marinePrimary, AppColors.splashBottom],
        ),
        border: Border.all(color: AppColors.logoBorder.withValues(alpha: 0.35)),
      ),
      child: Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.asset(
              'assets/branding/app_icon.png',
              width: 52,
              height: 52,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) =>
                  const MarineInspectLogo(size: 52, borderRadius: 12),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            Config.appName,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Vessel Digital Twin\n${Config.appSubtitle}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, height: 1.45, color: _subtitle),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.cyanBright.withValues(alpha: 0.45)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.flutter_dash, size: 15, color: AppColors.cyanBright),
                SizedBox(width: 6),
                Text(
                  'Powered by Flutter',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PackageLicenses {
  _PackageLicenses(this.name, this.entries);

  final String name;
  final List<LicenseEntry> entries;
}

class _PackageRow extends StatelessWidget {
  const _PackageRow({required this.package});

  final _PackageLicenses package;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final int n = package.entries.length;
    return InkWell(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _LicenseDetailScreen(package: package),
        ),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      package.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      n == 1 ? '1 license' : '$n licenses',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full license text(s) of one package.
class _LicenseDetailScreen extends StatelessWidget {
  const _LicenseDetailScreen({required this.package});

  final _PackageLicenses package;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Text(
          package.name,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: package.entries.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final List<LicenseParagraph> paragraphs =
              package.entries[index].paragraphs.toList();
          return AppCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (package.entries.length > 1) ...[
                  Text(
                    'License ${index + 1} of ${package.entries.length}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                for (final LicenseParagraph p in paragraphs)
                  Padding(
                    padding: EdgeInsets.only(
                      bottom: 8,
                      left: p.indent == LicenseParagraph.centeredIndent
                          ? 0
                          : 12.0 * p.indent,
                    ),
                    child: Text(
                      p.text,
                      textAlign: p.indent == LicenseParagraph.centeredIndent
                          ? TextAlign.center
                          : TextAlign.start,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.45,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
