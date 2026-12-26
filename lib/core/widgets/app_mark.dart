import 'package:flutter/material.dart';

/// The CampusPool icon, shared by the splash and welcome screens so it can
/// fly between them.
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size = 72});
  final double size;

  @override
  Widget build(BuildContext context) => Hero(
        tag: 'app-mark',
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(size * .235),
            boxShadow: const [
              BoxShadow(color: Color(0x40000000), blurRadius: 22, offset: Offset(0, 9)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(size * .235),
            child: Image.asset('assets/icon/mark.png', semanticLabel: 'CampusPool'),
          ),
        ),
      );
}
