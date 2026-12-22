import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_colors.dart';
import '../theme/app_text_styles.dart';

/// `true` cuando la app se ve en una pantalla ancha (la web en una
/// computadora): la barra de abajo pasa a ser un menú lateral y las tarjetas
/// se acomodan en columnas. Lo pone `AppFrame` (navigation/app_frame.dart).
class WideLayout extends InheritedWidget {
  const WideLayout({super.key, required this.wide, required super.child});

  final bool wide;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WideLayout>()?.wide ?? false;

  @override
  bool updateShouldNotify(WideLayout oldWidget) => oldWidget.wide != wide;
}

class AppNavItem {
  const AppNavItem({
    required this.icon,
    required this.label,
    required this.builder,
  });

  final IconData icon;
  final String label;
  final WidgetBuilder builder;
}

/// La barra de navegación de cada rol.
///
/// En pantallas anchas no se dibuja abajo: se anota en [SideNav] y la
/// muestra el menú lateral de `AppFrame`.
class AppBottomNav extends StatefulWidget {
  const AppBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
  });

  final List<AppNavItem> items;
  final int currentIndex;

  @override
  State<AppBottomNav> createState() => _AppBottomNavState();
}

class _AppBottomNavState extends State<AppBottomNav> {
  ModalRoute<Object?>? _route;
  bool _registered = false;

  bool get _isOnTop => _route?.isCurrent ?? true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // También avisa cuando esta pantalla vuelve a quedar arriba.
    _route = ModalRoute.of(context);
    final wide = WideLayout.of(context);
    if (wide && !_registered) {
      _registered = true;
      SideNav.instance._add(this);
    } else if (!wide && _registered) {
      _registered = false;
      SideNav.instance._remove(this);
    } else if (_registered) {
      SideNav.instance._changed();
    }
  }

  @override
  void didUpdateWidget(AppBottomNav oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_registered) SideNav.instance._changed();
  }

  @override
  void dispose() {
    if (_registered) SideNav.instance._remove(this);
    super.dispose();
  }

  /// Abre la sección [index]. La actual no se vuelve a abrir, salvo que haya
  /// un detalle encima (pasa en el menú lateral).
  void _go(int index) {
    if (index == widget.currentIndex && _isOnTop) return;
    Navigator.push(
      context,
      MaterialPageRoute(builder: widget.items[index].builder),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (WideLayout.of(context)) return const SizedBox.shrink();
    return BottomNavigationBar(
      currentIndex: widget.currentIndex,
      type: BottomNavigationBarType.fixed,
      backgroundColor: AppColors.bgPanel,
      selectedItemColor: AppColors.cyan,
      unselectedItemColor: AppColors.textMute,
      selectedLabelStyle: AppTextStyles.body(
        fontSize: 11,
        color: AppColors.cyan,
      ),
      unselectedLabelStyle: AppTextStyles.body(
        fontSize: 11,
        color: AppColors.textMute,
      ),
      onTap: _go,
      items: [
        for (final item in widget.items)
          BottomNavigationBarItem(icon: Icon(item.icon), label: item.label),
      ],
    );
  }
}

/// Lo que muestra el menú lateral.
class SideNavEntry {
  const SideNavEntry({
    required this.items,
    required this.currentIndex,
    required this.onSelect,
  });

  final List<AppNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelect;
}

/// Las barras de navegación abiertas en pantallas anchas. El menú lateral
/// muestra la de la pantalla visible o, si encima hay un detalle sin barra,
/// la última que se abrió. Sin ninguna (login, registro), no hay menú.
class SideNav extends ChangeNotifier {
  SideNav._();

  static final instance = SideNav._();

  final _navs = <_AppBottomNavState>[];
  bool _scheduled = false;

  SideNavEntry? get current {
    if (_navs.isEmpty) return null;
    final nav = _navs.lastWhere((n) => n._isOnTop, orElse: () => _navs.last);
    return SideNavEntry(
      items: nav.widget.items,
      currentIndex: nav.widget.currentIndex,
      onSelect: nav._go,
    );
  }

  void _add(_AppBottomNavState nav) {
    _navs.add(nav);
    _changed();
  }

  void _remove(_AppBottomNavState nav) {
    _navs.remove(nav);
    _changed();
  }

  /// Avisa después del cuadro actual: los cambios llegan mientras se
  /// construyen las pantallas.
  void _changed() {
    if (_scheduled) return;
    _scheduled = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _scheduled = false;
        notifyListeners();
      })
      ..ensureVisualUpdate();
  }
}
