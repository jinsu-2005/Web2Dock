import 'package:flutter/material.dart';
import '../../../core/app_links.dart';
import '../../../core/widgets/app_logo.dart';
import '../../../platform/system_channel.dart';

/// Dedicated About screen for Web2Dock with project, issue tracker,
/// releases, sponsor, and GNU GPL-3.0 links.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'About',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        children: [
          // ── Brand Hero Card ──────────────────────────────────────────────
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                children: [
                  const Web2DockLogo(size: 76, borderRadius: 20),
                  const SizedBox(height: 14),
                  const Text(
                    AppLinks.appName,
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Version ${AppLinks.appVersion}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Turn any website into a fast, isolated, ad-free Android app.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Open Source • GNU GPL-3.0',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'LINKS',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
                color: scheme.primary,
              ),
            ),
          ),
          const Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _AboutLinkRow(
                  icon: Icons.public_rounded,
                  badgeColor: Color(0xFF06B6D4),
                  title: 'Official Website',
                  url: AppLinks.website,
                ),
                Divider(height: 1, indent: 64),
                _AboutLinkRow(
                  icon: Icons.explore_outlined,
                  badgeColor: Color(0xFFA855F7),
                  title: 'Web2Dock Catalog Directory',
                  url: AppLinks.catalogDirectory,
                ),
                Divider(height: 1, indent: 64),
                _AboutLinkRow(
                  icon: Icons.code_rounded,
                  badgeColor: Color(0xFF6366F1),
                  title: 'GitHub Repository',
                  url: AppLinks.githubRepo,
                ),
                Divider(height: 1, indent: 64),
                _AboutLinkRow(
                  icon: Icons.new_releases_outlined,
                  badgeColor: Color(0xFF22C55E),
                  title: 'Releases',
                  url: AppLinks.githubReleases,
                ),
                Divider(height: 1, indent: 64),
                _AboutLinkRow(
                  icon: Icons.bug_report_outlined,
                  badgeColor: Color(0xFFF59E0B),
                  title: 'Report an Issue',
                  url: AppLinks.githubIssues,
                ),
                Divider(height: 1, indent: 64),
                _AboutLinkRow(
                  icon: Icons.coffee_rounded,
                  badgeColor: Color(0xFFEAB308),
                  title: 'Buy Me a Coffee',
                  url: AppLinks.buyMeACoffee,
                ),
                Divider(height: 1, indent: 64),
                _AboutLinkRow(
                  icon: Icons.gavel_rounded,
                  badgeColor: Color(0xFF38BDF8),
                  title: 'GPL-3.0 License',
                  url: AppLinks.gplLicense,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () => SystemChannel.openUrl(AppLinks.githubProfile),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: scheme.primary.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Built by ',
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    Text(
                      'Jinsu J',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.open_in_new_rounded,
                      size: 14,
                      color: scheme.primary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AboutLinkRow extends StatelessWidget {
  final IconData icon;
  final Color badgeColor;
  final String title;
  final String url;

  const _AboutLinkRow({
    required this.icon,
    required this.badgeColor,
    required this.title,
    required this.url,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final shortUrl = url.replaceFirst(RegExp(r'^https?://'), '');

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: badgeColor.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: badgeColor, size: 19),
      ),
      title: Text(
        title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        shortUrl,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
      ),
      trailing: Icon(
        Icons.open_in_new_rounded,
        size: 17,
        color: scheme.onSurfaceVariant,
      ),
      onTap: () => SystemChannel.openUrl(url),
    );
  }
}
