import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../audio/sfx.dart';

import '../art/textures.dart';
import '../core/appearance.dart';
import '../core/config.dart';

/// Paleta de madeira da versão web (ui.css).
class Palette {
  static const wood = Color(0xff2a1d14);
  static const wood2 = Color(0xff3a2a1d);
  static const wood3 = Color(0xff4a3626);
  static const border = Color(0xffc9873a);
  static const gold = Color(0xffffd34d);
  static const text = Color(0xfff4ead8);
  static const muted = Color(0xffbfae96);
  static const danger = Color(0xffff8a7a);
  static const ok = Color(0xff9be59a);
  static const focus = Color(0xffffe9a3);
  static const sky = Color(0xff9fe0ff);
}

Color hexColor(int rgb, [double alpha = 1]) => Color.fromARGB((alpha * 255).round(), (rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255);

ThemeData buildTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: const Color(0xff10131c),
    colorScheme: base.colorScheme.copyWith(primary: Palette.gold, secondary: Palette.border, surface: Palette.wood, error: Palette.danger),
    textTheme: base.textTheme.apply(bodyColor: Palette.text, displayColor: Palette.text),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xff1c130d),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Palette.wood3),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Palette.wood3),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: Palette.focus, width: 2),
      ),
      labelStyle: const TextStyle(color: Palette.muted),
      hintStyle: const TextStyle(color: Color(0xff8f8270)),
    ),
  );
}

/// Painel de madeira com borda dourada.
class WoodPanel extends StatelessWidget {
  final Widget child;
  final double? width;
  final EdgeInsets padding;
  const WoodPanel({super.key, required this.child, this.width, this.padding = const EdgeInsets.all(16)});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      padding: padding,
      decoration: BoxDecoration(
        color: Palette.wood.withValues(alpha: 0.97),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Palette.border, width: 3),
        boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 18, offset: Offset(0, 6))],
      ),
      child: child,
    );
  }
}

enum BtnKind { normal, primary, danger, link }

/// Botão no estilo da versão web.
class WoodButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final BtnKind kind;
  final bool expand;
  final bool selected;
  final Widget? leading;
  final double fontSize;
  const WoodButton(
    this.label, {
    super.key,
    this.onPressed,
    this.kind = BtnKind.normal,
    this.expand = false,
    this.selected = false,
    this.leading,
    this.fontSize = 14,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final (bg, fg, bd) = switch (kind) {
      BtnKind.primary => (const Color(0xffc9873a), const Color(0xff1c130d), const Color(0xffffd34d)),
      BtnKind.danger => (const Color(0xff5a2320), Palette.danger, const Color(0xff8a3a32)),
      BtnKind.link => (Colors.transparent, Palette.focus, Colors.transparent),
      BtnKind.normal => (selected ? Palette.wood3 : Palette.wood2, Palette.text, selected ? Palette.gold : Palette.wood3),
    };
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (leading != null) ...[leading!, const SizedBox(width: 6)],
        Flexible(
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: fg,
              fontSize: fontSize,
              fontWeight: kind == BtnKind.primary ? FontWeight.bold : FontWeight.w600,
              decoration: kind == BtnKind.link ? TextDecoration.underline : null,
              decorationColor: fg,
            ),
          ),
        ),
      ],
    );
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Material(
        color: bg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: bd, width: 2),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onPressed == null
              ? null
              : () {
                  sfx.play('click');
                  onPressed!();
                },
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40, minWidth: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Center(widthFactor: 1, child: content),
            ),
          ),
        ),
      ),
    );
  }
}

class Hint extends StatelessWidget {
  final String text;
  final TextAlign? align;
  final double size;
  final Color color;
  const Hint(this.text, {super.key, this.align, this.size = 12, this.color = Palette.muted});
  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: align,
    style: TextStyle(color: color, fontSize: size),
  );
}

/// Mostra uma textura gerada (pixel art, sem suavização).
class TexImage extends StatelessWidget {
  final String keyName;
  final double scale;
  final double opacity;
  const TexImage(this.keyName, {super.key, this.scale = 1, this.opacity = 1});

  @override
  Widget build(BuildContext context) {
    final img = Tex.maybe(keyName);
    if (img == null) return SizedBox(width: 16 * scale, height: 16 * scale);
    return RawImage(
      image: img,
      width: img.width * scale,
      height: img.height * scale,
      filterQuality: FilterQuality.none,
      opacity: AlwaysStoppedAnimation(opacity),
    );
  }
}

/// Ícone de item numa caixa de tamanho fixo.
class ItemIcon extends StatelessWidget {
  final String id;
  final double size;
  final double opacity;
  const ItemIcon(this.id, {super.key, this.size = 32, this.opacity = 1});
  @override
  Widget build(BuildContext context) {
    final img = Tex.maybe('item_$id');
    if (img == null) return SizedBox(width: size, height: size);
    final s = (size / math.max(img.width, img.height)).clamp(0.5, 8).toDouble();
    return SizedBox(
      width: size,
      height: size,
      child: Center(
        child: TexImage('item_$id', scale: s, opacity: opacity),
      ),
    );
  }
}

