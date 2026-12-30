import 'package:flutter/material.dart';

import '../../app/app_theme.dart';

class DesignHeader extends StatelessWidget {
  const DesignHeader({
    super.key,
    required this.title,
    this.subtitle = 'Smart Event Platform',
    this.organizer = false,
    this.roleLabel,
  });
  final String title;
  final String subtitle;
  final bool organizer;
  final String? roleLabel;
  @override
  Widget build(BuildContext context) {
    final badgeLabel = roleLabel ?? (organizer ? 'منظم' : null);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
      decoration: const BoxDecoration(
        color: AppColors.brand,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(42)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              if (badgeLabel != null) _RolePill(label: badgeLabel),
              const Spacer(),
              Container(
                width: 52,
                height: 52,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Image.asset(
                  'assets/branding/smart_event_logo.png',
                  fit: BoxFit.contain,
                  semanticLabel: 'شعار منصة الفعاليات الذكية',
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(width: 34, height: 2, color: AppColors.accent),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  subtitle,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontFamily: 'Roboto',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(width: 34, height: 2, color: AppColors.accent),
            ],
          ),
        ],
      ),
    );
  }
}

class _RolePill extends StatelessWidget {
  const _RolePill({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
    decoration: BoxDecoration(
      color: AppColors.accent,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.person, color: Colors.white, size: 19),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}

class DesignSectionTitle extends StatelessWidget {
  const DesignSectionTitle(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 5,
        height: 24,
        decoration: BoxDecoration(
          color: AppColors.accent,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      const SizedBox(width: 9),
      Expanded(
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(color: AppColors.brand, fontWeight: FontWeight.w800),
        ),
      ),
      if (action != null) TextButton(onPressed: onAction, child: Text(action!)),
    ],
  );
}

class DesignCard extends StatelessWidget {
  const DesignCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(padding: padding, child: child),
  );
}

class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    this.color = AppColors.success,
    this.icon = Icons.check_circle_outline,
  });
  final String label;
  final Color color;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 17, color: color),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(color: color, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class FakeQrCode extends StatelessWidget {
  const FakeQrCode({super.key, this.size = 190});
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: AppColors.accent, width: 3),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Icon(
      Icons.qr_code_2_rounded,
      size: size - 34,
      color: AppColors.brand,
    ),
  );
}

class DesignBottomNav extends StatelessWidget {
  const DesignBottomNav({
    super.key,
    required this.selectedIndex,
    this.organizer = false,
    this.onTap,
  });
  final int selectedIndex;
  final bool organizer;
  final ValueChanged<int>? onTap;
  @override
  Widget build(BuildContext context) {
    final items = organizer
        ? const [
            ('لوحة التحكم', Icons.dashboard_outlined),
            ('الفعاليات', Icons.calendar_month_outlined),
            ('المشاركون', Icons.people_outline),
            ('التقارير', Icons.bar_chart_outlined),
            ('الإعدادات', Icons.settings_outlined),
          ]
        : const [
            ('الرئيسية', Icons.home_outlined),
            ('التوصيات', Icons.star_border),
            ('جهات الاتصال', Icons.people_outline),
            ('الملف', Icons.person_outline),
          ];
    return BottomNavigationBar(
      currentIndex: selectedIndex,
      onTap: onTap,
      type: BottomNavigationBarType.fixed,
      backgroundColor: organizer ? AppColors.brand : Colors.white,
      selectedItemColor: AppColors.accent,
      unselectedItemColor: organizer ? Colors.white70 : AppColors.muted,
      items: [
        for (final item in items)
          BottomNavigationBarItem(icon: Icon(item.$2), label: item.$1),
      ],
    );
  }
}

class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.value,
    required this.label,
    required this.icon,
    this.color = AppColors.brand,
  });
  final String value;
  final String label;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Expanded(
    child: DesignCard(
      child: Column(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 25,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted),
          ),
        ],
      ),
    ),
  );
}

class PageScaffold extends StatelessWidget {
  const PageScaffold({
    super.key,
    required this.title,
    required this.child,
    this.header = true,
    this.organizer = false,
    this.bottomNavigationBar,
  });
  final String title;
  final Widget child;
  final bool header;
  final bool organizer;
  final Widget? bottomNavigationBar;
  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          if (header)
            DesignHeader(title: title, organizer: organizer)
          else
            AppBar(title: Text(title)),
          Expanded(child: child),
        ],
      ),
    ),
    bottomNavigationBar: bottomNavigationBar,
  );
}
