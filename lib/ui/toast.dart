import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../audio/sfx.dart';
import 'theme.dart';

class ToastAction {
  final String label;
  final bool primary;

  /// Devolve false para manter o aviso aberto.
  final bool Function() onTap;
  const ToastAction(this.label, this.onTap, {this.primary = false});
}

class ToastData {
  final int id;
  final String text;
  final String? title;
  final Widget? media;
  final List<ToastAction> actions;
  final bool sticky;
  final bool quiet;
  ToastData(this.id, this.text, this.title, this.media, this.actions, this.sticky, this.quiet);
}

/// Avisos que entram pela lateral (amigo entrou, missão completa, convite de troca...).
class Toasts extends ChangeNotifier {
  final List<ToastData> items = [];
  int _next = 0;

  /// `ms: 0` não some sozinho. Devolve a função que fecha o aviso.
  void Function() show(String text, {String? title, int? ms, bool quiet = false, Widget? media, List<ToastAction> actions = const []}) {
    final data = ToastData(_next++, text, title, media, actions, ms == 0, quiet);
    items.add(data);
    // no máximo 4 de uma vez: o mais antigo sai (menos os que esperam resposta)
    while (items.length > 4) {
      final oldest = items.where((x) => !x.sticky).firstOrNull;
      if (oldest == null) break;
      items.remove(oldest);
    }
    if (!quiet) sfx.play('chat');
    notifyListeners();
    void close() {
      if (items.remove(data)) notifyListeners();
    }

    if (ms != 0) Timer(Duration(milliseconds: ms ?? (actions.isNotEmpty ? 20000 : 6000)), close);
    return close;
  }

  void dismiss(ToastData d) {
    if (items.remove(d)) notifyListeners();
  }

  void clear() {
    items.clear();
    notifyListeners();
  }
}

final Toasts toasts = Toasts();

/// Pilha de avisos no canto superior direito.
class ToastHost extends StatelessWidget {
  const ToastHost({super.key});

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return Positioned(
      right: 8 + pad.right,
      top: 56,
      width: 300,
      child: ListenableBuilder(
        listenable: toasts,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [for (final d in toasts.items) _ToastCard(d, key: ValueKey(d.id))],
        ),
      ),
    );
  }
}

class _ToastCard extends StatelessWidget {
  final ToastData d;
  const _ToastCard(this.d, {super.key});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: d.quiet ? 0 : 1, end: 0),
      duration: const Duration(milliseconds: 220),
      builder: (context, v, child) => Transform.translate(offset: Offset(v * 320, 0), child: child),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Palette.wood.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: d.sticky ? Palette.gold : Palette.border, width: 2),
          boxShadow: const [BoxShadow(color: Color(0x88000000), blurRadius: 10)],
        ),
        child: Material(
          color: Colors.transparent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (d.media != null) ...[SizedBox(width: 40, height: 40, child: Center(child: d.media)), const SizedBox(width: 8)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (d.title != null)
                          Text(
                            d.title!,
                            style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        Text(d.text, style: const TextStyle(color: Palette.text, fontSize: 12)),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      toasts.dismiss(d);
                    },
                    child: const Padding(
                      padding: EdgeInsets.all(2),
                      child: Icon(Icons.close, size: 16, color: Palette.muted),
                    ),
                  ),
                ],
              ),
              if (d.actions.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final a in d.actions)
                      WoodButton(
                        a.label,
                        fontSize: 12,
                        kind: a.primary ? BtnKind.primary : BtnKind.normal,
                        onPressed: () {
                          if (a.onTap()) {
                            toasts.dismiss(d);
                          }
                        },
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
