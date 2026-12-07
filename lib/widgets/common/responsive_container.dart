import 'package:flutter/material.dart';

/// Membatasi lebar konten utama pada layar lebar (tablet, Windows, MacBook, Web)
/// agar kartu tetap proporsional dan nyaman dibaca tanpa melebar berlebihan.
class ResponsiveContainer extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final AlignmentGeometry alignment;

  const ResponsiveContainer({
    super.key,
    required this.child,
    this.maxWidth = 960,
    this.alignment = Alignment.topCenter,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 768) {
          final double targetWidth =
              constraints.maxWidth < maxWidth ? constraints.maxWidth : maxWidth;
          return Align(
            alignment: alignment,
            heightFactor: constraints.hasTightHeight ? null : 1.0,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: maxWidth),
              child: SizedBox(
                width: targetWidth,
                child: child,
              ),
            ),
          );
        }
        return child;
      },
    );
  }
}

/// Menyusun 4 kartu ringkasan secara adaptif:
/// - Layar sempit (< 360px): grid 2 kolom x 2 baris agar angka & label bebas overflow.
/// - Layar normal/lebar (>= 360px): 4 kolom sejajar.
class ResponsiveFourCardGrid extends StatelessWidget {
  final List<Widget> children;
  final double spacing;

  const ResponsiveFourCardGrid({
    super.key,
    required this.children,
    this.spacing = 8,
  }) : assert(children.length == 4);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 360) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: children[0]),
                  SizedBox(width: spacing),
                  Expanded(child: children[1]),
                ],
              ),
              SizedBox(height: spacing),
              Row(
                children: [
                  Expanded(child: children[2]),
                  SizedBox(width: spacing),
                  Expanded(child: children[3]),
                ],
              ),
            ],
          );
        }

        return Row(
          children: [
            Expanded(child: children[0]),
            SizedBox(width: spacing),
            Expanded(child: children[1]),
            SizedBox(width: spacing),
            Expanded(child: children[2]),
            SizedBox(width: spacing),
            Expanded(child: children[3]),
          ],
        );
      },
    );
  }
}
