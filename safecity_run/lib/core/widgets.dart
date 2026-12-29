import 'package:flutter/material.dart';
import '../models/alert_models.dart';
import 'theme.dart';
import 'utils.dart';

/// Fond dégradé pastel (lavande → rose) utilisé sur presque tous les écrans.
class GradientBackground extends StatelessWidget {
  const GradientBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.gradTop, AppColors.gradMid, AppColors.gradBottom],
            stops: [0, .55, 1],
          ),
        ),
        child: child,
      );
}

/// Hauteur occupée par la barre de navigation basse (+ zone système).
double navInset(BuildContext context) =>
    96 + MediaQuery.of(context).padding.bottom;

class PrimaryButton extends StatelessWidget {
  const PrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.blue = false,
    this.loading = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final bool blue;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final colors = !enabled && !loading
        ? [Colors.white, const Color(0xFFEDEEF6)]
        : blue
            ? [const Color(0xFF1070FF), const Color(0xFF0B4FE0)]
            : [const Color(0xFFF5557A), AppColors.coralDark];
    final glow = blue ? AppColors.blue : AppColors.coral;
    return Container(
      height: 54,
      decoration: BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: colors),
        borderRadius: BorderRadius.circular(27),
        boxShadow: [
          BoxShadow(
            color: enabled || loading
                ? glow.withOpacity(.35)
                : AppColors.navy.withOpacity(.1),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(27),
          onTap: enabled ? onPressed : null,
          child: Center(
            child: loading
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.5, color: Colors.white))
                : Text(
                    label,
                    style: TextStyle(
                      color: enabled ? Colors.white : AppColors.muted,
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.onTap,
    this.borderColor,
    this.accent,
    this.radius = 18,
  });
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;
  final Color? borderColor;

  /// Barre colorée à gauche (utilisée pour les notifications).
  final Color? accent;
  final double radius;

  @override
  Widget build(BuildContext context) {
    Widget content = Padding(padding: padding, child: child);
    if (accent != null) {
      content = IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: accent),
            Expanded(child: content),
          ],
        ),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
        border: borderColor == null
            ? null
            : Border.all(color: borderColor!, width: 2),
        boxShadow: [
          BoxShadow(
            color: AppColors.navy.withOpacity(.09),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Material(
          color: Colors.transparent,
          child: onTap == null
              ? content
              : InkWell(onTap: onTap, child: content),
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});
  final AlertStatus status;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
            color: status.color, borderRadius: BorderRadius.circular(20)),
        child: Text(status.label,
            style: const TextStyle(
                color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
      );
}

class CategoryBox extends StatelessWidget {
  const CategoryBox(this.category, {super.key, this.size = 44});
  final AlertCategory category;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: category.color.withOpacity(.16),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(category.icon, color: category.color, size: size * .52),
      );
}

/// Ligne d'alerte réutilisée dans « Mes signalements » et ailleurs.
class AlertTile extends StatelessWidget {
  const AlertTile({super.key, required this.alert, this.onTap});
  final CityAlert alert;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => AppCard(
        onTap: onTap,
        child: Row(
          children: [
            CategoryBox(alert.category),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(alert.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('${timeAgo(alert.createdAt)} · ${alert.address}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 10.5, color: AppColors.muted)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusBadge(alert.status),
          ],
        ),
      );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 8),
        child: Text(text.toUpperCase(),
            style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
                letterSpacing: .3)),
      );
}

class AppChip extends StatelessWidget {
  const AppChip(this.label, {super.key, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.navy : Colors.white,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                  color: AppColors.navy.withOpacity(.1),
                  blurRadius: 8,
                  offset: const Offset(0, 3))
            ],
          ),
          child: Text(label,
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppColors.ink)),
        ),
      );
}

class BackBar extends StatelessWidget {
  const BackBar({super.key, required this.label, required this.onTap, this.color});
  final String label;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.chevron_left_rounded, color: color ?? AppColors.navy),
              const SizedBox(width: 2),
              Text(label,
                  style: TextStyle(fontSize: 13, color: color ?? AppColors.navy)),
            ],
          ),
        ),
      );
}

/// Champ avec pastille d'icône colorée (style de l'application de référence).
class IconField extends StatefulWidget {
  const IconField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    this.obscure = false,
    this.valid = false,
    this.keyboardType,
    this.onChanged,
  });
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final bool obscure;
  final bool valid;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;

  @override
  State<IconField> createState() => _IconFieldState();
}

class _IconFieldState extends State<IconField> {
  bool _hide = true;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.92),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: AppColors.navy.withOpacity(.08),
              blurRadius: 14,
              offset: const Offset(0, 4))
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
                color: widget.iconBg, borderRadius: BorderRadius.circular(12)),
            child: Icon(widget.icon, color: widget.iconColor, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: TextField(
              controller: widget.controller,
              obscureText: widget.obscure && _hide,
              keyboardType: widget.keyboardType,
              onChanged: widget.onChanged,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
              decoration: InputDecoration(
                labelText: widget.label,
                labelStyle:
                    const TextStyle(fontSize: 12, color: AppColors.muted),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 6),
              ),
            ),
          ),
          if (widget.obscure)
            GestureDetector(
              onTap: () => setState(() => _hide = !_hide),
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Icon(
                    _hide ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                    color: AppColors.navy,
                    size: 22),
              ),
            ),
          if (widget.valid)
            Container(
              width: 24,
              height: 24,
              margin: const EdgeInsets.only(left: 4),
              decoration: const BoxDecoration(
                  color: AppColors.teal, shape: BoxShape.circle),
              child: const Icon(Icons.check, color: Colors.white, size: 15),
            ),
        ],
      ),
    );
  }
}

/// Logo SafeCity : bouclier dégradé + pin + coche.
class SafeCityLogo extends StatelessWidget {
  const SafeCityLogo({super.key, this.size = 80});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _LogoPainter()),
      );
}

class _LogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final k = s.width / 100;
    final shield = Path()
      ..moveTo(50 * k, 5 * k)
      ..lineTo(88 * k, 19 * k)
      ..lineTo(88 * k, 49 * k)
      ..cubicTo(88 * k, 74 * k, 70 * k, 90 * k, 50 * k, 96 * k)
      ..cubicTo(30 * k, 90 * k, 12 * k, 74 * k, 12 * k, 49 * k)
      ..lineTo(12 * k, 19 * k)
      ..close();
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [AppColors.blue, AppColors.purple, AppColors.coral],
        stops: [0, .55, 1],
      ).createShader(Rect.fromLTWH(0, 0, s.width, s.height));
    canvas.drawPath(shield, paint);

    final pin = Path()
      ..moveTo(35 * k, 37 * k)
      ..arcToPoint(Offset(65 * k, 37 * k), radius: Radius.circular(15 * k))
      ..cubicTo(65 * k, 49 * k, 50 * k, 65 * k, 50 * k, 65 * k)
      ..cubicTo(50 * k, 65 * k, 35 * k, 49 * k, 35 * k, 37 * k)
      ..close();
    canvas.drawPath(pin, Paint()..color = Colors.white);

    final check = Path()
      ..moveTo(45 * k, 37 * k)
      ..lineTo(49 * k, 41 * k)
      ..lineTo(56 * k, 33 * k);
    canvas.drawPath(
      check,
      Paint()
        ..color = AppColors.purple
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5 * k
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
