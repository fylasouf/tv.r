import 'package:flutter/material.dart';

const bg = Color(0xFF0B0D10), keyColor = Color(0xFF1B1F26), accent = Color(0xFF7C5CFF);

final condorTheme = ThemeData(
  brightness: Brightness.dark,
  scaffoldBackgroundColor: bg,
  colorScheme: ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark)
      .copyWith(primary: accent, onPrimary: Colors.white, surface: bg, onSurface: Colors.white),
  navigationBarTheme: const NavigationBarThemeData(backgroundColor: Color(0xFF101318), height: 66),
);

/// A tactile key: sinks, shrinks and glows while pressed.
class RemoteKey extends StatefulWidget {
  const RemoteKey({super.key, required this.onTap, required this.size, required this.semantics, this.icon, this.label, this.color});
  final VoidCallback onTap;
  final double size;
  final String semantics;
  final IconData? icon;
  final String? label;
  final Color? color;
  @override
  State<RemoteKey> createState() => _RemoteKeyState();
}

class _RemoteKeyState extends State<RemoteKey> {
  bool down = false;
  void sink(bool v) => setState(() => down = v);

  @override
  Widget build(BuildContext context) {
    final glow = widget.color ?? accent;
    return Semantics(
      button: true,
      label: widget.semantics,
      child: GestureDetector(
        onTapDown: (_) => sink(true),
        onTapCancel: () => sink(false),
        onTapUp: (_) => sink(false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: down ? .92 : 1,
          duration: const Duration(milliseconds: 90),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: widget.size,
            height: widget.size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: down ? const [Color(0xFF12151A), keyColor] : const [Color(0xFF2A2F39), Color(0xFF171A20)],
              ),
              border: Border.all(color: down || widget.color != null ? glow.withOpacity(.75) : Colors.white10),
              boxShadow: [
                if (down) BoxShadow(color: glow.withOpacity(.5), blurRadius: 18)
                else const BoxShadow(color: Colors.black87, blurRadius: 8, offset: Offset(0, 4)),
              ],
            ),
            child: widget.label != null
                ? Text(widget.label!, style: TextStyle(fontSize: widget.size * .3, fontWeight: FontWeight.w700))
                : Icon(widget.icon, size: widget.size * .42, color: widget.color ?? Colors.white),
          ),
        ),
      ),
    );
  }
}

/// Original mark: two swept wings.
class CondorLogo extends CustomPainter {
  const CondorLogo();
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final p = Path()
      ..moveTo(0, h * .1)
      ..quadraticBezierTo(w * .3, h * .15, w * .5, h * .55)
      ..quadraticBezierTo(w * .7, h * .15, w, h * .1)
      ..lineTo(w * .82, h * .45)
      ..lineTo(w * .9, h * .46)
      ..quadraticBezierTo(w * .65, h * .6, w * .5, h)
      ..quadraticBezierTo(w * .35, h * .6, w * .1, h * .46)
      ..lineTo(w * .18, h * .45)
      ..close();
    canvas.drawPath(p, Paint()..color = accent..maskFilter = const MaskFilter.blur(BlurStyle.solid, 8));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