/// Prévia do herói com o equipamento (como heroPreviewDataUrl da versão web).
class HeroPreview extends StatelessWidget {
  final HelmetId helmet;
  final Appearance look;
  final String gearKey;
  final double scale;
  const HeroPreview({super.key, required this.helmet, required this.look, this.gearKey = '00000', this.scale = 4});

  @override
  Widget build(BuildContext context) {
    final p = ensureHeroSet(helmet, look, gearKey);
    final arm = Tex.get('${p}arm');
    final h = (52 + math.max(0, arm.height - 48)) * scale;
    return ClipRect(
      child: CustomPaint(size: Size(32 * scale, h.toDouble()), painter: _HeroPainter(p, helmet, scale)),
    );
  }
}

class _HeroPainter extends CustomPainter {
  final String p;
  final HelmetId helmet;
  final double scale;
  _HeroPainter(this.p, this.helmet, this.scale);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..filterQuality = FilterQuality.none;
    void draw(ui.Image img, Rect dst) =>
        canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), dst, paint);
    final s = scale;
    final top = 8 * s;
    final shoulderX = 16 * s;
    final shoulderY = top + 22 * s;
    draw(Tex.get('${p}back'), Rect.fromLTWH(shoulderX - 7 * s, shoulderY, 8 * s, 15 * s));
    draw(Tex.get('${p}idle'), Rect.fromLTWH(0, top, 32 * s, 44 * s));
    final arm = Tex.get('${p}arm');
    canvas.save();
    canvas.translate(shoulderX + 2 * s, shoulderY);
    canvas.rotate((helmet == HelmetId.arqueiro ? -60 : -25) * math.pi / 180);
    draw(arm, Rect.fromLTWH(-arm.width / 2 * s, 0, arm.width * s, arm.height * s));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HeroPainter old) => old.p != p || old.scale != scale;
}

/// Pergunta sim/não no estilo do jogo.
Future<bool> confirmDialog(BuildContext context, String text, {String ok = 'Confirmar'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => Center(
      child: WoodPanel(
        width: 380,
        child: Material(
          color: Colors.transparent,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15)),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  WoodButton('Cancelar', onPressed: () => Navigator.pop(ctx, false)),
                  const SizedBox(width: 12),
                  WoodButton(ok, kind: BtnKind.danger, onPressed: () => Navigator.pop(ctx, true)),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
  return r ?? false;
}

/// Cabeçalho de painel com título e botão de fechar.
class PanelTop extends StatelessWidget {
  final Widget title;
  final VoidCallback onClose;
  const PanelTop({super.key, required this.title, required this.onClose});
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontSize: 19, color: Palette.gold, fontWeight: FontWeight.bold),
            child: title,
          ),
        ),
        CloseBtn(onClose: onClose),
      ],
    );
  }
}

class CloseBtn extends StatelessWidget {
  final VoidCallback onClose;
  const CloseBtn({super.key, required this.onClose});
  @override
  Widget build(BuildContext context) => Material(
    color: Palette.wood2,
    shape: const CircleBorder(side: BorderSide(color: Palette.wood3, width: 2)),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onClose,
      child: const SizedBox(width: 40, height: 40, child: Icon(Icons.close, color: Palette.text)),
    ),
  );
}

String pct(double v) => '${jsRound(v * 100)}%';
String sec(double ms) {
  var s = (ms / 1000).toStringAsFixed(1);
  if (s.endsWith('.0')) s = s.substring(0, s.length - 2);
  return '${s.replaceAll('.', ',')}s';
}

/// Moldura comum dos painéis: centralizada e do tamanho da tela.
class GameFrame extends StatelessWidget {
  final double maxWidth;
  final Widget child;
  const GameFrame({super.key, required this.child, this.maxWidth = 920});
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.fromLTRB(8 + pad.left, 8, 8 + pad.right, 8),
        child: SizedBox(
          width: math.min(maxWidth, size.width - 16 - pad.horizontal),
          height: size.height - 16,
          child: WoodPanel(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Material(
              color: Colors.transparent,
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Palette.text, fontSize: 13),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PanelNote extends StatelessWidget {
  final String text;
  final Color color;
  const PanelNote(this.text, {super.key, this.color = Palette.ok});
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 20,
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(color: color, fontSize: 13),
    ),
  );
}

Widget boxed({required Widget child, Color? color, Color? border, EdgeInsets padding = const EdgeInsets.all(8)}) => Container(
  padding: padding,
  decoration: BoxDecoration(
    color: color ?? Palette.wood2,
    borderRadius: BorderRadius.circular(8),
    border: Border.all(color: border ?? Palette.wood3, width: 2),
  ),
  child: child,
);
