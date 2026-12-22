import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';
import '../widgets/app_bottom_nav.dart';

/// Arma la app según el ancho de la pantalla.
///
/// En el teléfono (y en ventanas angostas) no cambia nada. En la web con
/// pantalla ancha:
///  - con sesión iniciada, la barra de abajo pasa a ser un menú lateral y el
///    contenido usa hasta [contentMaxWidth];
///  - en el login y el registro (sin barra), a la izquierda se ve un panel
///    de presentación y el formulario queda a la derecha.
class AppFrame extends StatefulWidget {
  const AppFrame({super.key, required this.child, this.enabled = kIsWeb});

  final Widget child;

  /// Solo en la web; los tests lo activan a mano.
  final bool enabled;

  /// Desde este ancho se usa el diseño de computadora.
  static const minWideWidth = 900.0;
  static const sideWidth = 248.0;
  static const contentMaxWidth = 960.0;
  static const authWidth = 480.0;

  @override
  State<AppFrame> createState() => _AppFrameState();
}

class _AppFrameState extends State<AppFrame> {
  /// Conserva la navegación cuando la ventana cruza el ancho mínimo.
  final _childKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final wide = widget.enabled && media.size.width >= AppFrame.minWideWidth;
    final child = KeyedSubtree(key: _childKey, child: widget.child);
    if (!wide) return WideLayout(wide: false, child: child);

    Widget sized(double width) => SizedBox(
      width: width,
      height: media.size.height,
      child: MediaQuery(
        data: media.copyWith(size: Size(width, media.size.height)),
        child: child,
      ),
    );

    return WideLayout(
      wide: true,
      child: ListenableBuilder(
        listenable: SideNav.instance,
        builder: (context, _) {
          final nav = SideNav.instance.current;
          final width = media.size.width;
          return ColoredBox(
            color: AppColors.bgDeep,
            child: Row(
              children: nav == null
                  ? [
                      const Expanded(child: _BrandPanel()),
                      sized(AppFrame.authWidth),
                    ]
                  : [
                      _SideBar(nav),
                      Expanded(
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: sized(
                            (width - AppFrame.sideWidth).clamp(
                              0,
                              AppFrame.contentMaxWidth,
                            ),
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

/// Menú lateral con las secciones del rol.
class _SideBar extends StatelessWidget {
  const _SideBar(this.nav);

  final SideNavEntry nav;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.bgPanel,
      child: Container(
        width: AppFrame.sideWidth,
        decoration: BoxDecoration(
          border: Border(right: BorderSide(color: AppColors.line)),
        ),
        padding: const EdgeInsets.fromLTRB(14, 22, 14, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Row(
                spacing: 10,
                children: [
                  const _Logo(size: 36),
                  Expanded(
                    child: Text(
                      AppStrings.appName,
                      style: AppTextStyles.display(fontSize: 17),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Expanded(
              child: ListView(
                children: [
                  for (final (i, item) in nav.items.indexed)
                    _SideItem(
                      item: item,
                      selected: i == nav.currentIndex,
                      onTap: () => nav.onSelect(i),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final AppNavItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.cyan : AppColors.text;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected
              ? AppColors.cyan.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
              child: Row(
                spacing: 12,
                children: [
                  Icon(item.icon, size: 20, color: color),
                  Expanded(
                    child: Text(
                      item.label,
                      style: AppTextStyles.body(
                        fontSize: 13.5,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Presentación al lado del login y del registro.
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  static const _features = [
    (
      Icons.sensors,
      'Un mouse que se mueve con la cabeza, para personas con movilidad '
          'reducida en los brazos.',
    ),
    (
      Icons.bluetooth,
      'Configuración y calibración del dispositivo por Bluetooth, desde el '
          'teléfono o desde Chrome y Edge.',
    ),
    (
      Icons.medical_information_outlined,
      'Fichas clínicas, cuidadores, pagos y reportes en un solo lugar.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Material(
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color.alphaBlend(
                AppColors.violet.withValues(alpha: 0.22),
                AppColors.bgDeep,
              ),
              Color.alphaBlend(
                AppColors.cyan.withValues(alpha: 0.12),
                AppColors.bgDeep,
              ),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border(right: BorderSide(color: AppColors.line)),
        ),
        padding: const EdgeInsets.all(48),
        alignment: Alignment.center,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Logo(size: 72),
                const SizedBox(height: 24),
                Text(
                  AppStrings.appName,
                  style: AppTextStyles.display(fontSize: 36),
                ),
                const SizedBox(height: 8),
                Text(
                  AppStrings.tagline,
                  style: AppTextStyles.body(
                    fontSize: 16,
                    color: AppColors.textMute,
                  ),
                ),
                const SizedBox(height: 32),
                for (final (icon, text) in _features)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 14,
                      children: [
                        Icon(icon, color: AppColors.cyan, size: 22),
                        Expanded(
                          child: Text(
                            text,
                            style: AppTextStyles.body(
                              fontSize: 14,
                            ).copyWith(height: 1.45),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 0.24),
    child: Image.asset(
      'assets/images/headmouse-logo.jpeg',
      width: size,
      height: size,
      fit: BoxFit.cover,
      excludeFromSemantics: true,
    ),
  );
}
